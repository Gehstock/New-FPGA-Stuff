module Circus_Top (
    input  logic        clk,
    input  logic        reset,
    input  logic [2:0]  core_mod,
    input  logic        overlay,
    input  logic [7:0]  dsw,
    input  logic [7:0]  inputs,
    input  logic [7:0]  paddle,
    input  logic        ioctl_download,
    input  logic [7:0]  ioctl_index,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    output logic [2:0]  video_r,
    output logic [2:0]  video_g,
    output logic [2:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb,
    output logic [9:0]  audio
);

    logic [3:0] clk_div;
    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            clk_div <= 4'd0;
        else
            clk_div <= clk_div + 4'd1;
    end

    wire pix_en = (clk_div[0] == 1'b1);
    wire cpu_en = (clk_div == 4'b1111);

    logic [9:0] init_cnt;
    wire        ram_init_done = init_cnt[9];

    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            init_cnt <= 10'd0;
        else if (!ram_init_done)
            init_cnt <= init_cnt + 10'd1;
    end

    wire cpu_reset_n = ~reset && ram_init_done && ~ioctl_download;

    logic [23:0] cpu_a_full;
    wire  [15:0] cpu_a = cpu_a_full[15:0];
    logic [7:0]  cpu_di;
    logic [7:0]  cpu_do;
    logic        cpu_rw_n;
    logic        irq_n;

    T65 u_cpu (
        .Mode    (2'b00),
        .BCD_en  (1'b1),
        .Res_n   (cpu_reset_n),
        .Enable  (cpu_en),
        .Clk     (clk),
        .Rdy     (1'b1),
        .Abort_n (1'b1),
        .IRQ_n   (irq_n),
        .NMI_n   (1'b1),
        .SO_n    (1'b1),
        .R_W_n   (cpu_rw_n),
        .A       (cpu_a_full),
        .DI      (cpu_di),
        .DO      (cpu_do)
    );

    logic [7:0] work_ram [0:511];
    logic [7:0] ram_q;

    wire       ram_cs   = (cpu_a[15:12] == 4'h0);
    wire       ram_we   = !ram_init_done ? 1'b1 : (cpu_en && !cpu_rw_n && ram_cs);
    wire [8:0] ram_addr = !ram_init_done ? init_cnt[8:0] : cpu_a[8:0];
    wire [7:0] ram_din  = !ram_init_done ? (init_cnt[0] ? 8'hF0 : 8'h00) : cpu_do;

    always_ff @(posedge clk) begin
        if (ram_we)
            work_ram[ram_addr] <= ram_din;
        ram_q <= work_ram[ram_addr];
    end

    logic [7:0] rom_q;
    wire rom_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr[15:12] == 4'h0);

    dpram #(12, 8) u_prog_rom (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (rom_we),
        .addr_a   (ioctl_addr[11:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (cpu_a[11:0]),
        .din_b    (8'h00),
        .dout_b   (rom_q)
    );

    logic [7:0] clown_x;
    logic [7:0] clown_y;
    logic [7:0] clown_z;
    logic       sound_wr;
    logic       video_invert;
    logic       collision_irq;

    wire paddle_read = cpu_en && cpu_rw_n && (cpu_a[15:12] == 4'hD);

    always_ff @(posedge clk or negedge cpu_reset_n) begin
        if (!cpu_reset_n) begin
            clown_x      <= 8'd0;
            clown_y      <= 8'd0;
            clown_z      <= 8'd0;
            sound_wr     <= 1'b0;
            video_invert <= 1'b0;
        end else begin
            sound_wr <= 1'b0;
            if (cpu_en && !cpu_rw_n) begin
                case (cpu_a[15:12])
                    4'h2: clown_x <= cpu_do;
                    4'h3: clown_y <= cpu_do;
                    4'h8,
                    4'h9: begin
                        clown_z  <= cpu_do;
                        sound_wr <= 1'b1;
                        if (core_mod != 3'd2) begin
                            if (cpu_do[6:4] == 3'd3) video_invert <= 1'b0;
                            if (cpu_do[6:4] == 3'd5) video_invert <= 1'b1;
                        end else begin
                            video_invert <= cpu_do[2];
                        end
                    end
                    default: ;
                endcase
            end
        end
    end

    logic video_vb_d;
    always_ff @(posedge clk or negedge cpu_reset_n) begin
        if (!cpu_reset_n) begin
            irq_n      <= 1'b1;
            video_vb_d <= 1'b0;
        end else begin
            video_vb_d <= video_vb;
            if (paddle_read)
                irq_n <= 1'b1;
            else if (core_mod == 3'd3) begin
                if (video_vb && !video_vb_d)
                    irq_n <= 1'b0;
            end else begin
                if (collision_irq)
                    irq_n <= 1'b0;
            end
        end
    end

    logic [7:0] vram_q;
    wire vblank_bit = (core_mod == 3'd2 || core_mod == 3'd3) ? video_vb : ~video_vb;

    always_comb begin
        if (!cpu_rw_n) begin
            cpu_di = cpu_do;
        end else begin
            case (cpu_a[15:12])
                4'h0:    cpu_di = ram_q;
                4'h1:    cpu_di = rom_q;
                4'h4,
                4'h5:    cpu_di = vram_q;
                4'hA,
                4'hB:    cpu_di = inputs;
                4'hC:    cpu_di = {vblank_bit, dsw[6:0]};
                4'hD:    cpu_di = paddle;
                4'hE,
                4'hF:    cpu_di = rom_q;
                default: cpu_di = 8'hFF;
            endcase
        end
    end

    wire vram_we = cpu_en && !cpu_rw_n && (cpu_a[15:13] == 3'b010);

    Circus_Video u_video (
        .clk            (clk),
        .pix_en         (pix_en),
        .reset          (reset),
        .core_mod       (core_mod),
		  .overlay			(overlay),
        .ioctl_download (ioctl_download),
        .ioctl_index    (ioctl_index),
        .ioctl_wr       (ioctl_wr),
        .ioctl_addr     (ioctl_addr),
        .ioctl_dout     (ioctl_dout),
        .cpu_vram_addr  (cpu_a[9:0]),
        .cpu_vram_data  (cpu_do),
        .cpu_vram_we    (vram_we),
        .cpu_vram_q     (vram_q),
        .clown_x        (clown_x),
        .clown_y        (clown_y),
        .clown_z        (clown_z),
        .video_invert   (video_invert),
        .collision_irq  (collision_irq),
        .video_r        (video_r),
        .video_g        (video_g),
        .video_b        (video_b),
        .video_hs       (video_hs),
        .video_vs       (video_vs),
        .video_hb       (video_hb),
        .video_vb       (video_vb)
    );

    Circus_Audio u_audio (
        .clk      (clk),
        .reset    (reset),
        .core_mod (core_mod),
        .sound_wr (sound_wr),
        .data_in  (clown_z),
        .audio    (audio)
    );

endmodule

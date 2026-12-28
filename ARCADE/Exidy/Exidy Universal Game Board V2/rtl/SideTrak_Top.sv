module SideTrak_Top (
    input  logic        clk,
    input  logic        reset,
    input  logic [2:0]  core_mod,
    input  logic [7:0]  dsw,
    input  logic [7:0]  in0,
    input  logic [7:0]  in2,
    input  logic [7:0]  in3,
    input  logic [7:0]  in4,
    input  logic [7:0]  int_extra,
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
    output logic [9:0]  audio,
    output logic [1:0]  leds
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
    wire cpu_reset_n = ~reset && ~ioctl_download;

    logic [23:0] cpu_a_full;
    wire  [15:0] cpu_a = cpu_a_full[15:0];
    logic [7:0]  cpu_di;
    logic [7:0]  cpu_do;
    logic        cpu_rw_n;
    logic        irq_n;
    logic        nmi_n;

    T65 u_cpu (
        .Mode    (2'b00),
        .BCD_en  (1'b1),
        .Res_n   (cpu_reset_n),
        .Enable  (cpu_en),
        .Clk     (clk),
        .Rdy     (1'b1),
        .Abort_n (1'b1),
        .IRQ_n   (irq_n),
        .NMI_n   (nmi_n),
        .SO_n    (1'b1),
        .R_W_n   (cpu_rw_n),
        .A       (cpu_a_full),
        .DI      (cpu_di),
        .DO      (cpu_do)
    );

    wire is_early_hw = (core_mod <= 3'd3);
    wire is_rallys   = (core_mod == 3'd3);
    wire is_2bpp     = (core_mod >= 3'd6);
    wire is_fax      = (core_mod == 3'd7);

    logic [7:0] work_ram [0:2047];
    logic [7:0] ram_q;
    wire        ram_cs = is_fax ? (cpu_a[15:11] == 5'b00000) : (cpu_a[15:10] == 6'b000000);
    wire        ram_we = cpu_en && !cpu_rw_n && ram_cs;

    always_ff @(posedge clk) begin
        if (ram_we)
            work_ram[cpu_a[10:0]] <= cpu_do;
        ram_q <= work_ram[cpu_a[10:0]];
    end

    logic [4:0] fax_bank;
    always_ff @(posedge clk or negedge cpu_reset_n) begin
        if (!cpu_reset_n)
            fax_bank <= 5'd0;
        else if (cpu_en && !cpu_rw_n && is_fax && (cpu_a == 16'h2000))
            fax_bank <= cpu_do[4:0];
    end

    logic [7:0] main_rom_q;
    wire main_rom_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr[24:15] == 10'd0);

    logic [14:0] main_rom_addr;
    always_comb begin
        if (is_early_hw) begin
            if (cpu_a[15:8] == 8'hFF)
                main_rom_addr = {1'b0, 6'h3F, cpu_a[7:0]};
            else if (is_rallys && (cpu_a[15:11] == 5'b11111))
                main_rom_addr = {1'b0, 3'b111, cpu_a[10:0]};
            else
                main_rom_addr = {1'b0, cpu_a[13:0]};
        end else begin
            main_rom_addr = cpu_a[14:0];
        end
    end

    dpram #(15, 8) u_main_rom (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (main_rom_we),
        .addr_a   (ioctl_addr[14:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (main_rom_addr),
        .din_b    (8'h00),
        .dout_b   (main_rom_q)
    );

    logic [7:0] spr1_x, spr1_y, spr2_x, spr2_y;
    logic [7:0] spr_no, spr_en;
    logic [7:0] color_latch [0:2];
    logic [7:0] sound_port1, sound_port2;
    logic       sound_wr1, sound_wr2;

    always_ff @(posedge clk or negedge cpu_reset_n) begin
        if (!cpu_reset_n) begin
            spr1_x      <= 8'd0;
            spr1_y      <= 8'd0;
            spr2_x      <= 8'd0;
            spr2_y      <= 8'd0;
            spr_no      <= 8'd0;
            spr_en      <= 8'd0;
            sound_port1 <= 8'd0;
            sound_port2 <= 8'd0;
            sound_wr1   <= 1'b0;
            sound_wr2   <= 1'b0;
            leds        <= 2'b00;
            case (core_mod)
                3'd0: begin
                    color_latch[2] <= 8'hF8;
                    color_latch[1] <= 8'hDC;
                    color_latch[0] <= 8'hB8;
                end
                3'd1: begin
                    color_latch[2] <= 8'h54;
                    color_latch[1] <= 8'hEE;
                    color_latch[0] <= 8'h6B;
                end
                3'd2,
                3'd3: begin
                    color_latch[2] <= 8'hDA;
                    color_latch[1] <= 8'hEE;
                    color_latch[0] <= 8'h61;
                end
                default: begin
                    color_latch[2] <= 8'h00;
                    color_latch[1] <= 8'h00;
                    color_latch[0] <= 8'h00;
                end
            endcase
        end else begin
            sound_wr1 <= 1'b0;
            sound_wr2 <= 1'b0;
            if (cpu_en && !cpu_rw_n) begin
                if (is_rallys && (cpu_a == 16'h5000))      spr1_x <= cpu_do;
                else if (is_rallys && (cpu_a == 16'h5001)) spr1_y <= cpu_do;
                else if (is_rallys && (cpu_a == 16'h5300)) spr2_x <= cpu_do;
                else if (is_rallys && (cpu_a == 16'h5301)) spr2_y <= cpu_do;
                else if ((cpu_a & 16'hFFC0) == 16'h5000)   spr1_x <= cpu_do;
                else if ((cpu_a & 16'hFFC0) == 16'h5040)   spr1_y <= cpu_do;
                else if ((cpu_a & 16'hFFC0) == 16'h5080)   spr2_x <= cpu_do;
                else if ((cpu_a & 16'hFFC0) == 16'h50C0)   spr2_y <= cpu_do;
                else if ((cpu_a & 16'hFF03) == 16'h5100)   spr_no <= cpu_do;
                else if ((cpu_a & 16'hFF03) == 16'h5101) begin
                    spr_en <= cpu_do;
                    if (core_mod == 3'd5)
                        leds <= {~cpu_do[4], ~cpu_do[2]};
                end
                else if (cpu_a == 16'h5200) begin
                    sound_port1 <= cpu_do;
                    sound_wr1   <= 1'b1;
                end
                else if (cpu_a == 16'h5201) begin
                    sound_port2 <= cpu_do;
                    sound_wr2   <= 1'b1;
                end
                else if (cpu_a == 16'h5210) color_latch[0] <= cpu_do;
                else if (cpu_a == 16'h5211) color_latch[1] <= cpu_do;
                else if (cpu_a == 16'h5212) color_latch[2] <= cpu_do;
            end
        end
    end

    logic [2:0] col_mask, col_inv;
    always_comb begin
        case (core_mod)
            3'd0, 3'd1, 3'd2, 3'd3: begin col_mask = 3'b000; col_inv = 3'b000; end
            3'd4:                   begin col_mask = 3'b001; col_inv = 3'b001; end
            3'd5:                   begin col_mask = 3'b101; col_inv = 3'b000; end
            3'd6:                   begin col_mask = 3'b101; col_inv = 3'b001; end
            3'd7:                   begin col_mask = 3'b001; col_inv = 3'b001; end
            default:                begin col_mask = 3'b000; col_inv = 3'b000; end
        endcase
    end

    logic [2:0] col_detect;
    logic [7:0] int_cond;
    logic       video_vb_d;
    wire        int_read = cpu_en && cpu_rw_n && ((cpu_a & 16'hFF03) == 16'h5103);

    always_ff @(posedge clk or negedge cpu_reset_n) begin
        if (!cpu_reset_n) begin
            irq_n      <= 1'b1;
            int_cond   <= 8'h80;
            video_vb_d <= 1'b0;
        end else begin
            video_vb_d <= video_vb;
            if (int_read) begin
                irq_n <= 1'b1;
            end else if (video_vb && !video_vb_d) begin
                int_cond <= {1'b0, int_extra[6:5], (col_inv ^ 3'b000) & col_mask, int_extra[1:0]};
                irq_n    <= 1'b0;
            end else if (|(col_detect & col_mask)) begin
                int_cond <= {~video_vb, int_extra[6:5], ((col_detect ^ col_inv) & col_mask), int_extra[1:0]};
                irq_n    <= 1'b0;
            end
        end
    end

    logic [19:0] nmi_cnt;
    always_ff @(posedge clk or negedge cpu_reset_n) begin
        if (!cpu_reset_n) begin
            nmi_cnt <= 20'd0;
            nmi_n   <= 1'b1;
        end else begin
            if (nmi_cnt >= 20'd18815) begin
                nmi_cnt <= 20'd0;
                nmi_n   <= 1'b0;
            end else begin
                nmi_cnt <= nmi_cnt + 20'd1;
                if (nmi_cnt == 20'd32)
                    nmi_n <= 1'b1;
            end
        end
    end

    logic [7:0] vram_q, cram_q;
    wire vram_we = cpu_en && !cpu_rw_n && (cpu_a[15:11] == 5'b01000);
    wire cram_cs = is_2bpp ? (cpu_a[15:12] == 4'h6) : (cpu_a[15:11] == 5'b01001);
    wire cram_we = cpu_en && !cpu_rw_n && cram_cs && (core_mod != 3'd0);

    logic [7:0] fax_rom_q;
    wire fax_rom_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr >= 25'h10000) && (ioctl_addr < 25'h40000);
    wire [17:0] fax_rom_addr = {fax_bank, cpu_a[12:0]};

//    dpram #(18, 8) u_fax_rom (
//        .clk_a    (clk),
//        .enable_a (1'b1),
//        .we_a     (fax_rom_we),
//        .addr_a   (ioctl_addr[17:0]),
//        .din_a    (ioctl_dout),
//        .dout_a   (),
//        .clk_b    (clk),
//        .enable_b (1'b1),
//        .we_b     (1'b0),
//        .addr_b   (fax_rom_addr),
//        .din_b    (8'h00),
//        .dout_b   (fax_rom_q)
//    );

    always_comb begin
        if (!cpu_rw_n) begin
            cpu_di = cpu_do;
        end else if (ram_cs) begin
            cpu_di = ram_q;
        end else if (is_fax && (cpu_a == 16'h1A00)) begin
            cpu_di = in4;
        end else if (is_fax && (cpu_a == 16'h1C00)) begin
            cpu_di = in3;
        end else if (is_fax && (cpu_a >= 16'h2000) && (cpu_a <= 16'h3FFF)) begin
            cpu_di = fax_rom_q;
        end else if (is_early_hw && (cpu_a >= 16'h0800) && (cpu_a <= 16'h3FFF)) begin
            cpu_di = main_rom_q;
        end else if (cpu_a[15:11] == 5'b01000) begin
            cpu_di = vram_q;
        end else if (cram_cs) begin
            cpu_di = cram_q;
        end else if ((cpu_a & 16'hFF03) == 16'h5100) begin
            cpu_di = dsw;
        end else if ((cpu_a & 16'hFF03) == 16'h5101) begin
            cpu_di = in0;
        end else if ((cpu_a & 16'hFF03) == 16'h5103) begin
            cpu_di = int_cond;
        end else if (cpu_a == 16'h5213) begin
            cpu_di = in2;
        end else if (cpu_a[15]) begin
            cpu_di = main_rom_q;
        end else begin
            cpu_di = 8'hFF;
        end
    end

    SideTrak_Video u_video (
        .clk            (clk),
        .pix_en         (pix_en),
        .reset          (reset),
        .core_mod       (core_mod),
        .is_2bpp        (is_2bpp),
        .ioctl_download (ioctl_download),
        .ioctl_index    (ioctl_index),
        .ioctl_wr       (ioctl_wr),
        .ioctl_addr     (ioctl_addr),
        .ioctl_dout     (ioctl_dout),
        .cpu_vram_addr  (cpu_a[9:0]),
        .cpu_vram_data  (cpu_do),
        .cpu_vram_we    (vram_we),
        .cpu_vram_q     (vram_q),
        .cpu_cram_addr  (cpu_a[11:0]),
        .cpu_cram_data  (cpu_do),
        .cpu_cram_we    (cram_we),
        .cpu_cram_q     (cram_q),
        .spr1_x         (spr1_x),
        .spr1_y         (spr1_y),
        .spr2_x         (spr2_x),
        .spr2_y         (spr2_y),
        .spr_no         (spr_no),
        .spr_en         (spr_en),
        .color_r        (color_latch[2]),
        .color_g        (color_latch[1]),
        .color_b        (color_latch[0]),
        .col_detect     (col_detect),
        .video_r        (video_r),
        .video_g        (video_g),
        .video_b        (video_b),
        .video_hs       (video_hs),
        .video_vs       (video_vs),
        .video_hb       (video_hb),
        .video_vb       (video_vb)
    );

    SideTrak_Audio u_audio (
        .clk            (clk),
        .reset          (reset),
        .core_mod       (core_mod),
        .ioctl_download (ioctl_download),
        .ioctl_index    (ioctl_index),
        .ioctl_wr       (ioctl_wr),
        .ioctl_addr     (ioctl_addr),
        .ioctl_dout     (ioctl_dout),
        .port1_wr       (sound_wr1),
        .port1_data     (sound_port1),
        .port2_wr       (sound_wr2),
        .port2_data     (sound_port2),
        .audio          (audio)
    );

endmodule

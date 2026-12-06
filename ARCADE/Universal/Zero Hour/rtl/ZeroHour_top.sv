module ZeroHour_top (
    input  logic        clk_20,
    input  logic        rst_n,
    input  logic        core_mod,
    input  logic [7:0]  p1,
    input  logic [7:0]  p2,
    input  logic [7:0]  dsw1,
    input  logic [7:0]  dsw2,
    input  logic        coin1,
    input  logic        coin2,
    input  logic        ioctl_download,
    input  logic [7:0]  ioctl_index,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    output logic [16:1] cpu1_addr,
    input  logic [15:0] cpu1_q,
    output logic [16:1] cpu2_addr,
    input  logic [15:0] cpu2_q,
    output logic [16:2] sp_addr,
    input  logic [31:0] sp_q,
    output logic [7:0]  audio,
    output logic        ce_pix,
    output logic [4:0]  video_r,
    output logic [4:0]  video_g,
    output logic [4:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb
);

    logic [2:0] cpu_cnt;
    logic       clk_cpu;
    logic       clk_vid;

    always_ff @(posedge clk_20 or negedge rst_n) begin
        if (!rst_n) begin
            cpu_cnt <= 3'd0;
            clk_cpu <= 1'b0;
            clk_vid <= 1'b0;
        end else begin
            clk_vid <= ~clk_vid;
            if (cpu_cnt == 3'd4) begin
                cpu_cnt <= 3'd0;
                clk_cpu <= 1'b1;
            end else begin
                cpu_cnt <= cpu_cnt + 3'd1;
                if (cpu_cnt == 3'd1) clk_cpu <= 1'b0;
            end
        end
    end

    logic [15:0] z80_addr;
    logic [7:0]  z80_data_out;
    logic [7:0]  z80_data_in;
    logic        z80_mreq_n;
    logic        z80_rd_n;
    logic        z80_wr_n;
    logic        z80_int_n;
    logic        z80_nmi_n;

    wire cpu_mreq = ~z80_mreq_n;
    wire cpu_rd   = ~z80_rd_n;
    wire cpu_wr   = ~z80_wr_n;

    wire rom_en   = cpu_mreq && (z80_addr <= 16'h2FFF);
    wire ram_en   = cpu_mreq && (core_mod ? (z80_addr >= 16'h6000 && z80_addr <= 16'h67FF)
                                             : (z80_addr >= 16'h3000 && z80_addr <= 16'h37FF));
    wire spram_en = cpu_mreq && (core_mod ? (z80_addr >= 16'h6800 && z80_addr <= 16'h6BFF)
                                             : (z80_addr >= 16'h3800 && z80_addr <= 16'h3BFF));
    wire vram_en  = cpu_mreq && (z80_addr >= 16'h4000 && z80_addr <= 16'h43FF);

    assign cpu1_addr = {3'b000, z80_addr[13:1]};
    wire [7:0] rom_q = z80_addr[0] ? cpu1_q[15:8] : cpu1_q[7:0];

    logic [7:0] ram_q;
    spram #(11,8) work_ram (
        .clk    (clk_cpu),
        .enable (1'b1),
        .addr   (z80_addr[10:0]),
        .din    (z80_data_out),
        .dout   (ram_q),
        .we     (cpu_wr && ram_en)
    );

    logic [7:0] cpu_sram_q;
    logic [9:0] vid_sram_addr;
    logic [7:0] vid_sram_q;

    dpram #(10,8) sprite_ram (
        .clk_a    (clk_cpu),
        .clk_b    (clk_vid),
        .enable_a (1'b1),
        .we_a     (cpu_wr && spram_en),
        .addr_a   (z80_addr[9:0]),
        .din_a    (z80_data_out),
        .dout_a   (cpu_sram_q),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (vid_sram_addr),
        .din_b    (8'h00),
        .dout_b   (vid_sram_q)
    );

    logic [7:0] cpu_vram_q;
    logic [9:0] vid_vram_addr;
    logic [7:0] vid_vram_q;

    dpram #(10,8) video_ram (
        .clk_a    (clk_cpu),
        .clk_b    (clk_vid),
        .enable_a (1'b1),
        .we_a     (cpu_wr && vram_en),
        .addr_a   (z80_addr[9:0]),
        .din_a    (z80_data_out),
        .dout_a   (cpu_vram_q),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (vid_vram_addr),
        .din_b    (8'h00),
        .dout_b   (vid_vram_q)
    );

    logic [7:0] outlatch0;
    logic [7:0] outlatch1;
    logic [7:0] rc_bg_reg;
    logic [7:0] rc_beep_freq;
    logic       star_reset_pulse;
    logic       irq_pending;

    wire latch0_wr  = cpu_mreq && cpu_wr && (z80_addr[15:3] == 13'b0101_0000_0000_0);
    wire latch1_wr  = cpu_mreq && cpu_wr && (z80_addr[15:3] == 13'b0101_1000_0000_0);
    wire irqack_wr  = cpu_mreq && cpu_wr && (z80_addr == 16'h7800);
    wire starrst_wr = cpu_mreq && cpu_wr && (z80_addr == 16'h7000);

    always_ff @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            outlatch0        <= 8'h00;
            outlatch1        <= 8'h00;
            rc_bg_reg        <= 8'h00;
            rc_beep_freq     <= 8'hFF;
            star_reset_pulse <= 1'b0;
        end else begin
            star_reset_pulse <= 1'b0;
            if (latch0_wr)  outlatch0[z80_addr[2:0]] <= z80_data_out[0:0];
            if (latch1_wr)  outlatch1[z80_addr[2:0]] <= z80_data_out[0:0];
            if (starrst_wr) star_reset_pulse         <= 1'b1;

            if (core_mod && cpu_mreq && cpu_wr) begin
                if (z80_addr == 16'h3000) rc_bg_reg    <= z80_data_out;
                if (z80_addr == 16'h3800) rc_beep_freq <= z80_data_out;
            end
        end
    end

    logic [17:0] coin1_cnt, coin2_cnt;
    logic        coin1_clean, coin2_clean;
    logic        coin1_prev, coin2_prev;

    always_ff @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            coin1_cnt   <= 18'd0;
            coin2_cnt   <= 18'd0;
            coin1_clean <= 1'b0;
            coin2_clean <= 1'b0;
            coin1_prev  <= 1'b0;
            coin2_prev  <= 1'b0;
        end else begin
            if (coin1 != coin1_clean) begin
                if (coin1_cnt == 18'd131072) begin
                    coin1_clean <= coin1;
                    coin1_cnt   <= 18'd0;
                end else begin
                    coin1_cnt <= coin1_cnt + 18'd1;
                end
            end else begin
                coin1_cnt <= 18'd0;
            end

            if (coin2 != coin2_clean) begin
                if (coin2_cnt == 18'd131072) begin
                    coin2_clean <= coin2;
                    coin2_cnt   <= 18'd0;
                end else begin
                    coin2_cnt <= coin2_cnt + 18'd1;
                end
            end else begin
                coin2_cnt <= 18'd0;
            end

            coin1_prev <= coin1_clean;
            coin2_prev <= coin2_clean;
        end
    end

    wire coin1_edge = coin1_clean && !coin1_prev;
    wire coin2_edge = coin2_clean && !coin2_prev;
    logic        z80_m1_n;
    logic        z80_iorq_n;
    wire         z80_int_ack = (~z80_m1_n) && (~z80_iorq_n);
    logic [7:0]  irq_timeout;

    always_ff @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            irq_pending <= 1'b0;
            irq_timeout <= 8'd0;
        end else begin
            if (coin1_edge) begin
                irq_pending <= 1'b1;
                irq_timeout <= 8'd255;
            end else if (irqack_wr || z80_int_ack || (irq_timeout == 8'd1)) begin
                irq_pending <= 1'b0;
                irq_timeout <= 8'd0;
            end else if (irq_timeout != 8'd0) begin
                irq_timeout <= irq_timeout - 8'd1;
            end
        end
    end
    assign z80_int_n = ~irq_pending;


    logic [3:0] nmi_cnt;
    always_ff @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            nmi_cnt <= 4'd0;
        end else begin
            if (coin2_edge) begin
                nmi_cnt <= 4'd8;
            end else if (nmi_cnt != 4'd0) begin
                nmi_cnt <= nmi_cnt - 4'd1;
            end
        end
    end
    assign z80_nmi_n = (nmi_cnt != 4'd0) ? 1'b0 : 1'b1;

	 
	 
	 

    logic vblank_sig;
    wire [7:0] in1_composed = {vblank_sig, ~vblank_sig, p2[5:0]};

    always_comb begin
        z80_data_in = 8'hFF;
        if (cpu_mreq && cpu_rd) begin
            if (rom_en)        z80_data_in = rom_q;
            else if (ram_en)   z80_data_in = ram_q;
            else if (spram_en) z80_data_in = cpu_sram_q;
            else if (vram_en)  z80_data_in = cpu_vram_q;
            else if (z80_addr[15:2] == 14'b0100_1000_0000_00) begin
                case (z80_addr[1:0])
                    2'b00: z80_data_in = p1;
                    2'b01: z80_data_in = in1_composed;
                    2'b10: z80_data_in = dsw1;
                    2'b11: z80_data_in = dsw2;
                endcase
            end
        end
    end

    wire [2:0] stars_speed = {outlatch1[6], outlatch1[5], outlatch1[0]};
    wire       flip_screen = outlatch1[7];
    wire       gfxbank     = core_mod ? outlatch1[1] : 1'b0;

    ZeroHour_video u_video (
        .clk_vid        (clk_vid),
        .rst_n          (rst_n),
        .core_mod    	(core_mod),
        .flip_screen    (flip_screen),
        .gfxbank        (gfxbank),
        .stars_speed    (stars_speed),
        .star_reset     (star_reset_pulse),
        .rc_bg_reg      (rc_bg_reg),
        .ioctl_wr       (ioctl_download && ioctl_wr),
        .ioctl_addr     (ioctl_addr),
        .ioctl_dout     (ioctl_dout),
        .ioctl_index    (ioctl_index),
        .vram_addr      (vid_vram_addr),
        .vram_data      (vid_vram_q),
        .sram_addr      (vid_sram_addr),
        .sram_data      (vid_sram_q),
        .tile_rom_addr  (cpu2_addr),
        .tile_rom_data  (cpu2_q),
        .sp_rom_addr    (sp_addr),
        .sp_rom_data    (sp_q),
        .vblank_o       (vblank_sig),
        .ce_pix         (ce_pix),
        .video_r        (video_r),
        .video_g        (video_g),
        .video_b        (video_b),
        .video_hs       (video_hs),
        .video_vs       (video_vs),
        .video_hb       (video_hb),
        .video_vb       (video_vb)
    );

    ZeroHour_audio u_audio (
        .clk_cpu        (clk_cpu),
        .rst_n          (rst_n),
        .core_mod    	(core_mod),
        .outlatch0      (outlatch0),
        .outlatch1      (outlatch1),
        .rc_beep_freq   (rc_beep_freq),
        .audio_out      (audio)
    );

    T80se #(
        .Mode    (0),
        .T2Write (1),
        .IOWait  (1)
    ) u_cpu (
        .RESET_n (rst_n),
        .CLK_n   (clk_cpu),
        .CLKEN   (1'b1),
        .WAIT_n  (1'b1),
        .INT_n   (z80_int_n),
        .NMI_n   (z80_nmi_n),
        .BUSRQ_n (1'b1),
        .MREQ_n  (z80_mreq_n),
        .RD_n    (z80_rd_n),
        .WR_n    (z80_wr_n),
        .A       (z80_addr),
        .DI      (z80_data_in),
        .DO      (z80_data_out)
    );

endmodule

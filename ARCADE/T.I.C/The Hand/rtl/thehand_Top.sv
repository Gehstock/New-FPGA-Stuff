module thehand_Top (
    input  logic        clk_sys,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        clk_18m432,
    input  logic        reset_n,
    input  logic [7:0]  p1_in,
    input  logic [7:0]  p2_in,
    input  logic [7:0]  dsw_in,
    output logic [13:0] rom_addr,
    input  logic [7:0]  rom_data,
    output logic [21:0] smp_rom_addr,
    input  logic [15:0] smp_rom_data,
    output logic [3:0]  video_r,
    output logic [3:0]  video_g,
    output logic [3:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hblank,
    output logic        video_vblank,
    output logic [15:0] audio_out
);

    logic [2:0]  clk_div;
    logic        cen_cpu;
    logic        cen_pix;

    logic        m1_n;
    logic        mreq_n;
    logic        iorq_n;
    logic        rd_n;
    logic        wr_n;
    logic        rfsh_n;
    logic        halt_n;
    logic        busak_n;
    logic        int_n;
    logic [15:0] cpu_addr;
    logic [7:0]  cpu_di;
    logic [7:0]  cpu_do;

    logic        cs_rom;
    logic        cs_wram;
    logic        cs_io;
    logic        cs_vram0;
    logic        cs_cram;
    logic        cs_vram1;

    logic [7:0]  wram_dout;
    logic [7:0]  vram0_cpu_dout;
    logic [7:0]  cram_cpu_dout;
    logic [7:0]  vram1_cpu_dout;

    logic [10:0] vram0_vid_addr;
    logic [7:0]  vram0_vid_dout;
    logic [10:0] cram_vid_addr;
    logic [7:0]  cram_vid_dout;
    logic [9:0]  vram1_vid_addr;
    logic [7:0]  vram1_vid_dout;

    logic [7:0]  scroll_x_low;
    logic        scroll_x_bit8;
    logic        flip_screen;
    logic        sound_disable;
    logic [7:0]  sound_latch;
    logic        sound_trig;
    logic        vblank_irq;
    logic        vblank_irq_prev;

    always_ff @(posedge clk_18m432 or negedge reset_n) begin
        if (!reset_n) begin
            clk_div <= 3'd0;
        end else begin
            if (clk_div == 3'd5) begin
                clk_div <= 3'd0;
            end else begin
                clk_div <= clk_div + 3'd1;
            end
        end
    end

    assign cen_cpu = (clk_div == 3'd0);
    assign cen_pix = (clk_div == 3'd0) || (clk_div == 3'd3);

    assign cs_rom   = !mreq_n && (cpu_addr[15:14] == 2'b00);
    assign cs_wram  = !mreq_n && (cpu_addr[15:12] == 4'h5);
    assign cs_io    = !mreq_n && (cpu_addr[15:3]  == 13'b0110_0000_0000_0);
    assign cs_vram0 = !mreq_n && (cpu_addr[15:11] == 5'b1100_0);
    assign cs_cram  = !mreq_n && (cpu_addr[15:11] == 5'b1100_1);
    assign cs_vram1 = !mreq_n && (cpu_addr[15:10] == 6'b1101_00);

    assign rom_addr = cpu_addr[13:0];

    always_comb begin
        cpu_di = 8'hFF;
        if (cs_rom) begin
            cpu_di = rom_data;
        end else if (cs_wram) begin
            cpu_di = wram_dout;
        end else if (cs_vram0) begin
            cpu_di = vram0_cpu_dout;
        end else if (cs_cram) begin
            cpu_di = cram_cpu_dout;
        end else if (cs_vram1) begin
            cpu_di = vram1_cpu_dout;
        end else if (cs_io && !rd_n) begin
            case (cpu_addr[2:0])
                3'd0: cpu_di = p1_in;
                3'd1: cpu_di = p2_in;
                3'd2: cpu_di = dsw_in;
                default: cpu_di = 8'hFF;
            endcase
        end
    end

    logic wr_n_prev;

    always_ff @(posedge clk_18m432 or negedge reset_n) begin
        if (!reset_n) begin
            scroll_x_low  <= 8'd0;
            scroll_x_bit8 <= 1'b0;
            flip_screen   <= 1'b0;
            sound_disable <= 1'b0;
            sound_latch   <= 8'd0;
            sound_trig    <= 1'b0;
            wr_n_prev     <= 1'b1;
        end else begin
            wr_n_prev  <= wr_n;
            sound_trig <= 1'b0;
            if (cs_io && !wr_n && wr_n_prev) begin
                case (cpu_addr[2:0])
                    3'd4: begin
                        scroll_x_bit8 <= cpu_do[0];
                        flip_screen   <= cpu_do[1];
                        sound_disable <= cpu_do[2];
                    end
                    3'd5: begin
                        sound_latch <= cpu_do;
                        sound_trig  <= 1'b1;
                    end
                    3'd6: begin
                        scroll_x_low <= cpu_do;
                    end
                    default: ;
                endcase
            end
        end
    end

    always_ff @(posedge clk_18m432 or negedge reset_n) begin
        if (!reset_n) begin
            int_n           <= 1'b1;
            vblank_irq_prev <= 1'b0;
        end else begin
            vblank_irq_prev <= vblank_irq;
            if (vblank_irq && !vblank_irq_prev) begin
                int_n <= 1'b0;
            end else if (!iorq_n && !m1_n) begin
                int_n <= 1'b1;
            end
        end
    end

    T80se #(
        .Mode(0),
        .T2Write(0),
        .IOWait(1)
    ) cpu_inst (
        .RESET_n(reset_n),
        .CLK_n(clk_18m432),
        .CLKEN(cen_cpu),
        .WAIT_n(1'b1),
        .INT_n(int_n),
        .NMI_n(1'b1),
        .BUSRQ_n(1'b1),
        .M1_n(m1_n),
        .MREQ_n(mreq_n),
        .IORQ_n(iorq_n),
        .RD_n(rd_n),
        .WR_n(wr_n),
        .RFSH_n(rfsh_n),
        .HALT_n(halt_n),
        .BUSAK_n(busak_n),
        .A(cpu_addr),
        .DI(cpu_di),
        .DO(cpu_do)
    );

    spram #(12,8) wram_inst (
        .clk(clk_18m432),
        .enable(cs_wram),
        .addr(cpu_addr[11:0]),
        .din(cpu_do),
        .dout(wram_dout),
        .we(!wr_n)
    );

    dpram #(11,8) vram0_inst (
        .clk_a(clk_18m432),
        .clk_b(clk_18m432),
        .enable_a(cs_vram0),
        .we_a(!wr_n),
        .addr_a(cpu_addr[10:0]),
        .din_a(cpu_do),
        .dout_a(vram0_cpu_dout),
        .enable_b(cen_pix),
        .we_b(1'b0),
        .addr_b(vram0_vid_addr),
        .din_b(8'd0),
        .dout_b(vram0_vid_dout)
    );

    dpram #(11,8) cram_inst (
        .clk_a(clk_18m432),
        .clk_b(clk_18m432),
        .enable_a(cs_cram),
        .we_a(!wr_n),
        .addr_a(cpu_addr[10:0]),
        .din_a(cpu_do),
        .dout_a(cram_cpu_dout),
        .enable_b(cen_pix),
        .we_b(1'b0),
        .addr_b(cram_vid_addr),
        .din_b(8'd0),
        .dout_b(cram_vid_dout)
    );

    dpram #(10,8) vram1_inst (
        .clk_a(clk_18m432),
        .clk_b(clk_18m432),
        .enable_a(cs_vram1),
        .we_a(!wr_n),
        .addr_a(cpu_addr[9:0]),
        .din_a(cpu_do),
        .dout_a(vram1_cpu_dout),
        .enable_b(cen_pix),
        .we_b(1'b0),
        .addr_b(vram1_vid_addr),
        .din_b(8'd0),
        .dout_b(vram1_vid_dout)
    );

    thehand_video video_inst (
        .clk_sys(clk_sys),
        .ioctl_downl(ioctl_downl),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr),
        .ioctl_dout(ioctl_dout),
        .clk(clk_18m432),
        .reset_n(reset_n),
        .cen_pix(cen_pix),
        .scroll_x({scroll_x_bit8, scroll_x_low}),
        .flip_screen(flip_screen),
        .vram0_addr(vram0_vid_addr),
        .vram0_data(vram0_vid_dout),
        .cram_addr(cram_vid_addr),
        .cram_data(cram_vid_dout),
        .vram1_addr(vram1_vid_addr),
        .vram1_data(vram1_vid_dout),
        .video_r(video_r),
        .video_g(video_g),
        .video_b(video_b),
        .video_hs(video_hs),
        .video_vs(video_vs),
        .video_hblank(video_hblank),
        .video_vblank(video_vblank),
        .vblank_irq(vblank_irq)
    );

    thehand_audio audio_inst (
        .clk(clk_18m432),
        .reset_n(reset_n),
        .cen_cpu(cen_cpu),
        .sound_disable(sound_disable),
        .sound_latch(sound_latch),
        .sound_trig(sound_trig),
        .smp_rom_addr(smp_rom_addr),
        .smp_rom_data(smp_rom_data),
        .audio_out(audio_out)
    );

endmodule

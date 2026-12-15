module scyclone_top (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  in0_din,
    input  logic [7:0]  in1_din,
    input  logic [7:0]  dsw0_din,
    input  logic        flip_screen,

    output logic        video_vb,
    output logic        video_hb,
    output logic        video_vs,
    output logic        video_hs,
    output logic [5:0]  video_r,
    output logic [5:0]  video_g,
    output logic [5:0]  video_b,

    output logic signed [15:0] audio_out
);

    logic [1:0] clk_div;
    logic       cpu_en;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) clk_div <= 2'd0;
        else        clk_div <= clk_div + 2'd1;
    end
    assign cpu_en = (clk_div == 2'd3);

    logic [7:0] in0_s0, in0_s1;
    logic [7:0] in1_s0, in1_s1;
    logic [7:0] dsw_s0, dsw_s1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in0_s0 <= 8'h00; in0_s1 <= 8'h00;
            in1_s0 <= 8'h00; in1_s1 <= 8'h00;
            dsw_s0 <= 8'hE4; dsw_s1 <= 8'hE4;
        end else begin
            in0_s0 <= in0_din; in0_s1 <= in0_s0;
            in1_s0 <= in1_din; in1_s1 <= in1_s0;
            dsw_s0 <= dsw0_din; dsw_s1 <= dsw_s0;
        end
    end

    logic [15:0] m_addr;
    logic [7:0]  m_dout;
    logic [7:0]  m_din;
    logic        m_m1_n;
    logic        m_mreq_n;
    logic        m_iorq_n;
    logic        m_rd_n;
    logic        m_wr_n;
    logic        m_int_n;

    logic vb_d1;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            vb_d1   <= 1'b0;
            m_int_n <= 1'b1;
        end else begin
            vb_d1 <= video_vb;
            if (!m_m1_n && !m_iorq_n) begin
                m_int_n <= 1'b1;
            end else if (video_vb && !vb_d1) begin
                m_int_n <= 1'b0;
            end
        end
    end

    T80se main_cpu (
        .RESET_n (rst_n),
        .CLK_n   (clk),
        .CLKEN   (cpu_en),
        .WAIT_n  (1'b1),
        .INT_n   (m_int_n),
        .NMI_n   (1'b1),
        .BUSRQ_n (1'b1),
        .M1_n    (m_m1_n),
        .MREQ_n  (m_mreq_n),
        .IORQ_n  (m_iorq_n),
        .RD_n    (m_rd_n),
        .WR_n    (m_wr_n),
        .RFSH_n  (),
        .HALT_n  (),
        .BUSAK_n (),
        .A       (m_addr),
        .DI      (m_din),
        .DO      (m_dout)
    );

    logic [7:0] m_rom_q;
    logic [7:0] m_ram_q;

    dpram #(14, 8) main_rom_inst (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr < 25'h03000)),
        .addr_a   (ioctl_addr[13:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (m_addr[13:0]),
        .din_b    (8'h00),
        .dout_b   (m_rom_q)
    );

    dpram #(10, 8) main_ram_inst (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (!m_mreq_n && !m_wr_n && (m_addr[15:10] == 6'b010000)),
        .addr_a   (m_addr[9:0]),
        .din_a    (m_dout),
        .dout_a   (m_ram_q),
        .clk_b    (clk),
        .enable_b (1'b0),
        .we_b     (1'b0),
        .addr_b   (10'd0),
        .din_b    (8'h00),
        .dout_b   ()
    );

    logic        sel_vram;
    logic [12:0] cpu_vram_addr;
    logic [12:0] vid_vram_addr;
    logic [7:0]  vram0_cpu_q, vram1_cpu_q, vram2_cpu_q;
    logic [7:0]  vid_vram0_q, vid_vram1_q, vid_vram2_q;
    logic [7:0]  videowritemask;
    logic [7:0]  videowritemask2;

    assign sel_vram      = (m_addr >= 16'h4400) && (m_addr <= 16'h5FFF);
    assign cpu_vram_addr = m_addr[12:0] - 13'h0400;

    logic [7:0] vram0_din, vram1_din, vram2_din;
    always_comb begin
        for (int i = 0; i < 8; i++) begin
            logic [3:0] mask_nibble;
            if (i >= 6)      mask_nibble = videowritemask[7:4];
            else if (i >= 4) mask_nibble = videowritemask[3:0];
            else if (i >= 2) mask_nibble = videowritemask2[7:4];
            else             mask_nibble = videowritemask2[3:0];

            vram0_din[i] = (!mask_nibble[0] && m_dout[i]) ? 1'b1 : 1'b0;
            vram1_din[i] = (!mask_nibble[1] && m_dout[i]) ? 1'b1 : 1'b0;
            vram2_din[i] = (!mask_nibble[2] && m_dout[i]) ? 1'b1 : 1'b0;
        end
    end

    logic vram_we;
    assign vram_we = !m_mreq_n && !m_wr_n && sel_vram && cpu_en;

    dpram #(13, 8) vram_plane0 (
        .clk_a(clk), .enable_a(1'b1), .we_a(vram_we), .addr_a(cpu_vram_addr), .din_a(vram0_din), .dout_a(vram0_cpu_q),
        .clk_b(clk), .enable_b(1'b1), .we_b(1'b0),    .addr_b(vid_vram_addr), .din_b(8'h00),     .dout_b(vid_vram0_q)
    );

    dpram #(13, 8) vram_plane1 (
        .clk_a(clk), .enable_a(1'b1), .we_a(vram_we), .addr_a(cpu_vram_addr), .din_a(vram1_din), .dout_a(vram1_cpu_q),
        .clk_b(clk), .enable_b(1'b1), .we_b(1'b0),    .addr_b(vid_vram_addr), .din_b(8'h00),     .dout_b(vid_vram1_q)
    );

    dpram #(13, 8) vram_plane2 (
        .clk_a(clk), .enable_a(1'b1), .we_a(vram_we), .addr_a(cpu_vram_addr), .din_a(vram2_din), .dout_a(vram2_cpu_q),
        .clk_b(clk), .enable_b(1'b1), .we_b(1'b0),    .addr_b(vid_vram_addr), .din_b(8'h00),     .dout_b(vid_vram2_q)
    );

    logic [15:0] mb_shift_data;
    logic [2:0]  mb_shift_count;
    logic [7:0]  mb_result;

    always_comb begin
        logic [15:0] shifted;
        shifted   = mb_shift_data << mb_shift_count;
        mb_result = shifted[15:8];
    end

    logic [7:0] sprite_xpos;
    logic [7:0] sprite_ypos;
    logic [7:0] sprite_colour;
    logic [7:0] sprite_tile;
    logic [7:0] starscroll;
    logic [7:0] vidctrl;
    logic       has_collided;

    logic [7:0] sound_latch_in;
    logic       sound_latch_wr;
    logic       sound_latch_clear;
    logic [7:0] port0e_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mb_shift_data   <= 16'h0000;
            mb_shift_count  <= 3'd0;
            vidctrl         <= 8'h00;
            sprite_xpos     <= 8'h00;
            sprite_ypos     <= 8'h00;
            sprite_colour   <= 8'h00;
            sprite_tile     <= 8'h00;
            starscroll      <= 8'h00;
            port0e_reg      <= 8'h00;
            videowritemask  <= 8'h00;
            videowritemask2 <= 8'h00;
            sound_latch_in  <= 8'h00;
            sound_latch_wr  <= 1'b0;
        end else begin
            sound_latch_wr <= 1'b0;

            if (!m_iorq_n && !m_wr_n && cpu_en) begin
                unique case (m_addr[7:0])
                    8'h00: mb_shift_count  <= m_dout[2:0];
                    8'h01: mb_shift_data   <= {m_dout, mb_shift_data[15:8]};
                    8'h03: vidctrl         <= m_dout;
                    8'h04: sprite_xpos     <= m_dout;
                    8'h05: sprite_ypos     <= m_dout;
                    8'h06: ;
                    8'h08: sprite_colour   <= m_dout;
                    8'h09: sprite_tile     <= m_dout;
                    8'h0A: starscroll      <= m_dout;
                    8'h0E: port0e_reg      <= m_dout;
                    8'h0F: begin
                        sound_latch_in <= m_dout;
                        sound_latch_wr <= 1'b1;
                    end
                    8'h40: videowritemask  <= m_dout;
                    8'h80: videowritemask2 <= m_dout;
                    default: ;
                endcase
            end
        end
    end

    always_comb begin
        m_din = 8'hFF;
        if (!m_m1_n && !m_iorq_n) begin
            m_din = 8'hD7;
        end else if (!m_iorq_n && !m_rd_n) begin
            unique case (m_addr[7:0])
                8'h00:   m_din = mb_result;
                8'h01:   m_din = in0_s1;
                8'h02:   m_din = {in1_s1[7:1], has_collided};
                8'h03:   m_din = dsw_s1;
                default: m_din = 8'hFF;
            endcase
        end else if (!m_mreq_n && !m_rd_n) begin
            if (m_addr <= 16'h2FFF)                         m_din = m_rom_q;
            else if (m_addr[15:10] == 6'b010000)            m_din = m_ram_q;
            else if (sel_vram)                              m_din = vram0_cpu_q | vram1_cpu_q | vram2_cpu_q;
            else if (m_addr[15:8] == 8'h60)                 m_din = 8'h00;
        end
    end

    SCyclone_Video video_inst (
        .clk           (clk),
        .rst_n         (rst_n),
        .ioctl_clk     (ioctl_clk),
        .ioctl_wr      (ioctl_wr),
        .ioctl_addr    (ioctl_addr),
        .ioctl_dout    (ioctl_dout),
        .sprite_xpos   (sprite_xpos),
        .sprite_ypos   (sprite_ypos),
        .sprite_colour (sprite_colour),
        .sprite_tile   (sprite_tile),
        .starscroll    (starscroll),
        .vidctrl       (vidctrl),
        .flip_screen   (flip_screen),
        .vid_vram_addr (vid_vram_addr),
        .vid_vram0_q   (vid_vram0_q),
        .vid_vram1_q   (vid_vram1_q),
        .vid_vram2_q   (vid_vram2_q),
        .video_vb      (video_vb),
        .video_hb      (video_hb),
        .video_vs      (video_vs),
        .video_hs      (video_hs),
        .video_r       (video_r),
        .video_g       (video_g),
        .video_b       (video_b),
        .has_collided  (has_collided)
    );

    SCyclone_Audio audio_inst (
        .clk               (clk),
        .rst_n             (rst_n),
        .cpu_en            (cpu_en),
        .ioctl_clk         (ioctl_clk),
        .ioctl_wr          (ioctl_wr),
        .ioctl_addr        (ioctl_addr),
        .ioctl_dout        (ioctl_dout),
        .sound_latch_in    (sound_latch_in),
        .sound_latch_wr    (sound_latch_wr),
        .sound_latch_clear (sound_latch_clear),
        .audio_out         (audio_out)
    );

endmodule

module BKing_Top (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [1:0]  core_mod,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic [7:0]  in0_din,
    input  logic [7:0]  in1_din,
    input  logic [7:0]  dswa_din,
    input  logic [7:0]  dswb_din,
    input  logic [7:0]  dswc_din,
    input  logic [7:0]  track0_x_din,
    input  logic [7:0]  track0_y_din,
    input  logic [7:0]  track1_x_din,
    input  logic [7:0]  track1_y_din,
    output logic [14:0] rom_addr,
    input  logic [7:0]  rom_do,
    output logic [5:0]  Video_R,
    output logic [5:0]  Video_G,
    output logic [5:0]  Video_B,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB,
    output logic [15:0] audio_out
);

    logic [3:0] clk_div;
    logic       cpu_en;
    logic       mcu_en;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) clk_div <= 4'b0000;
        else        clk_div <= clk_div + 4'd1;
    end

    assign cpu_en = (clk_div[1:0] == 2'b11);
    assign mcu_en = (clk_div == 4'b1111);


    logic [15:0] bus_addr;
    logic [7:0]  bus_din;
    logic [7:0]  bus_dout;
    logic        main_mreq_n, main_iorq_n, main_rd_n, main_wr_n, main_int_n;
    logic        sel_rom, sel_wram, sel_playfield;

    logic [7:0]  wram_dout, playfield_q_a, video_playfield_q;
    logic [10:0] video_playfield_addr;

    always_comb begin
        sel_rom       = 1'b0;
        sel_wram      = 1'b0;
        sel_playfield = 1'b0;

        if (!main_mreq_n) begin
            if (bus_addr >= 16'h0000 && bus_addr <= 16'h7FFF) begin
                sel_rom = 1'b1;
            end else if (bus_addr >= 16'h8000 && bus_addr <= 16'h8FFF) begin
                sel_wram = 1'b1;
            end else if (bus_addr >= 16'h9000 && bus_addr <= 16'h97FF) begin
                sel_playfield = 1'b1;
            end
        end
    end

    T80se main_cpu (
        .RESET_n(rst_n),
        .CLK_n(!clk),
        .CLKEN(cpu_en),
        .WAIT_n(1'b1),
        .INT_n(main_int_n),
        .NMI_n(1'b1),
        .BUSRQ_n(1'b1),
        .MREQ_n(main_mreq_n),
        .IORQ_n(main_iorq_n),
        .RD_n(main_rd_n),
        .WR_n(main_wr_n),
        .A(bus_addr),
        .DI(bus_din),
        .DO(bus_dout)
    );

    assign rom_addr = bus_addr[14:0];

    spram #(10,8) wram (
        .clk(clk),
        .enable(sel_wram),
        .addr(bus_addr[9:0]),
        .din(bus_dout),
        .dout(wram_dout),
        .we(!main_wr_n && cpu_en)
    );

    dpram #(11,8) playfield_ram (
        .clk_a(clk),
        .clk_b(clk),
        .enable_a(sel_playfield),
        .we_a(!main_wr_n && cpu_en),
        .addr_a(bus_addr[10:0]),
        .din_a(bus_dout),
        .dout_a(playfield_q_a),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(video_playfield_addr),
        .din_b(8'h00),
        .dout_b(video_playfield_q)
    );

    logic [7:0]  m_xld0, m_yld0;
    logic [7:0]  m_xld1, m_yld1;
    logic [7:0]  m_xld2, m_yld2;
    logic [7:0]  io_rd_data;
    logic [2:0]  ball1_pic, ball2_pic;
    logic [3:0]  crow_pic;
    logic        crow_flip;
    logic [1:0]  palette_bank, hit_mode;
    logic        controller_select, flip_screen;
    logic        hit_clear, sound_latch_wr;
    logic [15:0] collision_latch;
    logic [2:0]  pc3259_mask;
    logic        sound_stop;
    logic [7:0]  latch_data;

    logic main_wr_n_d1;
    logic main_rd_n_d1;
    logic io_write_stroke;
    logic io_read_stroke;

    always_ff @(posedge clk) begin
        main_wr_n_d1 <= main_wr_n;
        main_rd_n_d1 <= main_rd_n;
    end

    assign io_write_stroke = cpu_en && !main_iorq_n && !main_wr_n && main_wr_n_d1;
    assign io_read_stroke  = cpu_en && !main_iorq_n && !main_rd_n && main_rd_n_d1;

    logic        is_bking3;
    logic        mcu_data_wr, mcu_data_rd;
    logic        addr_h_wr, addr_l_wr;
    logic [7:0]  mcu_data_out, mcu_status_out, ext_rom_out;

    assign is_bking3   = (core_mod == 2'b10);
    assign mcu_data_wr = is_bking3 && io_write_stroke && (bus_addr[7:0] == 8'h2F);
    assign mcu_data_rd = is_bking3 && io_read_stroke  && (bus_addr[7:0] == 8'h2F);
    assign addr_h_wr   = is_bking3 && io_write_stroke && (bus_addr[7:0] == 8'h6F);
    assign addr_l_wr   = is_bking3 && io_write_stroke && (bus_addr[7:0] == 8'h8F);

    bking3_subpcb subpcb_inst (
        .clk(clk),
        .cen_mcu(cpu_en),
        .rst_n(rst_n && mcu_en),
        .ioctl_clk(ioctl_clk),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr),
        .ioctl_dout(ioctl_dout),
        .mcu_data_wr(mcu_data_wr),
        .mcu_data_rd(mcu_data_rd),
        .z80_dout(bus_dout),
        .mcu_data_out(mcu_data_out),
        .mcu_status_out(mcu_status_out),
        .addr_h_wr(addr_h_wr),
        .addr_l_wr(addr_l_wr),
        .ext_rom_out(ext_rom_out)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_xld0            <= 8'h00;
            m_yld0            <= 8'h00;
            m_xld1            <= 8'h00;
            m_yld1            <= 8'h00;
            m_xld2            <= 8'h00;
            m_yld2            <= 8'h00;
            ball1_pic         <= 3'b000;
            ball2_pic         <= 3'b000;
            crow_pic          <= 4'b0000;
            crow_flip         <= 1'b0;
            palette_bank      <= 2'b00;
            controller_select <= 1'b0;
            flip_screen       <= 1'b0;
            hit_mode          <= 2'b00;
            hit_clear         <= 1'b0;
            sound_latch_wr    <= 1'b0;
            pc3259_mask       <= 3'b000;
            sound_stop        <= 1'b0;
            latch_data        <= 8'h00;
        end else begin
            hit_clear      <= 1'b0;
            sound_latch_wr <= 1'b0;

            if (io_write_stroke) begin
                unique case (bus_addr[7:0])
                    8'h00: m_xld0      <= ~bus_dout + 8'd1;
                    8'h01: m_yld0      <= ~bus_dout + 8'd1;
                    8'h02: m_xld1      <= ~bus_dout + 8'd1;
                    8'h03: m_yld1      <= ~bus_dout + 8'd1;
                    8'h04: m_xld2      <= ~bus_dout + 8'd1;
                    8'h05: m_yld2      <= ~bus_dout + 8'd1;
                    8'h06: pc3259_mask <= pc3259_mask + 3'b001;
                    8'h08: begin
                        controller_select <= bus_dout[1];
                        flip_screen       <= bus_dout[2];
                        crow_pic          <= bus_dout[7:4];
                    end
                    8'h09: begin
                        ball1_pic <= bus_dout[2:0];
                        ball2_pic <= bus_dout[5:3];
                        hit_mode  <= bus_dout[7:6];
                    end
                    8'h0a: begin
                        crow_flip    <= ~bus_dout[0];
                        palette_bank <= bus_dout[2:1];
                        sound_stop   <= bus_dout[3];
                    end
                    8'h0b: begin
                        sound_latch_wr <= 1'b1;
                        latch_data     <= {bus_dout[0], bus_dout[1], bus_dout[2], bus_dout[3],
                                           bus_dout[4], bus_dout[5], bus_dout[6], bus_dout[7]};
                    end
                    8'h0d: begin
                        hit_clear   <= 1'b1;
                        pc3259_mask <= 3'b000;
                    end
                    default: ;
                endcase
            end
        end
    end

    logic [7:0] active_track_x;
    logic [7:0] active_track_y;

    assign active_track_x = controller_select ? track1_x_din : track0_x_din;
    assign active_track_y = controller_select ? track1_y_din : track0_y_din;

    logic [7:0] relative_io_addr;
    logic [1:0] pos_r_index;
    assign relative_io_addr = bus_addr[7:0] - 8'h07;
    assign pos_r_index      = relative_io_addr[4:3];

    always_comb begin
        io_rd_data = 8'hFF;
        if (!main_iorq_n && !main_rd_n) begin
            if (is_bking3 && bus_addr[7:0] == 8'h2F) begin
                io_rd_data = mcu_data_out;
            end else if (is_bking3 && bus_addr[7:0] == 8'h4F) begin
                io_rd_data = mcu_status_out;
            end else if (is_bking3 && bus_addr[7:0] == 8'h60) begin
                io_rd_data = ext_rom_out;
            end else if (is_bking3 && bus_addr[7:0] == 8'h6F) begin
                io_rd_data = 8'h31;
            end else if (bus_addr[7:0] >= 8'h07 && bus_addr[7:0] <= 8'h1F) begin
                unique case (pos_r_index)
                    2'b00: io_rd_data = {collision_latch[3:0],   4'h0};
                    2'b01: io_rd_data = {collision_latch[7:4],   4'h0};
                    2'b10: io_rd_data = {collision_latch[11:8],  4'h0};
                    2'b11: io_rd_data = {collision_latch[15:12], 4'h0};
                endcase
            end else begin
                unique case (bus_addr[7:0])
                    8'h00:   io_rd_data = in0_din;
                    8'h01:   io_rd_data = in1_din;
                    8'h02:   io_rd_data = dswa_din;
                    8'h03:   io_rd_data = dswb_din;
                    8'h04:   io_rd_data = dswc_din;
                    8'h05:   io_rd_data = active_track_x;
                    8'h06:   io_rd_data = active_track_y;
                    default: io_rd_data = 8'hFF;
                endcase
            end
        end
    end

    always_comb begin
        bus_din = 8'hFF;
        if (!main_rd_n) begin
            if (!main_mreq_n) begin
                if (sel_rom)            bus_din = rom_do;
                else if (sel_wram)      bus_din = wram_dout;
                else if (sel_playfield) bus_din = playfield_q_a;
            end else if (!main_iorq_n) begin
                bus_din = io_rd_data;
            end
        end
    end

    BKing_Video video_inst (
        .clk(clk),
        .rst_n(rst_n),
        .ioctl_clk(ioctl_clk),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr),
        .ioctl_dout(ioctl_dout),
        .scroll_x(8'h00),
        .scroll_y(8'h00),
        .palette_bank(palette_bank),
        .flip_screen(flip_screen),
        .playfield_addr(video_playfield_addr),
        .playfield_q(video_playfield_q),
        .ball1_x(m_xld0),
        .ball1_y(m_yld0),
        .ball1_pic(ball1_pic),
        .ball2_x(m_xld1),
        .ball2_y(m_yld1),
        .ball2_pic(ball2_pic),
        .crow_x(m_xld2),
        .crow_y(m_yld2),
        .crow_pic(crow_pic),
        .crow_flip(crow_flip),
        .hit_mode(hit_mode),
        .hit_clear(hit_clear),
        .pc3259_mask(pc3259_mask),
        .collision_latch(collision_latch),
        .main_int_n(main_int_n),
        .Video_R(Video_R),
        .Video_G(Video_G),
        .Video_B(Video_B),
        .Video_HS(Video_HS),
        .Video_VS(Video_VS),
        .Video_HB(Video_HB),
        .Video_VB(Video_VB)
    );

    BKing_Audio audio_inst (
        .clk(clk),
        .rst_n(rst_n),
        .ioctl_clk(ioctl_clk),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr),
        .ioctl_dout(ioctl_dout),
        .sound_latch_wr(sound_latch_wr),
        .sound_latch_din(latch_data),
        .sound_stop(sound_stop),
        .audio_out(audio_out)
    );

endmodule

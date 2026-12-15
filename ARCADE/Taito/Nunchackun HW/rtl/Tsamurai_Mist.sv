module Tsamurai_Mist (
    input         CLOCK_27,
    output  [5:0] VGA_R,
    output  [5:0] VGA_G,
    output  [5:0] VGA_B,
    output        VGA_HS,
    output        VGA_VS,
    output        LED,
    output        AUDIO_L,
    output        AUDIO_R,
    input         SPI_SCK,
    output        SPI_DO,
    input         SPI_DI,
    input         SPI_SS2,
    input         SPI_SS3,
    input         CONF_DATA0,
    output [12:0] SDRAM_A,
    inout  [15:0] SDRAM_DQ,
    output        SDRAM_DQML,
    output        SDRAM_DQMH,
    output        SDRAM_nWE,
    output        SDRAM_nCAS,
    output        SDRAM_nRAS,
    output        SDRAM_nCS,
    output  [1:0] SDRAM_BA,
    output        SDRAM_CLK,
    output        SDRAM_CKE
);

    wire clk_sys;
    wire clk_sdram;
    wire pll_locked;

    pll pll_inst (
        .inclk0(CLOCK_27),
        .c1(clk_sys),
        .c0(clk_sdram),
        .locked(pll_locked)
    );

    assign SDRAM_CLK = ~clk_sdram;
    assign SDRAM_CKE = 1'b1;

    localparam CONF_STR = {
        "TSAMURAI;;",
        "O2,Rotate Controls,Off,On;",
        "O34,Scanlines,Off,25%,50%,75%;",
        "O5,Blend,Off,On;",
        "O6,Swap Buttons,Off,On;",
        "O7,Cabinet,Upright,Cocktail;",
        "O89,Lives,3,4,5,6;",
        "OAB,Bonus Life,Normal,Hard,Easy,Very Hard;",
        "OCD,Difficulty,Normal,Easy,Hard,Very Hard;",
        "OE,Demo Sounds,On,Off;",
        "OF,Flip Screen,Off,On;",
        "T0,Reset;",
        "V,v1.00;"
    };

    wire [31:0] status;
    wire  [1:0] buttons;
    wire  [1:0] switches;
    wire [31:0] joystick_0;
    wire [31:0] joystick_1;
    wire        scandoubler_disable;
    wire        ypbpr;
    wire        no_csync;
    wire  [7:0] core_mod;
    wire        key_pressed;
    wire  [7:0] key_code;
    wire        key_strobe;

    user_io #(
        .STRLEN($size(CONF_STR) >> 3),
        .FEATURES(32'h0)
    ) user_io_inst (
        .clk_sys(clk_sys),
        .conf_str(CONF_STR),
        .SPI_CLK(SPI_SCK),
        .SPI_SS_IO(CONF_DATA0),
        .SPI_MISO(SPI_DO),
        .SPI_MOSI(SPI_DI),
        .buttons(buttons),
        .switches(switches),
        .scandoubler_disable(scandoubler_disable),
        .ypbpr(ypbpr),
        .no_csync(no_csync),
        .core_mod(core_mod),
        .key_strobe(key_strobe),
        .key_pressed(key_pressed),
        .key_code(key_code),
        .joystick_0(joystick_0),
        .joystick_1(joystick_1),
        .status(status)
    );

    wire        ioctl_downl;
    wire  [7:0] ioctl_index;
    wire        ioctl_wr;
    wire [24:0] ioctl_addr;
    wire  [7:0] ioctl_dout;

    data_io data_io_inst (
        .clk_sys(clk_sys),
        .SPI_SCK(SPI_SCK),
        .SPI_SS2(SPI_SS2),
        .SPI_DI(SPI_DI),
        .ioctl_download(ioctl_downl),
        .ioctl_index(ioctl_index),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr),
        .ioctl_dout(ioctl_dout)
    );

    assign LED = ~ioctl_downl;

    reg        port1_req = 1'b0;
    reg [23:1] port1_a;
    reg  [1:0] port1_ds;
    reg [15:0] port1_d;

    reg        port2_req = 1'b0;
    reg [23:1] port2_a;
    reg  [1:0] port2_ds;
    reg [15:0] port2_d;

    wire [24:0] dl_bg_p0 = ioctl_addr - 25'h1C000;
    wire [24:0] dl_bg_p1 = ioctl_addr - 25'h20000;
    wire [24:0] dl_bg_p2 = ioctl_addr - 25'h24000;
    wire [24:0] dl_fg_p0 = ioctl_addr - 25'h28000;
    wire [24:0] dl_fg_p1 = ioctl_addr - 25'h2A000;
    wire [24:0] dl_fg_p2 = ioctl_addr - 25'h2C000;
    wire [24:0] dl_sp_p0 = ioctl_addr - 25'h2E000;
    wire [24:0] dl_sp_p1 = ioctl_addr - 25'h32000;
    wire [24:0] dl_sp_p2 = ioctl_addr - 25'h36000;

    always @(posedge clk_sys) begin
        if (ioctl_wr && (ioctl_index == 8'd0)) begin
            if (ioctl_addr <= 25'h1BFFF) begin
                port1_a   <= ioctl_addr[23:1];
                port1_ds  <= ioctl_addr[0] ? 2'b10 : 2'b01;
                port1_d   <= {ioctl_dout, ioctl_dout};
                port1_req <= ~port1_req;
            end else if ((ioctl_addr >= 25'h1C000) && (ioctl_addr <= 25'h1FFFF)) begin
                port2_a   <= {6'd0, 2'b00, dl_bg_p0[13:0], 1'b0};
                port2_ds  <= 2'b01;
                port2_d   <= {8'h00, ioctl_dout};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h20000) && (ioctl_addr <= 25'h23FFF)) begin
                port2_a   <= {6'd0, 2'b00, dl_bg_p1[13:0], 1'b0};
                port2_ds  <= 2'b10;
                port2_d   <= {ioctl_dout, 8'h00};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h24000) && (ioctl_addr <= 25'h27FFF)) begin
                port2_a   <= {6'd0, 2'b00, dl_bg_p2[13:0], 1'b1};
                port2_ds  <= 2'b01;
                port2_d   <= {8'h00, ioctl_dout};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h28000) && (ioctl_addr <= 25'h29FFF)) begin
                port2_a   <= {6'd0, 2'b01, 1'b0, dl_fg_p0[12:0], 1'b0};
                port2_ds  <= 2'b01;
                port2_d   <= {8'h00, ioctl_dout};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h2A000) && (ioctl_addr <= 25'h2BFFF)) begin
                port2_a   <= {6'd0, 2'b01, 1'b0, dl_fg_p1[12:0], 1'b0};
                port2_ds  <= 2'b10;
                port2_d   <= {ioctl_dout, 8'h00};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h2C000) && (ioctl_addr <= 25'h2DFFF)) begin
                port2_a   <= {6'd0, 2'b01, 1'b0, dl_fg_p2[12:0], 1'b1};
                port2_ds  <= 2'b01;
                port2_d   <= {8'h00, ioctl_dout};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h2E000) && (ioctl_addr <= 25'h31FFF)) begin
                port2_a   <= {6'd0, 2'b10, dl_sp_p0[13:0], 1'b0};
                port2_ds  <= 2'b01;
                port2_d   <= {8'h00, ioctl_dout};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h32000) && (ioctl_addr <= 25'h35FFF)) begin
                port2_a   <= {6'd0, 2'b10, dl_sp_p1[13:0], 1'b0};
                port2_ds  <= 2'b10;
                port2_d   <= {ioctl_dout, 8'h00};
                port2_req <= ~port2_req;
            end else if ((ioctl_addr >= 25'h36000) && (ioctl_addr <= 25'h39FFF)) begin
                port2_a   <= {6'd0, 2'b10, dl_sp_p2[13:0], 1'b1};
                port2_ds  <= 2'b01;
                port2_d   <= {8'h00, ioctl_dout};
                port2_req <= ~port2_req;
            end
        end
    end
    wire [15:0] main_rom_addr;
    wire [15:0] main_rom_q16;
    wire [15:0] aud1_rom_addr;
    wire [15:0] aud1_rom_q16;
    wire [15:0] aud2_rom_addr;
    wire [15:0] aud2_rom_q16;
    wire [14:0] aud3_rom_addr;
    wire [15:0] aud3_rom_q16;

    wire [13:0] bg_gfx_addr;
    wire [31:0] bg_gfx_q32;
    wire [12:0] fg_gfx_addr;
    wire [31:0] fg_gfx_q32;
    wire [13:0] sp_gfx_addr;
    wire [31:0] sp_gfx_q32;

    wire [16:1] sdram_cpu1_addr = {1'b0, main_rom_addr[15:1]};
    wire [16:1] sdram_cpu2_addr = 16'h6000 + {3'd0, aud1_rom_addr[13:1]};
    wire [16:1] sdram_cpu3_addr = 16'h8000 + {3'd0, aud2_rom_addr[13:1]};
    wire [16:1] sdram_cpu4_addr = 16'hA000 + {2'd0, aud3_rom_addr[14:1]};

    wire [17:2] sdram_bg_addr   = {2'b00, bg_gfx_addr};
    wire [17:2] sdram_fg_addr   = {2'b01, 1'b0, fg_gfx_addr};
    wire [17:2] sdram_sp_addr   = {2'b10, sp_gfx_addr};

    sdramX7 #(
        .MHZ(96)
    ) sdram_inst (
        .SDRAM_DQ(SDRAM_DQ),
        .SDRAM_A(SDRAM_A),
        .SDRAM_DQML(SDRAM_DQML),
        .SDRAM_DQMH(SDRAM_DQMH),
        .SDRAM_BA(SDRAM_BA),
        .SDRAM_nCS(SDRAM_nCS),
        .SDRAM_nWE(SDRAM_nWE),
        .SDRAM_nRAS(SDRAM_nRAS),
        .SDRAM_nCAS(SDRAM_nCAS),
        .init_n(pll_locked),
        .clk(clk_sdram),

        .port1_req(port1_req),
        .port1_ack(),
        .port1_we(1'b1),
        .port1_a(port1_a),
        .port1_ds(port1_ds),
        .port1_d(port1_d),
        .port1_q(),

        .cpu1_addr(sdram_cpu1_addr),
        .cpu1_q(main_rom_q16),
        .cpu2_addr(sdram_cpu2_addr),
        .cpu2_q(aud1_rom_q16),
        .cpu3_addr(sdram_cpu3_addr),
        .cpu3_q(aud2_rom_q16),
        .cpu4_addr(sdram_cpu4_addr),
        .cpu4_q(aud3_rom_q16),

        .port2_req(port2_req),
        .port2_ack(),
        .port2_we(1'b1),
        .port2_a(port2_a),
        .port2_ds(port2_ds),
        .port2_d(port2_d),
        .port2_q(),

        .bg_addr(sdram_bg_addr),
        .bg_q(bg_gfx_q32),
        .fg_addr(sdram_fg_addr),
        .fg_q(fg_gfx_q32),
        .sp_addr(sdram_sp_addr),
        .sp_q(sp_gfx_q32)
    );

    wire [7:0] main_rom_dout = main_rom_addr[0] ? main_rom_q16[15:8] : main_rom_q16[7:0];
    wire [7:0] aud1_rom_dout = aud1_rom_addr[0] ? aud1_rom_q16[15:8] : aud1_rom_q16[7:0];
    wire [7:0] aud2_rom_dout = aud2_rom_addr[0] ? aud2_rom_q16[15:8] : aud2_rom_q16[7:0];
    wire [7:0] aud3_rom_dout = aud3_rom_addr[0] ? aud3_rom_q16[15:8] : aud3_rom_q16[7:0];

    wire m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

    arcade_inputs #(
        .START1(10),
        .START2(12),
        .COIN1(11)
    ) arcade_inputs_inst (
        .clk(clk_sys),
        .key_strobe(key_strobe),
        .key_pressed(key_pressed),
        .key_code(key_code),
        .joystick_0(joystick_0),
        .joystick_1(joystick_1),
        .joyswap(1'b0),
        .oneplayer(1'b0),
        .controls({m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player}),
        .player1({m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right}),
        .player2({m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2})
    );

    wire swap_btns;
    assign swap_btns = status[6] ^ (core_mod[3:0] == 4'd4);

    wire p1_b1, p1_b2, p2_b1, p2_b2;
    assign p1_b1 = swap_btns ? m_fireB  : m_fireA;
    assign p1_b2 = swap_btns ? m_fireA  : m_fireB;
    assign p2_b1 = swap_btns ? m_fire2B : m_fire2A;
    assign p2_b2 = swap_btns ? m_fire2A : m_fire2B;

    wire [7:0] in_p1;
    wire [7:0] in_p2;
    wire [7:0] in_sys;
    reg  [7:0] in_dsw1;
    reg  [7:0] in_dsw2;

    assign in_p1  = {2'b00, p1_b2, p1_b1, m_down, m_up, m_left, m_right};
    assign in_p2  = {2'b00, p2_b2, p2_b1, m_down2, m_up2, m_left2, m_right2};
    assign in_sys = {2'b00, m_two_players, m_one_player, 1'b0, m_tilt, m_coin2, m_coin1};

    wire       cabinet;
    wire [1:0] lives;
    wire [1:0] bonus;
    wire [1:0] diff;
    wire       demo_snd;

    assign cabinet  = status[7];
    assign lives    = status[9:8];
    assign bonus    = status[11:10];
    assign diff     = status[13:12];
    assign demo_snd = ~status[14];

    always @(*) begin
        case (core_mod[3:0])
            4'd1, 4'd2: begin
                in_dsw1 = {1'b0, 1'b0, 3'b000, 3'b000};
                in_dsw2 = {1'b1, cabinet, diff, bonus, lives};
            end
            4'd3, 4'd5: begin
                in_dsw1 = {cabinet, 1'b0, 3'b000, 3'b000};
                in_dsw2 = 8'h00;
            end
            default: begin
                in_dsw1 = {cabinet, 1'b0, 3'b000, 3'b000};
                in_dsw2 = {1'b1, demo_snd, 2'b11, 2'b11, lives};
            end
        endcase
    end

    wire reset_n;
    assign reset_n = pll_locked && !status[0] && !buttons[1] && !ioctl_downl;

    wire [5:0] vid_r, vid_g, vid_b;
    wire       vid_hs, vid_vs, vid_hb, vid_vb;
    wire [15:0] audio_out;

    Tsamurai_Top top_inst (
        .clk(clk_sys),
        .rst_n(reset_n),
        .core_mod(core_mod[3:0]),
        .ioctl_clk(clk_sys),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr),
        .ioctl_dout(ioctl_dout),
        .main_rom_addr(main_rom_addr),
        .main_rom_q(main_rom_dout),
        .aud1_rom_addr(aud1_rom_addr),
        .aud1_rom_q(aud1_rom_dout),
        .aud2_rom_addr(aud2_rom_addr),
        .aud2_rom_q(aud2_rom_dout),
        .aud3_rom_addr(aud3_rom_addr),
        .aud3_rom_q(aud3_rom_dout),
        .bg_gfx_addr(bg_gfx_addr),
        .bg_gfx_q(bg_gfx_q32[23:0]),
        .fg_gfx_addr(fg_gfx_addr),
        .fg_gfx_q(fg_gfx_q32[23:0]),
        .sp_gfx_addr(sp_gfx_addr),
        .sp_gfx_q(sp_gfx_q32[23:0]),
        .in_p1(in_p1),
        .in_p2(in_p2),
        .in_sys(in_sys),
        .in_dsw1(in_dsw1),
        .in_dsw2(in_dsw2),
        .flip_dip(status[15]),
        .Video_R(vid_r),
        .Video_G(vid_g),
        .Video_B(vid_b),
        .Video_HS(vid_hs),
        .Video_VS(vid_vs),
        .Video_HB(vid_hb),
        .Video_VB(vid_vb),
        .audio_out(audio_out)
    );

    mist_video #(
        .COLOR_DEPTH(6),
        .SD_HCNT_WIDTH(10)
    ) mist_video_inst (
        .clk_sys(clk_sys),
        .SPI_SCK(SPI_SCK),
        .SPI_SS3(SPI_SS3),
        .SPI_DI(SPI_DI),
        .R(vid_r),
        .G(vid_g),
        .B(vid_b),
        .HBlank(vid_hb),
        .VBlank(vid_vb),
        .HSync(vid_hs),
        .VSync(vid_vs),
        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_VS(VGA_VS),
        .VGA_HS(VGA_HS),
        .ce_divider(3'd1),
        .rotate({1'b1, status[2]}),
        .blend(status[5]),
        .scandoubler_disable(scandoubler_disable),
        .scanlines(status[4:3]),
        .ypbpr(ypbpr),
        .no_csync(no_csync)
    );

    wire dac_out;
    dac #(
        .C_bits(16)
    ) dac_inst (
        .clk_i(clk_sys),
        .res_n_i(reset_n),
        .dac_i({~audio_out[15], audio_out[14:0]}),
        .dac_o(dac_out)
    );

    assign AUDIO_L = dac_out;
    assign AUDIO_R = dac_out;

endmodule

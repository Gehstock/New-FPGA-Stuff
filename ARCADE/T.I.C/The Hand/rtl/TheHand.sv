module TheHand (
    input  logic        CLOCK_27,
    output logic        LED,
    input  logic        SPI_SCK,
    output logic        SPI_DO,
    input  logic        SPI_DI,
    input  logic        SPI_SS2,
    input  logic        SPI_SS3,
    input  logic        CONF_DATA0,
    output logic [5:0]  VGA_R,
    output logic [5:0]  VGA_G,
    output logic [5:0]  VGA_B,
    output logic        VGA_HS,
    output logic        VGA_VS,
    output logic        AUDIO_L,
    output logic        AUDIO_R,
    output logic [12:0] SDRAM_A,
    inout  wire  [15:0] SDRAM_DQ,
    output logic        SDRAM_DQML,
    output logic        SDRAM_DQMH,
    output logic        SDRAM_nWE,
    output logic        SDRAM_nCAS,
    output logic        SDRAM_nRAS,
    output logic        SDRAM_nCS,
    output logic [1:0]  SDRAM_BA,
    output logic        SDRAM_CLK,
    output logic        SDRAM_CKE
);

    logic clk_sys, clk_cor, locked;
    assign SDRAM_CLK = ~clk_sys;
    assign SDRAM_CKE = 1'b1;

    pll pll_inst (
        .inclk0(CLOCK_27),
        .locked(locked),
        .c0(clk_sys),
        .c1(clk_cor)
    );

`include "rtl/build_id.v"

    localparam CONF_STR = {
        "THEHAND;;",
        "O1,Lives,3,5;",
        "O2,Bonus Life,15000,None;",
        "O3,Difficulty,Easy,Hard;",
        "O4,Cabinet,Upright,Cocktail;",
        "O5,Game Type,Normal,Endless;",
        "O6,Sound Test,Off,On;",
        "O78,Scandoubler Fx,None,CRT 25%,CRT 50%,CRT 75%;",
        "O9,Service,Off,On;",
        "T0,Reset;",
        "V,v1.00.", `BUILD_DATE
    };

    logic [31:0] status;
    logic [1:0]  buttons;
    logic [1:0]  switches;
    logic [7:0]  joystick_0, joystick_1;
    logic        scandoublerD, ypbpr;
    logic [15:0] audio;
    logic        hs, vs, hb, vb;
    logic [3:0]  r, g, b;
    logic        m_one_player, m_two_players, m_three_players, m_four_players;
    logic        m_coin1, m_coin2, m_coin3, m_coin4, m_tilt;
    logic        m_right, m_left, m_down, m_up, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    logic        m_right2, m_left2, m_down2, m_up2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    logic        key_strobe;
    logic        key_pressed;
    logic [7:0]  key_code;
    logic        ioctl_downl;
    logic [7:0]  ioctl_index;
    logic        ioctl_wr;
    logic [24:0] ioctl_addr;
    logic [7:0]  ioctl_dout;

    logic [13:0] rom_addr;
    logic [15:0] mrom_do;
    logic [21:0] smp_rom_addr;
    logic [21:0] smp_rom_addr_last;
    logic [31:0] smp_rom_do_32;

    logic        port1_req, port2_req, port2_rd_req;
    logic        reset = 1'b1;
    logic        rom_loaded = 1'b0;
    logic        ioctl_wr_last = 1'b0;
    logic        ioctl_downlD = 1'b0;

    assign LED     = ~ioctl_downl;
    assign AUDIO_R = AUDIO_L;

    thehand_Top thehand_top_inst (
        .clk_sys     (clk_sys),
        .ioctl_downl (ioctl_downl),
        .ioctl_wr    (ioctl_wr),
        .ioctl_addr  (ioctl_addr),
        .ioctl_dout  (ioctl_dout),
        .clk_18m432  (clk_cor),
        .reset_n     (~reset),
        .p1_in       ({~m_fireA, ~m_fireB, ~m_fireC, ~status[9], ~m_up, ~m_down, ~m_right, ~m_left}),
        .p2_in       ({~m_fire2A, ~m_fire2B, ~m_fire2C, ~status[6], ~m_up2, ~m_down2, ~m_right2, ~m_left2}),
        .dsw_in      ({~status[5], status[1], ~status[2], status[3], ~m_two_players, ~m_one_player, status[4], ~m_coin1}),
        .rom_addr    (rom_addr),
        .rom_data    (rom_addr[0] ? mrom_do[15:8] : mrom_do[7:0]),
        .smp_rom_addr(smp_rom_addr),
        .smp_rom_data(smp_rom_do_32[15:0]),
        .video_r     (r),
        .video_g     (g),
        .video_b     (b),
        .video_hs    (hs),
        .video_vs    (vs),
        .video_hblank(hb),
        .video_vblank(vb),
        .audio_out   (audio)
    );

    mist_video #(.COLOR_DEPTH(4), .SD_HCNT_WIDTH(12)) mist_video (
        .clk_sys            (clk_sys),
        .SPI_SCK            (SPI_SCK),
        .SPI_SS3            (SPI_SS3),
        .SPI_DI             (SPI_DI),
        .R                  (r),
        .G                  (g),
        .B                  (b),
        .HSync              (hs),
        .VSync              (vs),
        .HBlank             (hb),
        .VBlank             (vb),
        .VGA_R              (VGA_R),
        .VGA_G              (VGA_G),
        .VGA_B              (VGA_B),
        .VGA_VS             (VGA_VS),
        .VGA_HS             (VGA_HS),
        .rotate             (2'b01),
        .ce_divider         (2),
        .scandoubler_disable(scandoublerD),
        .ypbpr              (ypbpr)
    );

    user_io #(.STRLEN(($size(CONF_STR)>>3))) user_io (
        .clk_sys            (clk_sys),
        .conf_str           (CONF_STR),
        .SPI_CLK            (SPI_SCK),
        .SPI_SS_IO          (CONF_DATA0),
        .SPI_MISO           (SPI_DO),
        .SPI_MOSI           (SPI_DI),
        .buttons            (buttons),
        .switches           (switches),
        .scandoubler_disable(scandoublerD),
        .ypbpr              (ypbpr),
        .key_strobe         (key_strobe),
        .key_pressed        (key_pressed),
        .key_code           (key_code),
        .joystick_0         (joystick_0),
        .joystick_1         (joystick_1),
        .status             (status)
    );

    sdram #(73) sdram (
        .SDRAM_DQ  (SDRAM_DQ),
        .SDRAM_A   (SDRAM_A),
        .SDRAM_DQML(SDRAM_DQML),
        .SDRAM_DQMH(SDRAM_DQMH),
        .SDRAM_BA  (SDRAM_BA),
        .SDRAM_nCS (SDRAM_nCS),
        .SDRAM_nWE (SDRAM_nWE),
        .SDRAM_nRAS(SDRAM_nRAS),
        .SDRAM_nCAS(SDRAM_nCAS),
        .init_n    (locked),
        .clk       (clk_sys),

        .port1_req (port1_req),
        .port1_ack (),
        .port1_we  (ioctl_downl && (ioctl_addr < 25'h04000)),
        .port1_a   (ioctl_addr[23:1]),
        .port1_ds  ({ioctl_addr[0], ~ioctl_addr[0]}),
        .port1_d   ({ioctl_dout, ioctl_dout}),
        .port1_q   (),

        .cpu1_addr (reset ? 16'hffff : {3'd0, rom_addr[13:1]}),
        .cpu1_q    (mrom_do),
        .cpu2_addr (16'hffff),
        .cpu2_q    (),
        .cpu3_addr (16'hffff),
        .cpu3_q    (),

        .port2_req (ioctl_downl ? port2_req : port2_rd_req),
        .port2_ack (),
        .port2_we  (ioctl_downl && (ioctl_addr >= 25'h0B120)),
        .port2_a   (ioctl_downl ? (ioctl_addr[23:1] - 23'h05890) : {2'd0, smp_rom_addr[21:1]}),
        .port2_ds  (ioctl_downl ? {ioctl_addr[0], ~ioctl_addr[0]} : 2'b11),
        .port2_d   ({ioctl_dout, ioctl_dout}),
        .port2_q   (smp_rom_do_32),

        .sp_addr   (15'h7fff),
        .sp_q      ()
    );

    data_io data_io (
        .clk_sys       (clk_sys),
        .SPI_SCK       (SPI_SCK),
        .SPI_SS2       (SPI_SS2),
        .SPI_DI        (SPI_DI),
        .SPI_DO        (SPI_DO),
        .ioctl_download(ioctl_downl),
        .ioctl_index   (ioctl_index),
        .ioctl_wr      (ioctl_wr),
        .ioctl_addr    (ioctl_addr),
        .ioctl_dout    (ioctl_dout)
    );

    always_ff @(posedge clk_sys) begin
        ioctl_wr_last <= ioctl_wr;
        if (ioctl_downl) begin
            if (~ioctl_wr_last && ioctl_wr) begin
                if (ioctl_addr < 25'h04000) port1_req <= ~port1_req;
                if (ioctl_addr >= 25'h0B120) port2_req <= ~port2_req;
            end
        end
    end

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            smp_rom_addr_last <= 22'h3fffff;
            port2_rd_req      <= 1'b0;
        end else if (!ioctl_downl && (smp_rom_addr != smp_rom_addr_last)) begin
            smp_rom_addr_last <= smp_rom_addr;
            port2_rd_req      <= ~port2_rd_req;
        end
    end

    always_ff @(posedge clk_sys) begin
        ioctl_downlD <= ioctl_downl;
        if (ioctl_downlD & ~ioctl_downl) rom_loaded <= 1'b1;
        reset <= status[0] | buttons[1] | ~rom_loaded;
    end

    arcade_inputs inputs (
        .clk         (clk_sys),
        .key_strobe  (key_strobe),
        .key_pressed (key_pressed),
        .key_code    (key_code),
        .joystick_0  (joystick_0),
        .joystick_1  (joystick_1),
        .joyswap     (1'b0),
        .oneplayer   (1'b0),
        .controls    ({m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player}),
        .player1     ({m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right}),
        .player2     ({m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2})
    );

    dac #(.C_bits(16)) dac (
        .clk_i   (clk_sys),
        .res_n_i (1'b1),
        .dac_i   ({~audio[15], audio[14:0]}),
        .dac_o   (AUDIO_L)
    );

endmodule

module DottoriKun_Mist (
    input  logic        CLOCK_27,
    output logic        LED,
    output logic [5:0]  VGA_R,
    output logic [5:0]  VGA_G,
    output logic [5:0]  VGA_B,
    output logic        VGA_HS,
    output logic        VGA_VS,
    input  logic        SPI_SCK,
    inout  logic        SPI_DO,
    input  logic        SPI_DI,
    input  logic        SPI_SS2,
    input  logic        SPI_SS3,
    input  logic        CONF_DATA0
);

    `include "build_id.sv"

    localparam CONF_STR = {
        "DOTTORI;;",
        "O12,Scanlines,Off,25%,50%,75%;",
        "T0,Reset;",
        "V,v1.00.", `BUILD_DATE
    };

    // PLL: 27 MHz -> 24 MHz (identisch zum Mini-Vaders-Core)
    logic clk_24, pll_locked;
    pll pll_inst (
        .inclk0 (CLOCK_27),
        .c0     (clk_24),
        .locked (pll_locked)
    );

    logic [31:0] status;
    logic [1:0]  buttons;
    logic [1:0]  switches;
    logic        scandoubler_disable;
    logic        ypbpr;
    logic        no_csync;
    logic        key_pressed;
    logic [7:0]  key_code;
    logic        key_strobe;
    logic m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    logic m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;

    logic m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;
    logic [31:0] joystick_0, joystick_1;

    user_io #(
        .STRLEN($size(CONF_STR)>>3)
    ) user_io (
        .clk_sys             (clk_24),
        .conf_str            (CONF_STR),
        .SPI_CLK             (SPI_SCK),
        .SPI_SS_IO           (CONF_DATA0),
        .SPI_MISO            (SPI_DO),
        .SPI_MOSI            (SPI_DI),
        .buttons             (buttons),
        .switches            (switches),
        .scandoubler_disable (scandoubler_disable),
        .ypbpr               (ypbpr),
        .no_csync            (no_csync),
        .status              (status),
		          .key_strobe(key_strobe),
        .key_pressed(key_pressed),
        .key_code(key_code),
        .joystick_0          (joystick_0),
        .joystick_1          (joystick_1)
    );

    logic        ioctl_downl;
    logic [7:0]  ioctl_index;
    logic        ioctl_wr;
    logic [24:0] ioctl_addr;
    logic [7:0]  ioctl_dout;

    data_io data_io (
        .clk_sys        (clk_24),
        .SPI_SCK        (SPI_SCK),
        .SPI_SS2        (SPI_SS2),
        .SPI_DI         (SPI_DI),
        .ioctl_download (ioctl_downl),
        .ioctl_index    (ioctl_index),
        .ioctl_wr       (ioctl_wr),
        .ioctl_addr     (ioctl_addr),
        .ioctl_dout     (ioctl_dout)
    );

    assign LED = ~ioctl_downl;

    logic reset;
    assign reset = !pll_locked || status[0] || buttons[1] || ioctl_downl;
    logic       ce_pix;
    logic       hs, vs, hb, vb;
    logic [5:0] r, g, b;

    DottoriKun_Top core (
        .clk        (clk_24),
        .reset      (reset),
        .ioctl_clk  (clk_24),
        .ioctl_wr   (ioctl_wr && (ioctl_index == 8'd0)),
        .ioctl_addr (ioctl_addr),
        .ioctl_dout (ioctl_dout),
        .inputs     ({m_coin1, m_one_player, m_fireB, m_fireA, m_right, m_left, m_down, m_up}),
        .ce_pix     (ce_pix),
        .Video_HS   (hs),
        .Video_VS   (vs),
        .Video_HB   (hb),
        .Video_VB   (vb),
        .Video_R    (r),
        .Video_G    (g),
        .Video_B    (b)
    );

    mist_video #(
        .COLOR_DEPTH(6),
        .SD_HCNT_WIDTH(11)
    ) mist_video (
        .clk_sys             (clk_24),
        .SPI_SCK             (SPI_SCK),
        .SPI_SS3             (SPI_SS3),
        .SPI_DI              (SPI_DI),
        .R                   (r),
        .G                   (g),
        .B                   (b),
        .HSync               (hs),
        .VSync               (vs),
        .VGA_R               (VGA_R),
        .VGA_G               (VGA_G),
        .VGA_B               (VGA_B),
        .VGA_VS              (VGA_VS),
        .VGA_HS              (VGA_HS),
        .ce_divider          (1'b1),     // 24 MHz / 4 = 6 MHz ce_pix
        .rotate              (2'b00),    // ROT0 (Horizontal)
        .blend               (1'b0),
        .scandoubler_disable (scandoubler_disable),
        .scanlines           (status[2:1]),
        .ypbpr               (ypbpr),
        .no_csync            (no_csync)
    );
	 
	 	 
    arcade_inputs inputs (
        .clk(clk_24),
        .key_strobe(key_strobe),
        .key_pressed(key_pressed),
        .key_code(key_code),
        .joystick_0(joystick_0),
        .joystick_1(joystick_1),
        .orientation(2'b00),
        .joyswap(joyswap),
        .oneplayer(1'b0),
        .controls({m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player}),
        .player1({m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right}),
        .player2({m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2})
    );

endmodule

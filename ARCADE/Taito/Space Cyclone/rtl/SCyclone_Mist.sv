module SCyclone_Mist (
    input         CLOCK_27,
    output        LED,
    output [5:0]  VGA_R,
    output [5:0]  VGA_G,
    output [5:0]  VGA_B,
    output        VGA_HS,
    output        VGA_VS,
    output        AUDIO_L,
    output        AUDIO_R,
    input         SPI_SCK,
    output        SPI_DO,
    input         SPI_DI,
    input         SPI_SS2,
    input         SPI_SS3,
    input         CONF_DATA0
);

`include "build_id.sv"

localparam CONF_STR = {
    "SCYCLONE;;",
    "O34,Scandoubler Fx,None,CRT 25%,CRT 50%,CRT 75%;",
	 "O5,Screen Flip,Off,On;",
    "DIP;",
    "T0,Reset;",
    "V,v1.0.",`BUILD_DATE
};

wire        clk_10;
wire        clk_40;
wire        pll_locked;

pll pll (
    .inclk0 (CLOCK_27),
    .c0     (clk_40),
    .c1     (clk_10),
    .locked (pll_locked)
);

wire [31:0] status;
wire  [1:0] buttons;
wire  [1:0] switches;
wire [31:0] joystick_0;
wire [31:0] joystick_1;
wire        scandoubler_disable;
wire        ypbpr;
wire        no_csync;
wire        key_strobe;
wire        key_pressed;
wire  [7:0] key_code;

user_io #(
    .STRLEN($size(CONF_STR)>>3)
) user_io (
    .clk_sys             (clk_40),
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
    .key_strobe          (key_strobe),
    .key_pressed         (key_pressed),
    .key_code            (key_code),
    .joystick_0          (joystick_0),
    .joystick_1          (joystick_1),
    .status              (status)
);

wire        ioctl_downl;
wire  [7:0] ioctl_index;
wire        ioctl_wr;
wire [24:0] ioctl_addr;
wire  [7:0] ioctl_dout;

data_io data_io (
    .clk_sys       (clk_40),
    .SPI_SCK       (SPI_SCK),
    .SPI_SS2       (SPI_SS2),
    .SPI_DI        (SPI_DI),
    .ioctl_download(ioctl_downl),
    .ioctl_index   (ioctl_index),
    .ioctl_wr      (ioctl_wr),
    .ioctl_addr    (ioctl_addr),
    .ioctl_dout    (ioctl_dout)
);

wire m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

arcade_inputs inputs (
    .clk         (clk_40),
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

reg [7:0] dip_sw[8] = '{8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00};
always @(posedge clk_40) begin
    if (ioctl_wr && (ioctl_index == 8'd254) && !ioctl_addr[24:3])
        dip_sw[ioctl_addr[2:0]] <= ioctl_dout;
end
wire [7:0] sw0 = dip_sw[0]; 

wire rst_n = pll_locked && !status[0] && !buttons[1] && !ioctl_downl;

wire        video_vb;
wire        video_hb;
wire        video_vs;
wire        video_hs;
wire  [5:0] video_r, video_g, video_b;
wire signed [15:0] audio_out;
wire  [7:0] in0_din = {m_left, m_right, m_fireA, m_coin1, m_one_player, m_two_players, m_tilt, 1'b0};
wire  [7:0] in1_din = {m_left2, m_right2, m_fire2A, 4'b0000, 1'b0};

scyclone_top scyclone_top (
    .clk         (clk_10),
    .rst_n       (rst_n),
    .ioctl_clk   (clk_40),
    .ioctl_wr    (ioctl_wr && (ioctl_index == 8'd0)),
    .ioctl_addr  (ioctl_addr),
    .ioctl_dout  (ioctl_dout),
    .in0_din     (in0_din),
    .in1_din     (in1_din),
    .dsw0_din    (sw0),
    .flip_screen (status[5]),
    .video_vb    (video_vb),
    .video_hb    (video_hb),
    .video_vs    (video_vs),
    .video_hs    (video_hs),
    .video_r     (video_r),
    .video_g     (video_g),
    .video_b     (video_b),
    .audio_out   (audio_out)
);

mist_video #(
    .COLOR_DEPTH(6),
    .SD_HCNT_WIDTH(10)
) mist_video (
    .clk_sys     (clk_40),
    .SPI_SCK     (SPI_SCK),
    .SPI_SS3     (SPI_SS3),
    .SPI_DI      (SPI_DI),
    .R           (video_r),
    .G           (video_g),
    .B           (video_b),
    .HSync       (video_hs),
    .VSync       (video_vs),
    .HBlank      (video_hb),
    .VBlank      (video_vb),
    .VGA_R       (VGA_R),
    .VGA_G       (VGA_G),
    .VGA_B       (VGA_B),
    .VGA_HS      (VGA_HS),
    .VGA_VS      (VGA_VS),
    .scandoubler_disable(scandoubler_disable),
    .no_csync    (no_csync),
    .ypbpr       (ypbpr),
    .scanlines   (status[4:3])
);

wire dac_o;
assign AUDIO_L = dac_o;
assign AUDIO_R = dac_o;

dac #(
    .C_bits(16)
) dac (
    .clk_i   (clk_40),
    .res_n_i (rst_n),
    .dac_i   ({~audio_out[15], audio_out[14:0]}),
    .dac_o   (dac_o)
);

assign LED = ~ioctl_downl;

endmodule

module KILLCOM(
	output        LED,
	output  [5:0] VGA_R,
	output  [5:0] VGA_G,
	output  [5:0] VGA_B,
	output        VGA_HS,
	output        VGA_VS,
	output        AUDIO_L,
	output        AUDIO_R,
	input         SPI_SCK,
	output        SPI_DO,
	input         SPI_DI,
	input         SPI_SS2,
	input         SPI_SS3,
	input         CONF_DATA0,
	input         CLOCK_27
);

`include "rtl/build_id.v"

localparam CONF_STR = {
	"KILLCOM;;",
	"O2,Rotate Controls,Off,On;",
	"O34,Scanlines,Off,25%,50%,75%;",
	"O5,Blend,Off,On;",
	"O6,Joystick Swap,Off,On;",
	"O78,Hardware,Killer Comet,Leprechaun,Pirate Treas.;",
	"O9A,Lives,5/3,4/4;",
	"OBC,Coinage,1C/1C,2C/3C,2C/4C,Free Play;",
	"OD,Cabinet,Upright,Cocktail;",
	"OE,Flip Screen,Off,On;",
	"OF,Service Test,Off,On;",
	"T0,Reset;",
	"V,v1.00.",`BUILD_DATE
};

wire       rotate    = status[2];
wire [1:0] scanlines = status[4:3];
wire       blend     = status[5];
wire       joyswap   = status[6];
wire [1:0] hw_mode   = status[8:7];
wire       lives_opt = status[9];
wire [1:0] coin_opt  = status[12:11];
wire       cocktail  = status[13];
wire       flip_opt  = status[14];
wire       svc_test  = status[15];

wire is_leprechn = (hw_mode != 2'd0);
wire is_piratetr = (hw_mode == 2'd2);

assign LED     = ~ioctl_downl;
assign AUDIO_R = AUDIO_L;

wire clock_36, clock_18;
pll pll(
	.inclk0(CLOCK_27),
	.c0(clock_36),
	.c1(clock_18)
);

wire [31:0] status;
wire  [1:0] buttons;
wire  [1:0] switches;
wire [19:0] joystick_0;
wire [19:0] joystick_1;
wire        scandoublerD;
wire        ypbpr;
wire        no_csync;
wire  [9:0] audio;
wire        hs, vs, hb, vb;
wire  [3:0] r, g, b;
wire        key_strobe;
wire        key_pressed;
wire  [7:0] key_code;

wire        ioctl_downl;
wire  [7:0] ioctl_index;
wire        ioctl_wr;
wire [24:0] ioctl_addr;
wire  [7:0] ioctl_dout;

data_io data_io(
	.clk_sys       ( clock_36      ),
	.SPI_SCK       ( SPI_SCK       ),
	.SPI_SS2       ( SPI_SS2       ),
	.SPI_DI        ( SPI_DI        ),
	.ioctl_download( ioctl_downl   ),
	.ioctl_index   ( ioctl_index   ),
	.ioctl_wr      ( ioctl_wr      ),
	.ioctl_addr    ( ioctl_addr    ),
	.ioctl_dout    ( ioctl_dout    )
);

wire  [8:0] controls;
wire [19:0] player1;
wire [19:0] player2;

wire m_tilt        = controls[8];
wire m_coin3       = controls[6];
wire m_coin2       = controls[5];
wire m_coin1       = controls[4];
wire m_two_players = controls[1];
wire m_one_player  = controls[0];

wire m_up    = player1[3];
wire m_down  = player1[2];
wire m_left  = player1[1];
wire m_right = player1[0];
wire m_fireA = player1[4];
wire m_fireB = player1[5];
wire m_fireC = player1[6];
wire m_fireD = player1[7];

wire m_up2    = player2[3];
wire m_down2  = player2[2];
wire m_left2  = player2[1];
wire m_right2 = player2[0];
wire m_fire2A = player2[4];
wire m_fire2B = player2[5];
wire m_fire2C = player2[6];
wire m_fire2D = player2[7];

wire [7:0] in0 = { m_coin1, m_coin2, m_coin3, 1'b1, ~svc_test, ~m_tilt, 2'b11 };
wire [7:0] in1 = { ~m_one_player, 1'b1, ~m_two_players, 5'b11111 };

wire [7:0] in2 = is_leprechn
	? { ~m_up, ~m_right, ~m_down, ~m_left, 4'b1111 }
	: { ~m_up, ~m_right, ~m_down, ~m_left, ~m_fireA, ~m_fireC, ~(m_fireA | m_fireB), ~m_fireD };

wire [7:0] in3 = is_leprechn
	? { ~m_up2, ~m_right2, ~m_down2, ~m_left2, 4'b1111 }
	: { ~m_up2, ~m_right2, ~m_down2, ~m_left2, ~m_fire2A, ~m_fire2C, ~(m_fire2A | m_fire2B), ~m_fire2D };

wire [1:0] dsw0_coin = (coin_opt == 2'd0) ? 2'b11 :
                       (coin_opt == 2'd1) ? 2'b10 :
                       (coin_opt == 2'd2) ? 2'b01 : 2'b00;

wire [7:0] dsw0 = is_leprechn
	? { (coin_opt == 2'd3) ? 2'b11 : 2'b11, 1'b1, (coin_opt == 2'd3) ? 1'b0 : 1'b1, 1'b1, ~cocktail, 2'b11 }
	: { 4'b1111, ~lives_opt, 1'b1, dsw0_coin };

wire [7:0] dsw1 = is_leprechn
	? { 2'b01, 2'b11, ~lives_opt, 3'b110 }
	: { ~cocktail, ~flip_opt, 6'b111111 };

wire [7:0] dsw2 = 8'hFF;
wire [7:0] dsw3 = 8'hFF;

killcom_top killcom_top(
	.clk_36m(clock_36),
	.hw_reset(status[0] | buttons[1] | ioctl_downl),
	.is_leprechn(is_leprechn),
	.is_piratetr(is_piratetr),
	.ioctl_wr(ioctl_wr && (ioctl_index == 8'd0)),
	.ioctl_addr(ioctl_addr[15:0]),
	.ioctl_data(ioctl_dout),
	.in0(in0),
	.in1(in1),
	.in2(in2),
	.in3(in3),
	.dsw0(dsw0),
	.dsw1(dsw1),
	.dsw2(dsw2),
	.dsw3(dsw3),
	.r(r),
	.g(g),
	.b(b),
	.hsync(hs),
	.vsync(vs),
	.hblank(hb),
	.vblank(vb),
	.audio(audio)
);

mist_video #(.COLOR_DEPTH(4), .SD_HCNT_WIDTH(9)) mist_video(
	.clk_sys            ( clock_36     ),
	.SPI_SCK            ( SPI_SCK      ),
	.SPI_SS3            ( SPI_SS3      ),
	.SPI_DI             ( SPI_DI       ),
	.R                  ( r            ),
	.G                  ( g            ),
	.B                  ( b            ),
	.HSync              ( hs           ),
	.VSync              ( vs           ),
	.VGA_R              ( VGA_R        ),
	.VGA_G              ( VGA_G        ),
	.VGA_B              ( VGA_B        ),
	.VGA_VS             ( VGA_VS       ),
	.VGA_HS             ( VGA_HS       ),
	.blend              ( blend        ),
	.scandoubler_disable( scandoublerD ),
	.scanlines          ( scanlines    ),
	.ypbpr              ( ypbpr        ),
	.no_csync           ( no_csync     )
);

user_io #(.STRLEN(($size(CONF_STR)>>3))) user_io(
	.clk_sys            ( clock_36     ),
	.conf_str           ( CONF_STR     ),
	.SPI_CLK            ( SPI_SCK      ),
	.SPI_SS_IO          ( CONF_DATA0   ),
	.SPI_MISO           ( SPI_DO       ),
	.SPI_MOSI           ( SPI_DI       ),
	.buttons            ( buttons      ),
	.switches           ( switches     ),
	.scandoubler_disable( scandoublerD ),
	.ypbpr              ( ypbpr        ),
	.no_csync           ( no_csync     ),
	.key_strobe         ( key_strobe   ),
	.key_pressed        ( key_pressed  ),
	.key_code           ( key_code     ),
	.joystick_0         ( joystick_0   ),
	.joystick_1         ( joystick_1   ),
	.status             ( status       )
);

dac #(.C_bits(10)) dac_l(
	.clk_i(clock_36),
	.res_n_i(1'b1),
	.dac_i(audio),
	.dac_o(AUDIO_L)
);

arcade_inputs inputs(
	.clk        ( clock_36    ),
	.key_strobe ( key_strobe  ),
	.key_pressed( key_pressed ),
	.key_code   ( key_code    ),
	.joystick_0 ( joystick_0  ),
	.joystick_1 ( joystick_1  ),
	.joystick_2 ( 20'd0       ),
	.joystick_3 ( 20'd0       ),
	.rotate     ( rotate      ),
	.orientation( 2'b00       ),
	.joyswap    ( joyswap     ),
	.oneplayer  ( 1'b0        ),
	.controls   ( controls    ),
	.player1    ( player1     ),
	.player2    ( player2     ),
	.player3    (),
	.player4    ()
);

endmodule

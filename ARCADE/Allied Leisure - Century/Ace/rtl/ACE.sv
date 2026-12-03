module ACE(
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
	"ACE;;",
	"O34,Scanlines,Off,25%,50%,75%;",
	"O5,Blend,Off,On;",
	"O6,Joystick Swap,Off,On;",
	"O78,Bullet Range,5,3,7,9;",
	"O9A,Game Time,5,3,7,9;",
	"OB,Color Overlay,Off,On;",
	"T0,Reset;",
	"V,v1.00.",`BUILD_DATE
};

wire [1:0] scanlines = status[4:3];
wire           blend = status[5];
wire       joyswap   = status[6];
wire         overlay = status[11];

wire [3:0] sw_range = (status[8:7] == 2'd0) ? 4'd5 :
                      (status[8:7] == 2'd1) ? 4'd3 :
                      (status[8:7] == 2'd2) ? 4'd7 : 4'd9;

wire [3:0] sw_time  = (status[10:9] == 2'd0) ? 4'd5 :
                      (status[10:9] == 2'd1) ? 4'd3 :
                      (status[10:9] == 2'd2) ? 4'd7 : 4'd9;

assign 		LED = 1'b1;
assign 		AUDIO_R = AUDIO_L;

wire clock_36, clock_18;
pll pll(
	.inclk0(CLOCK_27),
	.c0(clock_36),
	.c1(clock_18)
);
	
wire [31:0] status;
wire  [1:0] buttons;
wire  [1:0] switches;
wire [11:0] kbjoy;
wire  [7:0] joystick_0;
wire  [7:0] joystick_1;
wire        scandoublerD;
wire        ypbpr;
wire        no_csync;
wire [9:0] audio;
wire 		hs, vs, hb, vb;
wire [3:0] 	r, g, b; 
wire 		key_strobe;
wire 		key_pressed;
wire  [7:0] key_code;
wire m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

ace_top ace_top (
	.clk_18m(clock_18),
	.hw_reset(status[0] | buttons[1]),
	.debug_led(),
	.p1_inputs({ 3'b000, m_fire2A, m_right2, m_left2, m_down2, m_up2 }),
	.p2_inputs({ 3'b000, m_fireA, m_right, m_left, m_down, m_up }),
	.sys_inputs({ 3'b000, 1'b0, m_coin1, 1'b0, 2'b00 }),
	.sw_range(sw_range),
	.sw_time(sw_time),
	.overlay(overlay),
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
	.clk_sys        ( clock_36         ),
	.SPI_SCK        ( SPI_SCK          ),
	.SPI_SS3        ( SPI_SS3          ),
	.SPI_DI         ( SPI_DI           ),
	.R              ( r                ),
	.G              ( g                ),
	.B              ( b                ),
	.HSync          ( hs               ),
	.VSync          ( vs               ),
	.VGA_R          ( VGA_R            ),
	.VGA_G          ( VGA_G            ),
	.VGA_B          ( VGA_B            ),
	.VGA_VS         ( VGA_VS           ),
	.VGA_HS         ( VGA_HS           ),
	.blend          ( blend            ),
	.scandoubler_disable( scandoublerD ),
	.scanlines      ( scanlines        ),
	.ypbpr          ( ypbpr            ),
	.no_csync       ( no_csync         )
);
	
user_io #(.STRLEN(($size(CONF_STR)>>3)))user_io(
	.clk_sys        (clock_36       ),
	.conf_str       (CONF_STR       ),
	.SPI_CLK        (SPI_SCK        ),
	.SPI_SS_IO      (CONF_DATA0     ),
	.SPI_MISO       (SPI_DO         ),
	.SPI_MOSI       (SPI_DI         ),
	.buttons        (buttons        ),
	.switches       (switches       ),
	.scandoubler_disable (scandoublerD),
	.ypbpr          (ypbpr          ),
	.no_csync       (no_csync       ),
	.key_strobe     (key_strobe     ),
	.key_pressed    (key_pressed    ),
	.key_code       (key_code       ),
	.joystick_0     (joystick_0     ),
	.joystick_1     (joystick_1     ),
	.status         (status         )
);

dac #(.C_bits(10))dac_l(
	.clk_i(clock_36),
	.res_n_i(1'b1),
	.dac_i(audio),
	.dac_o(AUDIO_L)
);
	
arcade_inputs inputs (
	.clk         ( clock_36    ),
	.key_strobe  ( key_strobe  ),
	.key_pressed ( key_pressed ),
	.key_code    ( key_code    ),
	.joystick_0  ( joystick_0  ),
	.joystick_1  ( joystick_1  ),
	.joyswap     ( joyswap     ),
	.oneplayer   ( 1'b0        ),
	.controls    ( {m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player} ),
	.player1     ( {m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right} ),
	.player2     ( {m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2} )
);	

endmodule

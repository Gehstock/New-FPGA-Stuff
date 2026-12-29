module clayshoo_mist(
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
	input         CLOCK_27,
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

`include "rtl/build_id.sv"

localparam CONF_STR = {
	"CLAYSHOO;;",
	"O34,Scanlines,Off,25%,50%,75%;",
	"O56,P1 Skill,Amateur,Pro,Expert;",
	"O78,P2 Skill,Amateur,Pro,Expert;",
	"O9A,Coinage,1C_1C,1C_2C,2C_3C,Free Play;",
	"OB,Demo Sounds,On,Off;",
	"OCD,Time/Bonus,60/6k-90/6k,60/6k-120/8k,90/9.5k-150/9.5k,90/9.5k-190/11k;",
	"T0,Reset;",
	"V,v1.00.",`BUILD_DATE
};

wire [1:0] scanlines = status[4:3];
wire       joyswap   = status[1];

assign LED        = ~ioctl_downl;
assign AUDIO_R    = AUDIO_L;

assign SDRAM_A    = 13'd0;
assign SDRAM_DQ   = 16'hZZZZ;
assign SDRAM_DQML = 1'b1;
assign SDRAM_DQMH = 1'b1;
assign SDRAM_nWE  = 1'b1;
assign SDRAM_nCAS = 1'b1;
assign SDRAM_nRAS = 1'b1;
assign SDRAM_nCS  = 1'b1;
assign SDRAM_BA   = 2'd0;
assign SDRAM_CLK  = 1'b0;
assign SDRAM_CKE  = 1'b0;

wire clock_40, clock_20;
pll pll(
	.inclk0(CLOCK_27),
	.c0(clock_40),
	.c1(clock_20)
);

wire [31:0] status;
wire  [1:0] buttons;
wire  [1:0] switches;
wire [19:0] joystick_0, joystick_1, joystick_2, joystick_3;
wire [15:0] joystick_analog_0, joystick_analog_1;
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
	.clk_sys       ( clock_40      ),
	.SPI_SCK       ( SPI_SCK       ),
	.SPI_SS2       ( SPI_SS2       ),
	.SPI_DI        ( SPI_DI        ),
	.ioctl_download( ioctl_downl   ),
	.ioctl_index   ( ioctl_index   ),
	.ioctl_wr      ( ioctl_wr      ),
	.ioctl_addr    ( ioctl_addr    ),
	.ioctl_dout    ( ioctl_dout    )
);

logic m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
logic m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
logic m_up3, m_down3, m_left3, m_right3, m_fire3A, m_fire3B, m_fire3C, m_fire3D, m_fire3E, m_fire3F;
logic m_up4, m_down4, m_left4, m_right4, m_fire4A, m_fire4B, m_fire4C, m_fire4D, m_fire4E, m_fire4F;
logic m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

wire [1:0] p1_skill = (status[6:5] == 2'd2) ? 2'b11 : (status[6:5] == 2'd1) ? 2'b01 : 2'b00;
wire [1:0] p2_skill = (status[8:7] == 2'd2) ? 2'b11 : (status[8:7] == 2'd1) ? 2'b01 : 2'b00;

wire [7:0] in0 = {~status[11], 5'b00000, status[10:9]};
wire [7:0] in1 = {5'b00000, 1'b0, status[13:12]};
wire [7:0] in2 = {~m_fireA, ~m_fire2A, ~m_two_players, ~m_one_player, p1_skill, p2_skill};
wire [7:0] in3 = {7'b1111111, ~m_coin1};

reg [3:0]  paddle_p1 = 4'd8;
reg [3:0]  paddle_p2 = 4'd8;
reg [19:0] paddle_cnt;

always @(posedge clock_40) begin
	paddle_cnt <= paddle_cnt + 20'd1;
	if (paddle_cnt == 20'd0) begin
		if (m_up && paddle_p1 < 4'd15) paddle_p1 <= paddle_p1 + 4'd1;
		else if (m_down && paddle_p1 > 4'd1) paddle_p1 <= paddle_p1 - 4'd1;

		if (m_up2 && paddle_p2 < 4'd15) paddle_p2 <= paddle_p2 + 4'd1;
		else if (m_down2 && paddle_p2 > 4'd1) paddle_p2 <= paddle_p2 - 4'd1;
	end
end

wire [14:0] cpu_rom_addr;
wire  [7:0] cpu_rom_do;

dpram #(14,8) cpu_rom (
	.clk_a   ( clock_40                                          ),
	.enable_a( 1'b1                                              ),
	.we_a    ( ioctl_wr && ioctl_downl && (ioctl_index == 8'd0)  ),
	.addr_a  ( ioctl_addr[13:0]                                  ),
	.din_a   ( ioctl_dout                                        ),
	.dout_a  (                                                   ),
	.clk_b   ( clock_40                                          ),
	.enable_b( 1'b1                                              ),
	.we_b    ( 1'b0                                              ),
	.addr_b  ( cpu_rom_addr[13:0]                                ),
	.din_b   ( 8'd0                                              ),
	.dout_b  ( cpu_rom_do                                        )
);

reg reset = 1;
reg rom_loaded = 0;
always @(posedge clock_40) begin
	reg ioctl_downlD;
	ioctl_downlD <= ioctl_downl;
	if (ioctl_downlD & ~ioctl_downl) rom_loaded <= 1;
	reset <= status[0] | buttons[1] | ~rom_loaded;
end

clayshoo_top clayshoo_top(
	.clk_sys     ( clock_40     ),
	.hw_reset    ( reset        ),
	.cpu_rom_addr( cpu_rom_addr ),
	.cpu_rom_do  ( cpu_rom_do   ),
	.in0         ( in0          ),
	.in1         ( in1          ),
	.in2         ( in2          ),
	.in3         ( in3          ),
	.an0         ( paddle_p1    ),
	.an1         ( paddle_p2    ),
	.r           ( r            ),
	.g           ( g            ),
	.b           ( b            ),
	.hsync       ( hs           ),
	.vsync       ( vs           ),
	.hblank      ( hb           ),
	.vblank      ( vb           ),
	.audio       ( audio        )
);

mist_video #(.COLOR_DEPTH(4), .SD_HCNT_WIDTH(11)) mist_video(
	.clk_sys            ( clock_40     ),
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
	.ce_divider         ( 3'd7         ),
	.rotate             ( 2'b00        ),
	.scandoubler_disable( scandoublerD ),
	.scanlines          (scanlines),
	.ypbpr              ( ypbpr        ),
	.no_csync           ( no_csync     )
);

user_io #(.STRLEN(($size(CONF_STR)>>3))) user_io(
	.clk_sys            ( clock_40     ),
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
	.joystick_analog_0  ( joystick_analog_0 ),
	.joystick_analog_1  ( joystick_analog_1 ),
	.status             ( status       )
);

dac #(.C_bits(10)) dac_l(
	.clk_i  ( clock_40 ),
	.res_n_i( 1'b1     ),
	.dac_i  ( audio    ),
	.dac_o  ( AUDIO_L  )
);

arcade_inputs inputs(
	.clk        ( clock_40    ),
	.key_strobe ( key_strobe  ),
	.key_pressed( key_pressed ),
	.key_code   ( key_code    ),
	.joystick_0 ( joystick_0  ),
	.joystick_1 ( joystick_1  ),
	.joystick_2 ( joystick_2  ),
	.joystick_3 ( joystick_3  ),
	.joyswap    ( joyswap     ),
	.oneplayer  ( 1'b0        ),
	.controls   ( {m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player} ),
	.player1    ( {m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right} ),
	.player2    ( {m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2} ),
	.player3    ( {m_fire3F, m_fire3E, m_fire3D, m_fire3C, m_fire3B, m_fire3A, m_up3, m_down3, m_left3, m_right3} ),
	.player4    ( {m_fire4F, m_fire4E, m_fire4D, m_fire4C, m_fire4B, m_fire4A, m_up4, m_down4, m_left4, m_right4} )
);

endmodule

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

`include "rtl/build_id.v"

localparam CONF_STR = {
	"KILLCOM;;",
   "DIP;",
	"T0,Reset;",
	"V,v1.00.",`BUILD_DATE
};

assign LED     = ~ioctl_downl;
assign AUDIO_R = AUDIO_L;
	 assign SDRAM_CLK = ~clock_36;
	 assign SDRAM_CKE = 1;

wire clock_36, clock_18;
pll pll(
	.inclk0(CLOCK_27),
	.c0(clock_36),//36.864
	.c1(clock_18)//18.432
);

wire [31:0] status;
wire  [1:0] buttons;
wire  [1:0] switches;
wire [19:0] joystick_0, joystick_1, joystick_2, joystick_3;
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
    logic m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    logic m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    logic m_up3, m_down3, m_left3, m_right3, m_fire3A, m_fire3B, m_fire3C, m_fire3D, m_fire3E, m_fire3F;
    logic m_up4, m_down4, m_left4, m_right4, m_fire4A, m_fire4B, m_fire4C, m_fire4D, m_fire4E, m_fire4F;
    logic m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

//	 reg [7:0] dip_sw[8] = '{8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00};
//always @(posedge clock_36) begin
//    if (ioctl_wr && (ioctl_index == 8'd254) && !ioctl_addr[24:3])
//        dip_sw[ioctl_addr[2:0]] <= ioctl_dout;
//end
wire [7:0] dsw0;// = dip_sw[0];
wire [7:0] dsw1;// = dip_sw[1];
wire [7:0] dsw2;// = dip_sw[2];
wire [7:0] dsw3;// = dip_sw[3];
wire [6:0] core_mod;
wire [7:0] in0, in1, in2, in3;
wire sel_service = m_three_players;
wire do_service = m_four_players;

		
reg [1:0] rotate= 2'b00;// Rotate OSD [0] - rotate [1] - left or right
always @(*) begin
case (core_mod)
    7'd0: begin // Killer Comet (index=1: 00)
        in0 = {m_coin1, m_coin2, m_coin3, ~sel_service, ~do_service, ~m_tilt, 2'b11};
        in1 = ~{m_one_player, 1'b0, m_two_players, 5'b00000};
        in2 = ~{m_up, m_right, m_down, m_left, m_fireA, m_fireC, m_fireB, m_fireD};
        in3 = ~{m_up2, m_right2, m_down2, m_left2, m_fire2A, m_fire2C, m_fire2B, m_fire2D};
		  rotate = 2'b00;
		  dsw0 = {8'HFF};
		  dsw1 = {8'HFF};
		  dsw2 = {8'HFF};
		  dsw3 = {8'HFF};
    end
    7'd1, 7'd2, 7'd3: begin // Leprechaun (01), Pirate Treasure (02), Pot of Gold (03)				Coining, Screen, Sound,   PT Slow
        in0 = {m_coin1, m_coin2, 1'b1, ~sel_service, ~do_service, ~m_tilt, 2'b11};
        in1 = ~{m_one_player, 1'b0, m_two_players, 5'b00000};
        in2 = ~{m_up, m_right, m_down, m_left, 4'b0000};
        in3 = ~{m_up2, m_right2, m_down2, m_left2, 4'b0000};
		  rotate = 2'b00;
		  dsw0 = {8'HFF};
		  dsw1 = {8'HFF};
		  dsw2 = {8'HFF};
		  dsw3 = {8'HFF};
    end		  
    7'd4: begin // Kaos (index=1: 04)
        in0 = ~{~m_coin1, ~m_coin2, ~m_coin3, sel_service, do_service, m_tilt, 2'b00};//check controls
        in1 = ~{m_one_player, 1'b0, m_two_players, 5'b00000};
        in2 = ~{1'b0, m_right, 1'b0, m_left, m_fireA, m_fireC, m_fireB, 1'b0};
        in3 = ~{1'b0, m_right2, 1'b0, m_left2, m_fire2A, m_fire2C, m_fire2B, 1'b0};
		  rotate = 2'b01;
		  dsw0 = {8'HEE};
		  dsw1 = {8'HD1};
		  dsw2 = {8'HFF};
		  dsw3 = {8'HFF};	
    end
    7'd5: begin // Megatack (index=1: 05)
        in0 = ~{~m_coin1, ~m_coin2, ~m_coin3, sel_service, do_service, m_tilt, 2'b00};
        in1 = ~{m_one_player, 1'b0, m_two_players, 5'b00000};
        in2 = ~{1'b0, m_right, 1'b0, m_left, 1'b0, 1'b0, m_fireA, 1'b0};
        in3 = ~{1'b0, m_right2, 1'b0, m_left2, 1'b0, 1'b0, m_fire2A, 1'b0};
		  rotate = 2'b00;
		  dsw0 = {8'HFF};
		  dsw1 = {8'HFF};
		  dsw2 = {8'H80};//Soundtest
		  dsw3 = {8'H80};//Soundtest		  
    end
    7'd6: begin // Challenger (index=1: 06)
        in0 = ~{m_coin1, m_coin2, m_coin3, sel_service, do_service, m_tilt, 2'b00};//dosnt work
        in1 = ~{m_one_player, 1'b0, m_two_players, 5'b00000};
        in2 = ~{1'b0, m_right, 1'b0, m_left, m_fireB, 1'b0, m_fireA, m_fireC};
        in3 = ~{1'b0, m_right2, 1'b0, m_left2, m_fire2B, 1'b0, m_fire2A, m_fire2C};
		  rotate = 2'b01;
		  dsw0 = {8'HFF};
		  dsw1 = {8'HDF};
		  dsw2 = {8'H80};//Soundtest
		  dsw3 = {8'H00};//Soundtest				  
    end
    default: begin // Killer Comet (index=1: 00)
        in0 = ~{m_coin1, m_coin2, m_coin3, sel_service, do_service, m_tilt, 2'b00};
        in1 = ~{m_one_player, 1'b0, m_two_players, 5'b00000};
        in2 = ~{m_up, m_right, m_down, m_left, m_fireA, m_fireC, m_fireB, m_fireD};
        in3 = ~{m_up2, m_right2, m_down2, m_left2, m_fire2A, m_fire2C, m_fire2B, m_fire2D};
		  rotate = 2'b00;
		  dsw0 = {8'HFF};
		  dsw1 = {8'HFF};
		  dsw2 = {8'HFF};
		  dsw3 = {8'HFF};
    end
endcase
end

wire [14:0] cpu_rom_addr;
wire [15:0] cpu_rom_do;
wire [11:0] snd_rom_addr;
wire [15:0] snd_rom_do;

reg        port1_req = 0;
wire [23:1] dl_a   = ioctl_addr[23:1];
wire [15:0] dl_d   = {ioctl_dout, ioctl_dout};
wire  [1:0] dl_ds  = ioctl_addr[0] ? 2'b10 : 2'b01;

sdram #(36) u_sdram (
	.SDRAM_DQ      ( SDRAM_DQ     ),
	.SDRAM_A       ( SDRAM_A      ),
	.SDRAM_DQML    ( SDRAM_DQML   ),
	.SDRAM_DQMH    ( SDRAM_DQMH   ),
	.SDRAM_BA      ( SDRAM_BA     ),
	.SDRAM_nCS     ( SDRAM_nCS    ),
	.SDRAM_nWE     ( SDRAM_nWE    ),
	.SDRAM_nRAS    ( SDRAM_nRAS   ),
	.SDRAM_nCAS    ( SDRAM_nCAS   ),

	.init_n        ( 1'b1         ),
	.clk           ( clock_36     ),

	.port1_req     ( port1_req    ),
	.port1_ack     ( ),
	.port1_we      ( ioctl_downl  ),
	.port1_a       ( dl_a         ),
	.port1_ds      ( dl_ds        ), 
	.port1_d       ( dl_d         ),
	.port1_q       ( ),

	.cpu1_addr     ( {2'b00, cpu_rom_addr[14:1]} ),
	.cpu1_q        ( cpu_rom_do   ), 
	.cpu2_addr     ( {5'b01000, snd_rom_addr[11:1]} ),
	.cpu2_q        ( snd_rom_do   ), 
	.cpu3_addr     ( 16'hffff     ),
	.cpu3_q        ( ),

	.port2_req     ( 1'b0         ),
	.port2_ack     ( ),
	.port2_we      ( 1'b0         ),
	.port2_a       ( 23'd0        ),
	.port2_ds      ( 2'b00        ),
	.port2_d       ( 16'd0        ),
	.port2_q       ( ),

	.sp_addr       ( 15'h7fff     ), 
	.sp_q          ( )  
);

always @(posedge clock_36) begin
	reg ioctl_wr_last = 0;

	ioctl_wr_last <= ioctl_wr;
	if (ioctl_downl && ioctl_index == 0) begin
		if (~ioctl_wr_last && ioctl_wr) begin
			port1_req <= ~port1_req;
		end
	end
end


reg reset = 1;
reg rom_loaded = 0;
always @(posedge clock_36) begin
	reg ioctl_downlD;
	ioctl_downlD <= ioctl_downl;
	if (ioctl_downlD & ~ioctl_downl) rom_loaded <= 1;
	reset <= status[0] | buttons[1] | ~rom_loaded;
end

			
killcom_top killcom_top(
	.clk_36m(clock_36),
	.hw_reset(reset),
	.core_mod(core_mod),
	.in0(in0),
	.in1(in1),
	.in2(in2),
	.in3(in3),
	.dsw0(dsw0),
	.dsw1(dsw1),
	.dsw2(dsw2),
	.dsw3(dsw3),
	.cpu_rom_addr(cpu_rom_addr),
	.cpu_rom_do ( cpu_rom_addr[0] ? cpu_rom_do[15:8] : cpu_rom_do[7:0] ),
	.snd_rom_addr(snd_rom_addr),
	.snd_rom_do ( snd_rom_addr[0] ? snd_rom_do[15:8] : snd_rom_do[7:0] ),
	.r(r),
	.g(g),
	.b(b),
	.hsync(hs),
	.vsync(vs),
	.hblank(hb),
	.vblank(vb),
	.audio(audio)
);

mist_video #(.COLOR_DEPTH(4), .SD_HCNT_WIDTH(11)) mist_video(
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
	.ce_divider				(3'd5),
	.rotate					(rotate),
	.scandoubler_disable( scandoublerD ),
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
	.status             ( status       ),
	.core_mod           ( core_mod     )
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
	.joystick_2 ( joystick_2  ),
	.joystick_3 ( joystick_3  ),
	.joyswap    ( 1'b0     		),
	.oneplayer  ( 1'b0        ),
   .controls   ( {m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player} ),
   .player1    ( {m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right} ),
   .player2    ( {m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2} ),
   .player3    ( {m_fire3F, m_fire3E, m_fire3D, m_fire3C, m_fire3B, m_fire3A, m_up3, m_down3, m_left3, m_right3} ),
   .player4    ( {m_fire4F, m_fire4E, m_fire4D, m_fire4C, m_fire4B, m_fire4A, m_up4, m_down4, m_left4, m_right4} )
); 

endmodule

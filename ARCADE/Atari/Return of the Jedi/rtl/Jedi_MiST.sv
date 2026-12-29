module Jedi_MiST (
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

`include "build_id.v"

localparam CONF_STR = {
    "JEDI;;",
    "O34,Scanlines,Off,25%,50%,75%;",
    "O5,Blend,Off,On;",
    "T0,Reset;",
    "V,v1.00.",`BUILD_DATE
};

wire  [1:0] scanlines = status[4:3];
wire        blend     = status[5];
assign LED = ~ioctl_download;
assign SDRAM_CLK = clk_sdram;
assign SDRAM_CKE = 1'b1;

wire clk_sdram, clk_sys, pll_locked;
pll pll (
    .inclk0 ( CLOCK_27   ),
    .c0     ( clk_sdram  ),
    .c1     ( clk_sys    ),
    .locked ( pll_locked )
);

wire [31:0] status;
wire  [1:0] buttons;
wire  [1:0] switches;
wire  [7:0] joystick_0;
wire  [7:0] joystick_1;
wire        scandoublerD;
wire        ypbpr;
wire        no_csync;
wire        key_strobe;
wire        key_pressed;
wire  [7:0] key_code;

user_io #(
    .STRLEN(($size(CONF_STR)>>3))
) user_io (
    .clk_sys             ( clk_sys        ),
    .conf_str            ( CONF_STR       ),
    .SPI_CLK             ( SPI_SCK        ),
    .SPI_SS_IO           ( CONF_DATA0     ),
    .SPI_MISO            ( SPI_DO         ),
    .SPI_MOSI            ( SPI_DI         ),
    .buttons             ( buttons        ),
    .switches            ( switches       ),
    .scandoubler_disable ( scandoublerD   ),
    .ypbpr               ( ypbpr          ),
    .no_csync            ( no_csync       ),
    .key_strobe          ( key_strobe     ),
    .key_pressed         ( key_pressed    ),
    .key_code            ( key_code       ),
    .joystick_0          ( joystick_0     ),
    .joystick_1          ( joystick_1     ),
    .status              ( status         )
);

wire        ioctl_download;
wire        ioctl_wr;
wire [24:0] ioctl_addr;
wire  [7:0] ioctl_dout;

data_io data_io (
    .clk_sys        ( clk_sys        ),
    .SPI_SCK        ( SPI_SCK        ),
    .SPI_SS2        ( SPI_SS2        ),
    .SPI_DI         ( SPI_DI         ),
    .ioctl_download ( ioctl_download ),
    .ioctl_index    (                ),
    .ioctl_wr       ( ioctl_wr       ),
    .ioctl_addr     ( ioctl_addr     ),
    .ioctl_dout     ( ioctl_dout     )
);

reg         port1_req;
wire        port1_ack;
reg  [23:1] port1_a;
reg  [15:0] port1_d;
reg   [1:0] port1_ds;

reg         port2_req;
wire        port2_ack;
reg  [23:1] port2_a;
reg  [15:0] port2_d;
reg   [1:0] port2_ds;

reg   [7:0] ioctl_lo_byte;

always @(posedge clk_sys) begin
    if (ioctl_download && ioctl_wr) begin
        if (ioctl_addr < 25'h01C000) begin
            if (!ioctl_addr[0]) begin
                ioctl_lo_byte <= ioctl_dout;
            end else begin
                port1_a   <= ioctl_addr[23:1];
                port1_d   <= {ioctl_dout, ioctl_lo_byte};
                port1_ds  <= 2'b11;
                port1_req <= ~port1_req;
            end
        end else if (ioctl_addr < 25'h04C000) begin
            if (!ioctl_addr[0]) begin
                ioctl_lo_byte <= ioctl_dout;
            end else begin
                port2_a   <= ioctl_addr[23:1] - 23'h00E000;
                port2_d   <= {ioctl_dout, ioctl_lo_byte};
                port2_ds  <= 2'b11;
                port2_req <= ~port2_req;
            end
        end
    end
end

wire [16:1] main_rom_addr;
wire [15:0] main_rom_q;
wire [16:1] snd_rom_addr;
wire [15:0] snd_rom_q;

wire        bg_req;
wire        bg_ack;
wire [18:2] bg_addr;
wire [31:0] bg_q;
wire        sp_req;
wire        sp_ack;
wire [18:2] sp_addr;
wire [31:0] sp_q;

sdramX7 sdram (
    .SDRAM_DQ   ( SDRAM_DQ      ),
    .SDRAM_A    ( SDRAM_A       ),
    .SDRAM_DQML ( SDRAM_DQML    ),
    .SDRAM_DQMH ( SDRAM_DQMH    ),
    .SDRAM_BA   ( SDRAM_BA      ),
    .SDRAM_nCS  ( SDRAM_nCS     ),
    .SDRAM_nWE  ( SDRAM_nWE     ),
    .SDRAM_nRAS ( SDRAM_nRAS    ),
    .SDRAM_nCAS ( SDRAM_nCAS    ),

    .init_n     ( pll_locked    ),
    .clk        ( clk_sdram     ),

    .port1_req  ( port1_req     ),
    .port1_ack  ( port1_ack     ),
    .port1_we   ( ioctl_download),
    .port1_a    ( port1_a       ),
    .port1_ds   ( port1_ds      ),
    .port1_d    ( port1_d       ),
    .port1_q    (               ),

    .cpu1_addr  ( {6'd0, main_rom_addr} ),
    .cpu1_q     ( main_rom_q    ),
    .cpu2_addr  ( {6'd0, snd_rom_addr}  ),
    .cpu2_q     ( snd_rom_q     ),

    .port2_req  ( port2_req     ),
    .port2_ack  ( port2_ack     ),
    .port2_we   ( ioctl_download),
    .port2_a    ( port2_a       ),
    .port2_ds   ( port2_ds      ),
    .port2_d    ( port2_d       ),
    .port2_q    (               ),

    .bg_req     ( bg_req        ),
    .bg_ack     ( bg_ack        ),
    .bg_addr    ( {3'd0, bg_addr} ),
    .bg_q       ( bg_q          ),

    .sp_req     ( sp_req        ),
    .sp_ack     ( sp_ack        ),
    .sp_addr    ( {3'd0, sp_addr} ),
    .sp_q       ( sp_q          )
);

wire m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

arcade_inputs inputs (
    .clk         (clk_sys),
    .key_strobe  (key_strobe),
    .key_pressed (key_pressed),
    .key_code    (key_code),
    .joystick_0  (joystick_0),
    .joystick_1  (joystick_1),
    .joyswap     (1'b0),
    .oneplayer   (1'b1),
    .controls    ({m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player}),
    .player1     ({m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right}),
    .player2     ({m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2})
);



wire [7:0] stick_x = m_left ? 8'h20 : (m_right ? 8'hE0 : 8'h80);
wire [7:0] stick_y = m_up   ? 8'h20 : (m_down  ? 8'hE0 : 8'h80);
wire reset = status[0] | buttons[1] | ~pll_locked;
wire        hsync, vsync, hblank, vblank;
wire  [5:0] r, g, b;
wire [15:0] audio_l, audio_r;

Jedi_Top Jedi_Top (
    .clk_sys        ( clk_sys        ),
    .reset          ( reset          ),
    .ioctl_download ( ioctl_download ),
    .ioctl_wr       ( ioctl_wr       ),
    .ioctl_addr     ( ioctl_addr     ),
    .ioctl_dout     ( ioctl_dout     ),

    .SW_0C00        (~{m_coin1, m_coin2, 1'b0, 1'b0, m_fireA, m_fireB, m_one_player}),
    .TILT_IN        ( m_tilt         ),
    .STICK_X        ( stick_x        ),
    .STICK_Y        ( stick_y        ),

    .main_rom_addr  ( main_rom_addr  ),
    .main_rom_q     ( main_rom_q     ),
    .snd_rom_addr   ( snd_rom_addr   ),
    .snd_rom_q      ( snd_rom_q      ),

    .bg_req         ( bg_req         ),
    .bg_ack         ( bg_ack         ),
    .bg_addr        ( bg_addr        ),
    .bg_q           ( bg_q           ),
    .sp_req         ( sp_req         ),
    .sp_ack         ( sp_ack         ),
    .sp_addr        ( sp_addr        ),
    .sp_q           ( sp_q           ),

    .hsync          ( hsync          ),
    .vsync          ( vsync          ),
    .hblank         ( hblank         ),
    .vblank         ( vblank         ),
    .video_r        ( r              ),
    .video_g        ( g              ),
    .video_b        ( b              ),
    .audio_l        ( audio_l        ),
    .audio_r        ( audio_r        )
);

mist_video #(
    .COLOR_DEPTH(6),
    .SD_HCNT_WIDTH(12)
) mist_video (
    .clk_sys             ( clk_sys        ),
    .SPI_SCK             ( SPI_SCK        ),
    .SPI_SS3             ( SPI_SS3        ),
    .SPI_DI              ( SPI_DI         ),
    .R                   ( r              ),
    .G                   ( g              ),
    .B                   ( b              ),
    .HSync               ( hsync          ),
    .VSync               ( vsync          ),
    .HBlank              ( hblank         ),
    .VBlank              ( vblank         ),
    .VGA_R               ( VGA_R          ),
    .VGA_G               ( VGA_G          ),
    .VGA_B               ( VGA_B          ),
    .VGA_VS              ( VGA_VS         ),
    .VGA_HS              ( VGA_HS         ),
    .ce_divider          ( 1'b1           ),
    .scandoubler_disable ( scandoublerD   ),
    .scanlines           ( scanlines      ),
    .ypbpr               ( ypbpr          ),
    .no_csync            ( no_csync       ),
    .blend               ( blend          )
);

dac #(
    .C_bits(16)
) dac_l (
    .clk_i   ( clk_sys ),
    .res_n_i ( 1'b1    ),
    .dac_i   ( audio_l ),
    .dac_o   ( AUDIO_L )
);

dac #(
    .C_bits(16)
) dac_r (
    .clk_i   ( clk_sys ),
    .res_n_i ( 1'b1    ),
    .dac_i   ( audio_r ),
    .dac_o   ( AUDIO_R )
);

endmodule

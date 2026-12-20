module RollRace_Mist (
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
    input         CONF_DATA0,
    output [12:0] SDRAM_A,
    inout  [15:0] SDRAM_DQ,
    output        SDRAM_DQML,
    output        SDRAM_DQMH,
    output        SDRAM_nWE,
    output        SDRAM_nCAS,
    output        SDRAM_nRAS,
    output        SDRAM_nCS,
    output [1:0]  SDRAM_BA,
    output        SDRAM_CLK,
    output        SDRAM_CKE
);

    `include "rtl/build_id.sv"

    localparam CONF_STR = {
        "Rollace;;",
        "O56,Lives,3,2,5,7;",
        "O78,Bonus Life,None,20k,50k,100k;",
        "O9A,Difficulty,A,B,C,D;",
        "OB,Cabinet,Upright,Cocktail;",
        "OC,Invulnerability,Off,On;",
        "OD,Freeze,Off,On;",
        "O2,Service,Off,On;",
        "T0,Reset;",
        "V,v1.00.",`BUILD_DATE
    };


    assign LED = ~ioctl_downl;
    assign SDRAM_CLK = ~clk_72;
    assign SDRAM_CKE = 1;

    wire clk_72, clk_24, pll_locked;
    pll pll (
        .inclk0 ( CLOCK_27   ),
        .c0     ( clk_72     ),
        .c1     ( clk_24     ),
        .locked ( pll_locked )
    );

    wire [31:0] status;
    wire  [1:0] buttons;
    wire  [1:0] switches;
    wire [31:0] joystick_0;
    wire [31:0] joystick_1;
    wire        scandoublerD;
    wire        ypbpr;
    wire        no_csync;
    wire        key_pressed;
    wire  [7:0] key_code;
    wire        key_strobe;

    user_io #(
        .STRLEN(($size(CONF_STR)>>3))
    ) user_io (
        .clk_sys             ( clk_72         ),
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

    wire        ioctl_downl;
    wire  [7:0] ioctl_index;
    wire        ioctl_wr;
    wire [24:0] ioctl_addr;
    wire  [7:0] ioctl_dout;

    data_io data_io (
        .clk_sys        ( clk_72      ),
        .SPI_SCK        ( SPI_SCK     ),
        .SPI_SS2        ( SPI_SS2     ),
        .SPI_DI         ( SPI_DI      ),
        .ioctl_download ( ioctl_downl ),
        .ioctl_index    ( ioctl_index ),
        .ioctl_wr       ( ioctl_wr    ),
        .ioctl_addr     ( ioctl_addr  ),
        .ioctl_dout     ( ioctl_dout  )
    );

    wire [15:0] main_rom_addr;
    wire [15:0] main_rom_do;
    wire [17:0] tile_rom_addr;
    wire [15:0] tile_rom_do;
    wire [14:0] road_lay_addr;
    wire [15:0] road_lay_do;
    wire [16:0] sp_rom_addr;
    wire [31:0] sp_rom_do;

    reg         port1_req, port2_req;
    wire [24:0] sp_ioctl_addr = ioctl_addr - 25'h1F300;

    sdramX7 #(
        .MHZ(96)
    ) sdram (
        .SDRAM_DQ   ( SDRAM_DQ   ),
        .SDRAM_A    ( SDRAM_A    ),
        .SDRAM_DQML ( SDRAM_DQML ),
        .SDRAM_DQMH ( SDRAM_DQMH ),
        .SDRAM_BA   ( SDRAM_BA   ),
        .SDRAM_nCS  ( SDRAM_nCS  ),
        .SDRAM_nWE  ( SDRAM_nWE  ),
        .SDRAM_nRAS ( SDRAM_nRAS ),
        .SDRAM_nCAS ( SDRAM_nCAS ),

        .init_n     ( pll_locked ),
        .clk        ( clk_72     ),

        .port1_req  ( port1_req  ),
        .port1_ack  (),
        .port1_we   ( ioctl_downl && (ioctl_index == 8'd0) && (ioctl_addr < 25'h1F300) ),
        .port1_a    ( ioctl_addr[23:1] ),
        .port1_ds   ( {ioctl_addr[0], ~ioctl_addr[0]} ),
        .port1_d    ( {ioctl_dout, ioctl_dout} ),
        .port1_q    (),

        .cpu1_addr  ( ioctl_downl ? 16'hffff : (16'h8000 + {2'd0, road_lay_addr[14:1]}) ),
        .cpu1_q     ( road_lay_do   ),

        .cpu2_addr  ( ioctl_downl ? 16'hffff : tile_rom_addr[16:1] ),
        .cpu2_q     ( tile_rom_do   ),

        .cpu3_addr  ( ioctl_downl ? 16'hffff : {1'b0, main_rom_addr[15:1]} ),
        .cpu3_q     ( main_rom_do   ),

        .cpu4_addr  ( 16'hffff ),
        .cpu4_q     (     ),


        .port2_req  ( port2_req  ),
        .port2_ack  (),
        .port2_we   ( ioctl_downl && (ioctl_index == 8'd0) && (ioctl_addr >= 25'h1F300) ),
        .port2_a    ( sp_ioctl_addr[23:1] ),
        .port2_ds   ( {sp_ioctl_addr[0], ~sp_ioctl_addr[0]} ),
        .port2_d    ( {ioctl_dout, ioctl_dout} ),
        .port2_q    (),

        .bg_addr    ( 17'h1ffff  ),
        .bg_q       (),
        .fg_addr    ( 17'h1ffff  ),
        .fg_q       (),
        .sp_addr    ( ioctl_downl ? 17'h1ffff : {2'd0, sp_rom_addr[16:2]} ),
        .sp_q       ( sp_rom_do )
    );

    always @(posedge clk_72) begin
        reg ioctl_wr_last = 0;
        ioctl_wr_last <= ioctl_wr;
        if (ioctl_downl && (ioctl_index == 8'd0)) begin
            if (~ioctl_wr_last && ioctl_wr) begin
                if (ioctl_addr < 25'h1F300) begin
                    port1_req <= ~port1_req;
                end else if (ioctl_addr >= 25'h1F300) begin
                    port2_req <= ~port2_req;
                end
            end
        end
    end

    reg reset = 1;
    reg rom_loaded = 0;
    always @(posedge clk_72) begin
        reg ioctl_downlD;
        ioctl_downlD <= ioctl_downl;
        if (ioctl_downlD && ~ioctl_downl) rom_loaded <= 1;
        reset <= status[0] | buttons[1] | ~rom_loaded;
    end

    wire        m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    wire        m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    wire        m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

    arcade_inputs inputs (
        .clk         ( clk_72      ),
        .key_strobe  ( key_strobe  ),
        .key_pressed ( key_pressed ),
        .key_code    ( key_code    ),
        .joystick_0  ( joystick_0  ),
        .joystick_1  ( joystick_1  ),
        .joyswap     ( 1'b0        ),
        .oneplayer   ( 1'b0        ),
        .controls    ( {m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player} ),
        .player1     ( {m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right} ),
        .player2     ( {m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2} )
    );

    wire [1:0] lives_dsw = (status[6:5] == 2'd0) ? 2'b01 :
                           (status[6:5] == 2'd1) ? 2'b00 :
                           (status[6:5] == 2'd2) ? 2'b10 : 2'b11;

    wire [7:0] p1_in   = {2'b00, m_fireB, m_fireA, m_down, m_up, m_right, m_left};
    wire [7:0] p2_in   = {2'b00, m_fire2B, m_fire2A, m_down2, m_up2, m_right2, m_left2};
    wire [7:0] sys_in  = {1'b0, status[2], m_two_players, m_one_player, 1'b0, 1'b0, m_coin2, m_coin1};
    wire [7:0] dsw1_in = {status[12], status[13], 6'b000000};
    wire [7:0] dsw2_in = {1'b0, status[11], status[10:9], status[8:7], lives_dsw};


    wire [7:0] sp_byte = (sp_rom_addr[1:0] == 2'd0) ? sp_rom_do[7:0]   :
                         (sp_rom_addr[1:0] == 2'd1) ? sp_rom_do[15:8]  :
                         (sp_rom_addr[1:0] == 2'd2) ? sp_rom_do[23:16] :
                                                      sp_rom_do[31:24];

    wire [3:0]  r, g, b;
    wire        hs, vs, hb, vb;
    wire signed [15:0] audio_l, audio_r;

    RollRace_Top RollRace_Top (
        .clk_sys       ( clk_24        ),
        .reset         ( reset         ),
        .ioctl_clk     ( clk_72        ),
        .ioctl_downl   ( ioctl_downl   ),
        .ioctl_wr      ( ioctl_wr      ),
        .ioctl_addr    ( ioctl_addr    ),
        .ioctl_dout    ( ioctl_dout    ),
        .p1_in         ( p1_in         ),
        .p2_in         ( p2_in         ),
        .sys_in        ( sys_in        ),
        .dsw1_in       ( dsw1_in       ),
        .dsw2_in       ( dsw2_in       ),
        .main_rom_addr ( main_rom_addr ),
        .main_rom_data ( main_rom_addr[0] ? main_rom_do[15:8] : main_rom_do[7:0] ),
        .tile_rom_addr ( tile_rom_addr ),
        .tile_rom_data ( tile_rom_addr[0] ? tile_rom_do[15:8] : tile_rom_do[7:0] ),
        .road_lay_addr ( road_lay_addr ),
        .road_lay_data ( road_lay_addr[0] ? road_lay_do[15:8] : road_lay_do[7:0] ),
        .sp_rom_addr   ( sp_rom_addr   ),
        .sp_rom_data_0 ( sp_byte       ),
        .sp_rom_data_1 ( sp_byte       ),
        .sp_rom_data_2 ( sp_byte       ),
        .hsync         ( hs            ),
        .vsync         ( vs            ),
        .hblank        ( hb            ),
        .vblank        ( vb            ),
        .r             ( r             ),
        .g             ( g             ),
        .b             ( b             ),
        .audio_l       ( audio_l       ),
		  .audio_r       ( audio_r       )
    );

    mist_video #(
        .COLOR_DEPTH(4),
        .SD_HCNT_WIDTH(12)
    ) mist_video (
        .clk_sys             ( clk_72         ),
        .SPI_SCK             ( SPI_SCK        ),
        .SPI_SS3             ( SPI_SS3        ),
        .SPI_DI              ( SPI_DI         ),
        .R                   ( r              ),
        .G                   ( g              ),
        .B                   ( b              ),
        .HSync               ( hs             ),
        .VSync               ( vs             ),
		  .HBlank					(hb),
		  .VBlank					(vb),
        .VGA_R               ( VGA_R          ),
        .VGA_G               ( VGA_G          ),
        .VGA_B               ( VGA_B          ),
        .VGA_VS              ( VGA_VS         ),
        .VGA_HS              ( VGA_HS         ),
        .rotate              ( 2'b01 ),
        .ce_divider          ( 1'b1           ),
        .scandoubler_disable ( scandoublerD   ),
        .ypbpr               ( ypbpr          )
    );

    dac #(.C_bits(16)) dac_l (
        .clk_i   ( clk_72  ),
        .res_n_i ( 1       ),
        .dac_i   ( {~audio_l[15], audio_l[14:0]} ),
        .dac_o   ( AUDIO_L )
    );

    dac #(.C_bits(16)) dac_r (
        .clk_i   ( clk_72  ),
        .res_n_i ( 1       ),
        .dac_i   ( {~audio_r[15], audio_r[14:0]} ),
        .dac_o   ( AUDIO_R )
    );
endmodule

module Turbo_Mist (
    output        LED,
    output  [5:0] VGA_R,
    output  [5:0] VGA_G,
    output  [5:0] VGA_B,
    output        VGA_HS,
    output        VGA_VS,
    output        AUDIO_L,
    output        AUDIO_R,
    input         SPI_SCK,
    inout         SPI_DO,
    input         SPI_DI,
    input         SPI_SS2,
    input         SPI_SS3,
    input         SPI_SS4,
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

    localparam CONF_STR = {
        "TURBO;;",
        "DIP;",
        "T0,Reset;",
        "V,v1.0."
    };

    wire CLK_80M, CLK_40M, pll_locked;

    assign SDRAM_CLK = ~CLK_80M;
    assign SDRAM_CKE = 1'b1;
    assign LED       = ~ioctl_downl;

    pll pll_inst (
        .inclk0 ( CLOCK_27   ),
        .c0     ( CLK_80M    ),
        .c1     ( CLK_40M    ),
        .locked ( pll_locked )
    );

    wire [63:0] status;
    wire  [1:0] buttons, switches;
    wire [15:0] joystick_0, joystick_1;
    wire        scandoublerD, ypbpr, no_csync, key_strobe, key_pressed;
    wire  [7:0] key_code;
    reg   [6:0] core_mod;

    user_io #(
        .STRLEN ( ($size(CONF_STR) >> 3) )
    ) user_io_inst (
        .clk_sys             ( CLK_40M      ),
        .conf_str            ( CONF_STR     ),
        .SPI_CLK             ( SPI_SCK      ),
        .SPI_SS_IO           ( CONF_DATA0   ),
        .SPI_MISO            ( SPI_DO       ),
        .SPI_MOSI            ( SPI_DI       ),
        .buttons             ( buttons      ),
        .switches            ( switches     ),
        .scandoubler_disable ( scandoublerD ),
        .ypbpr               ( ypbpr        ),
        .core_mod            ( core_mod     ),
        .no_csync            ( no_csync     ),
        .key_strobe          ( key_strobe   ),
        .key_pressed         ( key_pressed  ),
        .key_code            ( key_code     ),
        .joystick_0          ( joystick_0   ),
        .joystick_1          ( joystick_1   ),
        .status              ( status       )
    );

    wire        ioctl_downl, ioctl_wr;
    wire  [7:0] ioctl_index, ioctl_dout;
    wire [24:0] ioctl_addr;

    data_io data_io_inst (
        .clk_sys        ( CLK_40M     ),
        .SPI_SCK        ( SPI_SCK     ),
        .SPI_SS2        ( SPI_SS2     ),
        .SPI_SS4        ( SPI_SS4     ),
        .SPI_DI         ( SPI_DI      ),
        .SPI_DO         ( SPI_DO      ),
        .clkref_n       ( 1'b0        ),
        .ioctl_download ( ioctl_downl ),
        .ioctl_index    ( ioctl_index ),
        .ioctl_wr       ( ioctl_wr    ),
        .ioctl_addr     ( ioctl_addr  ),
        .ioctl_dout     ( ioctl_dout  )
    );

    reg        reset      = 1'b1;
    reg        rom_loaded = 1'b0;
    reg        ioctl_downlD;
    reg [15:0] reset_count;

    always @(posedge CLK_40M) begin
        ioctl_downlD <= ioctl_downl;
        if (status[0] | buttons[1] | ~rom_loaded) begin
            reset_count <= 16'hFFFF;
        end else if (reset_count != 16'h0000) begin
            reset_count <= reset_count - 16'd1;
        end

        if (ioctl_downlD & ~ioctl_downl && (ioctl_index == 8'h00)) begin
            rom_loaded <= 1'b1;
        end

        reset <= (reset_count != 16'h0000);
    end

    localparam GFX_START = 25'h18000;

    wire        is_gfx_rom          = (ioctl_addr >= GFX_START);
    wire [24:0] adjusted_ioctl_addr = is_gfx_rom ? (ioctl_addr - GFX_START) : ioctl_addr;

    reg         rom_wr_tgl_p1, rom_wr_tgl_p2;
    reg  [23:0] rom_wr_addr;
    reg   [7:0] rom_wr_data;
    reg   [1:0] rom_wr_be;

    always @(posedge CLK_40M) begin
        if (ioctl_wr && (ioctl_index == 8'h00)) begin
            rom_wr_addr <= adjusted_ioctl_addr[23:0];
            rom_wr_data <= ioctl_dout;
            rom_wr_be   <= adjusted_ioctl_addr[0] ? 2'b10 : 2'b01;
            if (is_gfx_rom)
                rom_wr_tgl_p2 <= ~rom_wr_tgl_p2;
            else
                rom_wr_tgl_p1 <= ~rom_wr_tgl_p1;
        end
    end

    reg  [2:0] p1_sync, p2_sync;
    reg        sdr_p1_req, sdr_p2_req;
    wire       sdr_p1_ack, sdr_p2_ack;

    always @(posedge CLK_80M or negedge pll_locked) begin
        if (!pll_locked) begin
            p1_sync    <= 3'b000;
            sdr_p1_req <= 1'b0;
            p2_sync    <= 3'b000;
            sdr_p2_req <= 1'b0;
        end else begin
            p1_sync <= {p1_sync[1:0], rom_wr_tgl_p1};
            if (p1_sync[2] ^ p1_sync[1])
                sdr_p1_req <= ~sdr_p1_req;

            p2_sync <= {p2_sync[1:0], rom_wr_tgl_p2};
            if (p2_sync[2] ^ p2_sync[1])
                sdr_p2_req <= ~sdr_p2_req;
        end
    end

    reg  [7:0] steer_pos = 8'd128;
    reg  [7:0] gas_pedal = 8'd0;
    reg [17:0] steer_div;

    always @(posedge CLK_40M) begin
        if (reset) begin
            steer_pos <= 8'd128;
            gas_pedal <= 8'd0;
            steer_div <= 18'd0;
        end else begin
            steer_div <= steer_div + 18'd1;
            if (steer_div == 18'd0) begin
                if (m_left)
                    steer_pos <= steer_pos - 8'd3;
                else if (m_right)
                    steer_pos <= steer_pos + 8'd3;
            end
            gas_pedal <= (m_fireA || m_up) ? 8'd255 : 8'd0;
        end
    end

    reg [7:0] dip_sw[8] = '{8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00};

    always @(posedge CLK_40M) begin
        if (ioctl_wr && (ioctl_index == 8'd254) && !ioctl_addr[24:3])
            dip_sw[ioctl_addr[2:0]] <= ioctl_dout;
    end

    wire [1:0] pedal_g = {gas_pedal[7], gas_pedal[7] ^ gas_pedal[6]} ^ 2'b11;

    wire [7:0] sw1  = dip_sw[1];
    wire [7:0] sw2  = dip_sw[2];
    wire [7:0] sw3  = dip_sw[3];

    wire [7:0] dsw1 = (core_mod[1:0] == 2'd2) ? {sw3[6], sw3[4], sw3[3], sw3[0], sw2[6], sw2[4], sw2[3], sw2[0]} : sw1;
    wire [7:0] dsw2 = (core_mod[1:0] == 2'd2) ? {sw3[7], sw3[5], sw3[2], sw3[1], sw2[7], sw2[5], sw2[2], sw2[1]} : sw2;
    wire [7:0] dsw3 = sw3;

    wire [7:0] in0, in1;
    wire [1:0] rotate;
    wire       encrypted;

    always_comb begin
        case (core_mod[1:0])
            2'd0: begin//turbo dec
                in0       = ~{m_coin1, m_coin2, 2'b00, m_one_player, m_fireB, 2'b00};
                in1       = 8'hFF;
                encrypted = 1'b0;
                rotate    = 2'b01;
            end
            2'd1: begin// subroc 3d
                in0       = ~{4'b0000, m_up, m_down, 2'b00};
                in1       = ~{m_coin1, m_coin2, 2'b00, m_one_player, (m_fireA | m_fireB), m_left, m_right};
                encrypted = 1'b1;
                rotate    = 2'b00;
            end
            2'd2: begin// buck rogers / zoom 909
                in0       = {~m_up, ~m_down, sw3[1] ? {~m_fireC, ~m_fireB} : pedal_g, ~m_two_players, 3'b111};
                in1       = ~{m_coin1, m_coin2, 2'b00, m_one_player, m_fireA, m_right, m_left};
                encrypted = 1'b0;
                rotate    = 2'b00;
            end
            2'd3: begin//turbo enc
                in0       = ~{m_coin1, m_coin2, 2'b00, m_one_player, m_fireB, 2'b00};
                in1       = 8'hFF;
                encrypted = 1'b1;
                rotate    = 2'b01;
            end
        endcase
    end

    wire [15:0] main_rom_addr, road_rom_addr;
    wire [11:0] fgt_rom_addr;
    wire [15:0] cpu1_ram_q, cpu2_ram_q, cpu3_ram_q;
    wire [16:1] sdr_cpu1_addr = {1'b0, main_rom_addr[15:1]};
    wire [7:0]  sdr_cpu1_dout = main_rom_addr[0] ? cpu1_ram_q[15:8] : cpu1_ram_q[7:0];
    wire [16:1] sdr_cpu2_addr = {1'b0, road_rom_addr[15:1]};
    wire [7:0]  sdr_cpu2_dout = road_rom_addr[0] ? cpu2_ram_q[15:8] : cpu2_ram_q[7:0];
    wire [16:1] sdr_cpu3_addr = {5'b01110, fgt_rom_addr[11:1]};
    wire [7:0]  sdr_cpu3_dout = fgt_rom_addr[0] ? cpu3_ram_q[15:8] : cpu3_ram_q[7:0];
    wire [17:0] spr_sdram_byte;
    wire [31:0] sdram_sp_q;

    wire [7:0]  Vid_r, Vid_g, Vid_b;
    wire        HSync, VSync, HBlank, VBlank;
    wire [15:0] audio_l, audio_r;

    Turbo_Top arcade_core (
        .clk_sys       ( CLK_40M                ),
        .reset         ( reset                  ),
        .core_mod      ( core_mod[1:0]          ),
        .ioctl_wr      ( ioctl_wr               ),
        .ioctl_addr    ( ioctl_addr             ),
        .ioctl_dout    ( ioctl_dout             ),
        .dsw3          ( dsw3                   ),
        .dsw2          ( dsw2                   ),
        .dsw1          ( dsw1                   ),
        .in0           ( in0                    ),
        .in1           ( in1                    ),
        .dial          ( {gas_pedal, steer_pos} ),
        .encrypted     ( encrypted              ),
        .main_rom_addr ( main_rom_addr          ),
        .main_rom_data ( sdr_cpu1_dout          ),
        .road_rom_addr ( road_rom_addr          ),
        .road_rom_data ( sdr_cpu2_dout          ),
        .fgt_rom_addr  ( fgt_rom_addr           ),
        .fgt_rom_data  ( sdr_cpu3_dout          ),
        .spr_byte_addr ( spr_sdram_byte         ),
        .spr_data      ( sdram_sp_q             ),
        .hsync         ( HSync                  ),
        .vsync         ( VSync                  ),
        .hblank        ( HBlank                 ),
        .vblank        ( VBlank                 ),
        .video_r       ( Vid_r                  ),
        .video_g       ( Vid_g                  ),
        .video_b       ( Vid_b                  ),
        .audio_l       ( audio_l                ),
        .audio_r       ( audio_r                )
    );

    sdramX7 #(80) sdram (
        .SDRAM_DQ   ( SDRAM_DQ                   ),
        .SDRAM_A    ( SDRAM_A                    ),
        .SDRAM_DQML ( SDRAM_DQML                 ),
        .SDRAM_DQMH ( SDRAM_DQMH                 ),
        .SDRAM_BA   ( SDRAM_BA                   ),
        .SDRAM_nCS  ( SDRAM_nCS                  ),
        .SDRAM_nWE  ( SDRAM_nWE                  ),
        .SDRAM_nRAS ( SDRAM_nRAS                 ),
        .SDRAM_nCAS ( SDRAM_nCAS                 ),
        .init_n     ( pll_locked                 ),
        .clk        ( CLK_80M                    ),
        .port1_req  ( sdr_p1_req                 ),
        .port1_ack  ( sdr_p1_ack                 ),
        .port1_we   ( 1'b1                       ),
        .port1_a    ( rom_wr_addr[23:1]          ),
        .port1_ds   ( rom_wr_be                  ),
        .port1_d    ( {rom_wr_data, rom_wr_data} ),
        .port1_q    (                            ),
        .cpu1_addr  ( sdr_cpu1_addr              ),
        .cpu1_q     ( cpu1_ram_q                 ),
        .cpu2_addr  ( sdr_cpu2_addr              ),
        .cpu2_q     ( cpu2_ram_q                 ),
        .cpu3_addr  ( sdr_cpu3_addr              ),
        .cpu3_q     ( cpu3_ram_q                 ),
        .cpu4_addr  ( 16'd0                      ),
        .cpu4_q     (                            ),
        .port2_req  ( sdr_p2_req                 ),
        .port2_ack  ( sdr_p2_ack                 ),
        .port2_we   ( 1'b1                       ),
        .port2_a    ( rom_wr_addr[23:1]          ),
        .port2_ds   ( rom_wr_be                  ),
        .port2_d    ( {rom_wr_data, rom_wr_data} ),
        .port2_q    (                            ),
        .bg_addr    ( 17'd0                      ),
        .bg_q       (                            ),
        .fg_addr    ( 17'd0                      ),
        .fg_q       (                            ),
        .sp_addr    ( {1'b0, spr_sdram_byte[17:2]} ),
        .sp_q       ( sdram_sp_q                 )
    );

    mist_video #(
        .COLOR_DEPTH   ( 6  ),
        .SD_HCNT_WIDTH ( 12 )
    ) mist_video_inst (
        .clk_sys             ( CLK_40M      ),
        .SPI_SCK             ( SPI_SCK      ),
        .SPI_SS3             ( SPI_SS3      ),
        .SPI_DI              ( SPI_DI       ),
        .R                   ( Vid_r[7:2]   ),
        .G                   ( Vid_g[7:2]   ),
        .B                   ( Vid_b[7:2]   ),
        .HSync               ( HSync        ),
        .VSync               ( VSync        ),
        .HBlank              ( HBlank       ),
        .VBlank              ( VBlank       ),
        .VGA_R               ( VGA_R        ),
        .VGA_G               ( VGA_G        ),
        .VGA_B               ( VGA_B        ),
        .VGA_VS              ( VGA_VS       ),
        .VGA_HS              ( VGA_HS       ),
        .ce_divider          ( 2            ),
        .rotate              ( rotate       ),
        .scandoubler_disable ( scandoublerD ),
        .ypbpr               ( ypbpr        ),
        .no_csync            ( no_csync     )
    );

    dac #(
        .C_bits ( 16 )
    ) dacl (
        .clk_i   ( CLK_40M ),
        .res_n_i ( 1'b1    ),
        .dac_i   ( audio_l ),
        .dac_o   ( AUDIO_L )
    );

    dac #(
        .C_bits ( 16 )
    ) dacr (
        .clk_i   ( CLK_40M ),
        .res_n_i ( 1'b1    ),
        .dac_i   ( audio_r ),
        .dac_o   ( AUDIO_R )
    );

    wire m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

    arcade_inputs inputs_inst (
        .clk         ( CLK_40M      ),
        .key_strobe  ( key_strobe   ),
        .key_pressed ( key_pressed  ),
        .key_code    ( key_code     ),
        .joystick_0  ( joystick_0   ),
        .joystick_1  ( joystick_1   ),
        .joyswap     ( 1'b0         ),
        .oneplayer   ( 1'b1         ),
        .controls    ( {m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player} ),
        .player1     ( {m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right} ),
        .player2     ( {m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2} )
    );

endmodule

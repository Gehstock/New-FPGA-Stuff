module Ssrj_Mist (
    output logic        LED,
    output logic [5:0]  VGA_R,
    output logic [5:0]  VGA_G,
    output logic [5:0]  VGA_B,
    output logic        VGA_HS,
    output logic        VGA_VS,
    output logic        AUDIO_L,
    output logic        AUDIO_R,
    input  logic        SPI_SCK,
    output logic        SPI_DO,
    input  logic        SPI_DI,
    input  logic        SPI_SS2,
    input  logic        SPI_SS3,
    input  logic        CONF_DATA0,
    input  logic        CLOCK_27,
    output [12:0]       SDRAM_A,
    inout  [15:0]       SDRAM_DQ,
    output              SDRAM_DQML,
    output              SDRAM_DQMH,
    output              SDRAM_nWE,
    output              SDRAM_nCAS,
    output              SDRAM_nRAS,
    output              SDRAM_nCS,
    output [1:0]        SDRAM_BA,
    output              SDRAM_CLK,
    output              SDRAM_CKE
);

    `include "rtl\build_id.sv"
    localparam CONF_STR = {
        "ssrj;;",
        "O67,Difficulty,Easy,Normal,Difficult,Very Difficult;",
        "O8,Free Play,Off,On;",
        "O9,No Hit,Off,On;",
        "OA,Freeze,Off,On;",
        "T0,Reset;",
        "V,v1.00.", `BUILD_DATE
    };

    logic [63:0] status;
    logic [1:0]  buttons;
    logic [1:0]  switches;
    logic [1:0]  diff;
    logic        freeplay, nohit, freeze;

    assign diff     = status[7:6];
    assign freeplay = status[8];
    assign nohit    = status[9];
    assign freeze   = status[10];

    assign LED       = ~ioctl_downl;
    assign AUDIO_R   = AUDIO_L;
    assign SDRAM_CLK = ~clk_96;
    assign SDRAM_CKE = 1'b1;

    logic clk_96, clk_48, pll_locked;

    pll pll (
        .inclk0 ( CLOCK_27   ),
        .locked ( pll_locked ),
        .areset ( 1'b0       ),
        .c0     ( clk_96     ),
        .c1     ( clk_48     )
    );

    logic        key_pressed;
    logic [7:0]  key_code;
    logic        key_strobe;
    logic [3:0]  r, g, b;
    logic        hs, vs, vb, hb;
    logic [9:0]  audio;
    logic        scandoublerD;
    logic        ypbpr;
    logic        no_csync;

    logic m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    logic m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    logic m_up3, m_down3, m_left3, m_right3, m_fire3A, m_fire3B, m_fire3C, m_fire3D, m_fire3E, m_fire3F;
    logic m_up4, m_down4, m_left4, m_right4, m_fire4A, m_fire4B, m_fire4C, m_fire4D, m_fire4E, m_fire4F;
    logic m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;
    logic [31:0] joystick_0, joystick_1, joystick_2, joystick_3;
    wire  [6:0]  core_mod;
    wire  [1:0]  rotate = 2'b11;

    wire        ioctl_downl;
    wire  [7:0] ioctl_index;
    wire        ioctl_wr;
    wire [24:0] ioctl_addr;
    wire  [7:0] ioctl_dout;

    data_io data_io (
        .clk_sys        ( clk_96      ),
        .SPI_SCK        ( SPI_SCK     ),
        .SPI_SS2        ( SPI_SS2     ),
        .SPI_DI         ( SPI_DI      ),
        .SPI_DO         ( SPI_DO      ),
        .ioctl_download ( ioctl_downl ),
        .ioctl_index    ( ioctl_index ),
        .ioctl_wr       ( ioctl_wr    ),
        .ioctl_addr     ( ioctl_addr  ),
        .ioctl_dout     ( ioctl_dout  )
    );

    wire dl_cpu = ioctl_downl && (ioctl_index == 8'd0) && (ioctl_addr < 25'h08000);
    wire dl_gfx = ioctl_downl && (ioctl_index == 8'd0) && (ioctl_addr >= 25'h08000) && (ioctl_addr < 25'h0E000);

    wire [24:0] gfx_off     = ioctl_addr - 25'h08000;
    wire [1:0]  gfx_plane   = (gfx_off < 25'h2000) ? 2'd0 : (gfx_off < 25'h4000) ? 2'd2 : 2'd1;
    wire [12:0] gfx_row_off = gfx_off[12:0];
    wire [14:0] gfx_sd_byte = {gfx_row_off, gfx_plane};

    wire [14:0] main_rom_addr;
    wire        main_rom_cs;
    wire [15:0] main_rom_do16;

    wire        bg_req, sp_req;
    wire [12:0] bg_addr;
    wire [12:0] sp_addr;
    wire [31:0] bg_q, sp_q;

    logic port1_req = 1'b0, port2_req = 1'b0;
    wire  port1_ack, port2_ack, sd_bg_ack, sd_sp_ack;
    logic ioctl_wr_d;

    logic        p1_pend = 1'b0, p2_pend = 1'b0;
    logic [23:1] p1_a, p2_a;
    logic [1:0]  p1_ds, p2_ds;
    logic [15:0] p1_d, p2_d;

    logic bg_req_d = 1'b0, bg_toggle = 1'b0;
    logic sp_req_d = 1'b0, sp_toggle = 1'b0;
    logic [1:0] bg_ack_sync = 2'b00;
    logic [1:0] sp_ack_sync = 2'b00;

    always_ff @(posedge clk_48) begin
        bg_req_d <= bg_req;
        if (!bg_req_d && bg_req) bg_toggle <= ~bg_toggle;
        bg_ack_sync <= {bg_ack_sync[0], sd_bg_ack};

        sp_req_d <= sp_req;
        if (!sp_req_d && sp_req) sp_toggle <= ~sp_toggle;
        sp_ack_sync <= {sp_ack_sync[0], sd_sp_ack};
    end

    wire bg_rdy = bg_req && bg_req_d && (bg_ack_sync[1] == bg_toggle) && (bg_ack_sync[0] == bg_toggle);
    wire sp_rdy = sp_req && sp_req_d && (sp_ack_sync[1] == sp_toggle) && (sp_ack_sync[0] == sp_toggle);

    always_ff @(posedge clk_96) begin
        ioctl_wr_d <= ioctl_wr;

        if (dl_cpu && ~ioctl_wr_d && ioctl_wr) begin
            p1_a    <= {9'd0, ioctl_addr[14:1]};
            p1_ds   <= {ioctl_addr[0], ~ioctl_addr[0]};
            p1_d    <= {ioctl_dout, ioctl_dout};
            p1_pend <= 1'b1;
        end else if (p1_pend && (port1_req == port1_ack)) begin
            port1_req <= ~port1_req;
            p1_pend   <= 1'b0;
        end

        if (dl_gfx && ~ioctl_wr_d && ioctl_wr) begin
            p2_a    <= {9'd0, gfx_sd_byte[14:1]};
            p2_ds   <= {gfx_sd_byte[0], ~gfx_sd_byte[0]};
            p2_d    <= {ioctl_dout, ioctl_dout};
            p2_pend <= 1'b1;
        end else if (p2_pend && (port2_req == port2_ack)) begin
            port2_req <= ~port2_req;
            p2_pend   <= 1'b0;
        end
    end

    logic [16:1] lat_cpu1_a = 16'hffff;
    logic [4:0]  wait_cnt   = 5'd0;

    wire [16:1] next_cpu1_a = ioctl_downl ? 16'hffff : (main_rom_cs ? {2'b00, main_rom_addr[14:1]} : lat_cpu1_a);

    always_ff @(posedge clk_96) begin
        if (reset) begin
            lat_cpu1_a <= 16'hffff;
            wait_cnt   <= 5'd0;
        end else begin
            if (next_cpu1_a != lat_cpu1_a) begin
                lat_cpu1_a <= next_cpu1_a;
                wait_cnt   <= 5'd24;
            end else if (wait_cnt != 5'd0) begin
                wait_cnt   <= wait_cnt - 5'd1;
            end
        end
    end

    wire cpu_wait_n = (wait_cnt == 5'd0);

    sdramX7 #(96) sdram (
        .*,
        .init_n    ( pll_locked       ),
        .clk       ( clk_96           ),
        .port1_req ( port1_req        ),
        .port1_ack ( port1_ack        ),
        .port1_we  ( 1'b1             ),
        .port1_a   ( p1_a             ),
        .port1_ds  ( p1_ds            ),
        .port1_d   ( p1_d             ),
        .port1_q   (                  ),
        .cpu1_addr ( lat_cpu1_a       ),
        .cpu1_q    ( main_rom_do16    ),
        .cpu2_addr ( 16'hffff         ),
        .cpu2_q    (                  ),
        .cpu3_addr ( 16'hffff         ),
        .cpu3_q    (                  ),
        .cpu4_addr ( 16'hffff         ),
        .cpu4_q    (                  ),
        .port2_req ( port2_req        ),
        .port2_ack ( port2_ack        ),
        .port2_we  ( 1'b1             ),
        .port2_a   ( p2_a             ),
        .port2_ds  ( p2_ds            ),
        .port2_d   ( p2_d             ),
        .port2_q   (                  ),
        .bg_req    ( bg_toggle        ),
        .bg_ack    ( sd_bg_ack        ),
        .bg_addr   ( {4'd0, bg_addr}  ),
        .bg_q      ( bg_q             ),
        .fg_req    ( 1'b0             ),
        .fg_ack    (                  ),
        .fg_addr   ( 17'h1ffff        ),
        .fg_q      (                  ),
        .sp_req    ( sp_toggle        ),
        .sp_ack    ( sd_sp_ack        ),
        .sp_addr   ( {4'd0, sp_addr}  ),
        .sp_q      ( sp_q             )
    );

    logic reset = 1'b1;
    logic rom_loaded = 1'b0;
    always_ff @(posedge clk_96) begin
        logic ioctl_downlD;
        ioctl_downlD <= ioctl_downl;
        if (ioctl_downlD & ~ioctl_downl) rom_loaded <= 1'b1;
        reset <= status[0] | buttons[1] | ~rom_loaded;
    end

    logic [19:0] wheel_div = 20'd0;
    logic [7:0]  wheel_pos = 8'd0;

    always_ff @(posedge clk_48) begin
        if (reset) begin
            wheel_div <= 20'd0;
            wheel_pos <= 8'd0;
        end else begin
            wheel_div <= (wheel_div == 20'd799999) ? 20'd0 : wheel_div + 20'd1;
            if (wheel_div == 20'd0) begin
                if (m_left)       wheel_pos <= wheel_pos + 8'd4;
                else if (m_right) wheel_pos <= wheel_pos - 8'd4;
            end
        end
    end

    localparam [1:0] CTRL_TYPE = 2'd2; // Fest auf Type 3 gesetzt

    wire [2:0] pedal_val  = m_fireA ? 3'd7 : m_up ? 3'd5 : m_down ? 3'd2 : 3'd0;
    wire [1:0] diff_dip   = (diff == 2'd0) ? 2'b11 : (diff == 2'd1) ? 2'b10 : (diff == 2'd2) ? 2'b01 : 2'b00;
    wire [3:0] start_btns = {~m_fireD, ~m_fireC, ~m_two_players, ~m_one_player};

    wire [7:0] in0_din  = {pedal_val, 1'b0, ~m_tilt, m_coin2, 1'b0, m_coin1};
    wire [7:0] in2_din  = {~nohit, ~freeplay, diff_dip, start_btns};
    wire [7:0] dsw3_din = {2'b01, CTRL_TYPE, ~freeze, 3'b000};

    Ssrj_Top Ssrj_Top (
        .clk           ( clk_48        ),
        .rst_n         ( ~reset        ),
        .in0_din       ( in0_din       ),
        .wheel_pos     ( wheel_pos     ),
        .in2_din       ( in2_din       ),
        .dsw3_din      ( dsw3_din      ),
        .cpu_wait_n    ( cpu_wait_n    ),
        .main_rom_addr ( main_rom_addr ),
        .main_rom_cs   ( main_rom_cs   ),
        .main_rom_do   ( main_rom_addr[0] ? main_rom_do16[15:8] : main_rom_do16[7:0] ),
        .bg_req        ( bg_req        ),
        .bg_addr       ( bg_addr       ),
        .bg_q          ( bg_q          ),
        .bg_rdy        ( bg_rdy        ),
        .sp_req        ( sp_req        ),
        .sp_addr       ( sp_addr       ),
        .sp_q          ( sp_q          ),
        .sp_rdy        ( sp_rdy        ),
        .Video_R       ( r             ),
        .Video_G       ( g             ),
        .Video_B       ( b             ),
        .Video_HS      ( hs            ),
        .Video_VS      ( vs            ),
        .Video_HB      ( hb            ),
        .Video_VB      ( vb            ),
        .audio         ( audio         )
    );

    mist_video #(
        .COLOR_DEPTH(4),
        .SD_HCNT_WIDTH(12)
    ) mist_video (
        .clk_sys             ( clk_96       ),
        .SPI_SCK             ( SPI_SCK      ),
        .SPI_SS3             ( SPI_SS3      ),
        .SPI_DI              ( SPI_DI       ),
        .R                   ( r            ),
        .G                   ( g            ),
        .B                   ( b            ),
        .HSync               ( hs           ),
        .VSync               ( vs           ),
        .HBlank              ( hb           ),
        .VBlank              ( vb           ),
        .VGA_R               ( VGA_R        ),
        .VGA_G               ( VGA_G        ),
        .VGA_B               ( VGA_B        ),
        .VGA_VS              ( VGA_VS       ),
        .VGA_HS              ( VGA_HS       ),
        .rotate              ( rotate       ),
        .ce_divider          ( 1'b0         ),
        .blend               ( 1'b0         ),
        .scandoubler_disable ( scandoublerD ),
        .scanlines           ( 2'b00        ),
        .no_csync            ( 1'b1         ),
        .ypbpr               ( ypbpr        )
    );

    user_io #(
        .STRLEN(($size(CONF_STR)>>3))
    ) user_io (
        .clk_sys             ( clk_96       ),
        .conf_str            ( CONF_STR     ),
        .SPI_CLK             ( SPI_SCK      ),
        .SPI_SS_IO           ( CONF_DATA0   ),
        .SPI_MISO            ( SPI_DO       ),
        .SPI_MOSI            ( SPI_DI       ),
        .buttons             ( buttons      ),
        .switches            ( switches     ),
        .scandoubler_disable ( scandoublerD ),
        .ypbpr               ( ypbpr        ),
        .no_csync            ( no_csync     ),
        .key_strobe          ( key_strobe   ),
        .key_pressed         ( key_pressed  ),
        .key_code            ( key_code     ),
        .joystick_0          ( joystick_0   ),
        .joystick_1          ( joystick_1   ),
        .joystick_2          ( joystick_2   ),
        .joystick_3          ( joystick_3   ),
        .status              ( status       ),
        .core_mod            ( core_mod     )
    );

    dac #(
        .C_bits(10)
    ) dac (
        .clk_i               ( clk_96       ),
        .res_n_i             ( 1'b1         ),
        .dac_i               ( audio        ),
        .dac_o               ( AUDIO_L      )
    );

    arcade_inputs inputs (
        .clk                ( clk_96          ),
        .key_strobe         ( key_strobe      ),
        .key_pressed        ( key_pressed     ),
        .key_code           ( key_code        ),
        .joystick_0         ( joystick_0      ),
        .joystick_1         ( joystick_1      ),
        .joystick_2         ( joystick_2      ),
        .joystick_3         ( joystick_3      ),
        .joyswap            ( 1'b0            ),
        .oneplayer          ( 1'b0            ),
        .controls           ( {m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player} ),
        .player1            ( {m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right} ),
        .player2            ( {m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2} ),
        .player3            ( {m_fire3F, m_fire3E, m_fire3D, m_fire3C, m_fire3B, m_fire3A, m_up3, m_down3, m_left3, m_right3} ),
        .player4            ( {m_fire4F, m_fire4E, m_fire4D, m_fire4C, m_fire4B, m_fire4A, m_up4, m_down4, m_left4, m_right4} )
    );

endmodule

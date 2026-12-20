module Wiz_Mist (
    input         CLOCK_27,
    output        LED,
    input         SPI_SCK,
    output        SPI_DO,
    input         SPI_DI,
    input         SPI_SS2,
    input         SPI_SS3,
    input         CONF_DATA0,
    output [5:0]  VGA_R,
    output [5:0]  VGA_G,
    output [5:0]  VGA_B,
    output        VGA_HS,
    output        VGA_VS,
    output        AUDIO_L,
    output        AUDIO_R,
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

    logic clk_sys, clk_sdram, locked;
    assign SDRAM_CLK = ~clk_sdram;
    assign SDRAM_CKE = 1'b1;

    pll pll_inst (
        .inclk0(CLOCK_27),
        .locked(locked),
        .c0(clk_sdram),
        .c1(clk_sys)
    );

`include "rtl/build_id.sv"

    localparam CONF_STR = {
        "Wiz;;",
        "O12,Lives,3,4,5,2;",
        "O3,Cabinet,Upright,Cocktail;",
        "O45,Difficulty,Normal,Easy,Hard,Hardest;",
        "O6,Bonus Life,Normal,Alt;",
        "O78,Scandoubler Fx,None,CRT 25%,CRT 50%,CRT 75%;",
        "T0,Reset;",
        "V,v1.00.", `BUILD_DATE
    };

    logic [31:0] status;
    logic [1:0]  buttons;
    logic [1:0]  switches;
    logic [31:0] joystick_0, joystick_1;
    logic        scandoublerD, ypbpr, no_csync;
    logic [6:0]  user_core_mod;
    logic        key_strobe;
    logic        key_pressed;
    logic [7:0]  key_code;

    logic        ioctl_downl;
    logic [7:0]  ioctl_index;
    logic        ioctl_wr;
    logic [24:0] ioctl_addr;
    logic [7:0]  ioctl_dout;

    logic [6:0]  core_mod;

    user_io #(.STRLEN(($size(CONF_STR)>>3))) user_io (
        .clk_sys            (clk_sys),
        .conf_str           (CONF_STR),
        .SPI_CLK            (SPI_SCK),
        .SPI_SS_IO          (CONF_DATA0),
        .SPI_MISO           (SPI_DO),
        .SPI_MOSI           (SPI_DI),
        .buttons            (buttons),
        .switches           (switches),
        .scandoubler_disable(scandoublerD),
        .ypbpr              (ypbpr),
		  .core_mod				 (core_mod),
        .no_csync           (no_csync),
        .key_strobe         (key_strobe),
        .key_pressed        (key_pressed),
        .key_code           (key_code),
        .joystick_0         (joystick_0),
        .joystick_1         (joystick_1),
        .status             (status)
    );

    data_io data_io (
        .clk_sys       (clk_sys),
        .SPI_SCK       (SPI_SCK),
        .SPI_SS2       (SPI_SS2),
        .SPI_DI        (SPI_DI),
        .SPI_DO        (SPI_DO),
        .ioctl_download(ioctl_downl),
        .ioctl_index   (ioctl_index),
        .ioctl_wr      (ioctl_wr),
        .ioctl_addr    (ioctl_addr),
        .ioctl_dout    (ioctl_dout)
    );

    logic        dl_toggle;
    logic [24:0] dl_addr;
    logic [7:0]  dl_dout;

    always_ff @(posedge clk_sys) begin
        if (ioctl_wr && (ioctl_index == 8'd0)) begin
            dl_addr   <= ioctl_addr;
            dl_dout   <= ioctl_dout;
            dl_toggle <= ~dl_toggle;
        end
    end

    logic [2:0]  dl_sync;
    wire         dl_strobe = dl_sync[2] ^ dl_sync[1];

    logic        port1_req, port2_req;
    logic [23:1] port1_a, port2_a;
    logic [1:0]  port1_ds, port2_ds;
    logic [15:0] port1_d, port2_d;

    wire [24:0] gfx_dl_addr = dl_addr - 25'h0E000;

    always_ff @(posedge clk_sdram) begin
        dl_sync <= {dl_sync[1:0], dl_toggle};
        if (dl_strobe) begin
            if (dl_addr < 25'h0E000) begin
                port1_a   <= {8'd0, dl_addr[15:1]};
                port1_ds  <= dl_addr[0] ? 2'b10 : 2'b01;
                port1_d   <= {dl_dout, dl_dout};
                port1_req <= ~port1_req;
            end else if (dl_addr >= 25'h0E000 && dl_addr < 25'h26000) begin
                port2_a   <= {6'd0, gfx_dl_addr[17:1]};
                port2_ds  <= dl_addr[0] ? 2'b10 : 2'b01;
                port2_d   <= {dl_dout, dl_dout};
                port2_req <= ~port2_req;
            end
        end
    end
    logic [15:0] mrom_addr;
    logic [15:0] mrom_do;
    logic [12:0] srom_addr;
    logic [15:0] srom_do;

    logic [14:2] gfx1_addr;
    logic [31:0] gfx1_q;
    logic [15:2] gfx2_addr;
    logic [31:0] gfx2_q;
    logic [16:2] sp_addr;
    logic [31:0] sp_q;

    logic [18:2] sdram_bg_d0, sdram_bg_d1, sdram_bg_addr;
    logic [18:2] sdram_fg_d0, sdram_fg_d1, sdram_fg_addr;
    logic [18:2] sdram_sp_d0, sdram_sp_d1, sdram_sp_addr;

    wire [18:2] sdram_bg_raw = {4'd0, gfx1_addr};
    wire [18:2] sdram_fg_raw = 17'h02000 + {3'd0, gfx2_addr};
    wire [18:2] sdram_sp_raw = sp_addr[16] ? (17'h02000 + {3'd0, sp_addr[15:2]}) : {4'd0, sp_addr[14:2]};


    always_ff @(posedge clk_sdram) begin
        sdram_bg_d0 <= sdram_bg_raw;
        sdram_bg_d1 <= sdram_bg_d0;
        if (sdram_bg_d0 == sdram_bg_d1) sdram_bg_addr <= sdram_bg_d1;

        sdram_fg_d0 <= sdram_fg_raw;
        sdram_fg_d1 <= sdram_fg_d0;
        if (sdram_fg_d0 == sdram_fg_d1) sdram_fg_addr <= sdram_fg_d1;

        sdram_sp_d0 <= sdram_sp_raw;
        sdram_sp_d1 <= sdram_sp_d0;
        if (sdram_sp_d0 == sdram_sp_d1) sdram_sp_addr <= sdram_sp_d1;
    end

    sdramX7 #(
        .MHZ(110)
    ) sdram (
        .SDRAM_DQ   (SDRAM_DQ),
        .SDRAM_A    (SDRAM_A),
        .SDRAM_DQML (SDRAM_DQML),
        .SDRAM_DQMH (SDRAM_DQMH),
        .SDRAM_BA   (SDRAM_BA),
        .SDRAM_nCS  (SDRAM_nCS),
        .SDRAM_nWE  (SDRAM_nWE),
        .SDRAM_nRAS (SDRAM_nRAS),
        .SDRAM_nCAS (SDRAM_nCAS),
        .init_n     (locked),
        .clk        (clk_sdram),

        .port1_req  (port1_req),
        .port1_ack  (),
        .port1_we   (1'b1),
        .port1_a    (port1_a),
        .port1_ds   (port1_ds),
        .port1_d    (port1_d),
        .port1_q    (),

        .cpu1_addr  (ioctl_downl ? 16'hFFFF : {1'b0, mrom_addr[15:1]}),
        .cpu1_q     (mrom_do),
        .cpu2_addr  (ioctl_downl ? 16'hFFFF : (16'h6000 + {4'd0, srom_addr[12:1]})),
        .cpu2_q     (srom_do),
        .cpu3_addr  (16'hFFFF),
        .cpu3_q     (),
        .cpu4_addr  (16'hFFFF),
        .cpu4_q     (),

        .port2_req  (port2_req),
        .port2_ack  (),
        .port2_we   (1'b1),
        .port2_a    (port2_a),
        .port2_ds   (port2_ds),
        .port2_d    (port2_d),
        .port2_q    (),

        .bg_addr    (ioctl_downl ? 17'h1FFFF : sdram_bg_addr),
        .bg_q       (gfx1_q),
        .fg_addr    (ioctl_downl ? 17'h1FFFF : sdram_fg_addr),
        .fg_q       (gfx2_q),
        .sp_addr    (ioctl_downl ? 17'h1FFFF : sdram_sp_addr),
        .sp_q       (sp_q)
    );

    logic m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    logic m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    logic m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

    arcade_inputs inputs (
        .clk         (clk_sys),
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

    logic [7:0] in0_din, in1_din, dsw0_din, dsw1_din;
    logic [1:0] lives_stinger, lives_wiz;

    always_comb begin
        case (status[2:1])
            2'd0: begin lives_stinger = 2'b01; lives_wiz = 2'b10; end
            2'd1: begin lives_stinger = 2'b10; lives_wiz = 2'b11; end
            2'd2: begin lives_stinger = 2'b11; lives_wiz = 2'b00; end
            2'd3: begin lives_stinger = 2'b00; lives_wiz = 2'b01; end
        endcase

        case (core_mod[2:0])
            3'd0: begin
                in0_din  = {m_fire2A, m_fireA, m_coin2, m_one_player, m_two_players, m_fireB, m_fire2B, m_coin1};
                in1_din  = {m_down2, m_up2, m_down, m_up, m_right2, m_left2, m_left, m_right};
                dsw0_din = {status[6], 2'b11, lives_stinger, 3'b111};
                dsw1_din = {~status[3], status[4], 6'b101110};
            end
            3'd1: begin
                in0_din  = {m_fire2A, m_fireA, m_coin2, m_one_player, m_two_players, m_fireB, m_fire2B, m_coin1};
                in1_din  = {m_up2, m_left2, m_down, m_up, m_down2, m_right2, m_left, m_right};
                dsw0_din = {2'b00, status[6], 1'b0, lives_stinger, status[4], ~status[3]};
                dsw1_din = 8'h00;
            end
            3'd2, 3'd3: begin
                in0_din  = {m_fire2A, m_fireA, m_coin2, m_one_player, m_two_players, m_fireB, m_fire2B, m_coin1};
                in1_din  = {1'b0, m_left2, 1'b0, (m_fireC | m_fire2C), 1'b0, m_right2, m_left, m_right};
                dsw0_din = 8'h20;
                dsw1_din = {1'b0, status[6], 1'b0, lives_stinger, 1'b1, 1'b0, status[4]};
            end
            default: begin
                in0_din  = {m_fire2B, m_fireB, m_coin2, m_one_player, m_two_players, m_fireA, m_fire2A, m_coin1};
                in1_din  = {m_down2, m_up2, m_left2, m_right2, m_down, m_up, m_left, m_right};
                dsw0_din = 8'h00;
                dsw1_din = {1'b0, status[6], 1'b0, lives_wiz, status[5:4], status[3]};
            end
        endcase
    end

    logic rom_loaded;
    logic ioctl_downl_d;

    always_ff @(posedge clk_sys or negedge locked) begin
        if (!locked) begin
            ioctl_downl_d <= 1'b0;
            rom_loaded    <= 1'b0;
        end else begin
            ioctl_downl_d <= ioctl_downl;
            if (ioctl_downl_d && !ioctl_downl)
                rom_loaded <= 1'b1;
        end
    end

    wire rst_n = locked && rom_loaded && !status[0] && !buttons[1] && !ioctl_downl && !m_tilt;

    logic        video_vb, video_hb, video_vs, video_hs;
    logic [5:0]  video_r, video_g, video_b;
    logic signed [15:0] audio_out;

    Wiz_Top wiz_top_inst (
        .clk_sys      (clk_sys),
        .rst_n        (rst_n),
        .core_mod     (core_mod[2:0]),
        .ioctl_clk    (clk_sys),
        .ioctl_wr     (ioctl_wr && (ioctl_index == 8'd0)),
        .ioctl_addr   (ioctl_addr),
        .ioctl_dout   (ioctl_dout),
        .mrom_addr    (mrom_addr),
        .mrom_q       (mrom_addr[0] ? mrom_do[15:8] : mrom_do[7:0]),
        .srom_addr    (srom_addr),
        .srom_q       (srom_addr[0] ? srom_do[15:8] : srom_do[7:0]),
        .gfx1_addr    (gfx1_addr),
        .gfx1_q       (gfx1_q),
        .gfx2_addr    (gfx2_addr),
        .gfx2_q       (gfx2_q),
        .sp_addr      (sp_addr),
        .sp_q         (sp_q),
        .in0_din      (in0_din),
        .in1_din      (in1_din),
        .dsw0_din     (dsw0_din),
        .dsw1_din     (dsw1_din),
        .video_vb     (video_vb),
        .video_hb     (video_hb),
        .video_vs     (video_vs),
        .video_hs     (video_hs),
        .video_r      (video_r),
        .video_g      (video_g),
        .video_b      (video_b),
        .audio_out    (audio_out)
    );

    logic [1:0] rot_mode;
    always_comb begin
        case (core_mod[2:0])
            3'd0:    	rot_mode = 2'b11;//stinger
				3'd1, 3'd3: rot_mode = 2'b00;//kungfu, scion
            3'd4:    	rot_mode = 2'b01;//wiz
            default: 	rot_mode = 2'b00;
        endcase
    end

    mist_video #(
        .COLOR_DEPTH(6),
        .SD_HCNT_WIDTH(12)
    ) mist_video (
        .clk_sys             (clk_sys),
        .SPI_SCK             (SPI_SCK),
        .SPI_SS3             (SPI_SS3),
        .SPI_DI              (SPI_DI),
        .R                   (video_r),
        .G                   (video_g),
        .B                   (video_b),
        .HSync               (video_hs),
        .VSync               (video_vs),
        .HBlank              (video_hb),
        .VBlank              (video_vb),
        .VGA_R               (VGA_R),
        .VGA_G               (VGA_G),
        .VGA_B               (VGA_B),
        .VGA_HS              (VGA_HS),
        .VGA_VS              (VGA_VS),
        .rotate              (rot_mode),
        .ce_divider          (4),
        .scandoubler_disable (scandoublerD),
        .no_csync            (no_csync),
        .ypbpr               (ypbpr),
        .scanlines           (status[8:7])
    );

    wire dac_o;
    assign AUDIO_L = dac_o;
    assign AUDIO_R = dac_o;

    dac #(
        .C_bits(16)
    ) dac (
        .clk_i   (clk_sys),
        .res_n_i (rst_n),
        .dac_i   ({~audio_out[15], audio_out[14:0]}),
        .dac_o   (dac_o)
    );

    assign LED = ~ioctl_downl;

endmodule

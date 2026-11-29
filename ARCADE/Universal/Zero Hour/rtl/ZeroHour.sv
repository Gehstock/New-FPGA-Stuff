module ZeroHour (
    output logic        LED,
    output logic  [5:0] VGA_R,
    output logic  [5:0] VGA_G,
    output logic  [5:0] VGA_B,
    output logic        VGA_HS,
    output logic        VGA_VS,
    output logic        AUDIO_L,
    output logic        AUDIO_R,
    input  logic        SPI_SCK,
    output logic        SPI_DO,
    input  logic        SPI_DI,
    input  logic        SPI_SS2,
    input  logic        SPI_SS3,
    input  logic        SPI_SS4,
    input  logic        CONF_DATA0,
    input  logic        CLOCK_27,
    output logic [12:0] SDRAM_A,
    inout  wire  [15:0] SDRAM_DQ,
    output logic        SDRAM_DQML,
    output logic        SDRAM_DQMH,
    output logic        SDRAM_nWE,
    output logic        SDRAM_nCAS,
    output logic        SDRAM_nRAS,
    output logic        SDRAM_nCS,
    output logic  [1:0] SDRAM_BA,
    output logic        SDRAM_CLK,
    output logic        SDRAM_CKE
);

`include "rtl\build_id.v"

localparam CONF_STR = {
    "zerohour;rom;",
    "O1,Blending,Off,On;",
    "O34,Scanlines,Off,25%,50%,75%;",
    "DIP;",
    "T0,Reset;",
    "V,v1.00.",`BUILD_DATE
};

logic clk_80, clk_20, pll_locked;

pll pll (
    .inclk0 (CLOCK_27),
    .c0     (clk_80),
    .c1     (clk_20),
    .locked (pll_locked)
);

assign LED       = ~ioctl_downl;
assign SDRAM_CLK = ~clk_80;
assign SDRAM_CKE = 1'b1;
assign AUDIO_R   = AUDIO_L;

logic [63:0] status;
logic  [1:0] buttons;
logic  [1:0] switches;
logic [31:0] joystick_0, joystick_1;
logic        scandoublerD;
logic        ypbpr;
logic        no_csync;
logic        key_pressed;
logic  [7:0] key_code;
logic        key_strobe;

logic m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
logic m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
logic m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

logic        ioctl_downl;
logic  [7:0] ioctl_index;
logic        ioctl_wr;
logic [24:0] ioctl_addr;
logic  [7:0] ioctl_dout;

data_io #(.ROM_DIRECT_UPLOAD(1'b0)) data_io (
    .clk_sys        (clk_80),
    .SPI_SCK        (SPI_SCK),
    .SPI_SS2        (SPI_SS2),
    .SPI_SS4        (SPI_SS4),
    .SPI_DI         (SPI_DI),
    .SPI_DO         (SPI_DO),
    .ioctl_download (ioctl_downl),
    .ioctl_index    (ioctl_index),
    .ioctl_wr       (ioctl_wr),
    .ioctl_addr     (ioctl_addr),
    .ioctl_dout     (ioctl_dout)
);

reg [7:0] dip_sw[8] = '{8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00};
always @(posedge clk_80) begin
    if (ioctl_wr && (ioctl_index == 8'd254) && !ioctl_addr[24:3])
        dip_sw[ioctl_addr[2:0]] <= ioctl_dout;
end
wire [7:0] sw1 = dip_sw[0];
wire [7:0] sw2 = dip_sw[1];

logic port1_req = 1'b0;
logic port2_req = 1'b0;
always @(posedge clk_80) begin
    reg ioctl_wr_last = 0;

    ioctl_wr_last <= ioctl_wr;
    if (ioctl_downl && ioctl_index == 0) begin
        if (~ioctl_wr_last && ioctl_wr) begin
            port1_req <= ~port1_req;
            port2_req <= ~port2_req;
        end
    end
end

wire [7:0] p1 = ~{1'b0, m_two_players, m_one_player, m_fireA, m_up, m_right, m_down, m_left};
wire [7:0] p2 = ~{3'b000, m_fire2A, m_up2, m_right2, m_down2, m_left2};

logic reset = 1'b1;
logic rom_loaded = 1'b0;
logic ioctl_downlD;
always_ff @(posedge clk_80) begin
    ioctl_downlD <= ioctl_downl;
    if (ioctl_downlD && ~ioctl_downl) rom_loaded <= 1'b1;
    reset <= status[0] | buttons[1] | ~rom_loaded;
end

logic [16:1] cpu1_addr;
logic [15:0] cpu1_q;
logic [16:1] cpu2_addr;
logic [15:0] cpu2_q;
logic [16:2] sp_addr;
logic [31:0] sp_q;

sdram #(
    .MHZ(80)
) u_sdram (
    .SDRAM_DQ   (SDRAM_DQ),
    .SDRAM_A    (SDRAM_A),
    .SDRAM_DQML (SDRAM_DQML),
    .SDRAM_DQMH (SDRAM_DQMH),
    .SDRAM_BA   (SDRAM_BA),
    .SDRAM_nCS  (SDRAM_nCS),
    .SDRAM_nWE  (SDRAM_nWE),
    .SDRAM_nRAS (SDRAM_nRAS),
    .SDRAM_nCAS (SDRAM_nCAS),
    .init_n     (pll_locked),
    .clk        (clk_80),
    .port1_req  (port1_req),
    .port1_ack  (),
    .port1_we   (ioctl_downl && (ioctl_addr < 25'h38000)),
    .port1_a    (ioctl_addr[23:1]),
    .port1_ds   ({ioctl_addr[0], ~ioctl_addr[0]}),
    .port1_d    ({ioctl_dout, ioctl_dout}),
    .port1_q    (),
    .cpu1_addr  (ioctl_downl ? 16'hFFFF : cpu1_addr),
    .cpu1_q     (cpu1_q),
    .cpu2_addr  (ioctl_downl ? 16'hFFFF : cpu2_addr),
    .cpu2_q     (cpu2_q),
    .cpu3_addr  (16'hFFFF),
    .cpu3_q     (),
    .port2_req  (port2_req),
    .port2_ack  (),
    .port2_we   (ioctl_downl && (ioctl_addr < 25'h38000)),
    .port2_a    (ioctl_addr[23:1]),
    .port2_ds   ({ioctl_addr[0], ~ioctl_addr[0]}),
    .port2_d    ({ioctl_dout, ioctl_dout}),
    .port2_q    (),
    .sp_addr    (ioctl_downl ? 15'h7FFF : sp_addr),
    .sp_q       (sp_q)
);

logic [7:0] audio;
logic       ce_pix;
logic [4:0] video_r, video_g, video_b;
wire  [6:0] core_mod;
logic       video_hs, video_vs, video_hb, video_vb;

ZeroHour_top u_zerohour (
    .clk_20        (clk_20),
    .rst_n          (~reset),
    .core_mod    (core_mod[0:0]),
    .p1             (p1),
    .p2             (p2),
    .dsw1           (sw1),
    .dsw2           (sw2),
    .coin1          (m_coin1),
    .coin2          (m_coin2),
    .ioctl_download (ioctl_downl),
    .ioctl_index    (ioctl_index),
    .ioctl_wr       (ioctl_wr),
    .ioctl_addr     (ioctl_addr),
    .ioctl_dout     (ioctl_dout),
    .cpu1_addr      (cpu1_addr),
    .cpu1_q         (cpu1_q),
    .cpu2_addr      (cpu2_addr),
    .cpu2_q         (cpu2_q),
    .sp_addr        (sp_addr),
    .sp_q           (sp_q),
    .audio          (audio),
    .ce_pix         (ce_pix),
    .video_r        (video_r),
    .video_g        (video_g),
    .video_b        (video_b),
    .video_hs       (video_hs),
    .video_vs       (video_vs),
    .video_hb       (video_hb),
    .video_vb       (video_vb)
);

user_io #(
    .STRLEN(($size(CONF_STR)>>3))
) user_io (
    .clk_sys             (clk_80),
    .conf_str            (CONF_STR),
    .core_mod            (core_mod),
    .SPI_CLK             (SPI_SCK),
    .SPI_SS_IO           (CONF_DATA0),
    .SPI_MISO            (SPI_DO),
    .SPI_MOSI            (SPI_DI),
    .buttons             (buttons),
    .switches            (switches),
    .scandoubler_disable (scandoublerD),
    .ypbpr               (ypbpr),
    .no_csync            (no_csync),
    .key_strobe          (key_strobe),
    .key_pressed         (key_pressed),
    .key_code            (key_code),
    .joystick_0          (joystick_0),
    .joystick_1          (joystick_1),
    .status              (status)
);

logic clk_40 = 1'b0;
always_ff @(posedge clk_80) clk_40 <= ~clk_40;

mist_video #(
    .COLOR_DEPTH(5),
	 .SD_HCNT_WIDTH(12))
mist_video (
    .clk_sys             (clk_40),
    .SPI_SCK             (SPI_SCK),
    .SPI_SS3             (SPI_SS3),
    .SPI_DI              (SPI_DI),
    .scanlines           (status[4:3]),
    .ce_divider          (3'd3),
    .scandoubler_disable (scandoublerD),
    .no_csync            (no_csync),
    .ypbpr               (ypbpr),
    .rotate              (2'b01),
    .blend               (status[1:1]),
    .R                   (video_r),
    .G                   (video_g),
    .B                   (video_b),
    .HBlank              (video_hb),
    .VBlank              (video_vb),
    .HSync               (video_hs),
    .VSync               (video_vs),
    .VGA_R               (VGA_R),
    .VGA_G               (VGA_G),
    .VGA_B               (VGA_B),
    .VGA_VS              (VGA_VS),
    .VGA_HS              (VGA_HS)
);

dac #(8) dac_l (
    .clk_i   (clk_80),
    .res_n_i (1'b1),
    .dac_i   (audio),
    .dac_o   (AUDIO_L)
);

arcade_inputs inputs (
    .clk         (clk_80),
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

endmodule

module DragRace_MiST (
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

`include "rtl\build_id.v"

localparam CONF_STR = {
    "DragRace;;",
    "O12,Extended Play,6.9s,4.9s,5.9s,Never;",
    "O34,Number of Heats,5,4,3,3;",
    "O56,Coinage,Free Play,1C/1C,1C/2C,2C/1C;",
    "O7,Service Mode,Off,On;",
    "OB,Color Overlay,On,Off;",
    "O89,Scanlines,Off,25%,50%,75%;",
    "OA,Blend,Off,On;",
    "T0,Reset;",
    "V,v1.00.",`BUILD_DATE
};

wire [1:0] ext_play      = status[2:1];
wire [1:0] heats         = status[4:3];
wire [1:0] coinage       = status[6:5];
wire       service       = status[7];
wire [1:0] scanlines     = status[9:8];
wire       blend         = status[10];
wire       color_overlay = ~status[11];

wire clk_24, clk_12;
pll pll (
    .inclk0 (CLOCK_27),
    .areset (1'b0),
    .c0     (clk_24),
    .c1     (clk_12)
);

wire [63:0] status;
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

wire m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

arcade_inputs inputs (
    .clk         (clk_24),
    .key_strobe  (key_strobe),
    .key_pressed (key_pressed),
    .key_code    (key_code),
    .joystick_0  (joystick_0),
    .joystick_1  (joystick_1),
    .oneplayer   (1'b0),
    .controls    ({m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player}),
    .player1     ({m_fireF, m_fireE, m_fireD, m_fireC, m_fireB, m_fireA, m_up, m_down, m_left, m_right}),
    .player2     ({m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2})
);

logic [2:0] gear1, gear2;
logic m_right_d, m_left_d, m_right2_d, m_left2_d;

always_ff @(posedge clk_12) begin
    m_right_d  <= m_right;
    m_left_d  <= m_left;
    m_right2_d <= m_right2;
    m_left2_d <= m_left2;

    if (status[0] || buttons[1]) begin
        gear1 <= 3'd0;
        gear2 <= 3'd0;
    end else begin
        if (m_right && !m_right_d) begin
            if (gear1 < 3'd4) gear1 <= gear1 + 3'd1;
        end else if (m_left && !m_left_d) begin
            if (gear1 > 3'd0) gear1 <= gear1 - 3'd1;
        end

        if (m_right2 && !m_right2_d) begin
            if (gear2 < 3'd4) gear2 <= gear2 + 3'd1;
        end else if (m_left2 && !m_left2_d) begin
            if (gear2 > 3'd0) gear2 <= gear2 - 3'd1;
        end
    end
end

logic [15:0] dial_div;
logic [7:0]  dial1, dial2;

always_ff @(posedge clk_12) begin
    dial_div <= dial_div + 16'd1;
    if (dial_div == 16'd0) begin
        if (m_up)         dial1 <= dial1 - 8'd1;
        else if (m_down) dial1 <= dial1 + 8'd1;

        if (m_up2)         dial2 <= dial2 - 8'd1;
        else if (m_down2) dial2 <= dial2 + 8'd1;
    end
end

wire [7:0] dial1_p1 = dial1 + 8'd1;
wire [7:0] dial2_p1 = dial2 + 8'd1;
wire [7:0] in0   = {ext_play, ~service, (gear1 != 3'd4), (gear1 != 3'd3), (gear1 != 3'd2), (gear1 != 3'd1), ~m_fireA};
wire [7:0] in1   = {heats,    1'b1,     (gear2 != 3'd4), (gear2 != 3'd3), (gear2 != 3'd2), (gear2 != 3'd1), ~m_fire2A};
wire [7:0] in2   = {coinage,  m_two_players, m_one_player, m_coin2, m_coin1, 2'b00};
wire [3:0] steer = {dial2[1], dial2_p1[1], dial1[1], dial1_p1[1]};
wire  [3:0] r, g, b;
wire        hs, vs, hb, vb;
wire        led1, led2;
wire [15:0] audio_l, audio_r;

assign LED = ~(led1 | led2);

dragrace_top dragrace_top (
    .clk_12m096    (clk_12),
    .rst_n         (~(status[0] | buttons[1])),
    .color_overlay (color_overlay),
    .in0           (in0),
    .in1           (in1),
    .in2           (in2),
    .steer         (steer),
    .hsync         (hs),
    .vsync         (vs),
    .hblank        (hb),
    .vblank        (vb),
    .video_r       (r),
    .video_g       (g),
    .video_b       (b),
    .led_start1    (led1),
    .led_start2    (led2),
    .audio_l       (audio_l),
    .audio_r       (audio_r)
);

mist_video #(
    .COLOR_DEPTH  (4),
    .SD_HCNT_WIDTH(12)
) mist_video (
    .clk_sys             (clk_24),
    .SPI_SCK             (SPI_SCK),
    .SPI_SS3             (SPI_SS3),
    .SPI_DI              (SPI_DI),
    .R                   (r),
    .G                   (g),
    .B                   (b),
    .HSync               (hs),
    .VSync               (vs),
    .HBlank              (hb),
    .VBlank              (vb),
    .VGA_R               (VGA_R),
    .VGA_G               (VGA_G),
    .VGA_B               (VGA_B),
    .VGA_VS              (VGA_VS),
    .VGA_HS              (VGA_HS),
    .rotate              (2'b00),
    .ce_divider          (3'd0),
    .blend               (blend),
    .scandoubler_disable (scandoublerD),
    .scanlines           (scanlines),
    .no_csync            (no_csync),
    .ypbpr               (ypbpr)
);

user_io #(
    .STRLEN(($size(CONF_STR)>>3))
) user_io (
    .clk_sys             (clk_24),
    .conf_str            (CONF_STR),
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

dac #(
    .C_bits(16)
) dac_l (
    .clk_i   (clk_24),
    .res_n_i (1'b1),
    .dac_i   (audio_l),
    .dac_o   (AUDIO_L)
);

dac #(
    .C_bits(16)
) dac_r (
    .clk_i   (clk_24),
    .res_n_i (1'b1),
    .dac_i   (audio_r),
    .dac_o   (AUDIO_R)
);

endmodule

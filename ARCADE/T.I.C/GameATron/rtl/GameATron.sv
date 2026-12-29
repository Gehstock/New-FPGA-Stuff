module GameATron (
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

`include "rtl\build_id.sv"

localparam CONF_STR = {
    "Bingo;;",
    "O34,Scanlines,Off,25%,50%,75%;",
    "O5,Blend,Off,On;",
    "T0,Reset (Init NVRAM);",
    "V,v1.00.",`BUILD_DATE
};

wire [1:0] scanlines = status[4:3];
wire       blend     = status[5];

assign LED        = ~ioctl_download;


wire clk_fpga, clk_sys;
pll pll (
    .inclk0 (CLOCK_27),
    .c0     (clk_fpga),
    .c1     (clk_sys)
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
wire  [6:0] core_mod;

user_io #(.STRLEN(($size(CONF_STR)>>3))) user_io (
    .clk_sys             (clk_fpga),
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
    .status              (status),
    .core_mod            (core_mod)
);

wire        ioctl_download;
wire        ioctl_wr;
wire [24:0] ioctl_addr;
wire  [7:0] ioctl_dout;
wire  [7:0] ioctl_index;

data_io data_io (
    .clk_sys        (clk_fpga),
    .SPI_SCK        (SPI_SCK),
    .SPI_SS2        (SPI_SS2),
    .SPI_DI         (SPI_DI),
    .ioctl_download (ioctl_download),
    .ioctl_index    (ioctl_index),
    .ioctl_wr       (ioctl_wr),
    .ioctl_addr     (ioctl_addr),
    .ioctl_dout     (ioctl_dout)
);

logic key_srv1, key_srv2, key_srv3;
always_ff @(posedge clk_fpga or posedge reset) begin
    if (reset)
        {key_srv1, key_srv2, key_srv3} <= 3'b000;
    else if (key_strobe) begin
        case (key_code)
            8'h46: key_srv1 <= key_pressed;
            8'h45: key_srv2 <= key_pressed;
            8'h3E: key_srv3 <= key_pressed;
            default: ;
        endcase
    end
end

wire srv1 = key_srv1 | m_tilt;
wire srv2 = key_srv2 | m_coin2;
wire srv3 = key_srv3 | m_coin3;

logic [7:0] in0, in1;
always_comb begin
    case (core_mod[1:0])
        2'd0: begin // Bingo
            in0 = {2'b11, ~m_one_player, ~m_left, ~m_coin1, ~m_down , ~m_up, 1'b1};
            in1 = {2'b11, ~srv1, 2'b11, ~srv2, 1'b1, ~srv3};
        end
        2'd1: begin // Four In One Poker
            in0 = {~m_fireC, ~m_fireE, ~m_one_player, ~m_down, ~m_coin1, ~m_fireF, ~m_up, ~m_fireD};
            in1 = {~m_fireA, 1'b1, ~srv1, 2'b11, ~srv2, ~m_fireB, ~srv3};
        end
        default: begin // Pull Tabs (2'd2)
            in0 = {~(m_fireB | m_down), ~(m_fireC | m_right), 2'b11, ~m_coin1, 1'b1, ~m_up, ~m_down};
            in1 = {~(m_fireA | m_left), 1'b1, ~srv1, 2'b11, ~srv2, 1'b1, ~srv3};
        end
    endcase
end

reg rom_loaded = 0;

always_ff @(posedge clk_fpga) begin
    reg ioctl_downlD;
    ioctl_downlD <= ioctl_download;
    if (ioctl_downlD && ~ioctl_download)
        rom_loaded <= 1'b1;
end

wire reset = status[0] | buttons[1] | ioctl_download | ~rom_loaded;


wire [15:0] audio_out;
wire [2:0]  r, g, b;
wire        hs, vs, hb, vb;

top u_top (
    .clk            (clk_sys),
    .clk_fpga       (clk_fpga),
    .reset          (reset),
    .ioctl_download (ioctl_download),
    .ioctl_index    (ioctl_index),
    .ioctl_wr       (ioctl_wr),
    .ioctl_addr     (ioctl_addr),
    .ioctl_dout     (ioctl_dout),
    .in0            (in0),
    .in1            (in1),
    .nvram_wr       (1'b0),
    .nvram_addr     (11'd0),
    .nvram_din      (8'd0),
    .nvram_dout     (),
    .lamps0         (),
    .lamps1         (),
    .video_r        (r),
    .video_g        (g),
    .video_b        (b),
    .video_hs       (hs),
    .video_vs       (vs),
    .video_hb       (hb),
    .video_vb       (vb),
    .audio_out      (audio_out)
);

mist_video #(.COLOR_DEPTH(3), .SD_HCNT_WIDTH(11)) mist_video (
    .clk_sys             (clk_fpga),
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
    .ce_divider          (1'b1),
    .rotate              (2'b00),
    .scandoubler_disable (scandoublerD),
    .scanlines           (scanlines),
    .blend               (blend),
    .ypbpr               (ypbpr),
    .no_csync            (no_csync)
);

dac #(.C_bits(16)) dac_l (
    .clk_i   (clk_fpga),
    .res_n_i (1'b1),
    .dac_i   (audio_out),
    .dac_o   (AUDIO_L)
);

dac #(.C_bits(16)) dac_r (
    .clk_i   (clk_fpga),
    .res_n_i (1'b1),
    .dac_i   (audio_out),
    .dac_o   (AUDIO_R)
);

wire m_up,  m_down,  m_left,  m_right,  m_fireA,  m_fireB,  m_fireC,  m_fireD,  m_fireE,  m_fireF;
wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

arcade_inputs inputs (
    .clk         (clk_fpga),
    .key_strobe  (key_strobe),
    .key_pressed (key_pressed),
    .key_code    (key_code),
    .joystick_0  (joystick_0),
    .joystick_1  (joystick_1),
    .joyswap     (1'b0),
    .oneplayer   (1'b1),
    .controls    ({m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player}),
    .player1     ({m_fireF,  m_fireE,  m_fireD,  m_fireC,  m_fireB,  m_fireA,  m_up,  m_down,  m_left,  m_right}),
    .player2     ({m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2})
);

endmodule 
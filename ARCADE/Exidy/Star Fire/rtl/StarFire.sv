module StarFire (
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
    inout  [15:0] SDRAM_DQ,
    output [12:0] SDRAM_A,
    output        SDRAM_DQML,
    output        SDRAM_DQMH,
    output  [1:0] SDRAM_BA,
    output        SDRAM_nCS,
    output        SDRAM_nWE,
    output        SDRAM_nRAS,
    output        SDRAM_nCAS,
    output        SDRAM_CLK,
    output        SDRAM_CKE
);

`include "rtl\build_id.sv"

localparam CONF_STR = {
    "STARFIRE;;",
    "O34,Scanlines,Off,25%,50%,75%;",
    "O5,Blend,Off,On;",
//    "O67,Music Volume,100%,75%,50%,Off;",
//    "O89,SFX Volume,100%,75%,50%,Off;",
    "DIP;",
    "T0,Reset;",
    "V,v1.00.",`BUILD_DATE
};

wire [1:0] scanlines = status[4:3];
wire       blend     = status[5];

//wire [3:0] vol_music = (status[7:6] == 2'd0) ? 4'd8 :
//                       (status[7:6] == 2'd1) ? 4'd6 :
//                       (status[7:6] == 2'd2) ? 4'd4 : 4'd0;
//
//wire [3:0] vol_sfx   = (status[9:8] == 2'd0) ? 4'd8 :
//                       (status[9:8] == 2'd1) ? 4'd6 :
//                       (status[9:8] == 2'd2) ? 4'd4 : 4'd0;

assign LED       = ~ioctl_download;
assign SDRAM_CLK = ~clk_fpga;
assign SDRAM_CKE = 1'b1;

wire clk_sys, clk_fpga;
pll pll (
    .inclk0 (CLOCK_27),
    .c0     (clk_fpga),//60
    .c1     (clk_sys)//20
);

wire [31:0] status;
wire  [1:0] buttons;
wire  [1:0] switches;
wire  [7:0] joystick_0;
wire  [7:0] joystick_1;
wire [15:0] joystick_analog_0;
wire [15:0] joystick_analog_1;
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
    .joystick_analog_0   (joystick_analog_0),
    .joystick_analog_1   (joystick_analog_1),
    .status              (status),
    .core_mod            (core_mod)
);

wire        ioctl_download;
wire        ioctl_wr;
wire [24:0] ioctl_addr;
wire  [7:0] ioctl_dout;
wire  [7:0] ioctl_index;

data_io data_io (
    .clk_sys        (clk_sys),
    .SPI_SCK        (SPI_SCK),
    .SPI_SS2        (SPI_SS2),
    .SPI_DI         (SPI_DI),
    .ioctl_download (ioctl_download),
    .ioctl_index    (ioctl_index),
    .ioctl_wr       (ioctl_wr),
    .ioctl_addr     (ioctl_addr),
    .ioctl_dout     (ioctl_dout)
);

reg        port1_req;
wire       port1_ack;
reg [23:1] port1_a;
reg  [1:0] port1_ds;
reg [15:0] port1_d;

always_ff @(posedge clk_sys) begin
    if (ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr < 25'h08000)) begin
        port1_a   <= {9'd0, ioctl_addr[14:1]};
        port1_ds  <= ioctl_addr[0] ? 2'b10 : 2'b01;
        port1_d   <= {ioctl_dout, ioctl_dout};
        port1_req <= ~port1_req;
    end
end

wire [14:0] cpu_rom_addr;
wire [15:0] cpu1_q;

sdram #(60) sdram (
    .SDRAM_DQ   (SDRAM_DQ),
    .SDRAM_A    (SDRAM_A),
    .SDRAM_DQML (SDRAM_DQML),
    .SDRAM_DQMH (SDRAM_DQMH),
    .SDRAM_BA   (SDRAM_BA),
    .SDRAM_nCS  (SDRAM_nCS),
    .SDRAM_nWE  (SDRAM_nWE),
    .SDRAM_nRAS (SDRAM_nRAS),
    .SDRAM_nCAS (SDRAM_nCAS),
    .init_n     (1'b1),
    .clk        (clk_fpga),
    .port1_req  (port1_req),
    .port1_ack  (port1_ack),
    .port1_we   (1'b1),
    .port1_a    (port1_a),
    .port1_ds   (port1_ds),
    .port1_d    (port1_d),
    .port1_q    (),
    .cpu1_addr  ({2'd0, cpu_rom_addr[14:1]}),
    .cpu1_q     (cpu1_q),
    .cpu2_addr  (16'd0),
    .cpu2_q     (),
    .cpu3_addr  (16'd0),
    .cpu3_q     (),
    .port2_req  (1'b0),
    .port2_ack  (),
    .port2_we   (1'b0),
    .port2_a    (23'd0),
    .port2_ds   (2'b00),
    .port2_d    (16'd0),
    .port2_q    (),
    .sp_addr    (15'd0),
    .sp_q       ()
);

reg [7:0] dip_sw[8] = '{8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00,8'h00};
always_ff @(posedge clk_sys) begin
    if (ioctl_wr && (ioctl_index == 8'd254) && !ioctl_addr[24:3])
        dip_sw[ioctl_addr[2:0]] <= ioctl_dout;
end
wire [7:0] sw1 = dip_sw[1];
wire reset = status[0] | buttons[1] | ioctl_download;


wire [7:0] stick_x = m_left  ? 8'h10 :
                     m_right ? 8'hF0 : 8'h80;

wire [7:0] stick_y = m_up   ? 8'h10 :
                     m_down ? 8'hF0 : 8'h80;

reg [7:0]  throttle;
reg [16:0] thr_cnt;
always_ff @(posedge clk_sys) begin
    if (reset) begin
        throttle <= 8'h80;
        thr_cnt  <= 17'd0;
    end else begin
        if (thr_cnt >= 17'd80000) begin
            thr_cnt <= 17'd0;
            if (m_fireB && throttle < 8'hF0)
                throttle <= throttle + 8'd2;
            else if (m_fireC && throttle > 8'h10)
                throttle <= throttle - 8'd2;
        end else begin
            thr_cnt <= thr_cnt + 17'd1;
        end
    end
end

reg [5:0]  pad1, pad2;
reg [15:0] pad_cnt;
always_ff @(posedge clk_sys) begin
    if (reset) begin
        pad1    <= 6'd32;
        pad2    <= 6'd32;
        pad_cnt <= 16'd0;
    end else begin
        if (pad_cnt >= (m_fireC ? 16'd22000 : 16'd44000)) begin
            pad_cnt <= 16'd0;

            if (m_left && pad1 > 6'd0)
                pad1 <= pad1 - 6'd1;
            else if (m_right && pad1 < 6'd63)
                pad1 <= pad1 + 6'd1;

            if (m_left2 && pad2 > 6'd0)
                pad2 <= pad2 - 6'd1;
            else if (m_right2 && pad2 < 6'd63)
                pad2 <= pad2 + 6'd1;
        end else begin
            pad_cnt <= pad_cnt + 16'd1;
        end
    end
end



wire [7:0] IN1 = core_mod[0] ? // Fire One
    {4'b0000, m_coin2, m_coin1, m_two_players, m_one_player} :
    // Star Fire
    {2'b11, ~m_tilt, laser_on_n, tie_on_n, m_fireA, m_one_player, m_coin1};


wire [15:0] audio_l, audio_r;
wire        hs, vs, hb, vb;
wire [2:0]  r, g, b;
wire [7:0]  cpu_rom_data = cpu_rom_addr[0] ? cpu1_q[15:8] : cpu1_q[7:0];
wire laser_on_n, tie_on_n;
StarFire_Top StarFire_Top (
    .clk          (clk_sys),
    .reset        (reset),
    .fireone      (core_mod[0]),
    .dsw          (sw1),
    .sys_in       (IN1),
    .stick_x      (stick_x),
    .stick_y      (stick_y),
    .throttle     (throttle),
    .pad1         (pad1),
    .pad2         (pad2),
    .cpu_rom_addr (cpu_rom_addr),
    .cpu_rom_data (cpu_rom_data),
	 .tie_on_n(tie_on_n), 
    .laser_on_n(laser_on_n),
    .vol_music    (4'd8),//vol_music),
    .vol_sfx      (4'd8),//vol_sfx),
    .video_r      (r),
    .video_g      (g),
    .video_b      (b),
    .video_hs     (hs),
    .video_vs     (vs),
    .video_hb     (hb),
    .video_vb     (vb),
    .audio_l      (audio_l),
    .audio_r      (audio_r)
);

mist_video #(.COLOR_DEPTH(3), .SD_HCNT_WIDTH(13)) mist_video (
    .clk_sys             (clk_sys),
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
    .ce_divider          (1'b0),
    .scandoubler_disable (scandoublerD),
    .scanlines           (scanlines),
    .blend               (blend),
    .ypbpr               (ypbpr),
    .no_csync            (no_csync)
);

dac #(.C_bits(16)) dac_l (
    .clk_i   (clk_sys),
    .res_n_i (1'b1),
    .dac_i   (audio_l),
    .dac_o   (AUDIO_L)
);

dac #(.C_bits(16)) dac_r (
    .clk_i   (clk_sys),
    .res_n_i (1'b1),
    .dac_i   (audio_r),
    .dac_o   (AUDIO_R)
);

wire m_up,  m_down,  m_left,  m_right,  m_fireA,  m_fireB,  m_fireC,  m_fireD,  m_fireE,  m_fireF;
wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

arcade_inputs inputs (
    .clk         (clk_sys),
    .key_strobe  (key_strobe),
    .key_pressed (key_pressed),
    .key_code    (key_code),
    .joystick_0  (joystick_0),
    .joystick_1  (joystick_1),
	 .joyswap		(1),
    .controls    ({m_tilt, m_coin4, m_coin3, m_coin2, m_coin1, m_four_players, m_three_players, m_two_players, m_one_player}),
    .player1     ({m_fireF,  m_fireE,  m_fireD,  m_fireC,  m_fireB,  m_fireA,  m_up,  m_down,  m_left,  m_right}),
    .player2     ({m_fire2F, m_fire2E, m_fire2D, m_fire2C, m_fire2B, m_fire2A, m_up2, m_down2, m_left2, m_right2})
);

endmodule 
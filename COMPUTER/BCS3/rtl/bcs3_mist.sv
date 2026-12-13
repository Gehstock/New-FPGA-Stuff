module bcs3_mist (
    input  logic        CLOCK_27,
    output logic [5:0]  VGA_R,
    output logic [5:0]  VGA_G,
    output logic [5:0]  VGA_B,
    output logic        VGA_HS,
    output logic        VGA_VS,
    output logic        LED,
    input  logic        SPI_SCK,
    output logic        SPI_DO,
    input  logic        SPI_DI,
    input  logic        CONF_DATA0,
    input  logic        SPI_SS2,
    input  logic        SPI_SS3,
    input  logic        SPI_SS4,
    input  logic        UART_RX,
    output logic        UART_TX
);

    `include "build_id.v"
    assign LED = 1'b1;

    localparam CONF_STR = {
        "BCS3;;",
        "O2,System,BCS 3 (SE24),BCS 3.3 (SE33);",
        "T0,Reset;",
        "V,v1.0.", `BUILD_DATE
    };

    logic clk_sys, clk_5mhz;
    logic locked;

    pll pll_inst (
        .areset(),
        .inclk0(CLOCK_27),
        .c0(clk_sys),
        .c1(clk_5mhz),
        .locked(locked)
    );

    logic [63:0] status;
    logic [1:0]  buttons;
    logic [1:0]  switches;
    logic        scandoubler_disable;
    logic        ypbpr;
    logic        ps2_kbd_data;
    logic        ps2_kbd_clk;

    user_io #(.STRLEN(($size(CONF_STR)>>3))) user_io(
        .clk_sys             (clk_sys),
        .conf_str            (CONF_STR),
        .SPI_CLK             (SPI_SCK),
        .SPI_SS_IO           (CONF_DATA0),
        .SPI_MISO            (SPI_DO),
        .SPI_MOSI            (SPI_DI),
        .buttons             (buttons),
        .switches            (switches),
        .scandoubler_disable (scandoubler_disable),
        .ypbpr               (ypbpr),
        .ps2_kbd_clk         (ps2_kbd_clk),
        .ps2_kbd_data        (ps2_kbd_data),
        .status              (status)
    );

    logic       mode_d;
    logic [5:0] mode_rst_cnt;

    always_ff @(posedge clk_5mhz or negedge locked) begin
        if (!locked) begin
            mode_d       <= 1'b0;
            mode_rst_cnt <= 6'd63;
        end else begin
            mode_d <= status[2];
            if (status[2] != mode_d) begin
                mode_rst_cnt <= 6'd63;
            end else if (mode_rst_cnt > 6'd0) begin
                mode_rst_cnt <= mode_rst_cnt - 6'd1;
            end
        end
    end

    logic hsync, vsync, hblank, vblank, video_signal;
    wire  rst_n = ~(buttons[1] || status[0] || !locked || (mode_rst_cnt != 6'd0));

    bcs3_top bcs3_core (
        .clk_in_5mhz    (clk_5mhz),
        .reset_n        (rst_n),
        .hack_mode      (status[2]),
        .ps2_kbd_clk    (ps2_kbd_clk),
        .ps2_kbd_data   (ps2_kbd_data),
        .cassette_in    (UART_RX),
        .cassette_out   (UART_TX),
        .pio_port_a_in  (8'hFF),
        .pio_port_a_out (),
        .pio_port_b_in  (8'hFF),
        .pio_port_b_out (),
        .ctc_clk_trg    (4'h0),
        .hsync          (hsync),
        .vsync          (vsync),
        .hblank         (hblank),
        .vblank         (vblank),
        .video_out      (video_signal)
    );

    mist_video #(
        .COLOR_DEPTH(1),
        .SD_HCNT_WIDTH(10)
    ) mist_video_inst (
        .clk_sys             (clk_sys),
        .SPI_SCK             (SPI_SCK),
        .SPI_SS3             (SPI_SS3),
        .SPI_DI              (SPI_DI),
        .R                   (video_signal),
        .G                   (video_signal),
        .B                   (video_signal),
        .HSync               (hsync),
        .VSync               (vsync),
        .HBlank              (hblank),
        .VBlank              (vblank),
        .scandoubler_disable (scandoubler_disable),
        .ypbpr               (ypbpr),
        .VGA_R               (VGA_R),
        .VGA_G               (VGA_G),
        .VGA_B               (VGA_B),
        .VGA_VS              (VGA_VS),
        .VGA_HS              (VGA_HS)
    );

endmodule 
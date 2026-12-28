module SpaceTactics_Mist (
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
    input         CLOCK_27
);

    localparam CONF_STR = {
        "STACTICS;;",
        "O45,Scanlines,Off,25%,50%,75%;",
        "OA,Demo Sounds,On,Off;",
        "OB,Initial Entry,On,Off;",
        "OC,Free Play,Off,On;",
        "OD,Extended Play,On,Off;",
        "OE,Bonus Barriers,1,2;",
        "OF,Number of Barriers,4,6;",
        "T0,Reset;",
        "V,v1.0."
    };

    wire clk_46m, pll_locked;

    assign LED = ~ioctl_downl;

    pll pll_inst (
        .inclk0 ( CLOCK_27   ),
        .c0     ( clk_46m    ),
        .locked ( pll_locked )
    );

    wire [63:0] status;
    wire  [1:0] buttons, switches;
    wire [15:0] joystick_0, joystick_1;
    wire        scandoubler_dis, ypbpr, no_csync, key_strobe, key_pressed;
    wire  [7:0] key_code;

    user_io #(
        .STRLEN ( ($size(CONF_STR) >> 3) )
    ) user_io_inst (
        .clk_sys             ( clk_46m         ),
        .conf_str            ( CONF_STR        ),
        .SPI_CLK             ( SPI_SCK         ),
        .SPI_SS_IO           ( CONF_DATA0      ),
        .SPI_MISO            ( SPI_DO          ),
        .SPI_MOSI            ( SPI_DI          ),
        .buttons             ( buttons         ),
        .switches            ( switches        ),
        .scandoubler_disable ( scandoubler_dis ),
        .ypbpr               ( ypbpr           ),
        .no_csync            ( no_csync        ),
        .key_strobe          ( key_strobe      ),
        .key_pressed         ( key_pressed     ),
        .key_code            ( key_code        ),
        .joystick_0          ( joystick_0      ),
        .joystick_1          ( joystick_1      ),
        .status              ( status          )
    );

    wire        ioctl_downl, ioctl_wr;
    wire  [7:0] ioctl_index, ioctl_dout;
    wire [24:0] ioctl_addr;

    data_io data_io_inst (
        .clk_sys        ( clk_46m     ),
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
    reg        ioctl_downl_d;
    reg [15:0] reset_cnt;

    always @(posedge clk_46m) begin
        ioctl_downl_d <= ioctl_downl;
        if (status[0] | buttons[1] | ~rom_loaded) begin
            reset_cnt <= 16'hFFFF;
        end else if (reset_cnt != 16'h0000) begin
            reset_cnt <= reset_cnt - 16'd1;
        end

        if (ioctl_downl_d & ~ioctl_downl && (ioctl_index == 8'h00)) begin
            rom_loaded <= 1'b1;
        end

        reset <= (reset_cnt != 16'h0000);
    end

    reg key_coin = 1'b0, key_start1 = 1'b0, key_start2 = 1'b0;
    reg key_btn1 = 1'b0, key_btn2 = 1'b0, key_btn3 = 1'b0, key_btn4 = 1'b0, key_btn5 = 1'b0, key_btn6 = 1'b0, key_btn7 = 1'b0;
    reg key_up = 1'b0, key_down = 1'b0, key_left = 1'b0, key_right = 1'b0;
    reg key_strobe_d = 1'b0;

    always @(posedge clk_46m) begin
        key_strobe_d <= key_strobe;
        if (reset) begin
            {key_coin, key_start1, key_start2} <= 3'b000;
            {key_btn1, key_btn2, key_btn3, key_btn4, key_btn5, key_btn6, key_btn7} <= 7'b0000000;
            {key_up, key_down, key_left, key_right} <= 4'b0000;
        end else if (key_strobe && !key_strobe_d) begin
            case (key_code)
                8'h76: key_coin   <= key_pressed;//esc
                8'h05: key_start1 <= key_pressed;//f1
                8'h06: key_start2 <= key_pressed;//f2
                8'h14: key_btn1   <= key_pressed;//strg
                8'h11: key_btn2   <= key_pressed;//alt
                8'h16: key_btn3   <= key_pressed;
                8'h1E: key_btn4   <= key_pressed;
                8'h26: key_btn5   <= key_pressed;
                8'h25: key_btn6   <= key_pressed;
                8'h2E: key_btn7   <= key_pressed;
                8'h72: key_up     <= key_pressed;
                8'h75: key_down   <= key_pressed;
                8'h6B: key_left   <= key_pressed;
                8'h74: key_right  <= key_pressed;
                default: ;
            endcase
        end
    end

    wire btn_fire1 = key_btn1  | joystick_0[4];
    wire btn_fire2 = key_btn2  | joystick_0[5];
    wire btn_up    = key_up    | joystick_0[3];
    wire btn_down  = key_down  | joystick_0[2];
    wire btn_left  = key_left  | joystick_0[1];
    wire btn_right = key_right | joystick_0[0];

    wire [7:0] port_in0 = ~{1'b0, btn_fire2, key_start1, key_btn3, key_btn4, key_btn5, key_btn6, key_btn7};
    wire [7:0] port_in1 = {status[10], status[11], 6'b111111};
    wire [7:0] port_in2 = {1'b1, ~status[12], ~key_start2, ~key_coin, 4'hF};
    wire [7:0] port_in3 = {1'b1, ~btn_right, ~btn_left, status[13], ~status[14], ~status[15], 1'b1, ~btn_fire1};
    wire [7:0] port_inf = ~{6'b000000, btn_down, btn_up};

    wire [1:0]  core_vid_r, core_vid_g, core_vid_b;
    wire        core_hsync, core_vsync, core_hblank, core_vblank, core_ce_pix;
    wire [15:0] core_audio;

    SpaceTactics_Top arcade_core (
        .clk_sys   ( clk_46m                                                 ),
        .reset     ( reset                                                   ), 
        .rom_write_en    ( ioctl_wr                    ),
        .rom_write_addr  ( ioctl_addr                                              ),
        .rom_write_data  ( ioctl_dout                                              ),
        .io_ports_bus  ( {8'hFF, port_inf, port_in3, port_in2, port_in1, port_in0} ),
        .video_r   ( core_vid_r                                              ),
        .video_g   ( core_vid_g                                              ),
        .video_b   ( core_vid_b                                              ),
        .hsync     ( core_hsync                                              ),
        .vsync     ( core_vsync                                              ),
        .hblank    ( core_hblank                                             ),
        .vblank    ( core_vblank                                             ),
        .audio_pcm ( core_audio                                              )
    );

    mist_video #(
        .COLOR_DEPTH   ( 2  ),
        .SD_HCNT_WIDTH ( 12 )
    ) mist_video_inst (
        .clk_sys             ( clk_46m         ),
        .SPI_SCK             ( SPI_SCK         ),
        .SPI_SS3             ( SPI_SS3         ),
        .SPI_DI              ( SPI_DI          ),
        .R                   ( core_vid_r      ),
        .G                   ( core_vid_g      ),
        .B                   ( core_vid_b      ),
        .HSync               ( core_hsync      ),
        .VSync               ( core_vsync      ),
        .HBlank              ( core_hblank     ),
        .VBlank              ( core_vblank     ),
        .VGA_R               ( VGA_R           ),
        .VGA_G               ( VGA_G           ),
        .VGA_B               ( VGA_B           ),
        .VGA_VS              ( VGA_VS          ),
        .VGA_HS              ( VGA_HS          ),
        .ce_divider          ( 1               ),
        .rotate              ( 2'b11           ),
        .scandoubler_disable ( scandoubler_dis ),
        .scanlines           ( status[5:4]     ),
        .blend               ( status[7]       ),
        .ypbpr               ( ypbpr           ),
        .no_csync            ( no_csync        )
    );

    assign AUDIO_R = AUDIO_L;

    dac #(
        .C_bits ( 16 )
    ) dac_mono (
        .clk_i   ( clk_46m                             ),
        .res_n_i ( 1'b1                                ),
        .dac_i   ( {~core_audio[15], core_audio[14:0]} ),
        .dac_o   ( AUDIO_L                             )
    );

endmodule

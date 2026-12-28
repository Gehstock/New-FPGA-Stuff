module MonacoGP_Mist (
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
        "MONACOGP;;",
        "O45,Scanlines,Off,25%,50%,75%;",
        "O7,Blending,Off,On;",
        "DIP;",
        "T0,Reset;",
        "V,v1.0."
    };

    wire clk_28m, pll_locked;
    assign LED        = ~ioctl_downl;

    pll pll_inst (
        .inclk0 ( CLOCK_27   ),
        .c0     ( clk_28m    ),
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
        .clk_sys             ( clk_28m         ),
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
        .clk_sys        ( clk_28m     ),
        .SPI_SCK        ( SPI_SCK     ),
        .SPI_SS2        ( SPI_SS2     ),
        .SPI_SS4        ( SPI_SS4     ),
        .SPI_DI         ( SPI_DI      ),
        .SPI_DO         ( SPI_DO      ),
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

    always @(posedge clk_28m) begin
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

    reg  [7:0] steer_pos = 8'd128;
    reg  [7:0] gas_pedal = 8'd0;
    reg [15:0] steer_div;

    always @(posedge clk_28m) begin
        if (reset) begin
            steer_pos <= 8'd128;
            gas_pedal <= 8'd0;
            steer_div <= 16'd0;
        end else begin
            steer_div <= steer_div + 16'd1;
            if (steer_div == 16'd0) begin
                if (m_left)
                    steer_pos <= steer_pos - 8'd6;
                else if (m_right)
                    steer_pos <= steer_pos + 8'd6;
            end
            gas_pedal <= (m_fireA || m_up) ? 8'd255 : 8'd0;
        end
    end

    reg [7:0] dip_sw[8] = '{8'hFF, 8'hFB, 8'hFF, 8'hFF, 8'hFF, 8'hFF, 8'hFF, 8'hFF};

    always @(posedge clk_28m) begin
        if (ioctl_wr && (ioctl_index == 8'd254) && !ioctl_addr[24:3])
            dip_sw[ioctl_addr[2:0]] <= ioctl_dout;
    end

    wire [7:0] active_dsw = dip_sw[1];
    wire [7:0] inputs_bus = ~{2'b00, m_one_player, m_tilt, m_fireA, m_up, 1'b0, m_coin1};
    wire [1:0]  core_vid_r, core_vid_g, core_vid_b;
    wire        core_hsync, core_vsync, core_hblank, core_vblank;
    wire [15:0] core_audio;

    MonacoGP_Top arcade_core (
        .clk_sys       ( clk_28m                        ),
        .reset         ( reset                          ),
        .rom_wr        ( ioctl_wr ),
        .rom_addr      ( ioctl_addr                     ),
        .rom_data      ( ioctl_dout                     ),
        .inputs_in     ( inputs_bus                     ),
        .dip_sw        ( active_dsw                     ),
        .steering_dial ( {gas_pedal, steer_pos}         ),
        .hsync         ( core_hsync                     ),
        .vsync         ( core_vsync                     ),
        .hblank        ( core_hblank                    ),
        .vblank        ( core_vblank                    ),
        .video_r       ( core_vid_r                     ),
        .video_g       ( core_vid_g                     ),
        .video_b       ( core_vid_b                     ),
        .audio_out     ( core_audio                     )
    );

    mist_video #(
        .COLOR_DEPTH   ( 2  ),
        .SD_HCNT_WIDTH ( 12 )
    ) mist_video_inst (
        .clk_sys             ( clk_28m         ),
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

    dac #(
        .C_bits ( 16 )
    ) dac_left (
        .clk_i   ( clk_28m    ),
        .res_n_i ( 1'b1       ),
        .dac_i   ( core_audio ),
        .dac_o   ( AUDIO_L    )
    );
	 
    assign AUDIO_R = AUDIO_L;
    wire m_up, m_down, m_left, m_right, m_fireA, m_fireB, m_fireC, m_fireD, m_fireE, m_fireF;
    wire m_up2, m_down2, m_left2, m_right2, m_fire2A, m_fire2B, m_fire2C, m_fire2D, m_fire2E, m_fire2F;
    wire m_tilt, m_coin1, m_coin2, m_coin3, m_coin4, m_one_player, m_two_players, m_three_players, m_four_players;

    arcade_inputs inputs_inst (
        .clk         ( clk_28m      ),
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

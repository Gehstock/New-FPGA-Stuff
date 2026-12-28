module MonacoGP_Top (
    input  logic        clk_sys,
    input  logic        reset,

    input  logic        rom_wr,
    input  logic [24:0] rom_addr,
    input  logic  [7:0] rom_data,

    input  logic  [7:0] inputs_in,
    input  logic  [7:0] dip_sw,
    input  logic [15:0] steering_dial,

    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic  [1:0] video_r,
    output logic  [1:0] video_g,
    output logic  [1:0] video_b,
    output logic [15:0] audio_out
);

    logic [1:0] clk_div = 2'd0;
    wire        ce_pixel = (clk_div == 2'd3);

    logic [7:0] h_cnt  = 8'h98;
    logic [7:0] v_cnt  = 8'h08;
    logic       h_bit8 = 1'b0;
    logic       h_blank_int = 1'b0;
    logic       v_bit8 = 1'b0;

    wire hs_end     = h_blank_int && (h_cnt == 8'hDF);
    wire line_tick  = ce_pixel && hs_end;
    wire frame_tick = line_tick && v_bit8 && (v_cnt == 8'hF3);

    always_ff @(posedge clk_sys) begin
        clk_div <= clk_div + 2'd1;
        if (ce_pixel) begin
            if (h_cnt == 8'hFF) begin
                h_cnt       <= h_bit8 ? (h_blank_int ? 8'h98 : 8'hA0) : 8'h00;
                h_bit8      <= ~h_blank_int;
                h_blank_int <= h_bit8 & ~h_blank_int;
            end else begin
                h_cnt <= h_cnt + 8'd1;
            end
            if (hs_end) begin
                if (v_cnt == 8'hFF) begin
                    v_cnt  <= v_bit8 ? 8'h08 : 8'hF0;
                    v_bit8 <= ~v_bit8;
                end else begin
                    v_cnt <= v_cnt + 8'd1;
                end
            end
        end
    end

    wire [8:0] h_coord    = h_bit8 ? (h_blank_int ? {1'b0, h_cnt} + 9'd200 : {1'b0, h_cnt} + 9'd104) : {1'b0, h_cnt} - 9'h098;
    wire [8:0] v_coord    = v_bit8 ? {1'b0, v_cnt} + 9'd8 : {1'b0, v_cnt} - 9'd8;
    wire       v_zone_end = (v_cnt[7:4] == 4'h0);
    wire       blank_int  = h_blank_int | v_bit8 | v_zone_end;

    wire        game_active, has_credit, tilt_clear, gear_high, extended_play;
    wire        extend_banner, is_spinning, is_water_spin, is_exploding, no_credit_n;
    wire  [3:0] speed_level, explo_frame, timer_tens, timer_units;
    wire  [7:0] player_x;
    wire  [1:0] spare_cars;
    wire [15:0] score, highscore0, highscore1, highscore2, highscore3, highscore4;
    wire [11:0] total_players, player_rank;
    wire  [8:0] score_entries;

    wire        enemy0_active, enemy1_active, enemy2_active;
    wire [11:0] enemy0_y, enemy1_y, enemy2_y;
    wire  [7:0] enemy0_x, enemy1_x, enemy2_x;
    wire  [2:0] enemy0_color, enemy1_color, enemy2_color;

    wire        zone_tunnel, zone_slip, zone_pool;
    wire  [7:0] road_right_edge, road_left_edge, rng_rom_data;
    wire        coll_crash, coll_slip, coll_pool, enemy_pixel_on;
    wire        speed_irregular;
    wire  [9:0] frame_cnt;
    wire  [9:0] frame_cnt_rise;

    MonacoGP_Logic logic_inst (
        .clk_sys         ( clk_sys         ),
        .reset           ( reset           ),
        .clk_div         ( clk_div         ),
        .ce_pixel        ( ce_pixel        ),
        .line_tick       ( line_tick       ),
        .frame_tick      ( frame_tick      ),
        .h_cnt           ( h_cnt           ),
        .v_cnt           ( v_cnt           ),
        .h_bit8          ( h_bit8          ),
        .v_bit8          ( v_bit8          ),
        .inputs_in       ( inputs_in       ),
        .dip_sw          ( dip_sw          ),
        .steering_dial   ( steering_dial   ),
        .coll_crash      ( coll_crash      ),
        .coll_slip       ( coll_slip       ),
        .coll_pool       ( coll_pool       ),
        .road_right_edge ( road_right_edge ),
        .road_left_edge  ( road_left_edge  ),
        .rng_rom_data    ( rng_rom_data    ),
        .game_active     ( game_active     ),
        .has_credit      ( has_credit      ),
        .tilt_clear      ( tilt_clear      ),
        .gear_high       ( gear_high       ),
        .extended_play   ( extended_play   ),
        .extend_banner   ( extend_banner   ),
        .is_spinning     ( is_spinning     ),
        .is_water_spin   ( is_water_spin   ),
        .is_exploding    ( is_exploding    ),
        .no_credit_n     ( no_credit_n     ),
        .speed_level     ( speed_level     ),
        .explo_frame     ( explo_frame     ),
        .timer_tens      ( timer_tens      ),
        .timer_units     ( timer_units     ),
        .player_x        ( player_x        ),
        .spare_cars      ( spare_cars      ),
        .score           ( score           ),
        .highscore0      ( highscore0      ),
        .highscore1      ( highscore1      ),
        .highscore2      ( highscore2      ),
        .highscore3      ( highscore3      ),
        .highscore4      ( highscore4      ),
        .total_players   ( total_players   ),
        .player_rank     ( player_rank     ),
        .score_entries   ( score_entries   ),
        .zone_tunnel     ( zone_tunnel     ),
        .zone_slip       ( zone_slip       ),
        .zone_pool       ( zone_pool       ),
        .speed_irregular ( speed_irregular ),
        .frame_cnt       ( frame_cnt       ),
        .frame_cnt_rise  ( frame_cnt_rise  ),
        .enemy0_active   ( enemy0_active   ),
        .enemy1_active   ( enemy1_active   ),
        .enemy2_active   ( enemy2_active   ),
        .enemy0_y        ( enemy0_y        ),
        .enemy1_y        ( enemy1_y        ),
        .enemy2_y        ( enemy2_y        ),
        .enemy0_x        ( enemy0_x        ),
        .enemy1_x        ( enemy1_x        ),
        .enemy2_x        ( enemy2_x        ),
        .enemy0_color    ( enemy0_color    ),
        .enemy1_color    ( enemy1_color    ),
        .enemy2_color    ( enemy2_color    )
    );

    MonacoGP_Video video_inst (
        .clk_sys         ( clk_sys         ),
        .reset           ( reset           ),
        .clk_div         ( clk_div         ),
        .ce_pixel        ( ce_pixel        ),
        .line_tick       ( line_tick       ),
        .frame_tick      ( frame_tick      ),
        .rom_wr          ( rom_wr          ),
        .rom_addr        ( rom_addr        ),
        .rom_data        ( rom_data        ),
        .h_cnt           ( h_cnt           ),
        .v_cnt           ( v_cnt           ),
        .h_coord         ( h_coord         ),
        .v_coord         ( v_coord         ),
        .h_bit8          ( h_bit8          ),
        .h_blank_in      ( h_blank_int     ),
        .v_bit8          ( v_bit8          ),
        .v_zone_end      ( v_zone_end      ),
        .blank_in        ( blank_int       ),
        .game_active     ( game_active     ),
        .has_credit      ( has_credit      ),
        .tilt_clear      ( tilt_clear      ),
        .extended_play   ( extended_play   ),
        .extend_banner   ( extend_banner   ),
        .is_spinning     ( is_spinning     ),
        .is_water_spin   ( is_water_spin   ),
        .is_exploding    ( is_exploding    ),
        .no_credit_n     ( no_credit_n     ),
        .speed_level     ( speed_level     ),
        .explo_frame     ( explo_frame     ),
        .player_x        ( player_x        ),
        .spare_cars      ( spare_cars      ),
        .zone_tunnel     ( zone_tunnel     ),
        .zone_slip       ( zone_slip       ),
        .zone_pool       ( zone_pool       ),
        .speed_irregular ( speed_irregular ),
        .frame_cnt       ( frame_cnt       ),
        .enemy0_active   ( enemy0_active   ),
        .enemy1_active   ( enemy1_active   ),
        .enemy2_active   ( enemy2_active   ),
        .enemy0_y        ( enemy0_y        ),
        .enemy1_y        ( enemy1_y        ),
        .enemy2_y        ( enemy2_y        ),
        .enemy0_x        ( enemy0_x        ),
        .enemy1_x        ( enemy1_x        ),
        .enemy2_x        ( enemy2_x        ),
        .enemy0_color    ( enemy0_color    ),
        .enemy1_color    ( enemy1_color    ),
        .enemy2_color    ( enemy2_color    ),
        .coll_crash      ( coll_crash      ),
        .coll_slip       ( coll_slip       ),
        .coll_pool       ( coll_pool       ),
        .road_right_edge ( road_right_edge ),
        .road_left_edge  ( road_left_edge  ),
        .rng_rom_data    ( rng_rom_data    ),
        .enemy_pixel_on  ( enemy_pixel_on  ),
        .hsync           ( hsync           ),
        .vsync           ( vsync           ),
        .hblank          ( hblank          ),
        .vblank          ( vblank          ),
        .video_r         ( video_r         ),
        .video_g         ( video_g         ),
        .video_b         ( video_b         )
    );

    MonacoGP_Audio audio_inst (
        .clk_sys        ( clk_sys        ),
        .reset          ( reset          ),
        .ce_pixel       ( ce_pixel       ),
        .line_tick      ( line_tick      ),
        .rom_wr         ( rom_wr         ),
        .rom_addr       ( rom_addr       ),
        .rom_data       ( rom_data       ),
        .v_cnt          ( v_cnt          ),
        .frame_div16    ( frame_cnt[3]   ),
        .tilt_clear     ( tilt_clear     ),
        .game_active    ( game_active    ),
        .gear_high      ( gear_high      ),
        .speed_level    ( speed_level    ),
        .enemy_pixel_on ( enemy_pixel_on ),
        .extend_banner  ( extend_banner  ),
        .is_exploding   ( is_exploding   ),
        .is_spinning    ( is_spinning    ),
        .zone_slip      ( zone_slip      ),
        .audio_out      ( audio_out      )
    );

endmodule

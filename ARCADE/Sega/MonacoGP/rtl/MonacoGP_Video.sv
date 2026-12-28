module MonacoGP_Video (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic  [1:0] clk_div,
    input  logic        ce_pixel,
    input  logic        line_tick,
    input  logic        frame_tick,

    input  logic        rom_wr,
    input  logic [24:0] rom_addr,
    input  logic  [7:0] rom_data,

    input  logic  [7:0] h_cnt,
    input  logic  [7:0] v_cnt,
    input  logic  [8:0] h_coord,
    input  logic  [8:0] v_coord,
    input  logic        h_bit8,
    input  logic        h_blank_in,
    input  logic        v_bit8,
    input  logic        v_zone_end,
    input  logic        blank_in,

    input  logic        game_active,
    input  logic        has_credit,
    input  logic        tilt_clear,
    input  logic        extended_play,
    input  logic        extend_banner,
    input  logic        is_spinning,
    input  logic        is_water_spin,
    input  logic        is_exploding,
    input  logic        no_credit_n,

    input  logic  [3:0] speed_level,
    input  logic  [3:0] explo_frame,
    input  logic  [7:0] player_x,
    input  logic  [1:0] spare_cars,

    input  logic        zone_tunnel,
    input  logic        zone_slip,
    input  logic        zone_pool,
    input  logic        speed_irregular,
    input  logic  [9:0] frame_cnt,

    input  logic        enemy0_active,
    input  logic        enemy1_active,
    input  logic        enemy2_active,
    input  logic [11:0] enemy0_y,
    input  logic [11:0] enemy1_y,
    input  logic [11:0] enemy2_y,
    input  logic  [7:0] enemy0_x,
    input  logic  [7:0] enemy1_x,
    input  logic  [7:0] enemy2_x,
    input  logic  [2:0] enemy0_color,
    input  logic  [2:0] enemy1_color,
    input  logic  [2:0] enemy2_color,

    output logic        coll_crash,
    output logic        coll_slip,
    output logic        coll_pool,
    output logic  [7:0] road_right_edge,
    output logic  [7:0] road_left_edge,
    output logic  [7:0] rng_rom_data,
    output logic        enemy_pixel_on,

    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [1:0]  video_r,
    output logic [1:0]  video_g,
    output logic [1:0]  video_b
);

    localparam logic [8:0] PLAYER_Y_START = 9'd172;

    wire frame_div2   = frame_cnt[0];
    wire frame_div4   = frame_cnt[1];
    wire frame_div8   = frame_cnt[2];
    wire frame_div16  = frame_cnt[3];
    wire frame_div64  = frame_cnt[5];
    wire frame_div256 = frame_cnt[7];
    wire frame_div512 = frame_cnt[8];
    wire frame_div1k  = frame_cnt[9];

    logic [7:0] speed_rom_q = 8'hDC;
    logic [7:0] rng_rom_r   = 8'h00;
    assign rng_rom_data     = rng_rom_r;

    wire [3:0] scroll_speed = speed_rom_q[3:0];
    logic [8:0] map_h_cnt   = 9'h038;
    wire        v_sync_load = v_bit8 && (v_cnt == 8'hFF);

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            map_h_cnt <= 9'h038;
        end else if (ce_pixel) begin
            if (map_h_cnt == 9'h1FF)
                map_h_cnt <= {1'b0, v_sync_load ? {3'b001, scroll_speed, 1'b0} : 8'h38};
            else
                map_h_cnt <= map_h_cnt + 9'd1;
        end
    end

    logic [7:0] road_edge1_cnt    = 8'hC7;
    logic [7:0] road_edge2_cnt    = 8'h47;
    logic       road_dir1         = 1'b0;
    logic       road_dir2         = 1'b0;
    logic       in_road_ff        = 1'b0;
    logic       sel_edge2         = 1'b0;
    logic [7:0] road_right_edge_r = 8'h40;
    logic [7:0] road_left_edge_r  = 8'hB0;
    assign road_right_edge        = road_right_edge_r;
    assign road_left_edge         = road_left_edge_r;

    wire       edge1_hit  = (road_edge1_cnt == 8'hFF) && !v_bit8;
    wire       edge2_hit  = (road_edge2_cnt == 8'hFF) && !v_bit8;
    wire       curve_en   = ~zone_tunnel & ~(scroll_speed[2] & scroll_speed[3]);
    wire       straight_v = ~(frame_div2 & frame_div4 & curve_en) & ~tilt_clear;
    wire [3:0] step_edge1 = straight_v ? 4'd8 : {~road_dir1, road_dir1, road_dir1, 1'b1};
    wire [3:0] step_edge2 = straight_v ? 4'd8 : {~road_dir2, road_dir2, road_dir2, 1'b1};

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            road_edge1_cnt    <= 8'hC7;
            road_edge2_cnt    <= 8'h47;
            road_dir1         <= 1'b0;
            road_dir2         <= 1'b0;
            in_road_ff        <= 1'b0;
            sel_edge2         <= 1'b0;
            road_right_edge_r <= 8'h40;
            road_left_edge_r  <= 8'hB0;
        end else if (line_tick) begin
            if (edge1_hit)
                road_edge1_cnt <= {4'd0, step_edge1};
            else if (!v_bit8)
                road_edge1_cnt <= road_edge1_cnt + 8'd1;

            if (edge2_hit)
                road_edge2_cnt <= {4'd0, step_edge2};
            else if (!v_bit8)
                road_edge2_cnt <= road_edge2_cnt + 8'd1;

            if (edge1_hit && (v_cnt[7:5] == 3'd1) && !v_cnt[4])
                road_dir1 <= 1'b1;
            if (edge1_hit && (v_cnt[7:5] == 3'd2) &&  v_cnt[4])
                road_dir1 <= 1'b0;
            if (edge2_hit && (v_cnt[7:5] == 3'd5))
                road_dir2 <= 1'b1;
            if (edge2_hit && (v_cnt[7:5] == 3'd7) &&  v_cnt[4])
                road_dir2 <= 1'b0;

            if (edge1_hit)
                in_road_ff <= ~v_bit8;
            else if (edge2_hit)
                in_road_ff <= 1'b0;

            if (v_bit8)
                sel_edge2 <= 1'b0;
            else if (edge1_hit)
                sel_edge2 <= 1'b1;

            if (!v_bit8 && (road_edge1_cnt == 8'h1B))
                road_right_edge_r <= v_cnt;
            if (!v_bit8 && (road_edge2_cnt == 8'hEC))
                road_left_edge_r <= v_cnt;
        end
    end

    wire       is_road      = in_road_ff & ~edge2_hit;
    wire [7:0] map_v_cnt    = sel_edge2 ? road_edge2_cnt : road_edge1_cnt;
    wire       edge_hit     = sel_edge2 ? edge2_hit : edge1_hit;
    wire       road_border  = edge_hit & ~map_h_cnt[4];
    wire [3:0] tile_col     = map_h_cnt[8:5];
    wire       is_offroad   = ~is_road & ~edge_hit;
    wire       scenery_band = sel_edge2 ? ((road_edge2_cnt >= 8'h08) && (road_edge2_cnt < 8'h28)) : (road_edge1_cnt >= 8'hE0);
    wire       win_house    = is_offroad & scenery_band & ~zone_tunnel & ((tile_col == 4'd7) || (tile_col == 4'd13));
    wire       win_shrub    = is_offroad & scenery_band & ~zone_tunnel & ((tile_col == 4'd5) || (tile_col == 4'd6));
    wire       win_tree     = is_offroad & ~zone_tunnel & ~win_house & ~win_shrub;
    wire       win_wall     = is_offroad & zone_tunnel;
    wire       win_hazard   = is_road & (map_v_cnt[7:5] == (tile_col[0] ? 3'd4 : 3'd6)) & ((tile_col == 4'd4) || (tile_col == 4'd7) || (tile_col == 4'd10) || (tile_col == 4'd13));
    wire       win_pool     = win_hazard & zone_pool;
    wire       win_slip     = win_hazard & zone_slip;

    wire [7:0] player_dx       = v_cnt - player_x;
    wire       player_x_valid  = !v_bit8 && (v_cnt >= player_x) && !player_dx[7];
    wire [6:0] player_sprite_x = player_dx[6:0];
    wire [8:0] player_dy       = h_coord - PLAYER_Y_START;
    wire       player_y_valid  = (h_coord >= PLAYER_Y_START) && (player_dy < 9'd160);
    wire [7:0] player_sprite_y = player_dy[7:0];
    wire       win_player      = player_x_valid && (player_sprite_x >= 7'd48) && (player_sprite_x < 7'd80) && player_y_valid && (player_sprite_y[7:5] == 3'b100);
    wire       explo_color_alt = explo_frame[0] | explo_frame[2];

    wire [1:0] player_sprite_sel = is_spinning ? (frame_div16 ? 2'd2 : 2'd1) : 2'd0;
    wire       player_anim_bit   = is_spinning ? frame_div8 : frame_div64;

    wire                enemy_active [0:2] = '{enemy0_active, enemy1_active, enemy2_active};
    wire signed [11:0]  enemy_y      [0:2] = '{$signed(enemy0_y), $signed(enemy1_y), $signed(enemy2_y)};
    wire        [7:0]   enemy_x      [0:2] = '{enemy0_x, enemy1_x, enemy2_x};

    logic        [3:0]  enemy_hit_mask, enemy_spr_x, enemy_spr_y;
    logic        [1:0]  enemy_idx;
    logic        [7:0]  enemy_dx [0:2];
    logic signed [11:0] enemy_dy [0:2];

    always_comb begin
        enemy_hit_mask = 4'd0;
        enemy_spr_x    = 4'd0;
        enemy_spr_y    = 4'd0;
        enemy_idx      = 2'd0;
        for (int k = 0; k < 3; k++) begin
            enemy_dx[k] = v_cnt - enemy_x[k];
            enemy_dy[k] = $signed({3'b000, h_coord}) - (enemy_y[k] >>> 2);
        end
        for (int k = 2; k >= 0; k--) begin
            if (enemy_active[k] && !v_bit8 && (v_cnt >= enemy_x[k]) && (enemy_dx[k] < 8'd16) && (enemy_dy[k] >= 12'sd0) && (enemy_dy[k] < 12'sd32)) begin
                enemy_hit_mask = 4'd1 << k;
                enemy_idx      = 2'(k);
                enemy_spr_x    = enemy_dx[k][3:0];
                enemy_spr_y    = enemy_dy[k][4:1];
            end
        end
    end

    wire [8:0] life_icon_dy  = h_coord - 9'd296;
    wire       win_life_icon = !v_bit8 && (v_cnt >= 8'h14) && (v_cnt < 8'h20) && (h_coord >= 9'd296) && (h_coord < 9'd344) && (life_icon_dy[8:4] < {3'd0, spare_cars});

    wire [8:0] addr_headlight = {2'b01, player_sprite_x[6:0]};
    wire [8:0] addr_explosion = {explo_frame[1], explo_frame[0], player_sprite_y[4], player_sprite_y[3], player_sprite_x[4:0]};
    wire [8:0] addr_splash    = {frame_div8, frame_div4, player_sprite_y[4], player_sprite_y[3], player_sprite_x[4:0]};
    wire [8:0] addr_player    = {player_anim_bit, player_sprite_y[4:2], player_sprite_x[4:0]};
    wire [8:0] addr_enemy     = {1'b0, enemy_spr_y[3:1], frame_div8, enemy_spr_x};
    wire [8:0] addr_life_icon = {1'b0, life_icon_dy[3:1], 1'b1, v_cnt[3:0]};
    wire [8:0] addr_banner    = {no_credit_n, h_bit8, h_cnt[3], v_cnt[6:1]};
    wire [8:0] addr_house     = {map_h_cnt[4:1], map_v_cnt[4:0]};
    wire [8:0] addr_shrub     = {1'b0, map_h_cnt[4:2], map_v_cnt[4:0]};
    wire [8:0] addr_tree      = {((tile_col == 4'd2) || (tile_col == 4'd4)) ? 1'b0 : 1'b1, map_h_cnt[4:2], map_v_cnt[4:0]};
    wire [8:0] addr_wall_haz  = {~win_wall, map_h_cnt[4:2], map_v_cnt[4:0]};
    wire [4:0] addr_speed_rom = {1'b0, speed_level};
    wire [4:0] addr_rng_rom   = {~speed_irregular, frame_div4, frame_div1k, frame_div512, frame_div256};

    wire wr_headlight = rom_wr && (rom_addr[15:9] == 7'h00);
    wire wr_explosion = rom_wr && (rom_addr[15:9] == 7'h01);
    wire wr_splash    = rom_wr && (rom_addr[15:9] == 7'h02);
    wire wr_player0   = rom_wr && (rom_addr[15:9] == 7'h03);
    wire wr_player1   = rom_wr && (rom_addr[15:9] == 7'h05);
    wire wr_player2   = rom_wr && (rom_addr[15:9] == 7'h06);
    wire wr_enemy     = rom_wr && (rom_addr[15:9] == 7'h07);
    wire wr_life_icon = rom_wr && (rom_addr[15:9] == 7'h0B);
    wire wr_banner    = rom_wr && (rom_addr[15:9] == 7'h0C);
    wire wr_house     = rom_wr && (rom_addr[15:9] == 7'h0D);
    wire wr_shrub     = rom_wr && (rom_addr[15:9] == 7'h0E);
    wire wr_tree      = rom_wr && (rom_addr[15:9] == 7'h0F);
    wire wr_wall_haz  = rom_wr && (rom_addr[15:9] == 7'h10);
    wire wr_speed_rom = rom_wr && (rom_addr[15:5] == 11'h110);
    wire wr_rng_rom   = rom_wr && (rom_addr[15:5] == 11'h111);

    wire [7:0] dout_headlight, dout_explosion, dout_splash, dout_player0, dout_player1, dout_player2, dout_enemy;
    wire [7:0] dout_life_icon, dout_banner, dout_house, dout_shrub, dout_tree, dout_wall_haz, dout_speed_rom, dout_rng_rom;

    dpram #( 9, 8 ) rom_headlight (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_headlight), .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_headlight), .din_b(8'd0), .dout_b(dout_headlight));
    dpram #( 9, 8 ) rom_explosion (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_explosion), .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_explosion), .din_b(8'd0), .dout_b(dout_explosion));
    dpram #( 9, 8 ) rom_splash    (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_splash),    .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_splash),    .din_b(8'd0), .dout_b(dout_splash));
    dpram #( 9, 8 ) rom_player0   (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_player0),   .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_player),    .din_b(8'd0), .dout_b(dout_player0));
    dpram #( 9, 8 ) rom_player1   (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_player1),   .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_player),    .din_b(8'd0), .dout_b(dout_player1));
    dpram #( 9, 8 ) rom_player2   (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_player2),   .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_player),    .din_b(8'd0), .dout_b(dout_player2));
    dpram #( 9, 8 ) rom_enemy     (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_enemy),     .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_enemy),     .din_b(8'd0), .dout_b(dout_enemy));
    dpram #( 9, 8 ) rom_life_icon (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_life_icon), .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_life_icon), .din_b(8'd0), .dout_b(dout_life_icon));
    dpram #( 9, 8 ) rom_banner    (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_banner),    .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_banner),    .din_b(8'd0), .dout_b(dout_banner));
    dpram #( 9, 8 ) rom_house     (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_house),     .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_house),     .din_b(8'd0), .dout_b(dout_house));
    dpram #( 9, 8 ) rom_shrub     (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_shrub),     .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_shrub),     .din_b(8'd0), .dout_b(dout_shrub));
    dpram #( 9, 8 ) rom_tree      (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_tree),      .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_tree),      .din_b(8'd0), .dout_b(dout_tree));
    dpram #( 9, 8 ) rom_wall_haz  (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_wall_haz),  .addr_a(rom_addr[8:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_wall_haz),  .din_b(8'd0), .dout_b(dout_wall_haz));
    dpram #( 5, 8 ) rom_speed_rom (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_speed_rom), .addr_a(rom_addr[4:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_speed_rom), .din_b(8'd0), .dout_b(dout_speed_rom));
    dpram #( 5, 8 ) rom_rng_rom   (.clk_a(clk_sys), .enable_a(1'b1), .we_a(wr_rng_rom),   .addr_a(rom_addr[4:0]), .din_a(rom_data), .dout_a(), .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(addr_rng_rom),   .din_b(8'd0), .dout_b(dout_rng_rom));

    logic [7:0] reg_player_rom, reg_explosion_rom, reg_splash_rom, reg_headlight_rom, reg_enemy_rom, reg_banner_rom;
    logic [7:0] reg_tree_rom, reg_shrub_rom, reg_house_rom, reg_wall_haz_rom, reg_life_icon_rom;
    logic       lat_player, lat_explo, lat_headlight, lat_house, lat_shrub, lat_tree, lat_wall, lat_pool, lat_slip;
    logic       lat_road, lat_border, lat_offroad;
    logic [7:0] lat_player_y;
    logic [1:0] lat_map_h, lat_enemy_idx;
    logic       lat_map_h0, lat_enemy_hit, lat_enemy_px;
    logic [2:0] lat_h_cnt;
    logic       lat_banner_y, lat_banner_go, lat_banner_coin, lat_blank, lat_dither, lat_life_icon;
    logic [3:0] lat_life_icon_y;
    assign enemy_pixel_on = lat_enemy_hit;

    wire banner_v_win = !v_bit8 && (v_cnt >= 8'h40) && (v_cnt < 8'hC0);

    always_ff @(posedge clk_sys) begin
        if (clk_div == 2'd2) begin
            reg_player_rom    <= (player_sprite_sel == 2'd0) ? dout_player0 : (player_sprite_sel == 2'd1) ? dout_player1 : dout_player2;
            reg_explosion_rom <= dout_explosion;
            reg_splash_rom    <= dout_splash;
            reg_headlight_rom <= dout_headlight;
            reg_enemy_rom     <= dout_enemy;
            reg_banner_rom    <= dout_banner;
            reg_tree_rom      <= dout_tree;
            reg_shrub_rom     <= dout_shrub;
            reg_house_rom     <= dout_house;
            reg_wall_haz_rom  <= dout_wall_haz;
            reg_life_icon_rom <= dout_life_icon;
            speed_rom_q       <= dout_speed_rom;
            rng_rom_r         <= dout_rng_rom;

            lat_player        <= win_player & ~is_exploding;
            lat_explo         <= win_player & is_exploding;
            lat_player_y      <= player_sprite_y;
            lat_headlight     <= player_x_valid && player_y_valid && !player_sprite_y[7] && !is_spinning;
            lat_house         <= win_house;
            lat_shrub         <= win_shrub;
            lat_tree          <= win_tree;
            lat_wall          <= win_wall;
            lat_pool          <= win_pool;
            lat_slip          <= win_slip;
            lat_road          <= is_road;
            lat_border        <= road_border;
            lat_offroad       <= is_offroad;
            lat_map_h         <= map_h_cnt[1:0];
            lat_map_h0        <= map_h_cnt[0];
            lat_enemy_hit     <= (enemy_hit_mask != 4'd0);
            lat_enemy_idx     <= enemy_idx;
            lat_enemy_px      <= enemy_spr_y[0];
            lat_h_cnt         <= h_cnt[2:0];
            lat_banner_y      <= h_cnt[4] & h_cnt[6] & h_cnt[7] & banner_v_win;
            lat_banner_go     <= h_cnt[5] & ~h_bit8 & (extend_banner | no_credit_n) & frame_div16;
            lat_banner_coin   <= ~h_cnt[5] & h_bit8 & ~game_active;
            lat_blank         <= blank_in;
            lat_dither        <= h_cnt[0] ^ v_cnt[0];
            lat_life_icon     <= win_life_icon;
            lat_life_icon_y   <= life_icon_dy[3:0];
        end
    end

    wire [2:0] idx_player_hi  = {1'b1, lat_player_y[1:0]};
    wire [2:0] idx_player_lo  = {1'b0, lat_player_y[1:0]};
    wire [1:0] player_px_code = {reg_player_rom[idx_player_hi], reg_player_rom[idx_player_lo]};
    wire       px_player_body = lat_player && (player_px_code == 2'd1);
    wire       px_player_tire = lat_player && (player_px_code == 2'd2);
    wire       px_player_trim = lat_player && (player_px_code == 2'd3);
    wire       px_player_any  = lat_player && (player_px_code != 2'd0);
    wire       px_explo_bit   = lat_explo && reg_explosion_rom[lat_player_y[2:0]];
    wire       px_explo_any   = px_explo_bit;
    wire       px_explo_red   = px_explo_bit & explo_color_alt;
    wire       px_explo_yel   = px_explo_bit & ~explo_color_alt;
    wire       px_splash      = lat_player && is_spinning && is_water_spin && reg_splash_rom[lat_player_y[2:0]];
    wire       px_headlight   = zone_tunnel && lat_headlight && ({1'b0, lat_player_y} < {1'b0, reg_headlight_rom});

    wire       px_enemy_tire  = lat_enemy_hit && (lat_enemy_px ? reg_enemy_rom[3] : reg_enemy_rom[2]);
    wire       px_enemy_body  = lat_enemy_hit && (lat_enemy_px ? reg_enemy_rom[5] : reg_enemy_rom[4]);
    wire       px_enemy_any   = lat_enemy_hit && (lat_enemy_px ? reg_enemy_rom[7] : reg_enemy_rom[6]);
    wire [2:0] cur_enemy_col  = (lat_enemy_idx == 2'd0) ? enemy0_color : (lat_enemy_idx == 2'd1) ? enemy1_color : enemy2_color;
    wire       px_enemy_blue  = px_enemy_body && (cur_enemy_col == 3'd1);
    wire       px_enemy_mag   = px_enemy_body && (cur_enemy_col == 3'd2);
    wire       px_enemy_green = px_enemy_body && (cur_enemy_col == 3'd3);
    wire       px_enemy_yel   = px_enemy_body && (cur_enemy_col == 3'd4);
    wire       px_enemy_cyan  = px_enemy_body && (cur_enemy_col == 3'd5);

    wire       px_life_red    = lat_life_icon && (lat_life_icon_y[0] ? reg_life_icon_rom[1] : reg_life_icon_rom[0]);
    wire       px_life_white  = lat_life_icon && (lat_life_icon_y[0] ? reg_life_icon_rom[3] : reg_life_icon_rom[2]);
    wire       px_life_any    = px_life_red | px_life_white;

    wire       px_banner_bit  = reg_banner_rom[lat_h_cnt];
    wire       px_banner_go   = lat_banner_y & lat_banner_go & px_banner_bit;
    wire       px_banner_coin = lat_banner_y & lat_banner_coin & px_banner_bit;

    wire [2:0] idx_map_lo     = {1'b0, lat_map_h};
    wire [2:0] idx_map_hi     = {1'b1, lat_map_h};
    wire       tree_bit0      = reg_tree_rom[idx_map_lo];
    wire       tree_bit1      = reg_tree_rom[idx_map_hi];
    wire       shrub_bit0     = reg_shrub_rom[idx_map_lo];
    wire       shrub_bit1     = reg_shrub_rom[idx_map_hi];
    wire [2:0] house_code     = lat_map_h0 ? {reg_house_rom[5], reg_house_rom[3], reg_house_rom[1]} : {reg_house_rom[4], reg_house_rom[2], reg_house_rom[0]};
    wire       wall_haz_bit0  = reg_wall_haz_rom[idx_map_lo];
    wire       wall_haz_bit1  = reg_wall_haz_rom[idx_map_hi];
    wire       px_house_any   = lat_house && (house_code != 3'd0);
    wire       px_house_red   = lat_house && (house_code == 3'd1);
    wire       px_house_mag   = lat_house && (house_code == 3'd2);
    wire       px_house_cyan  = lat_house && (house_code == 3'd3);
    wire       px_house_white = lat_house && (house_code == 3'd4);
    wire       px_grass_green = (lat_tree && !tree_bit1) || (lat_shrub && !shrub_bit0) || (lat_house && house_code == 3'd0) || (lat_offroad && !lat_tree && !lat_shrub && !lat_house && !lat_wall);
    wire       px_foliage_alt = (lat_tree && tree_bit0) || (lat_shrub && shrub_bit1);
    wire       px_shrub_alt   = lat_shrub && shrub_bit1;
    wire       px_shrub_area  = lat_shrub;
    wire       px_wall_red    = lat_wall && wall_haz_bit0;
    wire       px_pool_cyan   = lat_pool && wall_haz_bit1;
    wire       px_slip_cyan   = lat_slip && wall_haz_bit0;

    wire       all_player_area = px_player_any | px_life_any | px_explo_any;
    wire       all_vehicle_area = px_enemy_any | all_player_area;
    wire       cyan_obj_layer  = (px_splash | px_pool_cyan | px_slip_cyan | px_house_cyan) & ~all_vehicle_area;
    wire       scenery_layer   = px_grass_green | px_house_any | px_shrub_area;
    wire       col_red         = ((px_house_red | px_wall_red) & ~all_player_area) | px_player_body | px_banner_go | px_life_red | px_explo_red;
    wire       col_cyan        = px_enemy_cyan | px_banner_coin | cyan_obj_layer;
    wire       any_fg_obj      = px_foliage_alt | scenery_layer | all_vehicle_area | col_red | col_cyan;
    wire       white_road_area = ~any_fg_obj & (lat_road | px_headlight);
    wire       bare_ground     = ~lat_road & ~scenery_layer & ~px_foliage_alt;
    wire       dither_road     = lat_dither & ~all_vehicle_area & lat_road;
    wire       mux_green       = extended_play ? 1'b0            : px_grass_green;
    wire       mux_white       = extended_play ? px_grass_green  : white_road_area;
    wire       mux_blue        = extended_play ? dither_road     : px_shrub_alt;
    wire       mux_yellow      = extended_play ? px_foliage_alt  : bare_ground;
    wire       col_blue        = px_enemy_blue | mux_blue | (extended_play & ~lat_road);
    wire       col_magenta     = px_enemy_mag | px_house_mag;
    wire       col_green       = px_enemy_green | mux_green;
    wire       col_yellow      = px_enemy_yel | mux_yellow | px_explo_yel;
    wire       col_white       = mux_white | px_player_tire | px_enemy_tire | px_house_white | px_life_white | lat_border;
    wire       col_black       = (~px_headlight & zone_tunnel & ~all_player_area) | px_player_trim | (px_life_any & ~px_life_red & ~px_life_white);
    wire       is_bright_white = white_road_area & ~extended_play;

    logic [2:0] rgb_code;
    always_comb begin
        if      (col_red)     rgb_code = 3'b001;
        else if (col_black)   rgb_code = 3'b000;
        else if (col_white)   rgb_code = 3'b111;
        else if (col_cyan)    rgb_code = 3'b110;
        else if (col_yellow)  rgb_code = 3'b101;
        else if (col_green)   rgb_code = 3'b100;
        else if (col_magenta) rgb_code = 3'b011;
        else if (col_blue)    rgb_code = 3'b010;
        else                  rgb_code = 3'b000;
    end

    wire [1:0] color_level = is_bright_white ? 2'b11 : 2'b10;

    always_ff @(posedge clk_sys) begin
        if (frame_tick) begin
            coll_crash <= 1'b0;
            coll_slip  <= 1'b0;
            coll_pool  <= 1'b0;
        end else if (ce_pixel && !lat_blank) begin
            if (px_player_body && (px_enemy_body || !lat_road)) coll_crash <= 1'b1;
            if (px_player_any && px_slip_cyan)                  coll_slip  <= 1'b1;
            if (px_player_any && px_pool_cyan)                  coll_pool  <= 1'b1;
        end
    end

    always_ff @(posedge clk_sys) begin
        if (ce_pixel) begin
            if (lat_blank) begin
                video_r <= 2'b00;
                video_g <= 2'b00;
                video_b <= 2'b00;
            end else begin
                video_r <= rgb_code[0] ? color_level : 2'b00;
                video_g <= rgb_code[2] ? color_level : 2'b00;
                video_b <= rgb_code[1] ? color_level : 2'b00;
            end
            hblank <= h_blank_in;
            vblank <= v_bit8 | v_zone_end;
            hsync  <= (h_coord >= 9'd392) && (h_coord < 9'd424);
            vsync  <= (v_coord >= 9'd252) && (v_coord < 9'd256);
        end
    end

endmodule

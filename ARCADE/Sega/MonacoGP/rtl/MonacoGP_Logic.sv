module MonacoGP_Logic (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic  [1:0] clk_div,
    input  logic        ce_pixel,
    input  logic        line_tick,
    input  logic        frame_tick,

    input  logic  [7:0] h_cnt,
    input  logic  [7:0] v_cnt,
    input  logic        h_bit8,
    input  logic        v_bit8,

    input  logic  [7:0] inputs_in,
    input  logic  [7:0] dip_sw,
    input  logic [15:0] steering_dial,

    input  logic        coll_crash,
    input  logic        coll_slip,
    input  logic        coll_pool,
    input  logic  [7:0] road_right_edge,
    input  logic  [7:0] road_left_edge,
    input  logic  [7:0] rng_rom_data,

    output logic        game_active,
    output logic        has_credit,
    output logic        tilt_clear,
    output logic        gear_high,
    output logic        extended_play,
    output logic        extend_banner,
    output logic        is_spinning,
    output logic        is_water_spin,
    output logic        is_exploding,
    output logic        no_credit_n,

    output logic  [3:0] speed_level,
    output logic  [3:0] explo_frame,
    output logic  [3:0] timer_tens,
    output logic  [3:0] timer_units,
    output logic  [7:0] player_x,
    output logic  [1:0] spare_cars,

    output logic [15:0] score,
    output logic [15:0] highscore0,
    output logic [15:0] highscore1,
    output logic [15:0] highscore2,
    output logic [15:0] highscore3,
    output logic [15:0] highscore4,
    output logic [11:0] total_players,
    output logic [11:0] player_rank,
    output logic  [8:0] score_entries,

    output logic        zone_tunnel,
    output logic        zone_slip,
    output logic        zone_pool,
    output logic        speed_irregular,
    output logic  [9:0] frame_cnt,
    output logic  [9:0] frame_cnt_rise,

    output logic        enemy0_active,
    output logic        enemy1_active,
    output logic        enemy2_active,
    output logic [11:0] enemy0_y,
    output logic [11:0] enemy1_y,
    output logic [11:0] enemy2_y,
    output logic  [7:0] enemy0_x,
    output logic  [7:0] enemy1_x,
    output logic  [7:0] enemy2_x,
    output logic  [2:0] enemy0_color,
    output logic  [2:0] enemy1_color,
    output logic  [2:0] enemy2_color
);

    localparam logic [7:0]  PLAYER_X_START = 8'h00;
    localparam logic [7:0]  PLAYER_X_HOME  = 8'h40;
    localparam logic [14:0] TIMER_LOW_TICKS = 15'd6137;

    logic [9:0] frame_cnt_r = 10'd0;
    logic [9:0] frame_cnt_d = 10'd0;
    assign frame_cnt      = frame_cnt_r;
    assign frame_cnt_rise = frame_cnt_r & ~frame_cnt_d;

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            frame_cnt_r <= 10'd0;
            frame_cnt_d <= 10'd0;
        end else if (frame_tick) begin
            frame_cnt_d <= frame_cnt_r;
            frame_cnt_r <= frame_cnt_r + 10'd1;
        end
    end

    wire frame_div2 = frame_cnt_r[0];
    wire frame_div4 = frame_cnt_r[1];

    logic [7:0]  inputs_r        = 8'hFF;
    logic [7:0]  dip_sw_r        = 8'hFF;
    logic [15:0] steering_dial_r = 16'd0;

    always_ff @(posedge clk_sys) begin
        inputs_r        <= inputs_in;
        dip_sw_r        <= dip_sw;
        steering_dial_r <= steering_dial;
    end

    wire coin_in_n    = inputs_r[0];
    wire test_in_n    = inputs_r[1];
    wire accel_btn    = ~inputs_r[2];
    wire shift_btn    = ~inputs_r[3];
    wire tilt_sw      = ~inputs_r[4];
    wire credit_btn   = ~inputs_r[5];
    wire one_coin_two = ~dip_sw_r[0];

    wire [1:0] pedal_pos  = accel_btn ? 2'd3 : steering_dial_r[15:14];
    wire       pedal_a    = (pedal_pos == 2'd0) || (pedal_pos == 2'd3);
    wire       pedal_b    = (pedal_pos[1] == 1'b0);
    wire       pedal_xor  = pedal_a ^ pedal_b;
    wire       pedal_down = ~pedal_b;
    wire       gas_active = pedal_down & pedal_xor;

    logic gear_high_r = 1'b0;
    logic shift_btn_d = 1'b0;
    assign gear_high  = gear_high_r;

    always_ff @(posedge clk_sys) begin
        shift_btn_d <= shift_btn;
        if (reset)
            gear_high_r <= 1'b0;
        else if (shift_btn && !shift_btn_d)
            gear_high_r <= ~gear_high_r;
    end

    logic       has_credit_r    = 1'b0, game_active_r = 1'b0, second_credit_pend = 1'b0;
    logic [3:0] timer_tens_r    = 4'd0, timer_units_r = 4'd0;
    logic       timer_nonzero_n = 1'b0;
    logic       reached_2000    = 1'b0, extended_play_r = 1'b0;
    logic [3:0] score_1000s     = 4'd0;
    logic       extend_banner_r = 1'b0;
    logic [6:0] banner_timer    = 7'd0;
    logic       tilt_clear_r    = 1'b0;
    logic [9:0] tilt_timer      = 10'd0;
    logic       game_over_cond;

    assign has_credit    = has_credit_r;
    assign game_active   = game_active_r;
    assign timer_tens    = timer_tens_r;
    assign timer_units   = timer_units_r;
    assign extended_play = extended_play_r;
    assign extend_banner = extend_banner_r;
    assign tilt_clear    = tilt_clear_r;
    assign no_credit_n   = ~has_credit_r;

    wire second_credit_avail = ~has_credit_r & second_credit_pend;
    wire second_credit_n     = second_credit_avail ? ~credit_btn : 1'b1;
    wire coin_2p_gate_n      = one_coin_two ? second_credit_n : 1'b1;
    wire coin_or_test_n      = coin_2p_gate_n & test_in_n & coin_in_n;
    wire not_tilted_n        = ~tilt_clear_r;
    wire timeup_no_ext       = ~timer_nonzero_n & ~reached_2000;
    wire game_clear_n        = ~(timeup_no_ext | game_over_cond | tilt_clear_r);
    wire extend_reset_n      = coin_or_test_n & game_clear_n;
    wire extend_set_n        = ~reached_2000 | timer_nonzero_n;

    logic coin_or_test_d = 1'b1, gas_active_d = 1'b0, coin_2p_gate_d = 1'b1, score_1k_bit0_d = 1'b0, extended_play_d = 1'b0, tilt_sw_d = 1'b0;
    logic pulse_2000_pts, pulse_1000_pts;

    logic [14:0] ne555_cnt   = 15'd0;
    logic        timer_clk   = 1'b0, timer_first_sec = 1'b1, timer_clk_d = 1'b0;
    logic [14:0] timer_hi_ticks, timer_hi_first_ticks;

    always_comb begin
        case (dip_sw_r[2:1])
            2'd0:    begin timer_hi_ticks = 15'd7823;  timer_hi_first_ticks = 15'd12419; end
            2'd1:    begin timer_hi_ticks = 15'd9561;  timer_hi_first_ticks = 15'd15182; end
            2'd2:    begin timer_hi_ticks = 15'd11304; timer_hi_first_ticks = 15'd17946; end
            default: begin timer_hi_ticks = 15'd12937; timer_hi_first_ticks = 15'd20536; end
        endcase
    end

    always_ff @(posedge clk_sys) begin
        coin_or_test_d  <= coin_or_test_n;
        gas_active_d    <= gas_active;
        coin_2p_gate_d  <= coin_2p_gate_n;
        extended_play_d <= extended_play_r;
        tilt_sw_d       <= tilt_sw;
        timer_clk_d     <= timer_clk;
        score_1k_bit0_d <= score_1000s[0];
        pulse_2000_pts  <= score_1k_bit0_d && !score_1000s[0] && game_active_r;

        if (!not_tilted_n)
            second_credit_pend <= 1'b0;
        else if (!coin_in_n)
            second_credit_pend <= 1'b1;
        else if (coin_2p_gate_n && !coin_2p_gate_d)
            second_credit_pend <= 1'b0;

        if (!game_clear_n) begin
            has_credit_r  <= 1'b0;
            game_active_r <= 1'b0;
        end else begin
            if (coin_or_test_n && !coin_or_test_d)
                has_credit_r <= 1'b1;
            if (gas_active && !gas_active_d)
                game_active_r <= has_credit_r;
        end

        if (!game_active_r) begin
            timer_clk       <= 1'b0;
            ne555_cnt       <= 15'd0;
            timer_first_sec <= 1'b1;
        end else if (line_tick) begin
            if (ne555_cnt == 15'd0) begin
                if (!timer_clk) begin
                    timer_clk       <= 1'b1;
                    ne555_cnt       <= timer_first_sec ? timer_hi_first_ticks : timer_hi_ticks;
                    timer_first_sec <= 1'b0;
                end else begin
                    timer_clk <= 1'b0;
                    ne555_cnt <= TIMER_LOW_TICKS;
                end
            end else begin
                ne555_cnt <= ne555_cnt - 15'd1;
            end
        end

        if (!coin_or_test_n) begin
            timer_tens_r  <= 4'd9;
            timer_units_r <= 4'd0;
        end else if (tilt_clear_r) begin
            timer_tens_r  <= 4'd0;
            timer_units_r <= 4'd0;
        end else if (timer_clk && !timer_clk_d && timer_nonzero_n) begin
            if (timer_units_r == 4'd0) begin
                timer_units_r <= 4'd9;
                timer_tens_r  <= (timer_tens_r == 4'd0) ? 4'd9 : timer_tens_r - 4'd1;
            end else begin
                timer_units_r <= timer_units_r - 4'd1;
            end
        end

        if (!coin_or_test_n)
            timer_nonzero_n <= 1'b1;
        else if (timer_tens_r == 4'd0 && timer_units_r == 4'd0 && (!timer_clk || !timer_nonzero_n))
            timer_nonzero_n <= 1'b0;
        else if (timer_tens_r != 4'd0 || timer_units_r != 4'd0)
            timer_nonzero_n <= 1'b1;

        if (!extend_reset_n) begin
            reached_2000    <= 1'b0;
            extended_play_r <= 1'b0;
        end else begin
            if (pulse_2000_pts)
                reached_2000 <= 1'b1;
            if (!extend_set_n)
                extended_play_r <= 1'b1;
        end

        if (!coin_or_test_n)
            score_1000s <= 4'd0;
        else if (pulse_1000_pts)
            score_1000s <= score_1000s + 4'd1;

        if (pulse_2000_pts) begin
            extend_banner_r <= 1'b1;
            banner_timer    <= 7'd127;
        end else if (frame_tick && extend_banner_r) begin
            if (banner_timer == 7'd0)
                extend_banner_r <= 1'b0;
            banner_timer <= banner_timer - 7'd1;
        end

        if (tilt_sw && !tilt_sw_d) begin
            tilt_clear_r <= 1'b1;
            tilt_timer   <= 10'd594;
        end else if (frame_tick && tilt_clear_r) begin
            if (tilt_timer == 10'd0)
                tilt_clear_r <= 1'b0;
            tilt_timer <= tilt_timer - 10'd1;
        end

        if (reset) begin
            has_credit_r    <= 1'b0;
            game_active_r   <= 1'b0;
            second_credit_pend <= 1'b0;
            timer_tens_r    <= 4'd0;
            timer_units_r   <= 4'd0;
            timer_nonzero_n <= 1'b0;
            reached_2000    <= 1'b0;
            extended_play_r <= 1'b0;
            score_1000s     <= 4'd0;
            extend_banner_r <= 1'b0;
            tilt_clear_r    <= 1'b0;
            timer_clk       <= 1'b0;
        end
    end

    wire clear_enemies   = ~coin_or_test_n | (extended_play_r & ~extended_play_d);
    assign speed_irregular = score_1000s[3];

    logic [3:0] speed_level_r  = 4'd0;
    logic       is_exploding_r = 1'b0;
    logic       is_spinning_r  = 1'b0;
    assign speed_level  = speed_level_r;
    assign is_exploding = is_exploding_r;
    assign is_spinning  = is_spinning_r;

    wire [3:0] target_speed = is_spinning_r ? 4'd1 : {gear_high_r & pedal_down, pedal_down, pedal_xor, 1'b1};
    wire       accel_tick   = gear_high_r ? frame_cnt_rise[5] : frame_cnt_rise[3];
    wire       decel_tick   = gear_high_r ? frame_cnt_rise[2] : frame_cnt_rise[0];

    always_ff @(posedge clk_sys) begin
        if (reset || !game_active_r || is_exploding_r)
            speed_level_r <= 4'd0;
        else if (frame_tick) begin
            if (accel_tick && speed_level_r < target_speed && speed_level_r != 4'hF)
                speed_level_r <= speed_level_r + 4'd1;
            else if (decel_tick && speed_level_r > target_speed)
                speed_level_r <= speed_level_r - 4'd1;
        end
    end

    logic [3:0] score_div_cnt   = 4'd0;
    logic       score_clk_tap_d = 1'b0, pulse_add_score, score_clk_tap;
    wire        double_score_zone = zone_tunnel | zone_slip;
    wire        score_line_tick   = line_tick && !v_bit8 && (v_cnt == 8'h80 || (double_score_zone && v_cnt == 8'h40));

    always_comb begin
        case (speed_level_r[3:1])
            3'd0:       score_clk_tap = 1'b0;
            3'd1, 3'd2: score_clk_tap = score_div_cnt[3];
            3'd3, 3'd4: score_clk_tap = score_div_cnt[2];
            3'd5, 3'd6: score_clk_tap = score_div_cnt[1];
            default:    score_clk_tap = score_div_cnt[0];
        endcase
    end

    always_ff @(posedge clk_sys) begin
        if (score_line_tick)
            score_div_cnt <= score_div_cnt + 4'd1;
        score_clk_tap_d <= score_clk_tap;
        pulse_add_score <= score_clk_tap && !score_clk_tap_d && game_active_r && !is_exploding_r && !is_spinning_r;
    end

    logic [15:0] score_r       = 16'h0000;
    wire   [3:0] score_100s    = score_r[11:8];
    logic [15:0] highscore_arr [0:4];
    logic [11:0] total_players_r = 12'h000, player_rank_r = 12'h001;
    logic  [8:0] score_entries_r = 9'd0;
    logic        game_active_d   = 1'b0;

    assign score         = score_r;
    assign highscore0    = highscore_arr[0];
    assign highscore1    = highscore_arr[1];
    assign highscore2    = highscore_arr[2];
    assign highscore3    = highscore_arr[3];
    assign highscore4    = highscore_arr[4];
    assign total_players = total_players_r;
    assign player_rank   = player_rank_r;
    assign score_entries = score_entries_r;
    assign zone_slip     = has_credit_r && (score_100s == 4'd2);
    assign zone_pool     = has_credit_r && (score_100s == 4'd4);
    assign zone_tunnel   = has_credit_r && (score_100s == 4'd7);

    function automatic [15:0] bcd_inc(input [15:0] x);
        logic [15:0] y;
        y = x;
        for (int i = 0; i < 4; i++) begin
            if (y[4*i +: 4] == 4'd9)
                y[4*i +: 4] = 4'd0;
            else begin
                y[4*i +: 4] = y[4*i +: 4] + 4'd1;
                break;
            end
        end
        return y;
    endfunction

    function automatic [11:0] bin2bcd(input [8:0] b);
        logic [11:0] r;
        r = 12'd0;
        for (int i = 8; i >= 0; i--) begin
            if (r[3:0]  >= 4'd5) r[3:0]  = r[3:0]  + 4'd3;
            if (r[7:4]  >= 4'd5) r[7:4]  = r[7:4]  + 4'd3;
            if (r[11:8] >= 4'd5) r[11:8] = r[11:8] + 4'd3;
            r = {r[10:0], b[i]};
        end
        return r;
    endfunction

    logic  [9:0] ram_scan_addr  = 10'd0;
    logic        ram_read_valid = 1'b0;
    logic  [8:0] ram_addr_q     = 9'd0;
    logic  [7:0] score_lo_byte  = 8'd0;
    logic  [8:0] higher_scores  = 9'd0;
    logic        score_wr_req   = 1'b0;
    logic  [1:0] score_wr_phase = 2'd0;
    logic [15:0] score_wr_val   = 16'd0;

    wire [8:0] score_ram_addr = (ram_scan_addr < 10'd512) ? ram_scan_addr[8:0] : {score_entries_r[7:0], score_wr_phase[0]};
    wire [7:0] score_ram_din  = score_wr_phase[0] ? score_wr_val[15:8] : score_wr_val[7:0];
    wire       score_ram_we   = (ram_scan_addr == 10'd512) && score_wr_req;
    wire [7:0] score_ram_q;

    dpram #( 9, 8 ) score_table_ram (
        .clk_a    ( clk_sys        ),
        .enable_a ( 1'b1           ),
        .we_a     ( score_ram_we   ),
        .addr_a   ( score_ram_addr ),
        .din_a    ( score_ram_din  ),
        .dout_a   ( score_ram_q    ),
        .clk_b    ( clk_sys        ),
        .enable_b ( 1'b0           ),
        .we_b     ( 1'b0           ),
        .addr_b   ( 9'd0           ),
        .din_b    ( 8'd0           ),
        .dout_b   (                )
    );

    logic score_100s_b3_d = 1'b0;
    wire [15:0] total_players_inc = bcd_inc({4'd0, total_players_r});

    always_ff @(posedge clk_sys) begin
        game_active_d   <= game_active_r;
        score_100s_b3_d <= score_100s[3];
        pulse_1000_pts  <= score_100s_b3_d && !score_100s[3];

        if (!coin_or_test_n || tilt_clear_r)
            score_r <= 16'h0000;
        else if (pulse_add_score)
            score_r <= bcd_inc(score_r);

        if (game_active_r && !game_active_d)
            total_players_r <= total_players_inc[11:0];

        if (!game_active_r && game_active_d) begin
            if (score_entries_r < 9'd256) begin
                score_wr_req <= 1'b1;
                score_wr_val <= score_r;
            end
            if (score_r > highscore_arr[4])
                highscore_arr[4] <= score_r;
            for (int i = 3; i >= 0; i--) begin
                if (score_r > highscore_arr[i]) begin
                    highscore_arr[i + 1] <= highscore_arr[i];
                    highscore_arr[i]     <= score_r;
                end
            end
        end

        ram_read_valid <= 1'b0;
        if (frame_tick) begin
            ram_scan_addr <= 10'd0;
            higher_scores <= 9'd0;
        end else if (ram_scan_addr < 10'd512) begin
            ram_scan_addr  <= ram_scan_addr + 10'd1;
            ram_read_valid <= 1'b1;
            ram_addr_q     <= ram_scan_addr[8:0];
        end else if (score_wr_req) begin
            score_wr_phase <= score_wr_phase + 2'd1;
            if (score_wr_phase == 2'd1) begin
                score_wr_req    <= 1'b0;
                score_wr_phase  <= 2'd0;
                score_entries_r <= score_entries_r + 9'd1;
            end
        end

        if (ram_read_valid) begin
            if (!ram_addr_q[0])
                score_lo_byte <= score_ram_q;
            else if ({1'b0, ram_addr_q[8:1]} < score_entries_r && {score_ram_q, score_lo_byte} > score_r)
                higher_scores <= higher_scores + 9'd1;
        end

        if (ram_scan_addr == 10'd512 && !ram_read_valid)
            player_rank_r <= bin2bcd(higher_scores + 9'd1);

        if (reset) begin
            score_r         <= 16'h0000;
            total_players_r <= 12'h000;
            score_entries_r <= 9'd0;
            score_wr_req    <= 1'b0;
            score_wr_phase  <= 2'd0;
            for (int i = 0; i < 5; i++)
                highscore_arr[i] <= 16'h0000;
        end
    end

    logic [7:0] player_x_r      = PLAYER_X_START;
    logic [1:0] player_state    = 2'd0;
    logic [3:0] explo_cnt       = 4'd0;
    logic [4:0] spin_timer      = 5'd0;
    logic       is_water_spin_r = 1'b0;
    logic [2:0] steer_l_timer   = 3'd0, steer_r_timer = 3'd0;
    logic [7:0] dial_prev       = 8'd0;
    logic [2:0] lives_left      = 3'd0;
    logic       explo_cnt_b3_d  = 1'b0;

    assign player_x       = player_x_r;
    assign explo_frame    = explo_cnt;
    assign is_water_spin  = is_water_spin_r;
    assign game_over_cond = explo_cnt[3] && !explo_cnt_b3_d && (lives_left == 3'd0) && extended_play_r;
    assign spare_cars     = (lives_left > 3'd3) ? 2'd3 : lives_left[1:0];

    logic               enemy_act_arr  [0:2];
    logic signed [11:0] enemy_y_arr    [0:2];
    logic         [7:0] enemy_x_arr    [0:2];
    logic               enemy_dir_arr  [0:2];
    logic         [2:0] enemy_col_arr  [0:2];
    logic         [8:0] enemy_ai_timer [0:2];

    assign enemy0_active = enemy_act_arr[0];
    assign enemy1_active = enemy_act_arr[1];
    assign enemy2_active = enemy_act_arr[2];
    assign enemy0_y      = enemy_y_arr[0];
    assign enemy1_y      = enemy_y_arr[1];
    assign enemy2_y      = enemy_y_arr[2];
    assign enemy0_x      = enemy_x_arr[0];
    assign enemy1_x      = enemy_x_arr[1];
    assign enemy2_x      = enemy_x_arr[2];
    assign enemy0_color  = enemy_col_arr[0];
    assign enemy1_color  = enemy_col_arr[1];
    assign enemy2_color  = enemy_col_arr[2];

    wire        [7:0] dial_delta_u   = steering_dial_r[7:0] - dial_prev;
    wire signed [7:0] dial_delta     = $signed(dial_delta_u);
    logic      [15:0] lfsr_rng       = 16'hACE1;
    wire        [1:0] free_enemy_idx = !enemy_act_arr[0] ? 2'd0 : !enemy_act_arr[1] ? 2'd1 : 2'd2;
    wire              has_free_enemy = !enemy_act_arr[0] || !enemy_act_arr[1] || !enemy_act_arr[2];
    wire        [1:0] spawn_lane     = rng_rom_data[1:0] + free_enemy_idx;
    wire signed [6:0] road_rel_vel   = 7'sd24 - $signed({2'b00, speed_level_r, 1'b0});
    wire signed [6:0] enemy_rel_vel  = speed_irregular ? 7'sd16 : 7'sd12;
    wire signed [8:0] enemy_dy_step  = ({{2{road_rel_vel[6]}}, road_rel_vel} - {{2{enemy_rel_vel[6]}}, enemy_rel_vel}) <<< 2;

    always_ff @(posedge clk_sys) begin
        lfsr_rng       <= {lfsr_rng[14:0], lfsr_rng[15] ^ lfsr_rng[13] ^ lfsr_rng[12] ^ lfsr_rng[10]};
        explo_cnt_b3_d <= explo_cnt[3];

        if (!has_credit_r)
            lives_left <= 3'd0;
        else if (pulse_2000_pts && lives_left != 3'd7)
            lives_left <= lives_left + 3'd1;
        else if (explo_cnt[3] && !explo_cnt_b3_d && lives_left != 3'd0)
            lives_left <= lives_left - 3'd1;

        if (frame_tick) begin
            dial_prev <= steering_dial_r[7:0];
            if (dial_delta > 0)
                steer_r_timer <= 3'd2;
            else if (steer_r_timer != 3'd0)
                steer_r_timer <= steer_r_timer - 3'd1;

            if (dial_delta < 0)
                steer_l_timer <= 3'd2;
            else if (steer_l_timer != 3'd0)
                steer_l_timer <= steer_l_timer - 3'd1;

            if (!game_active_r) begin
                player_state   <= 2'd0;
                player_x_r     <= PLAYER_X_START;
                is_exploding_r <= 1'b0;
                explo_cnt      <= 4'd0;
                is_spinning_r  <= 1'b0;
            end else begin
                if (player_state == 2'd0)
                    player_state <= 2'd1;
                if (player_state == 2'd1 && !is_exploding_r) begin
                    if (player_x_r < PLAYER_X_HOME)
                        player_x_r <= player_x_r + 8'd1;
                    else
                        player_state <= 2'd2;
                end
                if (player_state == 2'd2 && !is_exploding_r) begin
                    if (steer_r_timer != 3'd0 && player_x_r > 8'h00)
                        player_x_r <= player_x_r - 8'd1;
                    if (steer_l_timer != 3'd0 && player_x_r < 8'hD0)
                        player_x_r <= player_x_r + 8'd1;
                end
                if (!is_exploding_r && player_state == 2'd2 && coll_crash) begin
                    is_exploding_r <= 1'b1;
                    explo_cnt      <= 4'd0;
                    is_spinning_r  <= 1'b0;
                end else if (is_exploding_r && frame_cnt_rise[1]) begin
                    explo_cnt <= explo_cnt + 4'd1;
                    if (explo_cnt == 4'hF) begin
                        is_exploding_r <= 1'b0;
                        player_x_r     <= PLAYER_X_START;
                        player_state   <= 2'd1;
                    end
                end
                if (!is_exploding_r && player_state == 2'd2 && (coll_slip || coll_pool)) begin
                    is_spinning_r   <= 1'b1;
                    spin_timer      <= 5'd28;
                    is_water_spin_r <= coll_pool;
                end else if (is_spinning_r) begin
                    if (spin_timer == 5'd0)
                        is_spinning_r <= 1'b0;
                    spin_timer <= spin_timer - 5'd1;
                end
            end

            for (int k = 0; k < 3; k++) begin
                if (enemy_act_arr[k]) begin
                    enemy_y_arr[k] <= enemy_y_arr[k] + 12'(enemy_dy_step);
                    if (enemy_y_arr[k] > 12'sd1460 || enemy_y_arr[k] < -12'sd160)
                        enemy_act_arr[k] <= 1'b0;
                    if (frame_div2 && frame_div4) begin
                        if (enemy_dir_arr[k]) begin
                            if ({1'b0, enemy_x_arr[k]} + 9'd16 >= {1'b0, road_left_edge})
                                enemy_dir_arr[k] <= 1'b0;
                            else
                                enemy_x_arr[k] <= enemy_x_arr[k] + 8'd1;
                        end else begin
                            if (enemy_x_arr[k] <= road_right_edge)
                                enemy_dir_arr[k] <= 1'b1;
                            else
                                enemy_x_arr[k] <= enemy_x_arr[k] - 8'd1;
                        end
                    end
                    if (enemy_ai_timer[k] == 9'd0) begin
                        enemy_ai_timer[k] <= 9'd282;
                        if (lfsr_rng[k])
                            enemy_dir_arr[k] <= ~enemy_dir_arr[k];
                    end else begin
                        enemy_ai_timer[k] <= enemy_ai_timer[k] - 9'd1;
                    end
                end
            end

            if (frame_cnt_r[4:0] == 5'd2 && rng_rom_data[4] && has_free_enemy) begin
                enemy_act_arr[free_enemy_idx]  <= 1'b1;
                enemy_x_arr[free_enemy_idx]    <= road_right_edge + 8'd2 + {2'b00, spawn_lane, 4'd0} + {4'd0, spawn_lane, 2'd0};
                enemy_y_arr[free_enemy_idx]    <= (enemy_dy_step >= 9'sd0) ? -12'sd128 : 12'sd1440;
                enemy_dir_arr[free_enemy_idx]  <= lfsr_rng[3];
                enemy_col_arr[free_enemy_idx]  <= (free_enemy_idx == 2'd0) ? 3'd1 : (free_enemy_idx == 2'd1) ? 3'd3 : 3'd4;
                enemy_ai_timer[free_enemy_idx] <= 9'd282;
            end
        end

        if (clear_enemies || reset) begin
            for (int k = 0; k < 3; k++)
                enemy_act_arr[k] <= 1'b0;
        end
        if (reset) begin
            player_x_r     <= PLAYER_X_START;
            player_state   <= 2'd0;
            is_exploding_r <= 1'b0;
            is_spinning_r  <= 1'b0;
            lives_left     <= 3'd0;
        end
    end

endmodule

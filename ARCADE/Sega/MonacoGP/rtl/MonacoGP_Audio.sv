module MonacoGP_Audio (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic        ce_pixel,
    input  logic        line_tick,

    input  logic        rom_wr,
    input  logic [24:0] rom_addr,
    input  logic  [7:0] rom_data,

    input  logic  [7:0] v_cnt,
    input  logic        frame_div16,
    input  logic        tilt_clear,
    input  logic        game_active,
    input  logic        gear_high,
    input  logic  [3:0] speed_level,
    input  logic        enemy_pixel_on,
    input  logic        extend_banner,
    input  logic        is_exploding,
    input  logic        is_spinning,
    input  logic        zone_slip,

    output logic [15:0] audio_out
);

    wire       wr_sound_rom   = rom_wr && (rom_addr[15:5] == 11'h112);
    wire [4:0] addr_sound_rom = {gear_high, speed_level};
    wire [7:0] dout_sound_rom;

    dpram #( 5, 8 ) rom_sound_prom (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( wr_sound_rom    ),
        .addr_a   ( rom_addr[4:0]   ),
        .din_a    ( rom_data        ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( addr_sound_rom  ),
        .din_b    ( 8'd0            ),
        .dout_b   ( dout_sound_rom  )
    );

    logic enemy_line_det = 1'b0;
    logic enemy_line_lat = 1'b0;

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            enemy_line_det <= 1'b0;
            enemy_line_lat <= 1'b0;
        end else if (line_tick) begin
            enemy_line_lat <= enemy_line_det;
            enemy_line_det <= 1'b0;
        end else if (ce_pixel && enemy_pixel_on) begin
            enemy_line_det <= 1'b1;
        end
    end

    wire extend_tone   = v_cnt[1] & frame_div16 & extend_banner;
    wire player_snd_en = game_active & ~is_exploding;
    wire enemy_snd_en  = enemy_line_lat & game_active;
    wire skid_snd_en   = game_active & ~is_exploding & (is_spinning | zone_slip);

    logic [9:0]  sample_div_cnt = 10'd0;
    wire         sample_tick    = (sample_div_cnt == 10'd595);

    logic [23:0] player_phase = 24'd0;
    logic [23:0] enemy_phase  = 24'd0;
    logic [23:0] skid_phase   = 24'd0;
    logic [15:0] skid_lfo     = 16'd0;
    logic [15:0] noise_lfsr   = 16'h5A3C;
    logic  [3:0] noise_div    = 4'd0;
    logic [15:0] crash_env    = 16'd0;
    logic [11:0] enemy_env    = 12'd0;
    logic        exploding_d  = 1'b0;

    wire [23:0] player_step = gear_high ? (24'd32000 + ({20'd0, speed_level} * 24'd5200))
                                        : (24'd26000 + ({20'd0, speed_level} * 24'd3800));
    wire [23:0] enemy_step  = 24'd45000 + ({20'd0, speed_level} * 24'd1600);
    wire [23:0] skid_step   = 24'd420000 + {9'd0, skid_lfo[15:6], 5'd0};

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            sample_div_cnt <= 10'd0;
            player_phase   <= 24'd0;
            enemy_phase    <= 24'd0;
            skid_phase     <= 24'd0;
            skid_lfo       <= 16'd0;
            noise_lfsr     <= 16'h5A3C;
            noise_div      <= 4'd0;
            crash_env      <= 16'd0;
            enemy_env      <= 12'd0;
            exploding_d    <= 1'b0;
        end else begin
            sample_div_cnt <= sample_tick ? 10'd0 : (sample_div_cnt + 10'd1);

            if (sample_tick) begin
                exploding_d <= is_exploding;
                noise_div   <= (noise_div == 4'd11) ? 4'd0 : (noise_div + 4'd1);
                if (noise_div == 4'd0)
                    noise_lfsr <= {noise_lfsr[14:0], noise_lfsr[15] ^ noise_lfsr[13] ^ noise_lfsr[12] ^ noise_lfsr[10]};

                if (player_snd_en)
                    player_phase <= player_phase + player_step;
                else
                    player_phase <= 24'd0;

                if (enemy_snd_en) begin
                    enemy_phase <= enemy_phase + enemy_step;
                    if (enemy_env < 12'd4000)
                        enemy_env <= enemy_env + 12'd64;
                end else begin
                    if (enemy_env > 12'd32)
                        enemy_env <= enemy_env - 12'd32;
                    else begin
                        enemy_env   <= 12'd0;
                        enemy_phase <= 24'd0;
                    end
                end

                if (skid_snd_en) begin
                    skid_lfo   <= skid_lfo + 16'd320;
                    skid_phase <= skid_phase + skid_step;
                end else begin
                    skid_lfo   <= 16'd0;
                    skid_phase <= 24'd0;
                end

                if (is_exploding && !exploding_d)
                    crash_env <= 16'hFFFF;
                else if (crash_env != 16'd0)
                    crash_env <= crash_env - (crash_env >> 10) - 16'd1;
            end
        end
    end

    wire [7:0] player_tri = player_phase[23] ? ~player_phase[22:15] : player_phase[22:15];
    wire [7:0] enemy_tri  = enemy_phase[23]  ? ~enemy_phase[22:15]  : enemy_phase[22:15];
    wire [7:0] skid_tri   = skid_phase[23]   ? ~skid_phase[22:15]   : skid_phase[22:15];

    wire signed [15:0] player_raw = player_snd_en ? (($signed({1'b0, player_tri}) - 16'sd128) * 16'sd120) : 16'sd0;
    wire signed [15:0] enemy_raw  = (enemy_env != 12'd0) ? ((($signed({1'b0, enemy_tri}) - 16'sd128) * $signed({4'd0, enemy_env})) >>> 6) : 16'sd0;
    wire signed [15:0] skid_raw   = skid_snd_en   ? (($signed({1'b0, skid_tri}) - 16'sd128) * 16'sd80) : 16'sd0;
    wire signed [15:0] noise_s    = $signed({1'b0, noise_lfsr[7:0]}) - 16'sd128;
    wire signed [23:0] crash_mul  = noise_s * $signed({1'b0, crash_env[15:8]});
    wire signed [15:0] crash_raw  = crash_mul[18:3];
    wire signed [15:0] extend_raw = extend_banner ? (extend_tone ? 16'sd8000 : -16'sd8000) : 16'sd0;

    logic signed [17:0] lp_player = 18'sd0;
    logic signed [17:0] lp_crash1 = 18'sd0;
    logic signed [17:0] lp_crash2 = 18'sd0;
    logic signed [17:0] lp_mix    = 18'sd0;

    wire signed [17:0] player_filt = lp_player >>> 2;
    wire signed [17:0] crash_filt  = lp_crash2 >>> 4;
    wire signed [17:0] mix_sum     = player_filt + {{2{enemy_raw[15]}}, enemy_raw} + {{2{skid_raw[15]}}, skid_raw} + crash_filt + {{2{extend_raw[15]}}, extend_raw};
    wire signed [17:0] mix_scaled  = lp_mix    >>> 1;

    always_ff @(posedge clk_sys) begin
        if (reset || tilt_clear) begin
            lp_player <= 18'sd0;
            lp_crash1 <= 18'sd0;
            lp_crash2 <= 18'sd0;
            lp_mix    <= 18'sd0;
            audio_out <= 16'd0;
        end else if (sample_tick) begin
            lp_player <= lp_player - (lp_player >>> 2) + {{2{player_raw[15]}}, player_raw};
            lp_crash1 <= lp_crash1 - (lp_crash1 >>> 2) + {{2{crash_raw[15]}}, crash_raw};
            lp_crash2 <= lp_crash2 - (lp_crash2 >>> 3) + (lp_crash1 >>> 2);
            lp_mix    <= lp_mix    - (lp_mix    >>> 1) + mix_sum;

            if (mix_scaled > 18'sd32767)
                audio_out <= 16'h7FFF;
            else if (mix_scaled < -18'sd32768)
                audio_out <= 16'h8000;
            else
                audio_out <= mix_scaled[15:0];
        end
    end

endmodule

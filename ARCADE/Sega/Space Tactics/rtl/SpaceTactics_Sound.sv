module SpaceTactics_Sound (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic        vblank_pulse,

    input  logic [15:0] cpu_addr,
    input  logic        cpu_mem_wr,
    input  logic  [7:0] audio_ctrl_latch,
    input  logic [63:0] laser_beam_mask,
    input  logic        laser_far_bit,

    output logic [15:0] audio_pcm
);

    localparam logic        [12:0] BBD_PERIOD_TICKS = 13'd5190;
    localparam logic signed [17:0] BBD_FEEDBACK_G   = 18'sd16777;
    localparam logic signed [17:0] BBD_ECHO_GAIN    = 18'sd44115;

    wire       sound_port_wr     = cpu_mem_wr && (cpu_addr[15:12] == 4'h6);
    wire [4:0] sound_trig_strobe = {5{sound_port_wr}} & {
        (cpu_addr[7:4] == 4'hE),
        (cpu_addr[7:4] == 4'hD),
        (cpu_addr[7:4] == 4'hC),
        (cpu_addr[7:4] == 4'hB),
        (cpu_addr[7:4] == 4'hA)
    };

    logic laser_sound_arm = 1'b0;
    always_ff @(posedge clk_sys) begin
        if (reset)
            laser_sound_arm <= 1'b0;
        else if (vblank_pulse)
            laser_sound_arm <= laser_beam_mask[7]  | laser_beam_mask[15] | laser_beam_mask[23] | laser_beam_mask[31] |
                               laser_beam_mask[39] | laser_beam_mask[47] | laser_beam_mask[55] | laser_beam_mask[63];
    end

    wire laser_sound_gate = audio_ctrl_latch[6] && laser_sound_arm && !laser_far_bit;

    logic [9:0]  audio_div_cnt = 10'd0;
    wire         audio_tick    = (audio_div_cnt == 10'd966);

    logic [12:0] bbd_step_cnt   = 13'd0;
    logic [10:0] bbd_addr_ptr   = 11'd0;
    logic  [2:0] bbd_state      = 3'd0;
    logic  [7:0] bbd_low_byte   = 8'd0;
    logic signed [15:0] bbd_read_smp  = 16'sd0;
    logic signed [15:0] bbd_write_smp = 16'sd0;
    logic signed [17:0] bbd_filter_1  = 18'sd0;
    logic signed [17:0] bbd_filter_2  = 18'sd0;
    logic signed [17:0] bbd_filter_3  = 18'sd0;

    wire       bbd_hi_byte = (bbd_state == 3'd3) || (bbd_state == 3'd4) || (bbd_state == 3'd6);
    wire       bbd_ram_we  = (bbd_state == 3'd5) || (bbd_state == 3'd6);
    wire [7:0] bbd_ram_din = bbd_hi_byte ? bbd_write_smp[15:8] : bbd_write_smp[7:0];
    wire [7:0] bbd_ram_dout;

    dpram #( 12, 8 ) ram_bbd_echo (
        .clk_a    ( clk_sys                     ),
        .enable_a ( 1'b1                        ),
        .we_a     ( bbd_ram_we                  ),
        .addr_a   ( {bbd_addr_ptr, bbd_hi_byte} ),
        .din_a    ( bbd_ram_din                 ),
        .dout_a   ( bbd_ram_dout                ),
        .clk_b    ( clk_sys                     ),
        .enable_b ( 1'b0                        ),
        .we_b     ( 1'b0                        ),
        .addr_b   ( 12'd0                       ),
        .din_b    ( 8'd0                        ),
        .dout_b   (                             )
    );

    logic [7:0]  audio_latch_d  = 8'd0;
    logic [4:0]  sound_strobe_d = 5'd0;
    logic        laser_gate_d   = 1'b0;
    logic [15:0] noise_lfsr     = 16'hACE1;
    logic  [3:0] noise_div_cnt  = 4'd0;

    logic [23:0] laser_osc_phase   = 24'd0;
    logic [15:0] laser_env_level   = 16'd0;
    logic [23:0] motor_osc_phase   = 24'd0;
    logic [15:0] bomb_env_level    = 16'd0;
    logic [15:0] explo_env_level   = 16'd0;
    logic [23:0] ufo_osc_phase     = 24'd0;
    logic [15:0] ufo_env_level     = 16'd0;
    logic [23:0] invader_osc_phase = 24'd0;
    logic [15:0] invader_env_level = 16'd0;
    logic [23:0] char_osc_phase    = 24'd0;
    logic [15:0] char_env_level    = 16'd0;

    wire [23:0] laser_freq_step   = 24'd185000 + {4'd0, laser_env_level,   4'd0};
    wire [23:0] ufo_freq_step     = 24'd320000 + {5'd0, ufo_env_level,     3'd0};
    wire [23:0] invader_freq_step = 24'd220000 + {5'd0, invader_env_level, 3'd0};
    wire [23:0] char_freq_step    = 24'd410000 - {6'd0, char_env_level,    2'd0};

    wire trig_ufo     = (audio_ctrl_latch[1] && !audio_latch_d[1]) || (sound_trig_strobe[2] && !sound_strobe_d[2]);
    wire trig_invader = (audio_ctrl_latch[2] && !audio_latch_d[2]) || (sound_trig_strobe[3] && !sound_strobe_d[3]);
    wire trig_explo   = (audio_ctrl_latch[3] && !audio_latch_d[3]) || (sound_trig_strobe[1] && !sound_strobe_d[1]);
    wire trig_bomb    = (audio_ctrl_latch[4] && !audio_latch_d[4]) || (sound_trig_strobe[0] && !sound_strobe_d[0]);
    wire trig_char    = (audio_ctrl_latch[5] && !audio_latch_d[5]) || (sound_trig_strobe[4] && !sound_strobe_d[4]);
    wire trig_laser   = laser_sound_gate && !laser_gate_d;

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            audio_div_cnt     <= 10'd0;
            audio_latch_d     <= 8'd0;
            sound_strobe_d    <= 5'd0;
            laser_gate_d      <= 1'b0;
            noise_lfsr        <= 16'hACE1;
            noise_div_cnt     <= 4'd0;
            laser_osc_phase   <= 24'd0;
            laser_env_level   <= 16'd0;
            motor_osc_phase   <= 24'd0;
            bomb_env_level    <= 16'd0;
            explo_env_level   <= 16'd0;
            ufo_osc_phase     <= 24'd0;
            ufo_env_level     <= 16'd0;
            invader_osc_phase <= 24'd0;
            invader_env_level <= 16'd0;
            char_osc_phase    <= 24'd0;
            char_env_level    <= 16'd0;
        end else begin
            audio_div_cnt  <= audio_tick ? 10'd0 : (audio_div_cnt + 10'd1);
            audio_latch_d  <= audio_ctrl_latch;
            sound_strobe_d <= sound_trig_strobe;
            laser_gate_d   <= laser_sound_gate;

            if (trig_bomb)    bomb_env_level    <= 16'hFFFF;
            if (trig_explo)   explo_env_level   <= 16'hFFFF;
            if (trig_ufo)     ufo_env_level     <= 16'hFFFF;
            if (trig_invader) invader_env_level <= 16'hFFFF;
            if (trig_char)    char_env_level    <= 16'hFFFF;
            if (trig_laser)   laser_env_level   <= 16'hFFFF;

            if (audio_tick) begin
                noise_div_cnt <= (noise_div_cnt == 4'd11) ? 4'd0 : (noise_div_cnt + 4'd1);
                if (noise_div_cnt == 4'd0)
                    noise_lfsr <= {noise_lfsr[14:0], noise_lfsr[15] ^ noise_lfsr[13] ^ noise_lfsr[12] ^ noise_lfsr[10]};

                if (laser_env_level != 16'd0) begin
                    laser_osc_phase <= laser_osc_phase + laser_freq_step;
                    laser_env_level <= laser_env_level - (laser_env_level >> 8) - 16'd1;
                end else begin
                    laser_osc_phase <= 24'd0;
                end

                if (audio_ctrl_latch[6])
                    motor_osc_phase <= motor_osc_phase + 24'd78000;
                else
                    motor_osc_phase <= 24'd0;

                if (bomb_env_level != 16'd0)
                    bomb_env_level <= bomb_env_level - (bomb_env_level >> 9) - 16'd1;

                if (explo_env_level != 16'd0)
                    explo_env_level <= explo_env_level - (explo_env_level >> 10) - 16'd1;

                if (ufo_env_level != 16'd0) begin
                    ufo_osc_phase <= ufo_osc_phase + ufo_freq_step;
                    ufo_env_level <= ufo_env_level - (ufo_env_level >> 9) - 16'd1;
                end else begin
                    ufo_osc_phase <= 24'd0;
                end

                if (invader_env_level != 16'd0) begin
                    invader_osc_phase <= invader_osc_phase + invader_freq_step;
                    invader_env_level <= invader_env_level - (invader_env_level >> 8) - 16'd1;
                end else begin
                    invader_osc_phase <= 24'd0;
                end

                if (char_env_level != 16'd0) begin
                    char_osc_phase <= char_osc_phase + char_freq_step;
                    char_env_level <= char_env_level - (char_env_level >> 7) - 16'd1;
                end else begin
                    char_osc_phase <= 24'd0;
                end
            end
        end
    end

    wire [7:0] laser_tri_wave   = laser_osc_phase[23]   ? ~laser_osc_phase[22:15]   : laser_osc_phase[22:15];
    wire [7:0] motor_tri_wave   = motor_osc_phase[23]   ? ~motor_osc_phase[22:15]   : motor_osc_phase[22:15];
    wire [7:0] ufo_tri_wave     = ufo_osc_phase[23]     ? ~ufo_osc_phase[22:15]     : ufo_osc_phase[22:15];
    wire [7:0] invader_tri_wave = invader_osc_phase[23] ? ~invader_osc_phase[22:15] : invader_osc_phase[22:15];
    wire [7:0] char_tri_wave    = char_osc_phase[23]    ? ~char_osc_phase[22:15]    : char_osc_phase[22:15];

    wire signed [15:0] noise_signed = $signed({1'b0, noise_lfsr[7:0]}) - 16'sd128;
    wire signed [23:0] laser_prod   = ($signed({1'b0, laser_tri_wave})   - 16'sd128) * $signed({1'b0, laser_env_level[15:8]});
    wire signed [23:0] bomb_prod    = noise_signed * $signed({1'b0, bomb_env_level[15:8]});
    wire signed [23:0] explo_prod   = noise_signed * $signed({1'b0, explo_env_level[15:8]});
    wire signed [23:0] ufo_prod     = ($signed({1'b0, ufo_tri_wave})     - 16'sd128) * $signed({1'b0, ufo_env_level[15:8]});
    wire signed [23:0] invader_prod = ($signed({1'b0, invader_tri_wave}) - 16'sd128) * $signed({1'b0, invader_env_level[15:8]});
    wire signed [23:0] char_prod    = ($signed({1'b0, char_tri_wave})    - 16'sd128) * $signed({1'b0, char_env_level[15:8]});

    wire signed [15:0] voice_laser   = (laser_env_level != 16'd0)   ? laser_prod[17:2]   : 16'sd0;
    wire signed [15:0] voice_motor   = audio_ctrl_latch[6]          ? (($signed({1'b0, motor_tri_wave}) - 16'sd128) * 16'sd14) : 16'sd0;
    wire signed [15:0] voice_bomb    = (bomb_env_level != 16'd0)    ? bomb_prod[17:2]    : 16'sd0;
    wire signed [15:0] voice_explo   = (explo_env_level != 16'd0)   ? explo_prod[17:2]   : 16'sd0;
    wire signed [15:0] voice_ufo     = (ufo_env_level != 16'd0)     ? ufo_prod[17:2]     : 16'sd0;
    wire signed [15:0] voice_invader = (invader_env_level != 16'd0) ? invader_prod[17:2] : 16'sd0;
    wire signed [15:0] voice_char    = (char_env_level != 16'd0)    ? char_prod[17:2]    : 16'sd0;

    logic signed [17:0] lpf_explo_s1 = 18'sd0;
    logic signed [17:0] lpf_explo_s2 = 18'sd0;
    logic signed [17:0] lpf_motor    = 18'sd0;

    wire signed [17:0] explo_filtered  = lpf_explo_s2 >>> 3;
    wire signed [17:0] motor_filtered  = lpf_motor    >>> 2;
    wire signed [17:0] dry_bus_sum     = {{2{voice_laser[15]}}, voice_laser} + motor_filtered + explo_filtered +
                                         {{2{voice_ufo[15]}}, voice_ufo} + {{2{voice_invader[15]}}, voice_invader} + {{2{voice_char[15]}}, voice_char};
    wire signed [17:0] reverb_send_bus = {{2{voice_laser[15]}}, voice_laser} + explo_filtered + {{2{voice_ufo[15]}}, voice_ufo};

    wire signed [35:0] bbd_fb_mul      = bbd_filter_3 * BBD_FEEDBACK_G;
    wire signed [17:0] bbd_input_sum   = reverb_send_bus + bbd_fb_mul[32:15];

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            bbd_step_cnt  <= 13'd0;
            bbd_addr_ptr  <= 11'd0;
            bbd_state     <= 3'd0;
            bbd_low_byte  <= 8'd0;
            bbd_read_smp  <= 16'sd0;
            bbd_write_smp <= 16'sd0;
            bbd_filter_1  <= 18'sd0;
            bbd_filter_2  <= 18'sd0;
            bbd_filter_3  <= 18'sd0;
            lpf_explo_s1  <= 18'sd0;
            lpf_explo_s2  <= 18'sd0;
            lpf_motor     <= 18'sd0;
        end else begin
            bbd_step_cnt <= (bbd_step_cnt == BBD_PERIOD_TICKS) ? 13'd0 : (bbd_step_cnt + 13'd1);
            case (bbd_state)
                3'd0: if (bbd_step_cnt == 13'd0) bbd_state <= 3'd1;
                3'd2: begin
                    bbd_low_byte <= bbd_ram_dout;
                    bbd_state    <= 3'd3;
                end
                3'd4: begin
                    bbd_read_smp  <= {bbd_ram_dout, bbd_low_byte};
                    bbd_write_smp <= (bbd_input_sum > 18'sd32767) ? 16'sd32767 : (bbd_input_sum < -18'sd32767) ? -16'sd32767 : bbd_input_sum[15:0];
                    bbd_state     <= 3'd5;
                end
                3'd7: begin
                    bbd_addr_ptr <= bbd_addr_ptr + 11'd1;
                    bbd_state    <= 3'd0;
                end
                default: bbd_state <= bbd_state + 3'd1;
            endcase

            if (audio_tick) begin
                lpf_motor    <= lpf_motor    - (lpf_motor    >>> 2) + {{2{voice_motor[15]}}, voice_motor};
                lpf_explo_s1 <= lpf_explo_s1 - (lpf_explo_s1 >>> 2) + {{2{voice_bomb[15]}}, voice_bomb} + {{2{voice_explo[15]}}, voice_explo};
                lpf_explo_s2 <= lpf_explo_s2 - (lpf_explo_s2 >>> 3) + (lpf_explo_s1 >>> 2);

                bbd_filter_1 <= bbd_filter_1 + (($signed({{2{bbd_read_smp[15]}}, bbd_read_smp}) - bbd_filter_1) >>> 2);
                bbd_filter_2 <= bbd_filter_2 + ((bbd_filter_1 - bbd_filter_2) >>> 2);
                bbd_filter_3 <= bbd_filter_3 + ((bbd_filter_2 - bbd_filter_3) >>> 2);
            end
        end
    end

    wire signed [35:0] wet_echo_mul     = bbd_filter_3 * BBD_ECHO_GAIN;
    wire signed [18:0] wet_echo_scaled  = wet_echo_mul[33:15];
    wire signed [18:0] master_mix_sum   = {dry_bus_sum[17], dry_bus_sum} + wet_echo_scaled;
    wire               sound_shunt_en   = audio_ctrl_latch[0] || !audio_ctrl_latch[7];
    wire signed [18:0] master_mix_shunt = sound_shunt_en ? ((master_mix_sum >>> 4) + (master_mix_sum >>> 5)) : master_mix_sum;

    logic signed [23:0] dc_block_acc = 24'sd0;
    wire  signed [18:0] dc_offset    = dc_block_acc[23:5];
    wire  signed [18:0] audio_clean  = master_mix_shunt - dc_offset;

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            dc_block_acc <= 24'sd0;
            audio_pcm    <= 16'd0;
        end else if (audio_tick) begin
            dc_block_acc <= dc_block_acc + {{5{audio_clean[18]}}, audio_clean};
            if (audio_clean > 19'sd32767)
                audio_pcm <= 16'h7FFF;
            else if (audio_clean < -19'sd32768)
                audio_pcm <= 16'h8000;
            else
                audio_pcm <= audio_clean[15:0];
        end
    end

endmodule

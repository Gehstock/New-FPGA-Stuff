//module dragrace_audio (
//    input  logic        clk_12m096,
//    input  logic        rst_n,
//    input  logic        ce_pixel,
//    input  logic        hsync,
//    input  logic        vsync,
//    input  logic [4:0]  motor1_data,
//    input  logic [4:0]  motor2_data,
//    input  logic        motor1_en,
//    input  logic        motor2_en,
//    input  logic        screech1_en,
//    input  logic        screech2_en,
//    input  logic        explode1_en,
//    input  logic        explode2_en,
//    input  logic        klexpl1_en,
//    input  logic        klexpl2_en,
//    input  logic        lotone_en,
//    input  logic        hitone_en,
//    input  logic        attract_en,
//    output logic [15:0] audio_l,
//    output logic [15:0] audio_r
//);
//
//    logic hsync_d, vsync_d;
//    logic [5:0] v_div;
//    logic [15:0] lfsr;
//
//    always_ff @(posedge clk_12m096 or negedge rst_n) begin
//        if (!rst_n) begin
//            hsync_d <= 1'b0;
//            vsync_d <= 1'b0;
//            v_div   <= 6'd0;
//            lfsr    <= 16'h0001;
//        end else if (ce_pixel) begin
//            hsync_d <= hsync;
//            vsync_d <= vsync;
//            if (hsync && !hsync_d) begin
//                v_div <= v_div + 6'd1;
//                if (v_div[0]) begin
//                    if (!attract_en)
//                        lfsr <= 16'h0001;
//                    else
//                        lfsr <= {lfsr[14:0], ~(lfsr[0] ^ lfsr[14])};
//                end
//            end
//        end
//    end
//
//    wire lotone_sq = v_div[5];
//    wire hitone_sq = v_div[2];
//
//    logic [7:0] m1_ramp, m2_ramp;
//
//    always_ff @(posedge clk_12m096 or negedge rst_n) begin
//        if (!rst_n) begin
//            m1_ramp <= 8'd0;
//            m2_ramp <= 8'd0;
//        end else if (ce_pixel && vsync && !vsync_d) begin
//            if (m1_ramp < {motor1_data, 3'd0})
//                m1_ramp <= m1_ramp + 8'd3;
//            else if (m1_ramp > {motor1_data, 3'd0})
//                m1_ramp <= m1_ramp - 8'd2;
//
//            if (m2_ramp < {motor2_data, 3'd0})
//                m2_ramp <= m2_ramp + 8'd3;
//            else if (m2_ramp > {motor2_data, 3'd0})
//                m2_ramp <= m2_ramp - 8'd2;
//        end
//    end
//
//    logic [15:0] m1_cnt, m2_cnt;
//    logic [3:0]  m1_mod12, m2_mod12;
//    wire [15:0] m1_reload = 16'd32000 - {3'd0, m1_ramp, 5'd0};
//    wire [15:0] m2_reload = 16'd30800 - {3'd0, m2_ramp, 5'd0};
//
//    always_ff @(posedge clk_12m096 or negedge rst_n) begin
//        if (!rst_n) begin
//            m1_cnt   <= 16'd0;
//            m1_mod12 <= 4'd0;
//            m2_cnt   <= 16'd0;
//            m2_mod12 <= 4'd0;
//        end else if (ce_pixel) begin
//            if (m1_cnt >= m1_reload) begin
//                m1_cnt   <= 16'd0;
//                m1_mod12 <= (m1_mod12 == 4'd11) ? 4'd0 : (m1_mod12 + 4'd1);
//            end else begin
//                m1_cnt <= m1_cnt + 16'd1;
//            end
//
//            if (m2_cnt >= m2_reload) begin
//                m2_cnt   <= 16'd0;
//                m2_mod12 <= (m2_mod12 == 4'd11) ? 4'd0 : (m2_mod12 + 4'd1);
//            end else begin
//                m2_cnt <= m2_cnt + 16'd1;
//            end
//        end
//    end
//
//    wire [1:0] m1_sum = {1'b0, (m1_mod12 < 4'd6)} + {1'b0, (m1_mod12[1:0] < 2'd2)} + {1'b0, ((m1_mod12 % 4'd3) == 4'd0)};
//    wire [1:0] m2_sum = {1'b0, (m2_mod12 < 4'd6)} + {1'b0, (m2_mod12[1:0] < 2'd2)} + {1'b0, ((m2_mod12 % 4'd3) == 4'd0)};
//
//    logic [13:0] screech_cnt;
//    logic        screech_sq;
//
//    always_ff @(posedge clk_12m096 or negedge rst_n) begin
//        if (!rst_n) begin
//            screech_cnt <= 14'd0;
//            screech_sq  <= 1'b0;
//        end else if (ce_pixel) begin
//            if (screech_cnt >= (lfsr[15] ? 14'd4800 : 14'd3220)) begin
//                screech_cnt <= 14'd0;
//                screech_sq  <= ~screech_sq;
//            end else begin
//                screech_cnt <= screech_cnt + 14'd1;
//            end
//        end
//    end
//
//    logic [8:0] exp1_env, exp2_env;
//    logic       exp1_d, exp2_d;
//
//    always_ff @(posedge clk_12m096 or negedge rst_n) begin
//        if (!rst_n) begin
//            exp1_env <= 9'd0;
//            exp2_env <= 9'd0;
//            exp1_d   <= 1'b0;
//            exp2_d   <= 1'b0;
//        end else if (ce_pixel) begin
//            exp1_d <= explode1_en;
//            exp2_d <= explode2_en;
//
//            if (!attract_en || !klexpl1_en) begin
//                exp1_env <= 9'd0;
//            end else if (explode1_en && !exp1_d) begin
//                exp1_env <= 9'd380;
//            end else if (vsync && !vsync_d && exp1_env != 9'd0) begin
//                exp1_env <= (exp1_env > 9'd8) ? (exp1_env - 9'd8) : 9'd0;
//            end
//
//            if (!attract_en || !klexpl2_en) begin
//                exp2_env <= 9'd0;
//            end else if (explode2_en && !exp2_d) begin
//                exp2_env <= 9'd380;
//            end else if (vsync && !vsync_d && exp2_env != 9'd0) begin
//                exp2_env <= (exp2_env > 9'd8) ? (exp2_env - 9'd8) : 9'd0;
//            end
//        end
//    end
//
//    logic [15:0] exp1_filt, exp2_filt;
//    wire  [15:0] exp1_raw = lfsr[15] ? {1'b0, exp1_env, 6'd0} : 16'd0;
//    wire  [15:0] exp2_raw = lfsr[15] ? {1'b0, exp2_env, 6'd0} : 16'd0;
//
//    always_ff @(posedge clk_12m096 or negedge rst_n) begin
//        if (!rst_n) begin
//            exp1_filt <= 16'd0;
//            exp2_filt <= 16'd0;
//        end else if (ce_pixel && hsync && !hsync_d) begin
//            exp1_filt <= exp1_filt - (exp1_filt >> 3) + (exp1_raw >> 3);
//            exp2_filt <= exp2_filt - (exp2_filt >> 3) + (exp2_raw >> 3);
//        end
//    end
//
//    wire [15:0] tone_pcm = (lotone_en && lotone_sq ? 16'd5000 : 16'd0) +
//                           (hitone_en && hitone_sq ? 16'd5000 : 16'd0);
//
//    wire [15:0] m1_pcm   = motor1_en ? {1'd0, m1_sum, 13'd0} : 16'd0;
//    wire [15:0] m2_pcm   = motor2_en ? {1'd0, m2_sum, 13'd0} : 16'd0;
//
//    wire [15:0] sc1_pcm  = (screech1_en && screech_sq) ? 16'd2200 : 16'd0;
//    wire [15:0] sc2_pcm  = (screech2_en && screech_sq) ? 16'd2200 : 16'd0;
//
//    assign audio_l = attract_en ? (tone_pcm + m1_pcm + sc1_pcm + exp1_filt) : 16'd0;
//    assign audio_r = attract_en ? (tone_pcm + m2_pcm + sc2_pcm + exp2_filt) : 16'd0;
//
//endmodule

module dragrace_audio (
    input  logic        clk_12m096,
    input  logic        rst_n,
    input  logic        ce_pixel,
    input  logic        hsync,
    input  logic        vsync,
    input  logic [4:0]  motor1_data,
    input  logic [4:0]  motor2_data,
    input  logic        motor1_en,
    input  logic        motor2_en,
    input  logic        screech1_en,
    input  logic        screech2_en,
    input  logic        explode1_en,
    input  logic        explode2_en,
    input  logic        klexpl1_en,
    input  logic        klexpl2_en,
    input  logic        lotone_en,
    input  logic        hitone_en,
    input  logic        attract_en,
    output logic [15:0] audio_l,
    output logic [15:0] audio_r
);

    logic hsync_d, vsync_d;
    logic [5:0] v_div;
    logic [15:0] lfsr_4v;
    logic [15:0] lfsr_fast;

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            hsync_d   <= 1'b0;
            vsync_d   <= 1'b0;
            v_div     <= 6'd0;
            lfsr_4v   <= 16'h0001;
            lfsr_fast <= 16'hACE1;
        end else if (ce_pixel) begin
            hsync_d <= hsync;
            vsync_d <= vsync;

            if (hsync && !hsync_d) begin
                v_div     <= v_div + 6'd1;
                lfsr_fast <= {lfsr_fast[14:0], lfsr_fast[15] ^ lfsr_fast[13] ^ lfsr_fast[12] ^ lfsr_fast[10]};

                if (v_div[0]) begin
                    if (!attract_en)
                        lfsr_4v <= 16'h0001;
                    else
                        lfsr_4v <= {lfsr_4v[14:0], ~(lfsr_4v[0] ^ lfsr_4v[14])};
                end
            end
        end
    end

    wire lotone_sq = v_div[5];
    wire hitone_sq = v_div[2];

    logic [7:0] m1_ramp, m2_ramp;

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            m1_ramp <= 8'd0;
            m2_ramp <= 8'd0;
        end else if (ce_pixel && vsync && !vsync_d) begin
            if (m1_ramp < {motor1_data, 3'd0})
                m1_ramp <= m1_ramp + 8'd3;
            else if (m1_ramp > {motor1_data, 3'd0})
                m1_ramp <= m1_ramp - 8'd2;

            if (m2_ramp < {motor2_data, 3'd0})
                m2_ramp <= m2_ramp + 8'd3;
            else if (m2_ramp > {motor2_data, 3'd0})
                m2_ramp <= m2_ramp - 8'd2;
        end
    end

    logic [15:0] m1_cnt, m2_cnt;
    logic [3:0]  m1_mod12, m2_mod12;
    wire [15:0] m1_reload = 16'd32000 - {3'd0, m1_ramp, 5'd0};
    wire [15:0] m2_reload = 16'd30800 - {3'd0, m2_ramp, 5'd0};

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            m1_cnt   <= 16'd0;
            m1_mod12 <= 4'd0;
            m2_cnt   <= 16'd0;
            m2_mod12 <= 4'd0;
        end else if (ce_pixel) begin
            if (m1_cnt >= m1_reload) begin
                m1_cnt   <= 16'd0;
                m1_mod12 <= (m1_mod12 == 4'd11) ? 4'd0 : (m1_mod12 + 4'd1);
            end else begin
                m1_cnt <= m1_cnt + 16'd1;
            end

            if (m2_cnt >= m2_reload) begin
                m2_cnt   <= 16'd0;
                m2_mod12 <= (m2_mod12 == 4'd11) ? 4'd0 : (m2_mod12 + 4'd1);
            end else begin
                m2_cnt <= m2_cnt + 16'd1;
            end
        end
    end

    wire [1:0] m1_sum = {1'b0, (m1_mod12 < 4'd6)} + {1'b0, (m1_mod12[1:0] < 2'd2)} + {1'b0, ((m1_mod12 % 4'd3) == 4'd0)};
    wire [1:0] m2_sum = {1'b0, (m2_mod12 < 4'd6)} + {1'b0, (m2_mod12[1:0] < 2'd2)} + {1'b0, ((m2_mod12 % 4'd3) == 4'd0)};
    logic [10:0] sc1_fm, sc2_fm;

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            sc1_fm <= 11'd512;
            sc2_fm <= 11'd512;
        end else if (ce_pixel && hsync && !hsync_d) begin
            sc1_fm <= sc1_fm - (sc1_fm >> 3) + {3'd0, lfsr_fast[7:0]};
            sc2_fm <= sc2_fm - (sc2_fm >> 3) + {3'd0, lfsr_fast[15:8]};
        end
    end

    logic [12:0] sc1_cnt, sc2_cnt;
    logic        sc1_sq, sc2_sq;

    wire [12:0] sc1_reload = 13'd1550 + {2'd0, sc1_fm};
    wire [12:0] sc2_reload = 13'd1620 + {2'd0, sc2_fm};

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            sc1_cnt <= 13'd0;
            sc1_sq  <= 1'b0;
            sc2_cnt <= 13'd0;
            sc2_sq  <= 1'b0;
        end else if (ce_pixel) begin
            if (sc1_cnt >= sc1_reload) begin
                sc1_cnt <= 13'd0;
                sc1_sq  <= ~sc1_sq;
            end else begin
                sc1_cnt <= sc1_cnt + 13'd1;
            end

            if (sc2_cnt >= sc2_reload) begin
                sc2_cnt <= 13'd0;
                sc2_sq  <= ~sc2_sq;
            end else begin
                sc2_cnt <= sc2_cnt + 13'd1;
            end
        end
    end

    logic [12:0] sc1_lp, sc2_lp;
    wire  [12:0] sc1_in = screech1_en ? (sc1_sq ? (lfsr_fast[0] ? 13'd4600 : 13'd3600) : 13'd0) : 13'd0;
    wire  [12:0] sc2_in = screech2_en ? (sc2_sq ? (lfsr_fast[1] ? 13'd4600 : 13'd3600) : 13'd0) : 13'd0;

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            sc1_lp <= 13'd0;
            sc2_lp <= 13'd0;
        end else if (ce_pixel && hsync && !hsync_d) begin
            sc1_lp <= sc1_lp - (sc1_lp >> 2) + (sc1_in >> 2);
            sc2_lp <= sc2_lp - (sc2_lp >> 2) + (sc2_in >> 2);
        end
    end

    wire [15:0] sc1_pcm = (sc1_in > sc1_lp) ? {3'd0, (sc1_in - sc1_lp)} : 16'd0;
    wire [15:0] sc2_pcm = (sc2_in > sc2_lp) ? {3'd0, (sc2_in - sc2_lp)} : 16'd0;
    logic [10:0] exp1_env, exp2_env;
    logic        exp1_d, exp2_d;

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            exp1_env <= 11'd0;
            exp2_env <= 11'd0;
            exp1_d   <= 1'b0;
            exp2_d   <= 1'b0;
        end else if (ce_pixel) begin
            exp1_d <= explode1_en;
            exp2_d <= explode2_en;

            if (!attract_en || !klexpl1_en) begin
                exp1_env <= 11'd0;
            end else if (explode1_en && !exp1_d) begin
                exp1_env <= 11'd1800;
            end else if (vsync && !vsync_d && exp1_env != 11'd0) begin
                exp1_env <= exp1_env - ((exp1_env >> 5) + 11'd1);
            end

            if (!attract_en || !klexpl2_en) begin
                exp2_env <= 11'd0;
            end else if (explode2_en && !exp2_d) begin
                exp2_env <= 11'd1800;
            end else if (vsync && !vsync_d && exp2_env != 11'd0) begin
                exp2_env <= exp2_env - ((exp2_env >> 5) + 11'd1);
            end
        end
    end

    logic [15:0] exp1_lp1, exp1_lp2;
    logic [15:0] exp2_lp1, exp2_lp2;

    wire [15:0] exp1_noise = (lfsr_4v[15] ? {1'b0, exp1_env, 4'd0} : 16'd0) +
                             (lfsr_fast[3] ? {3'd0, exp1_env, 2'd0} : 16'd0);
    wire [15:0] exp2_noise = (lfsr_4v[11] ? {1'b0, exp2_env, 4'd0} : 16'd0) +
                             (lfsr_fast[7] ? {3'd0, exp2_env, 2'd0} : 16'd0);

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            exp1_lp1 <= 16'd0;
            exp1_lp2 <= 16'd0;
            exp2_lp1 <= 16'd0;
            exp2_lp2 <= 16'd0;
        end else if (ce_pixel && hsync && !hsync_d) begin
            exp1_lp1 <= exp1_lp1 - (exp1_lp1 >> 3) + (exp1_noise >> 3);
            exp1_lp2 <= exp1_lp2 - (exp1_lp2 >> 4) + (exp1_lp1 >> 4);

            exp2_lp1 <= exp2_lp1 - (exp2_lp1 >> 3) + (exp2_noise >> 3);
            exp2_lp2 <= exp2_lp2 - (exp2_lp2 >> 4) + (exp2_lp1 >> 4);
        end
    end

    wire [15:0] exp1_pcm = exp1_lp2 + (exp1_lp1 >> 2);
    wire [15:0] exp2_pcm = exp2_lp2 + (exp2_lp1 >> 2);
    wire [15:0] tone_pcm = (lotone_en && lotone_sq ? 16'd5000 : 16'd0) +
                           (hitone_en && hitone_sq ? 16'd5000 : 16'd0);

    wire [15:0] m1_pcm   = motor1_en ? {1'd0, m1_sum, 13'd0} : 16'd0;
    wire [15:0] m2_pcm   = motor2_en ? {1'd0, m2_sum, 13'd0} : 16'd0;

    assign audio_l = attract_en ? (tone_pcm + m1_pcm + sc1_pcm + exp1_pcm) : 16'd0;
    assign audio_r = attract_en ? (tone_pcm + m2_pcm + sc2_pcm + exp2_pcm) : 16'd0;

endmodule


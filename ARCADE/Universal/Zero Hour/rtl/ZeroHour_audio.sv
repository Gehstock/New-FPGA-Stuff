module ZeroHour_audio (
    input  wire       clk_cpu,
    input  wire       rst_n,
    input  wire       core_mod,
    input  wire [7:0] outlatch0,
    input  wire [7:0] outlatch1,
    input  wire [7:0] rc_beep_freq,
    output reg  [7:0] audio_out
);

    wire sound_on  = outlatch1[2:2];
    wire dac_bit   = outlatch1[3:3];
    wire thrust_on = !core_mod && outlatch1[1:1];

    reg [7:0] l0_prev;
    reg       l1_4_prev;
    wire [7:0] l0_trig   = outlatch0 & ~l0_prev;
    wire       coin_trig = outlatch1[4:4] & ~l1_4_prev;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            l0_prev   <= 8'd0;
            l1_4_prev <= 1'b0;
        end else begin
            l0_prev   <= outlatch0;
            l1_4_prev <= outlatch1[4:4];
        end
    end

    // Oben rechts im Plan: CD4020 Binärzähler (liefert Phi1, Phi2, Phi4, Phi12)
    // und CD4006 18-Bit Schieberegister (IC11) für das Hardware-Rauschen
    reg [15:0] cd4020;
    reg [17:0] cd4006;

    wire phi1  = cd4020[8];
    wire phi2  = cd4020[9];
    wire phi4  = cd4020[10];
    wire phi12 = cd4020[13];

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            cd4020 <= 16'd0;
            cd4006 <= 18'h3FFFF;
        end else begin
            cd4020 <= cd4020 + 16'd1;
            // CD4006 wird vom Zähler getaktet (Feedback Pin 17 ^ Pin 10)
            if (cd4020[6:0] == 7'd0) begin
                cd4006 <= {cd4006[16:0], cd4006[17] ^ cd4006[10]};
            end
        end
    end

    // Pin 1 (IC6 LM3900 + IC17 NE555 + Phi12-Modulation): Spielerschuss
    reg [18:0] shoot_env;
    reg [15:0] shoot_cnt;
    reg        shoot_out;
    wire [15:0] shoot_period = 16'd850 + ({8'd0, ~shoot_env[18:11]} * 16'd22) + (phi12 ? 16'd40 : 16'd0);

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            shoot_env <= 19'd0;
            shoot_cnt <= 16'd0;
            shoot_out <= 1'b0;
        end else begin
            if (l0_trig[0:0]) begin
                shoot_env <= 19'h7FFFF;
                shoot_cnt <= 16'd0;
            end else if (shoot_env != 19'd0) begin
                shoot_env <= shoot_env - 19'd1;
                if (shoot_cnt >= shoot_period) begin
                    shoot_cnt <= 16'd0;
                    shoot_out <= ~shoot_out;
                end else begin
                    shoot_cnt <= shoot_cnt + 16'd1;
                end
            end else begin
                shoot_out <= 1'b0;
            end
        end
    end

    // Pin 10 / Pin 3 (IC11 CD4006 + Phi4-Zerhacker + RC-Entladung): Asteroid Hit 1 & 2
    reg [19:0] hit_env;
    reg [11:0] hit_cnt;
    reg        hit_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            hit_env <= 20'd0;
            hit_cnt <= 12'd0;
            hit_out <= 1'b0;
        end else begin
            if (l0_trig[1:1] || l0_trig[2:2]) begin
                hit_env <= 20'hFFFFF;
            end else if (hit_env != 20'd0) begin
                hit_env <= hit_env - 20'd1;
                if (hit_cnt >= 12'd1900) begin
                    hit_cnt <= 12'd0;
                    hit_out <= cd4006[0] ^ phi4;
                end else begin
                    hit_cnt <= hit_cnt + 12'd1;
                end
            end else begin
                hit_out <= 1'b0;
            end
        end
    end

    // Pin 2 / Pin 7 (IC9 NE555 VCO + Phi4-Modulation): Sinkflug / UFO-Heulen
    reg [19:0] desc_env;
    reg [15:0] desc_cnt;
    reg        desc_out;
    wire [15:0] desc_period = 16'd1800 + ({8'd0, ~desc_env[19:12]} << 4) + (phi4 ? 16'd180 : 16'd0);

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            desc_env <= 20'd0;
            desc_cnt <= 16'd0;
            desc_out <= 1'b0;
        end else begin
            if (l0_trig[3:3]) begin
                desc_env <= 20'hFFFFF;
            end else if (desc_env != 20'd0) begin
                desc_env <= desc_env - 20'd1;
                if (desc_cnt >= desc_period) begin
                    desc_cnt <= 16'd0;
                    desc_out <= ~desc_out;
                end else begin
                    desc_cnt <= desc_cnt + 16'd1;
                end
            end else begin
                desc_out <= 1'b0;
            end
        end
    end
    // Pin 8 / Pin 4 (IC12 NE555 + Red Clash 0x3800 Timer): Schildtreffer / Beep
    reg [18:0] beep_env;
    reg [15:0] beep_cnt;
    reg        beep_out;
    wire [15:0] rc_period = {4'd0, (8'hFF - rc_beep_freq), 4'd0} + 16'd600;
    wire [15:0] sh_period = 16'd1300 + ({8'd0, beep_env[16:9]} << 2);

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            beep_env <= 19'd0;
            beep_cnt <= 16'd0;
            beep_out <= 1'b0;
        end else begin
            if (core_mod && outlatch0[4:4]) begin
                beep_env <= 19'd120000;
            end else if (l0_trig[4:4]) begin
                beep_env <= 19'd180000;
                beep_cnt <= 16'd0;
            end

            if (beep_env != 19'd0) begin
                if (!(core_mod && outlatch0[4:4])) beep_env <= beep_env - 19'd1;
                if (beep_cnt >= (core_mod ? rc_period : sh_period)) begin
                    beep_cnt <= 16'd0;
                    beep_out <= ~beep_out;
                end else begin
                    beep_cnt <= beep_cnt + 16'd1;
                end
            end else begin
                beep_out <= 1'b0;
            end
        end
    end

    // Große Spieler-Explosion (CD4006 Rauschen + Phi12/Phi4 Niederfrequenz-Grollen + langer Decay)
    reg [21:0] die_env;
    reg [13:0] die_cnt;
    reg        die_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            die_env <= 22'd0;
            die_cnt <= 14'd0;
            die_out <= 1'b0;
        end else begin
            if (l0_trig[5:5]) begin
                die_env <= 22'h3FFFFF;
            end else if (die_env != 22'd0) begin
                die_env <= die_env - 22'd1;
                if (die_cnt >= 14'd4500) begin
                    die_cnt <= 14'd0;
                    die_out <= (cd4006[0] ^ phi12) & (cd4006[5] | phi4);
                end else begin
                    die_cnt <= die_cnt + 14'd1;
                end
            end else begin
                die_out <= 1'b0;
            end
        end
    end

    // Pin 5 (IC8 NE555 + Phi2-Modulation): Gegnerschuss
    reg [17:0] efire_env;
    reg [13:0] efire_cnt;
    reg        efire_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            efire_env <= 18'd0;
            efire_cnt <= 14'd0;
            efire_out <= 1'b0;
        end else begin
            if (l0_trig[6:6]) begin
                efire_env <= 18'h3FFFF;
            end else if (efire_env != 18'd0) begin
                efire_env <= efire_env - 18'd1;
                if (efire_cnt >= (14'd900 + ({8'd0, ~efire_env[17:10]} << 3) + (phi2 ? 14'd90 : 14'd0))) begin
                    efire_cnt <= 14'd0;
                    efire_out <= ~efire_out;
                end else begin
                    efire_cnt <= efire_cnt + 14'd1;
                end
            end else begin
                efire_out <= 1'b0;
            end
        end
    end

    // Pin 11 (IC8 NE555): Bonus-Warnung
    reg [17:0] warn_env;
    reg [12:0] warn_cnt;
    reg        warn_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            warn_env <= 18'd0;
            warn_cnt <= 13'd0;
            warn_out <= 1'b0;
        end else begin
            if (l0_trig[7:7]) begin
                warn_env <= 18'h3FFFF;
            end else if (warn_env != 18'd0) begin
                warn_env <= warn_env - 18'd1;
                if (warn_cnt >= 13'd1100) begin
                    warn_cnt <= 13'd0;
                    warn_out <= ~warn_out;
                end else begin
                    warn_cnt <= warn_cnt + 13'd1;
                end
            end else begin
                warn_out <= 1'b0;
            end
        end
    end

    // Pin 13 (IC8 NE555 + C24 10uF): Münzeinwurf Zweiklang
    reg [19:0] coin_env;
    reg [12:0] coin_cnt;
    reg        coin_out;
    wire [12:0] coin_period = (coin_env > 20'd600000) ? 13'd1500 : 13'd1120;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            coin_env <= 20'd0;
            coin_cnt <= 13'd0;
            coin_out <= 1'b0;
        end else begin
            if (coin_trig) begin
                coin_env <= 20'd850000;
            end else if (coin_env != 20'd0) begin
                coin_env <= coin_env - 20'd1;
                if (coin_cnt >= coin_period) begin
                    coin_cnt <= 13'd0;
                    coin_out <= ~coin_out;
                end else begin
                    coin_cnt <= coin_cnt + 13'd1;
                end
            end else begin
                coin_out <= 1'b0;
            end
        end
    end

    // Pin 6 (IC6 LM3900 + CD4006 + CD4015): Start-Triebwerk
    reg [12:0] thrust_cnt;
    reg        thrust_out;
    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            thrust_cnt <= 13'd0;
            thrust_out <= 1'b0;
        end else if (thrust_on) begin
            if (thrust_cnt >= 13'd5200) begin
                thrust_cnt <= 13'd0;
                thrust_out <= cd4006[0] ^ phi1;
            end else begin
                thrust_cnt <= thrust_cnt + 13'd1;
            end
        end else begin
            thrust_out <= 1'b0;
        end
    end

    // Summierverstärker gewichtet nach den Widerständen R77..R87 im Schaltplan:
    // R87 (100k) DAC, R79 (51k) Hit/Explosion, R78/R82 (100k) Thrust/Beep, R77/R80/R81/R83/R85/R86 (200k)
    wire [5:0] ch_dac    = dac_bit    ? 6'd48                    : 6'd0; // R87 (100k)
    wire [5:0] ch_shoot  = shoot_out  ? {1'b0, shoot_env[18:14]} : 6'd0; // R83 (200k)
    wire [5:0] ch_hit    = hit_out    ? hit_env[19:14]           : 6'd0; // R79 (51k -> kräftig)
    wire [5:0] ch_desc   = desc_out   ? {1'b0, desc_env[19:15]}  : 6'd0; // R80/R81 (200k)
    wire [5:0] ch_beep   = beep_out   ? {1'b0, beep_env[18:14]}  : 6'd0; // R82 (100k)
    wire [5:0] ch_die    = die_out    ? die_env[21:16]           : 6'd0; // R79 (51k -> kräftig)
    wire [5:0] ch_efire  = efire_out  ? {2'b0, efire_env[17:14]} : 6'd0; // R85 (200k)
    wire [5:0] ch_warn   = warn_out   ? {2'b0, warn_env[17:14]}  : 6'd0; // R86 (200k)
    wire [5:0] ch_coin   = coin_out   ? {1'b0, coin_env[19:15]}  : 6'd0; // R86 (200k)
    wire [5:0] ch_thrust = thrust_out ? 6'd42                    : 6'd0; // R78 (100k)

    wire [8:0] raw_sum   = {3'd0, ch_dac}   + {3'd0, ch_shoot} + {3'd0, ch_hit}  +
                           {3'd0, ch_desc}  + {3'd0, ch_beep}  + {3'd0, ch_die}  +
                           {3'd0, ch_efire} + {3'd0, ch_warn}  + {3'd0, ch_coin} +
                           {3'd0, ch_thrust};

    wire [7:0] clamped_sum = (raw_sum > 9'd255) ? 8'd255 : raw_sum[7:0];

    // Ausgangs-Operationsverstärker (IC4 LM324 + R76 1k + C26 Tiefpass)
    reg [11:0] lp_acc;
    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            lp_acc    <= 12'd0;
            audio_out <= 8'd0;
        end else if (!sound_on) begin
            lp_acc    <= 12'd0;
            audio_out <= 8'd0;
        end else begin
            lp_acc    <= lp_acc - (lp_acc >> 4) + {4'd0, clamped_sum};
            audio_out <= lp_acc[11:4];
        end
    end

endmodule

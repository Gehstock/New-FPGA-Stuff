module ZeroHour_audio (
    input  wire       clk_cpu,
    input  wire       rst_n,
    input  wire       core_mod,
    input  wire [7:0] outlatch0,
    input  wire [7:0] outlatch1,
    input  wire [7:0] rc_beep_freq,
    output reg  [7:0] audio_out
);

    wire sound_on = outlatch1[2:2];
    wire dac_bit  = outlatch1[3:3];
    wire thrust_on = !core_mod && outlatch1[1:1];

    reg [7:0] l0_prev;
    reg       l1_4_prev;
    wire [7:0] l0_trig = outlatch0 & ~l0_prev;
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

    reg [16:0] lfsr;
    reg [7:0]  noise_div;
    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            lfsr      <= 17'h1FFFF;
            noise_div <= 8'd0;
        end else begin
            noise_div <= noise_div + 8'd1;
            if (noise_div == 8'd45) begin
                noise_div <= 8'd0;
                lfsr      <= {lfsr[15:0], lfsr[16:16] ^ lfsr[13:13]};
            end
        end
    end

    reg [15:0] shoot_env;
    reg [15:0] shoot_cnt;
    reg        shoot_out;
    wire [15:0] shoot_period = 16'd1800 + {4'd0, ~shoot_env[15:8], 4'd0};

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            shoot_env <= 16'd0;
            shoot_cnt <= 16'd0;
            shoot_out <= 1'b0;
        end else begin
            if (l0_trig[0:0]) begin
                shoot_env <= 16'hFFFF;
                shoot_cnt <= 16'd0;
            end else if (shoot_env != 16'd0) begin
                shoot_env <= shoot_env - 16'd1;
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

    reg [17:0] hit_env;
    reg [11:0] hit_cnt;
    reg        hit_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            hit_env <= 18'd0;
            hit_cnt <= 12'd0;
            hit_out <= 1'b0;
        end else begin
            if (l0_trig[1:1]) begin
                hit_env <= 18'h3FFFF;
            end else if (hit_env != 18'd0) begin
                hit_env <= hit_env - 18'd1;
                if (hit_cnt >= 12'd1800) begin
                    hit_cnt <= 12'd0;
                    hit_out <= lfsr[0:0];
                end else begin
                    hit_cnt <= hit_cnt + 12'd1;
                end
            end else begin
                hit_out <= 1'b0;
            end
        end
    end

    reg [17:0] desc_env;
    reg [15:0] desc_cnt;
    reg        desc_out;
    wire [15:0] desc_period = 16'd2200 + ({8'd0, ~desc_env[17:10]} << 4);

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            desc_env <= 18'd0;
            desc_cnt <= 16'd0;
            desc_out <= 1'b0;
        end else begin
            if (l0_trig[3:3]) begin
                desc_env <= 18'h3FFFF;
            end else if (desc_env != 18'd0) begin
                desc_env <= desc_env - 18'd1;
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

    reg [18:0] beep_env;
    reg [15:0] beep_cnt;
    reg        beep_out;
    wire [15:0] rc_period = (rc_beep_freq == 8'hFF) ? 16'hFFFF : (16'd32000 / ({8'd0, rc_beep_freq} + 16'd4));
    wire [15:0] sh_period = 16'd1400 + ({8'd0, beep_env[15:8]} << 2);

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            beep_env <= 19'd0;
            beep_cnt <= 16'd0;
            beep_out <= 1'b0;
        end else begin
            if (l0_trig[4:4]) begin
                beep_env <= core_mod ? 19'd400000 : 19'd180000;
                beep_cnt <= 16'd0;
            end else if (beep_env != 19'd0) begin
                beep_env <= beep_env - 19'd1;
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

    reg [20:0] die_env;
    reg [13:0] die_cnt;
    reg        die_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            die_env <= 21'd0;
            die_cnt <= 14'd0;
            die_out <= 1'b0;
        end else begin
            if (l0_trig[5:5]) begin
                die_env <= 21'h1FFFFF;
            end else if (die_env != 21'd0) begin
                die_env <= die_env - 21'd1;
                if (die_cnt >= 14'd4500) begin
                    die_cnt <= 14'd0;
                    die_out <= lfsr[0:0];
                end else begin
                    die_cnt <= die_cnt + 14'd1;
                end
            end else begin
                die_out <= 1'b0;
            end
        end
    end

    reg [15:0] efire_env;
    reg [13:0] efire_cnt;
    reg        efire_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            efire_env <= 16'd0;
            efire_cnt <= 14'd0;
            efire_out <= 1'b0;
        end else begin
            if (l0_trig[6:6]) begin
                efire_env <= 16'hFFFF;
            end else if (efire_env != 16'd0) begin
                efire_env <= efire_env - 16'd1;
                if (efire_cnt >= (14'd1200 + {6'd0, ~efire_env[15:8]})) begin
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

    reg [16:0] warn_env;
    reg [12:0] warn_cnt;
    reg        warn_out;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            warn_env <= 17'd0;
            warn_cnt <= 13'd0;
            warn_out <= 1'b0;
        end else begin
            if (l0_trig[7:7]) begin
                warn_env <= 17'h1FFFF;
            end else if (warn_env != 17'd0) begin
                warn_env <= warn_env - 17'd1;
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

    reg [18:0] coin_env;
    reg [12:0] coin_cnt;
    reg        coin_out;
    wire [12:0] coin_period = (coin_env > 19'd260000) ? 13'd1500 : 13'd1120;

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            coin_env <= 19'd0;
            coin_cnt <= 13'd0;
            coin_out <= 1'b0;
        end else begin
            if (coin_trig) begin
                coin_env <= 19'd420000;
            end else if (coin_env != 19'd0) begin
                coin_env <= coin_env - 19'd1;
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

    reg [12:0] thrust_cnt;
    reg        thrust_out;
    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            thrust_cnt <= 13'd0;
            thrust_out <= 1'b0;
        end else if (thrust_on) begin
            if (thrust_cnt >= 13'd5200) begin
                thrust_cnt <= 13'd0;
                thrust_out <= lfsr[0:0];
            end else begin
                thrust_cnt <= thrust_cnt + 13'd1;
            end
        end else begin
            thrust_out <= 1'b0;
        end
    end

    wire [7:0] mix_sum = (dac_bit    ? 8'd55 : 8'd0) +
                         (shoot_out  ? 8'd30 : 8'd0) +
                         (hit_out    ? 8'd28 : 8'd0) +
                         (desc_out   ? 8'd25 : 8'd0) +
                         (beep_out   ? 8'd30 : 8'd0) +
                         (die_out    ? 8'd45 : 8'd0) +
                         (efire_out  ? 8'd22 : 8'd0) +
                         (warn_out   ? 8'd22 : 8'd0) +
                         (coin_out   ? 8'd28 : 8'd0) +
                         (thrust_out ? 8'd18 : 8'd0);

    always @(posedge clk_cpu or negedge rst_n) begin
        if (!rst_n) begin
            audio_out <= 8'd0;
        end else if (!sound_on) begin
            audio_out <= 8'd0;
        end else begin
            audio_out <= mix_sum;
        end
    end

endmodule

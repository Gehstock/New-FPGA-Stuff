module ace_sound (
    input  wire         clk_18m,
    input  wire         reset,
    
    input  wire [15:0]  cpu_addr,
    input  wire [7:0]   cpu_data_in,
    input  wire         cpu_wr_n,
    input  wire         cpu_en,

    input  wire [7:0]   p1_inputs,
    input  wire [7:0]   p2_inputs,
    input  wire         coin_in,
    input  wire [3:0]   sw_time,
    
    output reg  [9:0]   audio
);

    wire sound_access = (cpu_addr >= 16'hC020 && cpu_addr <= 16'hC026) && cpu_en;
    wire [2:0] sound_ch = cpu_addr[2:0];

    reg [21:0] p1_fire_timer;
    reg [21:0] p2_fire_timer;
    reg        explosion_trig;
    reg [21:0] extra_timer;
    reg        game_active;
    reg [31:0] game_timer;

    wire [31:0] round_duration = 32'd540000000 + ({28'd0, sw_time} * 32'd180000000);

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            p1_fire_timer  <= 22'd0;
            p2_fire_timer  <= 22'd0;
            explosion_trig <= 1'b0;
            extra_timer    <= 22'd0;
            game_active    <= 1'b0;
            game_timer     <= 32'd0;
        end else begin
            explosion_trig <= 1'b0;

            if (p1_fire_timer > 0) p1_fire_timer <= p1_fire_timer - 1'b1;
            if (p2_fire_timer > 0) p2_fire_timer <= p2_fire_timer - 1'b1;
            if (extra_timer > 0)   extra_timer   <= extra_timer - 1'b1;

            if (coin_in) begin
                game_active <= 1'b1;
                game_timer  <= round_duration;
            end else if (game_timer > 0) begin
                game_timer <= game_timer - 1'b1;
            end else begin
                game_active <= 1'b0;
            end

            if (game_active && sound_access) begin
                case (sound_ch)
                    3'd0: p1_fire_timer  <= 22'd2700000;
                    3'd1: p2_fire_timer  <= 22'd2700000;
                    3'd2: explosion_trig <= 1'b1;
                    3'd3: explosion_trig <= 1'b1;
                    3'd6: extra_timer    <= 22'd1800000;
                endcase
            end
        end
    end

    reg [15:0] tone_cnt_p1;
    reg        tone_p1;
    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            tone_cnt_p1 <= 16'd0;
            tone_p1     <= 1'b0;
        end else if (p1_fire_timer > 0) begin
            if (tone_cnt_p1 >= 16'd18000) begin
                tone_cnt_p1 <= 16'd0;
                tone_p1     <= ~tone_p1;
            end else begin
                tone_cnt_p1 <= tone_cnt_p1 + 1'b1;
            end
        end else begin
            tone_cnt_p1 <= 16'd0;
            tone_p1     <= 1'b0;
        end
    end

    reg [15:0] tone_cnt_p2;
    reg        tone_p2;
    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            tone_cnt_p2 <= 16'd0;
            tone_p2     <= 1'b0;
        end else if (p2_fire_timer > 0) begin
            if (tone_cnt_p2 >= 16'd14000) begin
                tone_cnt_p2 <= 16'd0;
                tone_p2     <= ~tone_p2;
            end else begin
                tone_cnt_p2 <= tone_cnt_p2 + 1'b1;
            end
        end else begin
            tone_cnt_p2 <= 16'd0;
            tone_p2     <= 1'b0;
        end
    end

    reg [15:0] tone_cnt_extra;
    reg        tone_extra;
    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            tone_cnt_extra <= 16'd0;
            tone_extra     <= 1'b0;
        end else if (extra_timer > 0) begin
            if (tone_cnt_extra >= 16'd9000) begin
                tone_cnt_extra <= 16'd0;
                tone_extra     <= ~tone_extra;
            end else begin
                tone_cnt_extra <= tone_cnt_extra + 1'b1;
            end
        end else begin
            tone_cnt_extra <= 16'd0;
            tone_extra     <= 1'b0;
        end
    end

    reg [16:0] noise_lfsr;
    wire       noise_bit = noise_lfsr[0];
    reg [11:0] noise_div;
    wire       noise_tick = (noise_div >= 12'd4000);

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            noise_div <= 12'd0;
        end else begin
            if (noise_tick)
                noise_div <= 12'd0;
            else
                noise_div <= noise_div + 1'b1;
        end
    end

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            noise_lfsr <= 17'h1FFFF;
        end else if (noise_tick) begin
            noise_lfsr <= {noise_lfsr[0] ^ noise_lfsr[3], noise_lfsr[16:1]};
        end
    end

    reg [7:0]  explosion_vol;
    reg [19:0] explosion_decay;

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            explosion_vol   <= 8'h00;
            explosion_decay <= 20'd0;
        end else if (explosion_trig) begin
            explosion_vol   <= 8'hFF;
            explosion_decay <= 20'd0;
        end else if (explosion_vol > 8'h00) begin
            if (explosion_decay >= 20'd140000) begin
                explosion_decay <= 20'd0;
                explosion_vol   <= explosion_vol - 1'b1;
            end else begin
                explosion_decay <= explosion_decay + 1'b1;
            end
        end
    end

    wire [7:0] noise_out = (noise_bit && (explosion_vol > 0)) ? explosion_vol : 8'h00;

    wire [14:0] engine1_period = p1_inputs[0] ? 15'd11500 :
                                 p1_inputs[1] ? 15'd22000 : 15'd16000;

    reg [14:0] engine1_cnt;
    reg [3:0]  engine1_phase;
    reg [7:0]  engine1_lpf;

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            engine1_cnt   <= 15'd0;
            engine1_phase <= 4'd0;
            engine1_lpf   <= 8'd0;
        end else if (game_active && (explosion_vol == 8'h00)) begin
            if (engine1_cnt >= engine1_period) begin
                engine1_cnt   <= 15'd0;
                engine1_phase <= engine1_phase + 4'd1;
                if ((engine1_phase < 4'd3) || ((engine1_phase == 4'd8) && noise_lfsr[1]))
                    engine1_lpf <= 8'd85;
                else
                    engine1_lpf <= (engine1_lpf > 8'd18) ? (engine1_lpf - 8'd18) : 8'd0;
            end else begin
                engine1_cnt <= engine1_cnt + 1'b1;
            end
        end else begin
            engine1_cnt   <= 15'd0;
            engine1_phase <= 4'd0;
            engine1_lpf   <= 8'd0;
        end
    end

    wire [14:0] engine2_period = p2_inputs[0] ? 15'd10800 :
                                 p2_inputs[1] ? 15'd20500 : 15'd15000;

    reg [14:0] engine2_cnt;
    reg [3:0]  engine2_phase;
    reg [7:0]  engine2_lpf;

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            engine2_cnt   <= 15'd0;
            engine2_phase <= 4'd0;
            engine2_lpf   <= 8'd0;
        end else if (game_active && (explosion_vol == 8'h00)) begin
            if (engine2_cnt >= engine2_period) begin
                engine2_cnt   <= 15'd0;
                engine2_phase <= engine2_phase + 4'd1;
                if ((engine2_phase < 4'd3) || ((engine2_phase == 4'd9) && noise_lfsr[2]))
                    engine2_lpf <= 8'd85;
                else
                    engine2_lpf <= (engine2_lpf > 8'd18) ? (engine2_lpf - 8'd18) : 8'd0;
            end else begin
                engine2_cnt <= engine2_cnt + 1'b1;
            end
        end else begin
            engine2_cnt   <= 15'd0;
            engine2_phase <= 4'd0;
            engine2_lpf   <= 8'd0;
        end
    end

    always @(posedge clk_18m) begin
        audio <= (tone_p1 ? 10'd160 : 10'd0) + 
                 (tone_p2 ? 10'd160 : 10'd0) + 
                 (tone_extra ? 10'd120 : 10'd0) +
                 {2'b00, noise_out} + 
                 {2'b00, engine1_lpf} +
                 {2'b00, engine2_lpf};
    end

endmodule

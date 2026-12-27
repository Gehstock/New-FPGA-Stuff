module Circus_Audio (
    input  logic       clk,
    input  logic       reset,
    input  logic [2:0] core_mod,
    input  logic       sound_wr,
    input  logic [7:0] data_in,
    output logic [9:0] audio
);

    logic music_bit;
    logic mute;
    logic [2:0] fx_trig;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            music_bit <= 1'b0;
            mute      <= 1'b0;
            fx_trig   <= 3'd0;
        end else begin
            fx_trig <= 3'd0;
            if (sound_wr) begin
                mute <= data_in[7];
                if (core_mod == 3'd2) begin
                    music_bit <= data_in[3];
                    if (data_in[6]) fx_trig <= 3'd1;
                    else if (data_in[5]) fx_trig <= 3'd2;
                    else if (data_in[4]) fx_trig <= 3'd3;
                    else if (data_in[1]) fx_trig <= 3'd4;
                    else if (data_in[0]) fx_trig <= 3'd5;
                end else begin
                    case (data_in[6:4])
                        3'd0: music_bit <= 1'b0;
                        3'd1: music_bit <= 1'b1;
                        3'd2: fx_trig   <= 3'd1;
                        3'd3: fx_trig   <= (core_mod == 3'd3) ? 3'd4 : 3'd0;
                        3'd4: fx_trig   <= 3'd2;
                        3'd5: fx_trig   <= (core_mod == 3'd3) ? 3'd4 : 3'd0;
                        3'd6: fx_trig   <= 3'd3;
                        default: ;
                    endcase
                end
            end
        end
    end

    logic [15:0] lfsr;
    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            lfsr <= 16'hACE1;
        else
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
    end

    logic [21:0] fx_timer;
    logic [2:0]  active_fx;
    logic [15:0] tone_cnt;
    logic [15:0] tone_period;
    logic        tone_out;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            fx_timer    <= 22'd0;
            active_fx   <= 3'd0;
            tone_cnt    <= 16'd0;
            tone_period <= 16'd14000;
            tone_out    <= 1'b0;
        end else begin
            if (fx_trig != 3'd0) begin
                active_fx <= fx_trig;
                case (fx_trig)
                    3'd1: begin
                        fx_timer    <= 22'd1400000;
                        tone_period <= 16'd6000;
                    end
                    3'd2: begin
                        fx_timer    <= 22'd3500000;
                        tone_period <= 16'd18000;
                    end
                    3'd3: begin
                        fx_timer    <= 22'd900000;
                        tone_period <= 16'd22000;
                    end
                    3'd4: begin
                        fx_timer    <= 22'd2400000;
                        tone_period <= 16'd5600;
                    end
                    default: begin
                        fx_timer    <= 22'd1200000;
                        tone_period <= 16'd9000;
                    end
                endcase
            end else if (fx_timer != 22'd0) begin
                fx_timer <= fx_timer - 22'd1;
                if (fx_timer[12:0] == 13'd0) begin
                    if (active_fx == 3'd2)
                        tone_period <= tone_period + 16'd45;
                    else if (active_fx == 3'd3 && tone_period > 16'd4000)
                        tone_period <= tone_period - 16'd60;
                end
            end else begin
                active_fx <= 3'd0;
            end

            if (tone_cnt >= tone_period) begin
                tone_cnt <= 16'd0;
                tone_out <= ~tone_out;
            end else begin
                tone_cnt <= tone_cnt + 16'd1;
            end
        end
    end

    logic fx_bit;
    always_comb begin
        if (active_fx == 3'd0)
            fx_bit = 1'b0;
        else if (active_fx == 3'd1)
            fx_bit = lfsr[0] & tone_out;
        else
            fx_bit = tone_out;
    end

    logic [15:0] lpf_acc;
    wire [8:0] target_level = (music_bit ? 9'd260 : 9'd0) + (fx_bit ? 9'd240 : 9'd0);

    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            lpf_acc <= 16'd0;
        else if (tone_cnt[5:0] == 6'd0)
            lpf_acc <= lpf_acc - (lpf_acc >> 5) + {7'd0, target_level};
    end

    assign audio = mute ? 10'd0 : lpf_acc[14:5];

endmodule

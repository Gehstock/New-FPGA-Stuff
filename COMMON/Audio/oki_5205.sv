module oki_5205 #(
    parameter bit ENABLE_INTERP = 1'b0
)(
    input  logic               clk_i,
    input  logic               rst_i,
    input  logic               ce_384k_i,
    input  logic [1:0]         rate_sel_i,
    input  logic [3:0]         nibble_i,
    output logic signed [11:0] pcm_o,
    output logic               stb_o,
    output logic               vck_irq_o,
    output logic               vclk_o
);

    logic [6:0] div_cnt;
    logic [6:0] div_limit;
    logic       tick_full;
    logic       tick_half;

    always_comb begin
        unique case (rate_sel_i)
            2'b00: div_limit = 7'd95;
            2'b01: div_limit = 7'd63;
            2'b10: div_limit = 7'd47;
            2'b11: div_limit = 7'd1;
        endcase
    end

    always_ff @(posedge clk_i) begin
        tick_full <= 1'b0;
        tick_half <= 1'b0;

        if (rate_sel_i == 2'b11) begin
            div_cnt <= 7'd0;
            vclk_o  <= 1'b0;
        end else if (ce_384k_i) begin
            if (div_cnt >= div_limit) begin
                div_cnt   <= 7'd0;
                tick_full <= 1'b1;
                vclk_o    <= 1'b1;
            end else begin
                div_cnt <= div_cnt + 7'd1;
                if (div_cnt == (div_limit >> 1)) begin
                    tick_half <= 1'b1;
                    vclk_o    <= 1'b0;
                end
            end
        end
    end

    assign vck_irq_o = tick_full;

    function automatic logic [10:0] get_step_size(input logic [5:0] idx);
        case (idx)
            6'd0:  return 11'd16;   6'd1:  return 11'd17;   6'd2:  return 11'd19;   6'd3:  return 11'd21;
            6'd4:  return 11'd23;   6'd5:  return 11'd25;   6'd6:  return 11'd28;   6'd7:  return 11'd31;
            6'd8:  return 11'd34;   6'd9:  return 11'd37;   6'd10: return 11'd41;   6'd11: return 11'd45;
            6'd12: return 11'd50;   6'd13: return 11'd55;   6'd14: return 11'd60;   6'd15: return 11'd66;
            6'd16: return 11'd73;   6'd17: return 11'd80;   6'd18: return 11'd88;   6'd19: return 11'd97;
            6'd20: return 11'd107;  6'd21: return 11'd118;  6'd22: return 11'd130;  6'd23: return 11'd143;
            6'd24: return 11'd157;  6'd25: return 11'd173;  6'd26: return 11'd190;  6'd27: return 11'd209;
            6'd28: return 11'd230;  6'd29: return 11'd253;  6'd30: return 11'd279;  6'd31: return 11'd307;
            6'd32: return 11'd337;  6'd33: return 11'd371;  6'd34: return 11'd408;  6'd35: return 11'd449;
            6'd36: return 11'd494;  6'd37: return 11'd544;  6'd38: return 11'd598;  6'd39: return 11'd658;
            6'd40: return 11'd724;  6'd41: return 11'd796;  6'd42: return 11'd876;  6'd43: return 11'd963;
            6'd44: return 11'd1060; 6'd45: return 11'd1166; 6'd46: return 11'd1282; 6'd47: return 11'd1411;
            default: return 11'd1552;
        endcase
    endfunction

    logic [5:0]         step_idx;
    logic [5:0]         step_idx_next;
    logic signed [5:0]  idx_delta;
    logic signed [6:0]  idx_sum;
    logic [10:0]        cur_step;
    logic [12:0]        diff_mag;
    logic signed [13:0] accum_raw;
    logic signed [11:0] pcm_decoded;

    assign cur_step = get_step_size(step_idx);

    always_comb begin
        diff_mag = {2'd0, cur_step[10:3]}
                 + (nibble_i[2] ? {2'd0, cur_step}       : 13'd0)
                 + (nibble_i[1] ? {3'd0, cur_step[10:1]} : 13'd0)
                 + (nibble_i[0] ? {4'd0, cur_step[10:2]} : 13'd0);

        if (nibble_i[3])
            accum_raw = {{2{pcm_decoded[11]}}, pcm_decoded} - {1'b0, diff_mag};
        else
            accum_raw = {{2{pcm_decoded[11]}}, pcm_decoded} + {1'b0, diff_mag};

        idx_delta = -6'sd1;

        if (nibble_i[2]) begin
            unique case (nibble_i[1:0])
                2'b00: idx_delta = 6'sd2;
                2'b01: idx_delta = 6'sd4;
                2'b10: idx_delta = 6'sd6;
                2'b11: idx_delta = 6'sd8;
            endcase
        end

        idx_sum = $signed({1'b0, step_idx}) + $signed({idx_delta[5], idx_delta});
        if (idx_sum < 7'sd0)
            step_idx_next = 6'd0;
        else if (idx_sum > 7'sd48)
            step_idx_next = 6'd48;
        else
            step_idx_next = idx_sum[5:0];
    end

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            step_idx <= 6'd0;
            if (tick_full) begin
                if (pcm_decoded > 12'sd0 || pcm_decoded < -12'sd2)
                    pcm_decoded <= pcm_decoded >>> 1;
                else
                    pcm_decoded <= -12'sd2;
            end
        end else if (tick_full) begin
            step_idx <= step_idx_next;
            if (accum_raw[13:11] != {3{accum_raw[11]}})
                pcm_decoded <= {accum_raw[13], {11{~accum_raw[13]}}};
            else
                pcm_decoded <= accum_raw[11:0];
        end
    end

    generate
        if (ENABLE_INTERP) begin : gen_interp
            logic signed [11:0] prev_sample;
            logic signed [11:0] interp_sample;

            always_ff @(posedge clk_i) begin
                if (rst_i) begin
                    prev_sample   <= 12'sd0;
                    interp_sample <= 12'sd0;
                end else if (tick_full || tick_half) begin
                    prev_sample   <= pcm_decoded;
                    interp_sample <= (prev_sample >>> 1) + (pcm_decoded >>> 1);
                end
            end

            assign pcm_o = interp_sample;
            assign stb_o = tick_full || tick_half;
        end else begin : gen_raw
            assign pcm_o = pcm_decoded;
            assign stb_o = tick_full;
        end
    endgenerate

endmodule

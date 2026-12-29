module audio (
    input  logic        clk,
    input  logic        reset,
    input  logic        psg_en,
    input  logic        we,
    input  logic [7:0]  din,
    output logic [15:0] audio_out
);

    logic [9:0]  tone_freq [0:2];
    logic [3:0]  vol       [0:3];
    logic [2:0]  noise_ctrl;
    logic [2:0]  latch_reg;

    logic [9:0]  tone_cnt  [0:2];
    logic [2:0]  tone_out;
    logic [9:0]  noise_cnt;
    logic [14:0] lfsr;
    logic        noise_tick_prev;
	 logic n_clk;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            tone_freq[0] <= 10'd0;
            tone_freq[1] <= 10'd0;
            tone_freq[2] <= 10'd0;
            vol[0]       <= 4'hF;
            vol[1]       <= 4'hF;
            vol[2]       <= 4'hF;
            vol[3]       <= 4'hF;
            noise_ctrl   <= 3'd0;
            latch_reg    <= 3'd0;
            tone_cnt[0]  <= 10'd0;
            tone_cnt[1]  <= 10'd0;
            tone_cnt[2]  <= 10'd0;
            tone_out     <= 3'd0;
            noise_cnt    <= 10'd0;
            lfsr         <= 15'h4000;
            noise_tick_prev <= 1'b0;
        end else begin
            if (we) begin
                if (din[7]) begin
                    latch_reg <= din[6:4];
                    case (din[6:4])
                        3'd0: tone_freq[0][3:0] <= din[3:0];
                        3'd1: vol[0]            <= din[3:0];
                        3'd2: tone_freq[1][3:0] <= din[3:0];
                        3'd3: vol[1]            <= din[3:0];
                        3'd4: tone_freq[2][3:0] <= din[3:0];
                        3'd5: vol[2]            <= din[3:0];
                        3'd6: begin
                            noise_ctrl <= din[2:0];
                            lfsr       <= 15'h4000;
                        end
                        3'd7: vol[3]            <= din[3:0];
                    endcase
                end else begin
                    case (latch_reg)
                        3'd0: tone_freq[0][9:4] <= din[5:0];
                        3'd1: vol[0]            <= din[3:0];
                        3'd2: tone_freq[1][9:4] <= din[5:0];
                        3'd3: vol[1]            <= din[3:0];
                        3'd4: tone_freq[2][9:4] <= din[5:0];
                        3'd5: vol[2]            <= din[3:0];
                        3'd6: begin
                            noise_ctrl <= din[2:0];
                            lfsr       <= 15'h4000;
                        end
                        3'd7: vol[3]            <= din[3:0];
                    endcase
                end
            end

            if (psg_en) begin
                noise_cnt <= noise_cnt + 10'd1;
                if (noise_cnt[3:0] == 4'd15) begin
                    for (int i = 0; i < 3; i++) begin
                        if (tone_cnt[i] == 10'd0) begin
                            tone_cnt[i] <= tone_freq[i];
                            tone_out[i] <= ~tone_out[i];
                        end else begin
                            tone_cnt[i] <= tone_cnt[i] - 10'd1;
                        end
                    end

                    case (noise_ctrl[1:0])
                        2'd0: n_clk = noise_cnt[4];
                        2'd1: n_clk = noise_cnt[5];
                        2'd2: n_clk = noise_cnt[6];
                        2'd3: n_clk = tone_out[2];
                    endcase

                    noise_tick_prev <= n_clk;
                    if (n_clk && !noise_tick_prev) begin
                        logic fb;
                        fb   = noise_ctrl[2] ? (lfsr[0] ^ lfsr[3]) : lfsr[0];
                        lfsr <= {fb, lfsr[14:1]};
                    end
                end
            end
        end
    end

    function automatic [13:0] vol_lut(input [3:0] v);
        case (v)
            4'h0: vol_lut = 14'd16383;
            4'h1: vol_lut = 14'd13014;
            4'h2: vol_lut = 14'd10338;
            4'h3: vol_lut = 14'd8212;
            4'h4: vol_lut = 14'd6523;
            4'h5: vol_lut = 14'd5181;
            4'h6: vol_lut = 14'd4116;
            4'h7: vol_lut = 14'd3269;
            4'h8: vol_lut = 14'd2597;
            4'h9: vol_lut = 14'd2063;
            4'hA: vol_lut = 14'd1638;
            4'hB: vol_lut = 14'd1301;
            4'hC: vol_lut = 14'd1034;
            4'hD: vol_lut = 14'd821;
            4'hE: vol_lut = 14'd652;
            4'hF: vol_lut = 14'd0;
        endcase
    endfunction

    wire [15:0] ch0 = tone_out[0] ? {2'd0, vol_lut(vol[0])} : 16'd0;
    wire [15:0] ch1 = tone_out[1] ? {2'd0, vol_lut(vol[1])} : 16'd0;
    wire [15:0] ch2 = tone_out[2] ? {2'd0, vol_lut(vol[2])} : 16'd0;
    wire [15:0] ch3 = lfsr[0]     ? {2'd0, vol_lut(vol[3])} : 16'd0;

    assign audio_out = ch0 + ch1 + ch2 + ch3;

endmodule

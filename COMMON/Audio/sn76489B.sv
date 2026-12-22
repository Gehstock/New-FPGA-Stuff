module sn76489B (
    input  logic               rst,
    input  logic               clk,
    input  logic               clk_en,
    input  logic               wr_n,
    input  logic [7:0]         din,
    output logic signed [10:0] sound,
    output logic               ready
);

    logic [3:0]  div16;
    logic        ce_psg;
    logic        wr_n_d;
    logic [2:0]  latched_reg;

    logic [9:0]  tone_per [0:2];
    logic [9:0]  tone_cnt [0:2];
    logic [2:0]  tone_out;
    logic [3:0]  vol      [0:3];

    logic [2:0]  noise_ctrl;
    logic [6:0]  noise_cnt;
    logic        noise_trig_d;
    logic [14:0] lfsr;

    assign ready = 1'b1;

    function automatic logic [7:0] vol_lut(input logic in_bit, input logic [3:0] v);
        case (in_bit ? v : 4'hF)
            4'h0: vol_lut = 8'd255;
            4'h1: vol_lut = 8'd203;
            4'h2: vol_lut = 8'd161;
            4'h3: vol_lut = 8'd128;
            4'h4: vol_lut = 8'd102;
            4'h5: vol_lut = 8'd81;
            4'h6: vol_lut = 8'd64;
            4'h7: vol_lut = 8'd51;
            4'h8: vol_lut = 8'd40;
            4'h9: vol_lut = 8'd32;
            4'hA: vol_lut = 8'd26;
            4'hB: vol_lut = 8'd20;
            4'hC: vol_lut = 8'd16;
            4'hD: vol_lut = 8'd13;
            4'hE: vol_lut = 8'd10;
            default: vol_lut = 8'd0;
        endcase
    endfunction

    wire wr_edge = wr_n_d && !wr_n;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            div16       <= 4'd0;
            ce_psg      <= 1'b0;
            wr_n_d      <= 1'b1;
            latched_reg <= 3'd0;
            tone_per[0] <= 10'd0;
            tone_per[1] <= 10'd0;
            tone_per[2] <= 10'd0;
            vol[0]      <= 4'hF;
            vol[1]      <= 4'hF;
            vol[2]      <= 4'hF;
            vol[3]      <= 4'hF;
            noise_ctrl  <= 3'd0;
        end else begin
            wr_n_d <= wr_n;
            ce_psg <= 1'b0;

            if (clk_en) begin
                if (div16 == 4'd15) begin
                    div16  <= 4'd0;
                    ce_psg <= 1'b1;
                end else begin
                    div16 <= div16 + 4'd1;
                end
            end

            if (wr_edge) begin
                if (din[7]) begin
                    latched_reg <= din[6:4];
                    case (din[6:4])
                        3'd0: tone_per[0][3:0] <= din[3:0];
                        3'd1: vol[0]           <= din[3:0];
                        3'd2: tone_per[1][3:0] <= din[3:0];
                        3'd3: vol[1]           <= din[3:0];
                        3'd4: tone_per[2][3:0] <= din[3:0];
                        3'd5: vol[2]           <= din[3:0];
                        3'd6: noise_ctrl       <= din[2:0];
                        3'd7: vol[3]           <= din[3:0];
                    endcase
                end else begin
                    case (latched_reg)
                        3'd0: tone_per[0][9:4] <= din[5:0];
                        3'd1: vol[0]           <= din[3:0];
                        3'd2: tone_per[1][9:4] <= din[5:0];
                        3'd3: vol[1]           <= din[3:0];
                        3'd4: tone_per[2][9:4] <= din[5:0];
                        3'd5: vol[2]           <= din[3:0];
                        3'd6: noise_ctrl       <= din[2:0];
                        3'd7: vol[3]           <= din[3:0];
                    endcase
                end
            end
        end
    end

    logic noise_trig;
    always_comb begin
        case (noise_ctrl[1:0])
            2'b00: noise_trig = noise_cnt[4];
            2'b01: noise_trig = noise_cnt[5];
            2'b10: noise_trig = noise_cnt[6];
            2'b11: noise_trig = tone_out[2];
        endcase
    end

    wire restart_noise = wr_edge && ((din[7] && (din[6:4] == 3'd6)) || (!din[7] && (latched_reg == 3'd6)));

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            tone_cnt[0]  <= 10'd0;
            tone_cnt[1]  <= 10'd0;
            tone_cnt[2]  <= 10'd0;
            tone_out     <= 3'b000;
            noise_cnt    <= 7'd0;
            noise_trig_d <= 1'b0;
            lfsr         <= 15'h4000;
        end else begin
            noise_trig_d <= noise_trig;

            if (ce_psg) begin
                for (int i = 0; i < 3; i++) begin
                    if (tone_cnt[i] == 10'd0) begin
                        tone_cnt[i] <= tone_per[i] - 10'd1;
                        tone_out[i] <= ~tone_out[i];
                    end else begin
                        tone_cnt[i] <= tone_cnt[i] - 10'd1;
                    end
                end
                noise_cnt <= noise_cnt + 7'd1;
            end

            if (restart_noise) begin
                lfsr <= 15'h4000;
            end else if (!noise_trig_d && noise_trig) begin
                lfsr <= {(noise_ctrl[2] ? (lfsr[0] ^ lfsr[1]) : lfsr[0]), lfsr[14:1]};
            end
        end
    end

    logic [7:0] ch0_amp, ch1_amp, ch2_amp, ch3_amp;
    logic [9:0] mix_u;

    assign ch0_amp = vol_lut(tone_out[0], vol[0]);
    assign ch1_amp = vol_lut(tone_out[1], vol[1]);
    assign ch2_amp = vol_lut(tone_out[2], vol[2]);
    assign ch3_amp = vol_lut(lfsr[0],     vol[3]);
    assign mix_u   = {2'd0, ch0_amp} + {2'd0, ch1_amp} + {2'd0, ch2_amp} + {2'd0, ch3_amp};

    always_ff @(posedge clk or posedge rst) begin
        if (rst) sound <= 11'sd0;
        else     sound <= $signed({1'b0, mix_u}) - 11'sd512;
    end

endmodule

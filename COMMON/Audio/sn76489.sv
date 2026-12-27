module sn76489 #(
    parameter bit SEGA_MODE = 1'b0 // 0 = TI SN76489 (16-bit LFSR), 1 = Sega PSG (15-bit LFSR)
) (
    input  logic               rst,
    input  logic               clk,
    input  logic               clk_en,
    input  logic               wr_n,
    input  logic [7:0]         din,
    output logic signed [10:0] sound,
    output logic               ready
);

    localparam int LFSR_W    = SEGA_MODE ? 15 : 16;
    localparam logic [LFSR_W-1:0] LFSR_INIT = {1'b1, {(LFSR_W-1){1'b0}}};

    logic [3:0]        div16;
    logic              ce_psg;
    logic              wr_n_d;
    logic [2:0]        latched_reg;

    logic [9:0]        tone_per [0:2];
    logic [9:0]        tone_cnt [0:2];
    logic [2:0]        tone_out;
    logic [3:0]        vol      [0:3];

    logic [2:0]        noise_ctrl;
    logic [9:0]        noise_cnt;
    logic              noise_div2;
    logic [LFSR_W-1:0] lfsr;

    assign ready = 1'b1;

    function automatic logic [7:0] vol_lut(input logic [3:0] v);
        case (v)
            4'h0: vol_lut = 8'd255;
            4'h1: vol_lut = 8'd203;
            4'h2: vol_lut = 8'd161;
            4'h3: vol_lut = 8'd128;
            4'h4: vol_lut = 8'd101;
            4'h5: vol_lut = 8'd81;
            4'h6: vol_lut = 8'd64;
            4'h7: vol_lut = 8'd51;
            4'h8: vol_lut = 8'd40;
            4'h9: vol_lut = 8'd32;
            4'hA: vol_lut = 8'd25;
            4'hB: vol_lut = 8'd20;
            4'hC: vol_lut = 8'd16;
            4'hD: vol_lut = 8'd13;
            4'hE: vol_lut = 8'd10;
            4'hF: vol_lut = 8'd0;
        endcase
    endfunction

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

            if (wr_n_d && !wr_n) begin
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

    logic [9:0] noise_reload;
    always_comb begin
        case (noise_ctrl[1:0])
            2'd0: noise_reload = 10'h010;
            2'd1: noise_reload = 10'h020;
            2'd2: noise_reload = 10'h040;
            2'd3: noise_reload = tone_per[2];
        endcase
    end

    wire lfsr_fb = noise_ctrl[2] ? (SEGA_MODE ? (lfsr[0] ^ lfsr[1]) : (lfsr[0] ^ lfsr[3])) : lfsr[0];

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            tone_cnt[0] <= 10'd0;
            tone_cnt[1] <= 10'd0;
            tone_cnt[2] <= 10'd0;
            tone_out    <= 3'b000;
            noise_cnt   <= 10'd0;
            noise_div2  <= 1'b0;
            lfsr        <= LFSR_INIT;
        end else begin
            if (wr_n_d && !wr_n && ((din[7] && din[6:4] == 3'd6) || (!din[7] && latched_reg == 3'd6))) begin
                lfsr <= LFSR_INIT;
            end

            if (ce_psg) begin
                for (int i = 0; i < 3; i++) begin
                    if (tone_per[i] <= 10'd1) begin
                        tone_out[i] <= 1'b1;
                        tone_cnt[i] <= 10'd0;
                    end else if (tone_cnt[i] == 10'd0) begin
                        tone_cnt[i] <= tone_per[i] - 10'd1;
                        tone_out[i] <= ~tone_out[i];
                    end else begin
                        tone_cnt[i] <= tone_cnt[i] - 10'd1;
                    end
                end

                if (noise_cnt == 10'd0) begin
                    noise_cnt  <= (noise_reload == 10'd0) ? 10'd0 : (noise_reload - 10'd1);
                    noise_div2 <= ~noise_div2;
                    if (noise_div2) begin
                        lfsr <= {lfsr_fb, lfsr[LFSR_W-1:1]};
                    end
                end else begin
                    noise_cnt <= noise_cnt - 10'd1;
                end
            end
        end
    end

    logic [7:0] ch0_amp, ch1_amp, ch2_amp, ch3_amp;
    logic [9:0] mix_u;

    assign ch0_amp = tone_out[0] ? vol_lut(vol[0]) : 8'd0;
    assign ch1_amp = tone_out[1] ? vol_lut(vol[1]) : 8'd0;
    assign ch2_amp = tone_out[2] ? vol_lut(vol[2]) : 8'd0;
    assign ch3_amp = lfsr[0]     ? vol_lut(vol[3]) : 8'd0;
    assign mix_u   = {2'd0, ch0_amp} + {2'd0, ch1_amp} + {2'd0, ch2_amp} + {2'd0, ch3_amp};

    always_ff @(posedge clk or posedge rst) begin
        if (rst) sound <= 11'sd0;
        else     sound <= $signed({1'b0, mix_u}) - 11'sd512;
    end

endmodule

module POKEY (
    input  logic [3:0] ADDR,
    input  logic [7:0] DIN,
    output logic [7:0] DOUT,
    output logic       DOUT_OE_L,
    input  logic       RW_L,
    input  logic       CS,
    input  logic       CS_L,
    output logic       IRQ_L,
    output logic [7:0] AUDIO_OUT,
    input  logic [7:0] PIN,
    input  logic [7:0] POT_IN,
    input  logic       SERIN,
    output logic       SEROUT,
    input  logic       ENA,
    input  logic       CLK
);

    logic chip_sel;
    assign chip_sel  = CS && !CS_L;
    assign DOUT_OE_L = !(chip_sel && RW_L);

    logic wr_en;
    assign wr_en = ENA && chip_sel && !RW_L;

    logic [7:0] audf [0:3] = '{8'd0, 8'd0, 8'd0, 8'd0};
    logic [7:0] audc [0:3] = '{8'd0, 8'd0, 8'd0, 8'd0};
    logic [7:0] audctl     = 8'd0;
    logic [7:0] skctl      = 8'd3;
    logic [7:0] irqen      = 8'd0;
    logic [7:0] irqst      = 8'hFF;
    logic [7:0] serout_reg = 8'hFF;
    logic [7:0] serin_reg  = 8'h00;
    logic [7:0] kbcode     = 8'hFF;

    logic [16:0] poly17 = 17'h1FF7F;
    logic [8:0]  poly9  = 9'h0FF;
    logic [4:0]  poly5  = 5'h01;
    logic [3:0]  poly4  = 4'h1;

    logic [4:0] div_64k  = 5'd0;
    logic [6:0] div_15k  = 7'd0;
    logic       tick_64k = 1'b0;
    logic       tick_15k = 1'b0;

    always_ff @(posedge CLK) begin
        if (ENA) begin
            if (skctl[1:0] == 2'b00) begin
                poly17 <= 17'h1FF7F;
                poly9  <= 9'h0FF;
                poly5  <= 5'h01;
                poly4  <= 4'h1;
            end else begin
                poly17 <= {poly17[0], poly17[16:9], poly17[8] ^ poly17[13], poly17[7:1]};
                poly9  <= {poly9[0] ^ poly9[5], poly9[8:1]};
                poly5  <= {poly5[3:0], ~(poly5[2] ^ poly5[4])};
                poly4  <= {poly4[2:0], ~(poly4[2] ^ poly4[3])};
            end

            if (div_64k == 5'd27) begin
                div_64k  <= 5'd0;
                tick_64k <= 1'b1;
            end else begin
                div_64k  <= div_64k + 5'd1;
                tick_64k <= 1'b0;
            end

            if (div_15k == 7'd113) begin
                div_15k  <= 7'd0;
                tick_15k <= 1'b1;
            end else begin
                div_15k  <= div_15k + 7'd1;
                tick_15k <= 1'b0;
            end
        end
    end

    always_ff @(posedge CLK) begin
        if (wr_en) begin
            case (ADDR)
                4'h0: audf[0]    <= DIN;
                4'h1: audc[0]    <= DIN;
                4'h2: audf[1]    <= DIN;
                4'h3: audc[1]    <= DIN;
                4'h4: audf[2]    <= DIN;
                4'h5: audc[2]    <= DIN;
                4'h6: audf[3]    <= DIN;
                4'h7: audc[3]    <= DIN;
                4'h8: audctl     <= DIN;
                4'hD: serout_reg <= DIN;
                4'hE: irqen      <= DIN;
                4'hF: skctl      <= DIN;
                default: ;
            endcase
        end
    end

    logic base_tick;
    assign base_tick = audctl[0] ? tick_15k : tick_64k;

    logic [3:0] ch_tick;
    assign ch_tick[0] = audctl[6] ? 1'b1 : base_tick;
    assign ch_tick[1] = base_tick;
    assign ch_tick[2] = audctl[5] ? 1'b1 : base_tick;
    assign ch_tick[3] = base_tick;

    logic [7:0]  cnt [0:3] = '{8'd0, 8'd0, 8'd0, 8'd0};
    logic [15:0] cnt16_01  = 16'd0;
    logic [15:0] cnt16_23  = 16'd0;
    logic [3:0]  out_ff    = 4'd0;
    logic [1:0]  hp_ff     = 2'd0;

    logic [15:0] reload16_01, reload16_23;
    assign reload16_01 = {audf[1], audf[0]} + (audctl[6] ? 16'd6 : 16'd0);
    assign reload16_23 = {audf[3], audf[2]} + (audctl[5] ? 16'd6 : 16'd0);

    logic poly_noise_bit;
    assign poly_noise_bit = audctl[7] ? poly9[0] : poly17[0];

    logic [3:0] borrow;
    always_comb begin
        borrow[0] = !audctl[4] && ch_tick[0] && (cnt[0] == 8'd0);
        borrow[1] =  audctl[4] ? (ch_tick[0] && (cnt16_01 == 16'd0)) : (ch_tick[1] && (cnt[1] == 8'd0));
        borrow[2] = !audctl[3] && ch_tick[2] && (cnt[2] == 8'd0);
        borrow[3] =  audctl[3] ? (ch_tick[2] && (cnt16_23 == 16'd0)) : (ch_tick[3] && (cnt[3] == 8'd0));
    end

    always_ff @(posedge CLK) begin
        if (wr_en && (ADDR == 4'h9)) begin
            cnt[0]   <= audf[0];
            cnt[1]   <= audf[1];
            cnt[2]   <= audf[2];
            cnt[3]   <= audf[3];
            cnt16_01 <= reload16_01;
            cnt16_23 <= reload16_23;
            out_ff   <= 4'd0;
            hp_ff    <= 2'd0;
        end else if (ENA) begin
            if (audctl[4]) begin
                if (ch_tick[0]) begin
                    if (cnt16_01 == 16'd0)
                        cnt16_01 <= reload16_01;
                    else
                        cnt16_01 <= cnt16_01 - 16'd1;
                end
            end else begin
                if (ch_tick[0]) begin
                    if (cnt[0] == 8'd0)
                        cnt[0] <= audf[0] + (audctl[6] ? 8'd3 : 8'd0);
                    else
                        cnt[0] <= cnt[0] - 8'd1;
                end
                if (ch_tick[1]) begin
                    if (cnt[1] == 8'd0)
                        cnt[1] <= audf[1];
                    else
                        cnt[1] <= cnt[1] - 8'd1;
                end
            end

            if (audctl[3]) begin
                if (ch_tick[2]) begin
                    if (cnt16_23 == 16'd0)
                        cnt16_23 <= reload16_23;
                    else
                        cnt16_23 <= cnt16_23 - 16'd1;
                end
            end else begin
                if (ch_tick[2]) begin
                    if (cnt[2] == 8'd0)
                        cnt[2] <= audf[2] + (audctl[5] ? 8'd3 : 8'd0);
                    else
                        cnt[2] <= cnt[2] - 8'd1;
                end
                if (ch_tick[3]) begin
                    if (cnt[3] == 8'd0)
                        cnt[3] <= audf[3];
                    else
                        cnt[3] <= cnt[3] - 8'd1;
                end
            end

            for (int c = 0; c < 4; c = c + 1) begin
                if (borrow[c]) begin
                    if (audc[c][7] || poly5[0]) begin
                        case (audc[c][6:5])
                            2'd0: out_ff[c] <= poly_noise_bit;
                            2'd1: out_ff[c] <= ~out_ff[c];
                            2'd2: out_ff[c] <= poly4[0];
                            2'd3: out_ff[c] <= ~out_ff[c];
                        endcase
                    end
                end
            end

            if (borrow[2])
                hp_ff[0] <= out_ff[0];
            if (borrow[3])
                hp_ff[1] <= out_ff[1];
        end
    end

    logic [7:0] pot_reg [0:7] = '{8'd0, 8'd0, 8'd0, 8'd0, 8'd0, 8'd0, 8'd0, 8'd0};
    logic [7:0] pot_cnt       = 8'd0;
    logic [7:0] allpot        = 8'hFF;
    logic       pot_scanning  = 1'b0;
    logic       pot_tick;

    assign pot_tick = skctl[2] ? 1'b1 : tick_15k;

    always_ff @(posedge CLK) begin
        if (wr_en && (ADDR == 4'hB)) begin
            pot_cnt      <= 8'd0;
            allpot       <= 8'hFF;
            pot_scanning <= 1'b1;
        end else if (ENA && pot_scanning && pot_tick) begin
            for (int p = 0; p < 8; p = p + 1) begin
                if (allpot[p]) begin
                    pot_reg[p] <= pot_cnt;
                    if (POT_IN[p] || (pot_cnt == 8'd228))
                        allpot[p] <= 1'b0;
                end
            end

            if (pot_cnt == 8'd228) begin
                pot_scanning <= 1'b0;
            end else begin
                pot_cnt <= pot_cnt + 8'd1;
            end
        end
    end

    logic [9:0] tx_shift      = 10'h3FF;
    logic [3:0] tx_bit_cnt    = 4'd0;
    logic       tx_busy       = 1'b0;
    logic       tx_buf_full   = 1'b0;
    logic       serout_or_irq = 1'b0;
    logic       serout_cd_irq = 1'b0;

    logic [9:0] rx_shift      = 10'h3FF;
    logic [3:0] rx_bit_cnt    = 4'd0;
    logic       rx_busy       = 1'b0;
    logic       serin_irq     = 1'b0;
    logic       rx_overrun    = 1'b0;
    logic       rx_frame_err  = 1'b0;
    logic       serin_d       = 1'b1;

    logic ser_tx_tick, ser_rx_tick;
    assign ser_tx_tick = (skctl[6:4] == 3'b000 || skctl[6:4] == 3'b001) ? borrow[1] : borrow[3];
    assign ser_rx_tick = (skctl[6:4] == 3'b001 || skctl[6:4] == 3'b011 || skctl[6:4] == 3'b101) ? borrow[1] : borrow[3];

    assign SEROUT = skctl[3] ? (tx_shift[0] ? out_ff[0] : out_ff[1]) : tx_shift[0];

    always_ff @(posedge CLK) begin
        if (ENA) begin
            serout_or_irq <= 1'b0;
            serout_cd_irq <= 1'b0;
            serin_irq     <= 1'b0;
            serin_d       <= SERIN;

            if (wr_en && (ADDR == 4'hD)) begin
                tx_buf_full <= 1'b1;
            end

            if (!tx_busy) begin
                if (tx_buf_full) begin
                    tx_shift      <= {1'b1, serout_reg, 1'b0};
                    tx_bit_cnt    <= 4'd10;
                    tx_busy       <= 1'b1;
                    tx_buf_full   <= 1'b0;
                    serout_or_irq <= 1'b1;
                end
            end else if (ser_tx_tick) begin
                tx_shift <= {1'b1, tx_shift[9:1]};
                if (tx_bit_cnt == 4'd1) begin
                    tx_busy <= 1'b0;
                    if (!tx_buf_full)
                        serout_cd_irq <= 1'b1;
                end else begin
                    tx_bit_cnt <= tx_bit_cnt - 4'd1;
                end
            end

            if (!rx_busy) begin
                if (serin_d && !SERIN) begin
                    rx_busy    <= 1'b1;
                    rx_bit_cnt <= 4'd9;
                end
            end else if (ser_rx_tick) begin
                if (rx_bit_cnt == 4'd1) begin
                    rx_busy      <= 1'b0;
                    serin_reg    <= rx_shift[9:2];
                    serin_irq    <= 1'b1;
                    rx_frame_err <= !SERIN;
                    if (!irqst[5])
                        rx_overrun <= 1'b1;
                end else begin
                    rx_shift   <= {SERIN, rx_shift[9:1]};
                    rx_bit_cnt <= rx_bit_cnt - 4'd1;
                end
            end
        end
    end

    always_ff @(posedge CLK) begin
        if (wr_en && (ADDR == 4'hE)) begin
            irqst <= irqst | ~DIN;
        end else if (ENA) begin
            if (borrow[0] && irqen[0]) irqst[0] <= 1'b0;
            if (borrow[1] && irqen[1]) irqst[1] <= 1'b0;
            if (borrow[3] && irqen[2]) irqst[2] <= 1'b0;

            if (serout_cd_irq && irqen[3])
                irqst[3] <= 1'b0;
            else if (!irqen[3])
                irqst[3] <= 1'b1;

            if (serout_or_irq && irqen[4]) irqst[4] <= 1'b0;
            if (serin_irq     && irqen[5]) irqst[5] <= 1'b0;
        end
    end

    assign IRQ_L = &irqst;

    logic [3:0] ch_out;
    assign ch_out[0] = audc[0][4] ? 1'b1 : (audctl[2] ? (out_ff[0] ^ hp_ff[0]) : out_ff[0]);
    assign ch_out[1] = audc[1][4] ? 1'b1 : (audctl[1] ? (out_ff[1] ^ hp_ff[1]) : out_ff[1]);
    assign ch_out[2] = audc[2][4] ? 1'b1 : out_ff[2];
    assign ch_out[3] = audc[3][4] ? 1'b1 : out_ff[3];

    logic [3:0] vol0, vol1, vol2, vol3;
    assign vol0 = ch_out[0] ? audc[0][3:0] : 4'd0;
    assign vol1 = ch_out[1] ? audc[1][3:0] : 4'd0;
    assign vol2 = ch_out[2] ? audc[2][3:0] : 4'd0;
    assign vol3 = ch_out[3] ? audc[3][3:0] : 4'd0;

    logic [5:0] vol_sum;
    assign vol_sum   = {2'b00, vol0} + {2'b00, vol1} + {2'b00, vol2} + {2'b00, vol3};
    assign AUDIO_OUT = {vol_sum, 2'b00};

    logic [7:0] skstat;
    assign skstat = {
        !rx_frame_err,
        1'b1,
        !rx_overrun,
        SERIN,
        1'b1,
        1'b1,
        !rx_busy,
        1'b1
    };

    always_comb begin
        case (ADDR)
            4'h0:    DOUT = pot_reg[0];
            4'h1:    DOUT = pot_reg[1];
            4'h2:    DOUT = pot_reg[2];
            4'h3:    DOUT = pot_reg[3];
            4'h4:    DOUT = pot_reg[4];
            4'h5:    DOUT = pot_reg[5];
            4'h6:    DOUT = pot_reg[6];
            4'h7:    DOUT = pot_reg[7];
            4'h8:    DOUT = allpot;
            4'h9:    DOUT = kbcode;
            4'hA:    DOUT = audctl[7] ? poly9[7:0] : poly17[15:8];
            4'hD:    DOUT = serin_reg;
            4'hE:    DOUT = irqst;
            4'hF:    DOUT = skstat;
            default: DOUT = 8'hFF;
        endcase
    end

endmodule

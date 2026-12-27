module mc6850_acia (
    input  logic       clk,
    input  logic       clk_en,
    input  logic       reset,

    input  logic       cs,
    input  logic       rw_n,
    input  logic       rs,
    input  logic [7:0] data_in,
    output logic [7:0] data_out,

    input  logic       txc_ce,
    input  logic       rxc_ce,

    output logic       txd,
    input  logic       rxd,
    output logic       rts_n,
    input  logic       cts_n,
    input  logic       dcd_n,
    output logic       irq_n
);

    localparam [1:0] ST_START = 2'd0, ST_DATA = 2'd1, ST_STOP = 2'd2;
    localparam [1:0] DP_NONE  = 2'd0, DP_DATA = 2'd1, DP_STATUS = 2'd2;

    logic [7:0] cr;
    logic [7:0] tdr, rdr;
    logic       rdrf, tdre, dcdb, fe, ovrn, pe;
    logic       first_mr, ovrn_pend;
    logic [1:0] dcd_pend;
    logic       rts_q, irq_q, txd_q;

    logic [1:0] tx_state;
    logic [3:0] tx_bits;
    logic [7:0] tx_shift;
    logic       tx_par;
    logic [6:0] tx_cnt;

    logic [1:0] rx_state;
    logic [3:0] rx_bits;
    logic [7:0] rx_shift;
    logic       rx_par;
    logic [6:0] rx_cnt;

    logic       cts_d, dcd_d;

    assign txd   = txd_q;
    assign rts_n = rts_q;
    assign irq_n = irq_q;

    wire divon = (cr[1:0] != 2'b11);

    function automatic [6:0] divide_of(input [1:0] s);
        divide_of = (s == 2'd0) ? 7'd1 : (s == 2'd1) ? 7'd16 : 7'd64;
    endfunction

    function automatic [6:0] half_of(input [1:0] s);
        half_of = (s == 2'd0) ? 7'd0 : (s == 2'd1) ? 7'd8 : 7'd32;
    endfunction

    wire [7:0] status_rd = {
        ~irq_q,
        pe,
        ovrn,
        fe,
        cts_n,
        dcdb,
        tdre & divon & ~cts_n,
        rdrf & ~dcd_n
    };

    assign data_out = rs ? rdr : status_rd;

    wire wr_en = clk_en && cs && !rw_n;
    wire rd_en = clk_en && cs &&  rw_n;

    logic [7:0] n_cr, n_tdr, n_rdr;
    logic       n_rdrf, n_tdre, n_dcdb, n_fe, n_ovrn, n_pe, n_first_mr, n_ovrn_pend;
    logic [1:0] n_dcd_pend;
    logic       n_rts, n_irq, n_txd, upd;
    logic [1:0] n_tx_state;
    logic [3:0] n_tx_bits;
    logic [7:0] n_tx_shift;
    logic       n_tx_par;
    logic [6:0] n_tx_cnt;
    logic [1:0] n_rx_state;
    logic [3:0] n_rx_bits;
    logic [7:0] n_rx_shift;
    logic       n_rx_par;
    logic [6:0] n_rx_cnt;
    logic       rts_v, done;
    logic [3:0] w_bits, w_stop;
    logic       w_par, w_odd;
    logic [6:0] dv;
    always_comb begin
        n_cr = cr; n_tdr = tdr; n_rdr = rdr;
        n_rdrf = rdrf; n_tdre = tdre; n_dcdb = dcdb; n_fe = fe; n_ovrn = ovrn; n_pe = pe;
        n_first_mr = first_mr; n_ovrn_pend = ovrn_pend; n_dcd_pend = dcd_pend;
        n_rts = rts_q; n_txd = txd_q; n_irq = irq_q; upd = 1'b0;
        n_tx_state = tx_state; n_tx_bits = tx_bits; n_tx_shift = tx_shift; n_tx_par = tx_par; n_tx_cnt = tx_cnt;
        n_rx_state = rx_state; n_rx_bits = rx_bits; n_rx_shift = rx_shift; n_rx_par = rx_par; n_rx_cnt = rx_cnt;
        rts_v = 1'b0; done = 1'b0; dv = 7'd1;

        if ((cts_n != cts_d) || (dcd_n != dcd_d))
            upd = 1'b1;

        if (wr_en) begin
            upd = 1'b1;
            if (!rs) begin
                n_cr  = data_in;
                rts_v = (data_in[6:5] == 2'b10);
                if (data_in[1:0] == 2'b11) begin
                    if (n_first_mr) begin
                        rts_v      = 1'b1;
                        n_first_mr = 1'b0;
                    end
                    n_dcd_pend = DP_NONE;
                    n_ovrn_pend = 1'b0;
                    n_rx_state = ST_START;
                    n_rx_cnt   = 7'd0;
                    n_tx_state = ST_START;
                    n_txd      = 1'b1;
                    n_tdre     = 1'b1;
                    n_rdrf     = 1'b0;
                    n_fe       = 1'b0;
                    n_ovrn     = 1'b0;
                    n_pe       = 1'b0;
                    n_dcdb     = dcd_n;
                end
                n_rts = rts_v;
            end else if (n_cr[1:0] != 2'b11) begin
                n_tdr  = data_in;
                n_tdre = 1'b0;
            end
        end

        w_bits = n_cr[4] ? 4'd8 : 4'd7;
        w_par  = !n_cr[4] || n_cr[3];
        w_odd  = w_par && n_cr[2];
        w_stop = (n_cr[4:2] == 3'd0 || n_cr[4:2] == 3'd1 || n_cr[4:2] == 3'd4) ? 4'd2 : 4'd1;

        if (rd_en) begin
            if (!rs) begin
                if (n_dcd_pend == DP_STATUS)
                    n_dcd_pend = DP_DATA;
            end else begin
                upd = 1'b1;
                if (n_ovrn_pend) begin
                    n_ovrn      = 1'b1;
                    n_ovrn_pend = 1'b0;
                end else begin
                    n_ovrn = 1'b0;
                    n_rdrf = 1'b0;
                end
                if (n_dcd_pend == DP_DATA)
                    n_dcd_pend = DP_NONE;
            end
        end

        if (rxc_ce && n_cr[1:0] != 2'b11) begin
            upd = 1'b1;
            dv  = divide_of(n_cr[1:0]);
            if (dcd_n) begin
                if (!n_dcdb) begin
                    n_dcdb     = 1'b1;
                    n_dcd_pend = DP_STATUS;
                end
                n_rx_state = ST_START;
                n_rx_cnt   = 7'd0;
            end else begin
                if (n_dcd_pend == DP_NONE)
                    n_dcdb = 1'b0;
                if (n_rx_cnt != 7'd127)
                    n_rx_cnt = n_rx_cnt + 7'd1;
                case (n_rx_state)
                    ST_START: begin
                        if (!rxd) begin
                            if (n_rx_cnt >= half_of(n_cr[1:0])) begin
                                n_rx_state = ST_DATA;
                                n_rx_cnt   = 7'd0;
                                n_rx_shift = 8'd0;
                                n_rx_par   = 1'b0;
                                n_rx_bits  = 4'd0;
                            end
                        end else begin
                            n_rx_cnt = 7'd0;
                        end
                    end
                    ST_DATA: begin
                        if (n_rx_cnt == dv) begin
                            n_rx_cnt = 7'd0;
                            if (rxd && n_rx_bits < 4'd8)
                                n_rx_shift[n_rx_bits[2:0]] = 1'b1;
                            if (n_rx_bits != 4'd15)
                                n_rx_bits = n_rx_bits + 4'd1;
                            n_rx_par = n_rx_par ^ rxd;
                            done = (!w_par && n_rx_bits == w_bits) ||
                                   ( w_par && n_rx_bits == w_bits + 4'd1);
                            if (done) begin
                                if (n_rdrf) begin
                                    n_ovrn_pend = 1'b1;
                                end else begin
                                    if (w_odd)
                                        n_rx_par = !n_rx_par;
                                    n_pe   = (w_par && n_rx_par) ? 1'b1 : 1'b0;
                                    n_rdr  = (w_bits == 4'd7 && w_par) ? {1'b0, n_rx_shift[6:0]} : n_rx_shift;
                                    n_rdrf = 1'b1;
                                end
                                n_rx_state = ST_STOP;
                            end
                        end
                    end
                    default: begin
                        if (n_rx_cnt == dv) begin
                            n_rx_cnt   = 7'd0;
                            n_fe       = !rxd;
                            n_rx_state = ST_START;
                        end
                    end
                endcase
            end
        end

        if (txc_ce) begin
            upd = 1'b1;
            if (n_cr[1:0] != 2'b11) begin
                dv = divide_of(n_cr[1:0]);
                if (n_tx_cnt != 7'd127)
                    n_tx_cnt = n_tx_cnt + 7'd1;
                case (n_tx_state)
                    ST_START: begin
                        n_tx_cnt = 7'd0;
                        if (!n_tdre && !cts_n) begin
                            n_tx_state = ST_DATA;
                            n_tx_shift = n_tdr;
                            n_tx_bits  = 4'd0;
                            n_tx_par   = 1'b0;
                            n_tdre     = 1'b1;
                            n_txd      = 1'b0;
                        end else begin
                            n_txd = ~(n_cr[6:5] == 2'b11);
                        end
                    end
                    ST_DATA: begin
                        if (n_tx_cnt == dv) begin
                            n_tx_cnt = 7'd0;
                            if (n_tx_bits < w_bits) begin
                                n_txd     = n_tx_shift[n_tx_bits[2:0]];
                                n_tx_bits = n_tx_bits + 4'd1;
                                n_tx_par  = n_tx_par ^ n_txd;
                            end else if (n_tx_bits == w_bits && w_par) begin
                                n_tx_bits = n_tx_bits + 4'd1;
                                if (w_odd)
                                    n_tx_par = !n_tx_par;
                                n_txd = n_tx_par;
                            end else begin
                                n_tx_state = ST_STOP;
                                n_tx_bits  = 4'd0;
                                n_txd      = 1'b1;
                            end
                        end
                    end
                    default: begin
                        if (n_tx_cnt == dv) begin
                            n_tx_cnt = 7'd0;
                            if (n_tx_bits != 4'd15)
                                n_tx_bits = n_tx_bits + 4'd1;
                            if (n_tx_bits == w_stop)
                                n_tx_state = ST_START;
                        end
                    end
                endcase
            end
        end

        if (upd) begin
            n_irq = !((n_cr[6:5] == 2'b01) && (n_cr[1:0] != 2'b11) && n_tdre && !cts_n) &&
                    !( n_cr[7]             && (n_cr[1:0] != 2'b11) && (n_rdrf || n_dcd_pend != DP_NONE));
        end
    end

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            cr <= 8'h03; tdr <= 8'd0; rdr <= 8'd0;
            rdrf <= 1'b0; tdre <= 1'b1; dcdb <= 1'b0; fe <= 1'b0; ovrn <= 1'b0; pe <= 1'b0;
            first_mr <= 1'b1; ovrn_pend <= 1'b0; dcd_pend <= DP_NONE;
            rts_q <= 1'b1; irq_q <= 1'b1; txd_q <= 1'b1;
            tx_state <= ST_START; tx_bits <= 4'd0; tx_shift <= 8'd0; tx_par <= 1'b0; tx_cnt <= 7'd0;
            rx_state <= ST_START; rx_bits <= 4'd0; rx_shift <= 8'd0; rx_par <= 1'b0; rx_cnt <= 7'd0;
            cts_d <= 1'b0; dcd_d <= 1'b0;
        end else begin
            cr <= n_cr; tdr <= n_tdr; rdr <= n_rdr;
            rdrf <= n_rdrf; tdre <= n_tdre; dcdb <= n_dcdb; fe <= n_fe; ovrn <= n_ovrn; pe <= n_pe;
            first_mr <= n_first_mr; ovrn_pend <= n_ovrn_pend; dcd_pend <= n_dcd_pend;
            rts_q <= n_rts; irq_q <= n_irq; txd_q <= n_txd;
            tx_state <= n_tx_state; tx_bits <= n_tx_bits; tx_shift <= n_tx_shift; tx_par <= n_tx_par; tx_cnt <= n_tx_cnt;
            rx_state <= n_rx_state; rx_bits <= n_rx_bits; rx_shift <= n_rx_shift; rx_par <= n_rx_par; rx_cnt <= n_rx_cnt;
            cts_d <= cts_n; dcd_d <= dcd_n;
        end
    end

endmodule

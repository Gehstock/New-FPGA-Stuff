module pit8253 #(
    parameter bit PIT8254 = 1'b0
)(
    input  logic       clk,
    input  logic       reset,

    input  logic       cs,
    input  logic       wr,
    input  logic       rd,
    input  logic [1:0] rs,
    input  logic [7:0] data_in,
    output logic [7:0] data_out,

    input  logic [2:0] clk_ce,
    input  logic [2:0] gate_in,
    output logic [2:0] out
);

    function automatic [2:0] mode_of(input [3:1] c);
        mode_of = c[2] ? {1'b0, c[2:1]} : c[3:1];
    endfunction

    function automatic [15:0] dec_val(input [15:0] v, input bcd, input [1:0] n);
        logic [3:0] un, tn, hn, kn;
        logic [4:0] x;
        logic       bu, bt, bh;
        begin
            if (!bcd) begin
                dec_val = v - {14'd0, n};
            end else begin
                bu = (v[3:0] < {2'b00, n});
                un = bu ? (4'd10 + v[3:0] - {2'b00, n}) : (v[3:0] - {2'b00, n});
                bt = bu && (v[7:4] == 4'd0);
                tn = bu ? ((v[7:4] == 4'd0) ? 4'd9 : (v[7:4] - 4'd1)) : v[7:4];
                bh = bt && (v[11:8] == 4'd0);
                hn = bt ? ((v[11:8] == 4'd0) ? 4'd9 : (v[11:8] - 4'd1)) : v[11:8];
                x  = {1'b0, v[15:12]} + 5'd9;
                kn = bh ? ((x >= 5'd20) ? x[3:0] - 4'd4 : (x >= 5'd10) ? x[3:0] - 4'd10 : x[3:0]) : v[15:12];
                dec_val = {kn, hn, tn, un};
            end
        end
    endfunction

    wire [23:0] rdat_f;
    wire  [2:0] pin_f;

    genvar i;
    generate for (i = 0; i < 3; i = i + 1) begin : ctr
        localparam [1:0] ID  = i[1:0];
        localparam [2:0] RBB = i[2:0] + 3'd1;

        logic [5:0]  ctrl;
        logic [15:0] val;
        logic [15:0] cnt;
        logic [15:0] latch;
        logic [7:0]  lowcnt;
        logic [7:0]  status;
        logic [1:0]  ph;
        logic [1:0]  lat_cnt;
        logic        outp;
        logic        pin;
        logic        gate_reg;
        logic        rose;
        logic        lat_stat;
        logic        null_c;
        logic        rmsb, wmsb;
        logic        cnt_wr;

        logic [5:0]  n_ctrl;
        logic [15:0] n_val, n_cnt, n_latch;
        logic [7:0]  n_lowcnt, n_status;
        logic [1:0]  n_ph, n_lat_cnt;
        logic        n_outp, n_pin, n_gate_reg, n_rose, n_lat_stat, n_null, n_rmsb, n_wmsb, n_cnt_wr;
        logic        e;
        logic        do_ld;
        logic [15:0] ldv, ldn, rbv;

        wire         w_e     = cs && wr;
        wire  [1:0]  a_e     = rs;
        wire  [7:0]  d_e     = data_in;

        wire bus_ctl = w_e && (a_e == 2'd3);
        wire cw_lat  = bus_ctl && (d_e[7:6] == ID) && (d_e[5:4] == 2'b00);
        wire cw_set  = bus_ctl && (d_e[7:6] == ID) && (d_e[5:4] != 2'b00);
        wire rbc     = PIT8254 && bus_ctl && (d_e[7:6] == 2'b11) && d_e[RBB];
        wire rb_st   = rbc && !d_e[4];
        wire rb_ct   = cw_lat || (rbc && !d_e[5]);
        wire cnt_w   = w_e && (a_e == ID);
        wire rd_sel  = cs && rd && (rs == ID);

        always_comb begin : ev
            n_ctrl = ctrl; n_val = val; n_cnt = cnt; n_latch = latch; n_lowcnt = lowcnt; n_status = status;
            n_ph = ph; n_lat_cnt = lat_cnt; n_outp = outp; n_pin = pin; n_gate_reg = gate_reg; n_rose = rose;
            n_lat_stat = lat_stat; n_null = null_c; n_rmsb = rmsb; n_wmsb = wmsb; n_cnt_wr = cnt_wr;
            e = 1'b0; do_ld = 1'b0; ldv = 16'd0; ldn = 16'd0; rbv = 16'd0;

            if (gate_in[i] != gate_reg) begin
                n_gate_reg = gate_in[i];
                if (gate_in[i] && (ctrl[2] || ctrl[1]))
                    n_rose = 1'b1;
                if (n_ctrl[2] && !n_gate_reg)
                    n_outp = 1'b1;
                n_pin = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
            end

            if (rb_st && !n_lat_stat) begin
                n_status   = {n_outp, n_null, n_ctrl};
                n_lat_stat = 1'b1;
            end
            if (rb_ct && !n_rmsb && n_lat_cnt == 2'd0) begin
                rbv = (n_ctrl[2] && n_ctrl[1]) ? {n_val[15:1], 1'b0} : n_val;
                case (n_ctrl[5:4])
                    2'd1:    begin n_latch = {rbv[7:0],  rbv[7:0]};  n_lat_cnt = 2'd1; end
                    2'd2:    begin n_latch = {rbv[15:8], rbv[15:8]}; n_lat_cnt = 2'd1; end
                    2'd3:    begin n_latch = rbv;                    n_lat_cnt = 2'd2; end
                    default: ;
                endcase
            end

            if (cw_set) begin
                n_ctrl = d_e[5:0]; n_null = 1'b1; n_wmsb = 1'b0; n_rmsb = 1'b0; n_ph = 2'd0; n_cnt_wr = 1'b0;
                n_lat_cnt = 2'd0; n_lat_stat = 1'b0;
                if ((mode_of(d_e[3:1]) != 3'd0) != n_outp) begin
                    n_outp = (mode_of(d_e[3:1]) != 3'd0);
                    n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                end
            end

            if (cnt_w) begin
                case (n_ctrl[5:4])
                    2'd1: begin
                        ldv = {8'h00, d_e}; do_ld = 1'b1;
                        if (mode_of(n_ctrl[3:1]) == 3'd0 && n_outp != 1'b0) begin
                            n_outp = 1'b0;
                            n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                        end
                    end
                    2'd2: begin
                        ldv = {d_e, 8'h00}; do_ld = 1'b1;
                        if (mode_of(n_ctrl[3:1]) == 3'd0 && n_outp != 1'b0) begin
                            n_outp = 1'b0;
                            n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                        end
                    end
                    2'd3: begin
                        if (n_wmsb) begin
                            ldv = {d_e, n_lowcnt}; do_ld = 1'b1;
                        end else begin
                            n_lowcnt = d_e;
                            if (mode_of(n_ctrl[3:1]) == 3'd0) begin
                                n_ph = 2'd0;
                                if (n_outp != 1'b0) begin
                                    n_outp = 1'b0;
                                    n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                end
                            end
                        end
                        n_wmsb = ~n_wmsb;
                    end
                    default: ;
                endcase
            end

            if (do_ld) begin
                n_cnt_wr = 1'b1;
                ldn = ldv;
                if (ldv == 16'd1) begin
                    if (mode_of(n_ctrl[3:1]) == 3'd2) ldn = 16'd2;
                    if (mode_of(n_ctrl[3:1]) == 3'd3) ldn = 16'd0;
                end
                n_cnt = ldn;
                if (n_ctrl[2]) begin
                    if (n_ph == 2'd0) n_ph = 2'd1;
                end else if (n_ctrl[3:1] == 3'd0 || n_ctrl[3:1] == 3'd4) begin
                    n_ph = 2'd1;
                end
            end

            if (rd_sel) begin
                if (n_lat_stat)               n_lat_stat = 1'b0;
                else if (n_lat_cnt != 2'd0)   begin n_rmsb = ~n_rmsb; n_lat_cnt = n_lat_cnt - 2'd1; end
                else if (n_ctrl[5:4] == 2'd3) n_rmsb = ~n_rmsb;
            end

            if (clk_ce[i]) begin
                if (n_rose) begin
                    if ((n_ctrl[2] && n_cnt_wr) || (!n_ctrl[2] && n_ctrl[1])) n_ph = 2'd1;
                    n_rose = 1'b0;
                end
                e = 1'b1;
                case (mode_of(n_ctrl[3:1]))
                    3'd0: begin
                        if (n_ph != 2'd0) begin
                            if (n_ph == 2'd1) begin e = 1'b0; n_ph = 2'd2; n_val = n_cnt; n_null = 1'b0; end
                            if (n_gate_reg) begin
                                if (n_ph == 2'd2 && e && n_val == 16'd1) begin
                                    e = 1'b0; n_ph = 2'd3; n_val = 16'd0;
                                    if (n_outp != 1'b1) begin
                                        n_outp = 1'b1;
                                        n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                    end
                                end
                                n_val = dec_val(n_val, n_ctrl[0], {1'b0, e});
                            end
                        end
                    end
                    3'd1: begin
                        if (n_ph == 2'd1) begin
                            e = 1'b0; n_ph = 2'd2; n_val = n_cnt; n_null = 1'b0;
                            if (n_outp != 1'b0) begin
                                n_outp = 1'b0;
                                n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                            end
                        end
                        if (n_ph == 2'd2 && e && n_val == 16'd1) begin
                            n_ph = 2'd3;
                            if (n_outp != 1'b1) begin
                                n_outp = 1'b1;
                                n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                            end
                        end
                        n_val = dec_val(n_val, n_ctrl[0], {1'b0, e});
                    end
                    3'd2: begin
                        if (!n_gate_reg || n_ph == 2'd0) begin
                            if (n_outp != 1'b1) begin
                                n_outp = 1'b1;
                                n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                            end
                        end else begin
                            if (n_ph == 2'd1) begin e = 1'b0; n_ph = 2'd2; n_val = n_cnt; n_null = 1'b0; end
                            if (n_ph == 2'd2 && (e ? (n_val == 16'd1 || n_val == 16'd2) : (n_val == 16'd1))) begin
                                n_ph = 2'd3;
                                if (n_outp != 1'b0) begin
                                    n_outp = 1'b0;
                                    n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                end
                            end
                            if (e && n_ph == 2'd3 && n_val == 16'd1) begin
                                e = 1'b0; n_ph = 2'd2; n_val = n_cnt; n_null = 1'b0;
                                if (n_outp != 1'b1) begin
                                    n_outp = 1'b1;
                                    n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                end
                            end
                            n_val = dec_val(n_val, n_ctrl[0], {1'b0, e});
                        end
                    end
                    3'd3: begin
                        if (!n_gate_reg || n_ph == 2'd0) begin
                            if (n_outp != 1'b1) begin
                                n_outp = 1'b1;
                                n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                            end
                        end else begin
                            if (n_ph == 2'd1) begin e = 1'b0; n_ph = 2'd2; n_val = n_cnt; n_null = 1'b0; end
                            if (e) begin
                                if (n_ph == 2'd2 && e && (n_val == 16'd1 || n_val == 16'd2)) begin
                                    e = 1'b0; n_ph = 2'd3; n_val = n_cnt; n_null = 1'b0;
                                    if (n_outp != 1'b0) begin
                                        n_outp = 1'b0;
                                        n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                    end
                                end
                                if (n_ph == 2'd3 && (e ? (n_val >= 16'd1 && n_val <= 16'd3) : (n_val == 16'd1))) begin
                                    if (e && n_val != 16'd1) e = 1'b0;
                                    n_ph = 2'd2; n_val = n_cnt; n_null = 1'b0;
                                    if (n_outp != 1'b1) begin
                                        n_outp = 1'b1;
                                        n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                    end
                                end
                                n_val = dec_val(n_val, n_ctrl[0], {e, 1'b0});
                            end
                        end
                    end
                    3'd4, 3'd5: begin
                        if (!(n_ctrl[3:1] == 3'd4 && !n_gate_reg)) begin
                            if (n_ph == 2'd1) begin e = 1'b0; n_ph = 2'd2; n_val = n_cnt; n_null = 1'b0; end
                            if (n_ph == 2'd2 && (n_val == 16'd0 || e && n_val == 16'd1)) begin
                                if (n_val != 16'd0) e = 1'b0;
                                n_ph = 2'd3; n_val = 16'd0;
                                if (n_outp != 1'b0) begin
                                    n_outp = 1'b0;
                                    n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                end
                            end
                            if (e && n_ph == 2'd3) begin
                                e = 1'b0; n_ph = 2'd0; n_val = dec_val(n_val, n_ctrl[0], 2'd1);
                                if (n_outp != 1'b1) begin
                                    n_outp = 1'b1;
                                    n_pin  = (n_ctrl[2] && !n_gate_reg) ? 1'b1 : n_outp;
                                end
                            end
                            n_val = dec_val(n_val, n_ctrl[0], {1'b0, e});
                        end
                    end
                    default: ;
                endcase
            end
        end

        always_ff @(posedge clk) begin
            if (reset) begin
                ctrl <= 6'h30; val <= 16'd0; cnt <= 16'd0; ph <= 2'd0; lat_cnt <= 2'd0;
                outp <= 1'b1; pin <= 1'b1; gate_reg <= 1'b1; rose <= 1'b0; lat_stat <= 1'b0; null_c <= 1'b1;
                rmsb <= 1'b0; wmsb <= 1'b0; cnt_wr <= 1'b0;
                latch <= 16'd0; lowcnt <= 8'd0; status <= 8'd0;
            end else begin
                ctrl <= n_ctrl; val <= n_val; cnt <= n_cnt; ph <= n_ph; lat_cnt <= n_lat_cnt;
                outp <= n_outp; pin <= n_pin; gate_reg <= n_gate_reg; rose <= n_rose; lat_stat <= n_lat_stat;
                null_c <= n_null; rmsb <= n_rmsb; wmsb <= n_wmsb; cnt_wr <= n_cnt_wr;
                latch <= n_latch; lowcnt <= n_lowcnt; status <= n_status;
            end
        end

        wire [15:0] mv = (ctrl[2] && ctrl[1]) ? {val[15:1], 1'b0} : val;
        logic [7:0] rd_data;
        always_comb begin : rdmux
            if (lat_stat)                rd_data = status;
            else if (lat_cnt != 2'd0)    rd_data = rmsb ? latch[15:8] : latch[7:0];
            else case (ctrl[5:4])
                2'd1:    rd_data = mv[7:0];
                2'd2:    rd_data = mv[15:8];
                2'd3:    rd_data = wmsb ? ~lowcnt : (rmsb ? mv[15:8] : mv[7:0]);
                default: rd_data = 8'd0;
            endcase
        end

        assign rdat_f[8*i +: 8] = rd_data;
        assign pin_f[i]         = pin;
    end endgenerate

    assign out      = pin_f;
    assign data_out = (rs == 2'd0) ? rdat_f[7:0] :
                      (rs == 2'd1) ? rdat_f[15:8] :
                      (rs == 2'd2) ? rdat_f[23:16] : 8'h00;

endmodule

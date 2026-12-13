module z80_sio (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        m1_n,
    input  logic        ba_sel,
    input  logic        cd_sel,
    input  logic        ce_n,
    input  logic        iorq_n,
    input  logic        rd_n,
    input  logic [7:0]  din,
    output logic [7:0]  dout,
    output logic        dout_en,

    input  logic        txca,
    input  logic        rxca,
    input  logic        rxa,
    output logic        txda,
    input  logic        ctsa_n,
    input  logic        dcda_n,
    output logic        dtra_n,
    output logic        rtsa_n,

    input  logic        txcb,
    input  logic        rxcb,
    input  logic        rxb,
    output logic        txdb,
    input  logic        ctsb_n,
    input  logic        dcdb_n,
    output logic        dtrb_n,
    output logic        rtsb_n,

    input  logic        iei,
    output logic        ieo,
    output logic        int_n
);

    logic [7:0] int_vector;
    logic       status_affects_vector;
    logic [7:0] ack_vector_latched;
    logic       ack_active;

    logic       ch_a_rx_int, ch_a_tx_int;
    logic       ch_b_rx_int, ch_b_tx_int;
    logic       ch_a_spec_rx, ch_b_spec_rx;
    logic [3:0] int_in_service;

    logic [7:0] ch_a_dout, ch_b_dout;
    logic       ch_a_we, ch_b_we;
    logic       ch_a_re, ch_b_re;
    logic [2:0] ch_a_reg_sel, ch_b_reg_sel;

    logic [2:0] pointer_a;
    logic [2:0] pointer_b;

    wire is_sio_we_raw  = (!ce_n && !iorq_n && m1_n && rd_n);
    wire is_sio_re_raw  = (!ce_n && !iorq_n && m1_n && !rd_n);
    wire is_int_ack_raw = (!iorq_n && !m1_n);

    logic is_sio_we_d, is_sio_re_d, is_int_ack_d;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            is_sio_we_d  <= 1'b0;
            is_sio_re_d  <= 1'b0;
            is_int_ack_d <= 1'b0;
        end else begin
            is_sio_we_d  <= is_sio_we_raw;
            is_sio_re_d  <= is_sio_re_raw;
            is_int_ack_d <= is_int_ack_raw;
        end
    end

    wire we_pulse = is_sio_we_raw && !is_sio_we_d;
    wire re_end   = !is_sio_re_raw && is_sio_re_d;
    wire int_ack  = is_int_ack_raw && !is_int_ack_d;

    logic reti_prefix_ed;
    wire m1_read = (!m1_n) && (!rd_n) && (iorq_n);
    logic m1_read_d;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m1_read_d      <= 1'b0;
            reti_prefix_ed <= 1'b0;
        end else begin
            m1_read_d <= m1_read;
            if (m1_read && !m1_read_d) begin
                if (din == 8'hED)
                    reti_prefix_ed <= 1'b1;
                else if (din != 8'h4D)
                    reti_prefix_ed <= 1'b0;
            end
        end
    end
    wire reti_detected = m1_read && !m1_read_d && reti_prefix_ed && (din == 8'h4D);
    wire wr0_reti_a    = ch_a_we && cd_sel && (pointer_a == 3'd0) && (din[5:3] == 3'b111);

    assign ch_a_we = we_pulse && !ba_sel;
    assign ch_b_we = we_pulse && ba_sel;
    assign ch_a_re = re_end && !ba_sel;
    assign ch_b_re = re_end && ba_sel;

    assign ch_a_reg_sel = cd_sel ? pointer_a : 3'd0;
    assign ch_b_reg_sel = cd_sel ? pointer_b : 3'd0;

    logic int_req_valid;
    always_comb begin
        int_req_valid = 1'b0;
        if (iei) begin
            if (ch_a_rx_int && !int_in_service[3])
                int_req_valid = 1'b1;
            else if (ch_a_tx_int && !int_in_service[3] && !int_in_service[2])
                int_req_valid = 1'b1;
            else if (ch_b_rx_int && !int_in_service[3] && !int_in_service[2] && !int_in_service[1])
                int_req_valid = 1'b1;
            else if (ch_b_tx_int && (int_in_service == 4'b0000))
                int_req_valid = 1'b1;
        end
    end

    logic [7:0] calc_vector;
    always_comb begin
        if (!status_affects_vector) begin
            calc_vector = int_vector;
        end else begin
            if      (ch_a_rx_int) calc_vector = {int_vector[7:4], ch_a_spec_rx ? 3'b111 : 3'b110, int_vector[0]};
            else if (ch_a_tx_int) calc_vector = {int_vector[7:4], 3'b100, int_vector[0]};
            else if (ch_b_rx_int) calc_vector = {int_vector[7:4], ch_b_spec_rx ? 3'b011 : 3'b010, int_vector[0]};
            else if (ch_b_tx_int) calc_vector = {int_vector[7:4], 3'b000, int_vector[0]};
            else                  calc_vector = {int_vector[7:4], 3'b011, int_vector[0]};
        end
    end

    assign dout_en = is_sio_re_raw || (is_int_ack_raw && (ack_active || int_req_valid));

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pointer_a <= 3'd0;
        end else if (ch_a_we) begin
            if (cd_sel) begin
                if (pointer_a == 3'd0) begin
                    if (din[5:3] == 3'b011)
                        pointer_a <= 3'd0;
                    else
                        pointer_a <= din[2:0];
                end else begin
                    pointer_a <= 3'd0;
                end
            end else begin
                pointer_a <= 3'd0;
            end
        end else if (ch_a_re) begin
            if (cd_sel) pointer_a <= 3'd0;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pointer_b             <= 3'd0;
            int_vector            <= 8'h00;
            status_affects_vector <= 1'b0;
        end else if (ch_b_we) begin
            if (cd_sel) begin
                if (pointer_b == 3'd0) begin
                    if (din[5:3] == 3'b011)
                        pointer_b <= 3'd0;
                    else
                        pointer_b <= din[2:0];
                end else begin
                    if (pointer_b == 3'd1) status_affects_vector <= din[2];
                    if (pointer_b == 3'd2) int_vector <= din;
                    pointer_b <= 3'd0;
                end
            end else begin
                pointer_b <= 3'd0;
            end
        end else if (ch_b_re) begin
            if (cd_sel) pointer_b <= 3'd0;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            int_in_service     <= 4'b0000;
            ack_vector_latched <= 8'h00;
            ack_active         <= 1'b0;
        end else begin
            if (!is_int_ack_raw) begin
                ack_active <= 1'b0;
            end

            if ((reti_detected && iei) || wr0_reti_a) begin
                if      (int_in_service[3]) int_in_service[3] <= 1'b0;
                else if (int_in_service[2]) int_in_service[2] <= 1'b0;
                else if (int_in_service[1]) int_in_service[1] <= 1'b0;
                else if (int_in_service[0]) int_in_service[0] <= 1'b0;
            end

            if (int_ack && int_req_valid) begin
                ack_vector_latched <= calc_vector;
                ack_active         <= 1'b1;
                if      (ch_a_rx_int) int_in_service[3] <= 1'b1;
                else if (ch_a_tx_int) int_in_service[2] <= 1'b1;
                else if (ch_b_rx_int) int_in_service[1] <= 1'b1;
                else if (ch_b_tx_int) int_in_service[0] <= 1'b1;
            end
        end
    end

    z80_sio_channel channel_a (
        .clk         (clk),
        .rst_n       (rst_n),
        .we          (ch_a_we),
        .re          (ch_a_re),
        .cd_sel      (cd_sel),
        .reg_sel     (ch_a_reg_sel),
        .din         (din),
        .rr2_vector  (calc_vector),
        .is_ch_b     (1'b0),
        .any_int_pend(ch_a_rx_int || ch_a_tx_int || ch_b_rx_int || ch_b_tx_int),
        .dout        (ch_a_dout),
        .txc         (txca),
        .rxc         (rxca),
        .rx          (rxa),
        .tx          (txda),
        .cts_n       (ctsa_n),
        .dcd_n       (dcda_n),
        .dtr_n       (dtra_n),
        .rts_n       (rtsa_n),
        .rx_int      (ch_a_rx_int),
        .tx_int      (ch_a_tx_int),
        .spec_rx_cond(ch_a_spec_rx)
    );

    z80_sio_channel channel_b (
        .clk         (clk),
        .rst_n       (rst_n),
        .we          (ch_b_we),
        .re          (ch_b_re),
        .cd_sel      (cd_sel),
        .reg_sel     (ch_b_reg_sel),
        .din         (din),
        .rr2_vector  (calc_vector),
        .is_ch_b     (1'b1),
        .any_int_pend(1'b0),
        .dout        (ch_b_dout),
        .txc         (txcb),
        .rxc         (rxcb),
        .rx          (rxb),
        .tx          (txdb),
        .cts_n       (ctsb_n),
        .dcd_n       (dcdb_n),
        .dtr_n       (dtrb_n),
        .rts_n       (rtsb_n),
        .rx_int      (ch_b_rx_int),
        .tx_int      (ch_b_tx_int),
        .spec_rx_cond(ch_b_spec_rx)
    );

    assign ieo   = iei && !int_req_valid && (int_in_service == 4'b0000);
    assign int_n = int_req_valid ? 1'b0 : 1'b1;

    always_comb begin
        if (is_int_ack_raw) begin
            dout = ack_active ? ack_vector_latched : calc_vector;
        end else if (!ba_sel) begin
            dout = ch_a_dout;
        end else begin
            dout = ch_b_dout;
        end
    end

endmodule


module z80_sio_channel (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        we,
    input  logic        re,
    input  logic        cd_sel,
    input  logic [2:0]  reg_sel,
    input  logic [7:0]  din,
    input  logic [7:0]  rr2_vector,
    input  logic        is_ch_b,
    input  logic        any_int_pend,
    output logic [7:0]  dout,

    input  logic        txc,
    input  logic        rxc,
    input  logic        rx,
    output logic        tx,
    input  logic        cts_n,
    input  logic        dcd_n,
    output logic        dtr_n,
    output logic        rts_n,
    output logic        rx_int,
    output logic        tx_int,
    output logic        spec_rx_cond
);

    logic [7:0] wr [0:7];
    logic [7:0] rr0, rr1;

    logic [7:0] rx_fifo_data [0:2];
    logic [7:0] rx_fifo_err  [0:2];
    logic [1:0] rx_fifo_cnt;
    logic       rx_first;

    logic [9:0] tx_shift;
    logic [3:0] tx_bit_cnt;
    logic [5:0] tx_clk_div;
    logic       tx_buffer_empty;
    logic       tx_int_pending;
    logic       tx_int_disarm;

    logic [7:0] rx_shift;
    logic [7:0] next_shift;
    logic [3:0] rx_bit_cnt;
    logic [5:0] rx_clk_div;
    logic       rx_active;
    logic       sync_hunt;
    logic       rx_overrun;
    logic       rx_framing_err;

    logic txc_q, rxc_q, rx_q;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            txc_q <= 1'b0;
            rxc_q <= 1'b0;
            rx_q  <= 1'b1;
        end else begin
            txc_q <= txc;
            rxc_q <= rxc;
            rx_q  <= rx;
        end
    end

    wire txc_fall = (!txc && txc_q);
    wire rxc_rise = (rxc && !rxc_q);
    wire rx_fall  = (!rx && rx_q);

    wire ch_reset      = we && cd_sel && (reg_sel == 3'd0) && (din[5:3] == 3'b011);
    wire en_int_nxt_rx = we && cd_sel && (reg_sel == 3'd0) && (din[5:3] == 3'b100);
    wire reset_tx_int  = we && cd_sel && (reg_sel == 3'd0) && (din[5:3] == 3'b101);
    wire reset_err     = we && cd_sel && (reg_sel == 3'd0) && (din[5:3] == 3'b110);
    wire enter_hunt    = we && cd_sel && ((reg_sel == 3'd3 && din[4]) || (reg_sel == 3'd0 && din[5:3] == 3'b010));

    logic [5:0] clk_div_max;
    always_comb begin
        case (wr[4][7:6])
            2'b00: clk_div_max = 6'd0;
            2'b01: clk_div_max = 6'd15;
            2'b10: clk_div_max = 6'd31;
            2'b11: clk_div_max = 6'd63;
        endcase
    end

    wire async_mode = (wr[4][3:2] != 2'b00);
    wire rx_allowed = wr[3][0] && (!wr[3][5] || !dcd_n);
    wire tx_allowed = wr[5][3] && (!wr[3][5] || !cts_n);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < 8; i++) wr[i] <= 8'h00;
        end else if (ch_reset) begin
            for (int i = 0; i < 8; i++) wr[i] <= 8'h00;
        end else if (we && cd_sel) begin
            wr[reg_sel] <= din;
        end
    end

    wire all_sent          = tx_buffer_empty && (tx_bit_cnt == 4'd0);
    wire rx_char_available = (rx_fifo_cnt != 2'd0);

    assign dtr_n        = !wr[5][7];
    assign rts_n        = (!wr[5][1] && (!async_mode || all_sent)) ? 1'b1 : 1'b0;
    assign spec_rx_cond = (wr[1][4:3] != 2'b00) && (rx_overrun || rx_framing_err);
    assign tx_int       = wr[1][1] && tx_int_pending && !tx_int_disarm;

    always_comb begin
        rx_int = 1'b0;
        case (wr[1][4:3])
            2'b00: rx_int = 1'b0;
            2'b01: rx_int = rx_char_available && (rx_fifo_err[0][0] || spec_rx_cond);
            2'b10: rx_int = rx_char_available;
            2'b11: rx_int = rx_char_available;
        endcase
    end

    always_comb begin
        rr0 = {1'b0, 1'b0, !cts_n, sync_hunt, !dcd_n, tx_buffer_empty, is_ch_b ? 1'b0 : any_int_pend, rx_char_available};
        rr1 = {1'b0, rx_framing_err, rx_overrun, 1'b0, 3'b000, all_sent};

        if (!cd_sel) begin
            dout = rx_fifo_data[0];
        end else begin
            case (reg_sel)
                3'd0:    dout = rr0;
                3'd1:    dout = rr1;
                3'd2:    dout = is_ch_b ? rr2_vector : 8'h00;
                default: dout = rr0;
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx              <= 1'b1;
            tx_shift        <= 10'h3FF;
            tx_bit_cnt      <= 4'd0;
            tx_clk_div      <= 6'd0;
            tx_buffer_empty <= 1'b1;
            tx_int_pending  <= 1'b0;
            tx_int_disarm   <= 1'b0;
        end else if (ch_reset) begin
            tx              <= 1'b1;
            tx_shift        <= 10'h3FF;
            tx_bit_cnt      <= 4'd0;
            tx_clk_div      <= 6'd0;
            tx_buffer_empty <= 1'b1;
            tx_int_pending  <= 1'b0;
            tx_int_disarm   <= 1'b0;
        end else begin
            if (reset_tx_int) begin
                tx_int_disarm  <= 1'b1;
                tx_int_pending <= 1'b0;
            end

            if (!wr[5][3]) begin
                tx_int_pending <= 1'b0;
            end

            if (we && !cd_sel) begin
                if (async_mode) begin
                    tx_shift   <= {1'b1, din, 1'b0};
                    tx_bit_cnt <= (wr[4][3:2] == 2'b11) ? 4'd11 : 4'd10;
                end else begin
                    tx_shift   <= {2'b11, din};
                    tx_bit_cnt <= 4'd8;
                end
                tx_buffer_empty <= 1'b0;
                tx_int_pending  <= 1'b0;
                tx_int_disarm   <= 1'b0;
                tx_clk_div      <= 6'd0;
            end else if (txc_fall && tx_allowed) begin
                if (tx_bit_cnt > 4'd0) begin
                    if (tx_clk_div >= clk_div_max) begin
                        tx_clk_div <= 6'd0;
                        tx         <= tx_shift[0];
                        tx_shift   <= {1'b1, tx_shift[9:1]};
                        tx_bit_cnt <= tx_bit_cnt - 4'd1;
                        if (tx_bit_cnt == 4'd1) begin
                            tx_buffer_empty <= 1'b1;
                            tx_int_pending  <= 1'b1;
                        end
                    end else begin
                        tx_clk_div <= tx_clk_div + 6'd1;
                    end
                end
            end
        end
    end

    logic       rx_push;
    logic [7:0] rx_push_byte;
    logic       rx_push_ferr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_shift        <= 8'h00;
            rx_bit_cnt      <= 4'd0;
            rx_clk_div      <= 6'd0;
            rx_active       <= 1'b0;
            sync_hunt       <= 1'b1;
            rx_overrun      <= 1'b0;
            rx_framing_err  <= 1'b0;
            rx_fifo_cnt     <= 2'd0;
            rx_first        <= 1'b1;
            rx_fifo_data[0] <= 8'h00; rx_fifo_data[1] <= 8'h00; rx_fifo_data[2] <= 8'h00;
            rx_fifo_err[0]  <= 8'h00; rx_fifo_err[1]  <= 8'h00; rx_fifo_err[2]  <= 8'h00;
        end else if (ch_reset) begin
            rx_shift        <= 8'h00;
            rx_bit_cnt      <= 4'd0;
            rx_clk_div      <= 6'd0;
            rx_active       <= 1'b0;
            sync_hunt       <= 1'b1;
            rx_overrun      <= 1'b0;
            rx_framing_err  <= 1'b0;
            rx_fifo_cnt     <= 2'd0;
            rx_first        <= 1'b1;
            rx_fifo_data[0] <= 8'h00; rx_fifo_data[1] <= 8'h00; rx_fifo_data[2] <= 8'h00;
            rx_fifo_err[0]  <= 8'h00; rx_fifo_err[1]  <= 8'h00; rx_fifo_err[2]  <= 8'h00;
        end else begin
            rx_push      = 1'b0;
            rx_push_byte = 8'h00;
            rx_push_ferr = 1'b0;

            if (en_int_nxt_rx) begin
                rx_first <= 1'b1;
            end

            if (we && cd_sel && (reg_sel == 3'd3) && din[0] && !wr[3][0]) begin
                rx_first <= 1'b1;
            end

            if (reset_err) begin
                rx_overrun     <= 1'b0;
                rx_framing_err <= 1'b0;
                if ((wr[1][4:3] == 2'b01) && (rx_overrun || rx_framing_err) && (rx_fifo_cnt > 2'd0)) begin
                    rx_fifo_data[0] <= rx_fifo_data[1];
                    rx_fifo_data[1] <= rx_fifo_data[2];
                    rx_fifo_err[0]  <= rx_fifo_err[1];
                    rx_fifo_err[1]  <= rx_fifo_err[2];
                    rx_fifo_cnt     <= rx_fifo_cnt - 2'd1;
                end
            end

            if (enter_hunt) begin
                sync_hunt  <= 1'b1;
                rx_bit_cnt <= 4'd0;
                rx_active  <= 1'b0;
            end

            if (rx_allowed) begin
                if (async_mode) begin
                    if (!rx_active) begin
                        if (rx_fall) begin
                            rx_active  <= 1'b1;
                            rx_bit_cnt <= 4'd0;
                            rx_clk_div <= {1'b0, clk_div_max[5:1]};
                        end
                    end else if (rxc_rise) begin
                        if (rx_clk_div == 6'd0) begin
                            rx_clk_div <= clk_div_max;
                            if (rx_bit_cnt == 4'd0) begin
                                if (rx == 1'b0)
                                    rx_bit_cnt <= 4'd1;
                                else
                                    rx_active <= 1'b0;
                            end else if (rx_bit_cnt <= 4'd8) begin
                                rx_shift   <= {rx, rx_shift[7:1]};
                                rx_bit_cnt <= rx_bit_cnt + 4'd1;
                            end else begin
                                rx_active    <= 1'b0;
                                rx_bit_cnt   <= 4'd0;
                                rx_push      = 1'b1;
                                rx_push_byte = rx_shift;
                                rx_push_ferr = !rx;
                            end
                        end else begin
                            rx_clk_div <= rx_clk_div - 6'd1;
                        end
                    end
                end else if (rxc_rise) begin
                    if (sync_hunt) begin
                        next_shift = {rx, rx_shift[7:1]};
                        rx_shift <= next_shift;
                        if (next_shift == wr[6] || next_shift == wr[7]) begin
                            sync_hunt  <= 1'b0;
                            rx_bit_cnt <= 4'd0;
                        end
                    end else begin
                        if (rx_bit_cnt == 4'd7) begin
                            rx_push      = 1'b1;
                            rx_push_byte = {rx, rx_shift[7:1]};
                            rx_push_ferr = 1'b0;
                            rx_bit_cnt   <= 4'd0;
                        end else begin
                            rx_shift   <= {rx, rx_shift[7:1]};
                            rx_bit_cnt <= rx_bit_cnt + 4'd1;
                        end
                    end
                end
            end else begin
                rx_active  <= 1'b0;
                rx_bit_cnt <= 4'd0;
            end

            if (re && !cd_sel) begin
                if ((wr[1][4:3] != 2'b01) || (!rx_overrun && !rx_framing_err)) begin
                    if (rx_fifo_cnt > 2'd0) begin
                        rx_fifo_data[0] <= rx_fifo_data[1];
                        rx_fifo_data[1] <= rx_fifo_data[2];
                        rx_fifo_err[0]  <= rx_fifo_err[1];
                        rx_fifo_err[1]  <= rx_fifo_err[2];
                        rx_fifo_cnt     <= rx_fifo_cnt - 2'd1;
                    end
                end
            end

            if (rx_push) begin
                if (rx_push_ferr) rx_framing_err <= 1'b1;
                if (rx_fifo_cnt == 2'd3) begin
                    rx_overrun      <= 1'b1;
                    rx_fifo_data[2] <= rx_push_byte;
                    rx_fifo_err[2]  <= {7'd0, rx_first};
                end else begin
                    rx_fifo_data[rx_fifo_cnt] <= rx_push_byte;
                    rx_fifo_err[rx_fifo_cnt]  <= {7'd0, rx_first};
                    if (!(re && !cd_sel && (rx_fifo_cnt > 2'd0))) begin
                        rx_fifo_cnt <= rx_fifo_cnt + 2'd1;
                    end
                end
                rx_first <= 1'b0;
            end
        end
    end

endmodule

module z80_dma (
    input  logic        clk,
    input  logic        clken,
    input  logic        reset_n,
    input  logic        ce_n,
    input  logic        m1_n,
    input  logic        iorq_n,
    input  logic        mreq_n,
    input  logic        rd_n,
    input  logic        wr_n,
    input  logic        wait_n,
    input  logic        rdy,
    input  logic        busak_n,
    output logic        busrq_n,
    input  logic        bai,
    output logic        bao,
    output logic [15:0] addr_out,
    output logic        addr_en,
    input  logic [7:0]  din,
    output logic [7:0]  dout,
    output logic        dout_en,
    output logic        mreq_out_n,
    output logic        iorq_out_n,
    output logic        rd_out_n,
    output logic        wr_out_n,
    output logic        bus_ctrl_en,
    input  logic        iei,
    output logic        ieo,
    output logic        int_n
);

    typedef enum logic [1:0] {
        MODE_BYTE       = 2'b00,
        MODE_CONTINUOUS = 2'b01,
        MODE_BURST      = 2'b10,
        MODE_INVALID    = 2'b11
    } dma_mode_e;

    typedef enum logic [1:0] {
        FUNC_TRANSFER        = 2'b01,
        FUNC_SEARCH          = 2'b10,
        FUNC_SEARCH_TRANSFER = 2'b11
    } dma_func_e;

    typedef enum logic [1:0] {
        DIR_DEC = 2'b00,
        DIR_INC = 2'b01,
        DIR_FIX = 2'b10
    } dma_dir_e;

    typedef enum logic [3:0] {
        SEQ_BASE,
        SEQ_WR0_PORTA_L,
        SEQ_WR0_PORTA_H,
        SEQ_WR0_LEN_L,
        SEQ_WR0_LEN_H,
        SEQ_WR1_TIMING,
        SEQ_WR2_TIMING,
        SEQ_WR3_MASK,
        SEQ_WR3_MATCH,
        SEQ_WR4_PORTB_L,
        SEQ_WR4_PORTB_H,
        SEQ_WR4_INT_CTRL,
        SEQ_WR4_PULSE_CTRL,
        SEQ_WR4_INT_VEC,
        SEQ_WR6_READ_MASK
    } wr_seq_e;

    typedef enum logic [3:0] {
        DMA_IDLE,
        DMA_BUS_REQ,
        DMA_RD_T1,
        DMA_RD_T2,
        DMA_RD_T3,
        DMA_RD_T4,
        DMA_WR_T1,
        DMA_WR_T2,
        DMA_WR_T3,
        DMA_WR_T4,
        DMA_BYTE_DONE
    } dma_state_e;

    wr_seq_e    wr_seq;
    dma_state_e dma_state;

    logic [7:0]  wr0_mask;
    dma_func_e   dma_func;
    logic        dir_a_to_b;
    logic [15:0] port_a_start;
    logic [15:0] block_length;

    logic        port_a_is_io;
    dma_dir_e    port_a_dir;
    logic [7:0]  port_a_timing;

    logic        port_b_is_io;
    dma_dir_e    port_b_dir;
    logic [7:0]  port_b_timing;

    logic [7:0]  wr3_mask;
    logic        dma_enabled;
    logic        int_enable;
    logic        stop_on_match;
    logic [7:0]  mask_byte;
    logic [7:0]  match_byte;

    logic [7:0]  wr4_mask;
    dma_mode_e   dma_mode;
    logic [15:0] port_b_start;
    logic [7:0]  int_ctrl;
    logic [7:0]  pulse_ctrl;
    logic [7:0]  int_vector;

    logic        auto_restart;
    logic        rdy_active_high;
    logic        ce_wait_mux;

    logic [6:0]  read_mask;
    logic [2:0]  read_ptr;

    logic [15:0] port_a_addr;
    logic [15:0] port_b_addr;
    logic [15:0] byte_counter;
    logic [7:0]  data_latch;

    logic        status_match_found;
    logic        status_end_of_block;
    logic        status_at_least_one;

    logic        int_pending;
    logic        int_in_service;
    logic [7:0]  ack_vector_latched;
    logic        ack_active;

    wire bus_write_raw = (!iorq_n) && (!ce_n) && (rd_n) && (m1_n) && (busak_n);
    wire bus_read_raw  = (!iorq_n) && (!ce_n) && (!rd_n) && (m1_n) && (busak_n);
    wire int_ack_raw   = (!iorq_n) && (!m1_n);

    logic bus_write_d, bus_read_d, int_ack_d;
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            bus_write_d <= 1'b0;
            bus_read_d  <= 1'b0;
            int_ack_d   <= 1'b0;
        end else begin
            bus_write_d <= bus_write_raw;
            bus_read_d  <= bus_read_raw;
            int_ack_d   <= int_ack_raw;
        end
    end

    wire bus_write = bus_write_raw && !bus_write_d;
    wire bus_read  = bus_read_raw  && !bus_read_d;
    wire int_ack   = int_ack_raw   && !int_ack_d;

    logic reti_prefix_ed;
    wire m1_read = (!m1_n) && (!rd_n) && (iorq_n);
    logic m1_read_d;
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            m1_read_d      <= 1'b0;
            reti_prefix_ed <= 1'b0;
        end else begin
            m1_read_d <= m1_read;
            if (m1_read && !m1_read_d) begin
                reti_prefix_ed <= (din == 8'hED);
            end
        end
    end
    wire reti_detected = m1_read && !m1_read_d && reti_prefix_ed && (din == 8'h4D);

    wire rdy_valid     = rdy_active_high ? rdy : !rdy;
    wire int_req_valid = iei && int_enable && int_pending && !int_in_service;
    wire bus_master    = (!busak_n) && bai;

    function automatic wr_seq_e next_wr0_seq(input logic [6:0] mask);
        if      (mask[2]) return SEQ_WR0_PORTA_L;
        else if (mask[3]) return SEQ_WR0_PORTA_H;
        else if (mask[4]) return SEQ_WR0_LEN_L;
        else if (mask[5]) return SEQ_WR0_LEN_H;
        else              return SEQ_BASE;
    endfunction

    function automatic wr_seq_e next_wr3_seq(input logic [4:0] mask);
        if      (mask[2]) return SEQ_WR3_MASK;
        else if (mask[3]) return SEQ_WR3_MATCH;
        else              return SEQ_BASE;
    endfunction

    function automatic wr_seq_e next_wr4_seq(input logic [4:0] mask);
        if      (mask[1]) return SEQ_WR4_PORTB_L;
        else if (mask[2]) return SEQ_WR4_PORTB_H;
        else if (mask[3]) return SEQ_WR4_INT_CTRL;
        else              return SEQ_BASE;
    endfunction

    function automatic logic [2:0] next_rr_ptr(input logic [2:0] cur, input logic [6:0] mask);
        logic [2:0] idx;
        for (int i = 1; i <= 7; i++) begin
            idx = (cur + i[2:0]) % 3'd7;
            if (mask[idx]) return idx;
        end
        return 3'd0;
    endfunction

    function automatic logic [2:0] first_rr_ptr(input logic [6:0] mask);
        for (int i = 0; i < 7; i++) begin
            if (mask[i]) return i[2:0];
        end
        return 3'd0;
    endfunction

    wire [7:0] rr0_status = {
        1'b0,
        !status_end_of_block,
        !status_match_found,
        !int_pending,
        1'b0,
        1'b0,
        status_at_least_one,
        1'b0
    };

    wire byte_match = ((din ^ match_byte) & ~mask_byte) == 8'h00;

    wire src_is_a  = dir_a_to_b;
    wire src_is_io = src_is_a ? port_a_is_io : port_b_is_io;
    wire dst_is_io = src_is_a ? port_b_is_io : port_a_is_io;

    wire [1:0] src_cyc_len = src_is_a ? port_a_timing[1:0] : port_b_timing[1:0];
    wire [1:0] dst_cyc_len = src_is_a ? port_b_timing[1:0] : port_a_timing[1:0];

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            wr_seq              <= SEQ_BASE;
            dma_state           <= DMA_IDLE;
            wr0_mask            <= 8'h00;
            dma_func            <= FUNC_TRANSFER;
            dir_a_to_b          <= 1'b1;
            port_a_start        <= 16'h0000;
            block_length        <= 16'h0000;
            port_a_is_io        <= 1'b0;
            port_a_dir          <= DIR_INC;
            port_a_timing       <= 8'h00;
            port_b_is_io        <= 1'b0;
            port_b_dir          <= DIR_INC;
            port_b_timing       <= 8'h00;
            wr3_mask            <= 8'h00;
            dma_enabled         <= 1'b0;
            int_enable          <= 1'b0;
            stop_on_match       <= 1'b0;
            mask_byte           <= 8'h00;
            match_byte          <= 8'h00;
            wr4_mask            <= 8'h00;
            dma_mode            <= MODE_BYTE;
            port_b_start        <= 16'h0000;
            int_ctrl            <= 8'h00;
            pulse_ctrl          <= 8'h00;
            int_vector          <= 8'h00;
            auto_restart        <= 1'b0;
            rdy_active_high     <= 1'b0;
            ce_wait_mux         <= 1'b0;
            read_mask           <= 7'h7F;
            read_ptr            <= 3'd0;
            port_a_addr         <= 16'h0000;
            port_b_addr         <= 16'h0000;
            byte_counter        <= 16'h0000;
            data_latch          <= 8'h00;
            status_match_found  <= 1'b0;
            status_end_of_block <= 1'b0;
            status_at_least_one <= 1'b0;
            int_pending         <= 1'b0;
            int_in_service      <= 1'b0;
            ack_vector_latched  <= 8'h00;
            ack_active          <= 1'b0;
        end else begin
            if (!int_ack_raw) begin
                ack_active <= 1'b0;
            end

            if (reti_detected && iei) begin
                int_in_service <= 1'b0;
            end

            if (int_ack && int_req_valid) begin
                ack_active         <= 1'b1;
                int_pending        <= 1'b0;
                int_in_service     <= 1'b1;
                ack_vector_latched <= int_vector;
            end

            if (bus_read) begin
                read_ptr <= next_rr_ptr(read_ptr, read_mask);
            end

            if (bus_write) begin
                case (wr_seq)
                    SEQ_BASE: begin
                        if (din[7] == 1'b0) begin
                            if (din[1:0] != 2'b00) begin
                                wr0_mask   <= din;
                                dir_a_to_b <= din[2];
                                dma_func   <= dma_func_e'(din[1:0]);
                                wr_seq     <= next_wr0_seq(din[6:0]);
                            end else if (din[2:0] == 3'b100) begin
                                port_a_is_io <= din[3];
                                port_a_dir   <= dma_dir_e'(din[5:4]);
                                if (din[6]) wr_seq <= SEQ_WR1_TIMING;
                            end else if (din[2:0] == 3'b000) begin
                                port_b_is_io <= din[3];
                                port_b_dir   <= dma_dir_e'(din[5:4]);
                                if (din[6]) wr_seq <= SEQ_WR2_TIMING;
                            end
                        end else begin
                            if (din[1:0] == 2'b00) begin
                                wr3_mask      <= din;
                                dma_enabled   <= din[6];
                                int_enable    <= din[5];
                                stop_on_match <= din[4];
                                wr_seq        <= next_wr3_seq(din[4:0]);
                            end else if (din[1:0] == 2'b01) begin
                                wr4_mask <= din;
                                dma_mode <= dma_mode_e'(din[6:5]);
                                wr_seq   <= next_wr4_seq(din[4:0]);
                            end else if (din[1:0] == 2'b10) begin
                                auto_restart    <= din[5];
                                rdy_active_high <= din[3];
                                ce_wait_mux     <= din[4];
                            end else if (din[1:0] == 2'b11) begin
                                case (din)
                                    8'hC3: begin
                                        dma_enabled         <= 1'b0;
                                        int_enable          <= 1'b0;
                                        int_pending         <= 1'b0;
                                        int_in_service      <= 1'b0;
                                        auto_restart        <= 1'b0;
                                        rdy_active_high     <= 1'b0;
                                        ce_wait_mux         <= 1'b0;
                                        status_match_found  <= 1'b0;
                                        status_end_of_block <= 1'b0;
                                        status_at_least_one <= 1'b0;
                                        read_mask           <= 7'h7F;
                                        read_ptr            <= 3'd0;
                                        dma_state           <= DMA_IDLE;
                                        wr_seq              <= SEQ_BASE;
                                    end
                                    8'hC7: begin
                                        port_a_timing <= 8'h00;
                                    end
                                    8'hCB: begin
                                        port_b_timing <= 8'h00;
                                    end
                                    8'hCF: begin
                                        port_a_addr         <= port_a_start;
                                        port_b_addr         <= port_b_start;
                                        byte_counter        <= 16'h0000;
                                        status_match_found  <= 1'b0;
                                        status_end_of_block <= 1'b0;
                                        status_at_least_one <= 1'b0;
                                    end
                                    8'hD3: begin
                                        byte_counter        <= 16'h0000;
                                        status_match_found  <= 1'b0;
                                        status_end_of_block <= 1'b0;
                                        status_at_least_one <= 1'b0;
                                    end
                                    8'hAF: begin
                                        int_enable <= 1'b0;
                                    end
                                    8'hAB: begin
                                        int_enable <= 1'b1;
                                    end
                                    8'hA3: begin
                                        int_pending    <= 1'b0;
                                        int_in_service <= 1'b0;
                                    end
                                    8'hB7: begin
                                        dma_enabled <= 1'b1;
                                    end
                                    8'hBF: begin
                                        read_ptr <= first_rr_ptr(read_mask);
                                    end
                                    8'h8B: begin
                                        status_match_found  <= 1'b0;
                                        status_end_of_block <= 1'b0;
                                        status_at_least_one <= 1'b0;
                                    end
                                    8'hA7: begin
                                        read_ptr <= 3'd0;
                                    end
                                    8'hB3: begin
                                        if (rdy_valid) begin
                                            status_match_found <= 1'b1;
                                            if (int_enable && int_ctrl[2]) int_pending <= 1'b1;
                                        end
                                    end
                                    8'h87: begin
                                        dma_enabled <= 1'b1;
                                    end
                                    8'h83: begin
                                        dma_enabled <= 1'b0;
                                    end
                                    8'hBB: begin
                                        wr_seq <= SEQ_WR6_READ_MASK;
                                    end
                                    default: ;
                                endcase
                            end
                        end
                    end

                    SEQ_WR0_PORTA_L: begin
                        port_a_start[7:0] <= din;
                        if      (wr0_mask[3]) wr_seq <= SEQ_WR0_PORTA_H;
                        else if (wr0_mask[4]) wr_seq <= SEQ_WR0_LEN_L;
                        else if (wr0_mask[5]) wr_seq <= SEQ_WR0_LEN_H;
                        else                  wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR0_PORTA_H: begin
                        port_a_start[15:8] <= din;
                        if      (wr0_mask[4]) wr_seq <= SEQ_WR0_LEN_L;
                        else if (wr0_mask[5]) wr_seq <= SEQ_WR0_LEN_H;
                        else                  wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR0_LEN_L: begin
                        block_length[7:0] <= din;
                        if (wr0_mask[5]) wr_seq <= SEQ_WR0_LEN_H;
                        else             wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR0_LEN_H: begin
                        block_length[15:8] <= din;
                        wr_seq             <= SEQ_BASE;
                    end

                    SEQ_WR1_TIMING: begin
                        port_a_timing <= din;
                        wr_seq        <= SEQ_BASE;
                    end
                    SEQ_WR2_TIMING: begin
                        port_b_timing <= din;
                        wr_seq        <= SEQ_BASE;
                    end

                    SEQ_WR3_MASK: begin
                        mask_byte <= din;
                        if (wr3_mask[3]) wr_seq <= SEQ_WR3_MATCH;
                        else             wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR3_MATCH: begin
                        match_byte <= din;
                        wr_seq     <= SEQ_BASE;
                    end

                    SEQ_WR4_PORTB_L: begin
                        port_b_start[7:0] <= din;
                        if      (wr4_mask[2]) wr_seq <= SEQ_WR4_PORTB_H;
                        else if (wr4_mask[3]) wr_seq <= SEQ_WR4_INT_CTRL;
                        else                  wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR4_PORTB_H: begin
                        port_b_start[15:8] <= din;
                        if (wr4_mask[3]) wr_seq <= SEQ_WR4_INT_CTRL;
                        else             wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR4_INT_CTRL: begin
                        int_ctrl <= din;
                        if      (din[3]) wr_seq <= SEQ_WR4_PULSE_CTRL;
                        else if (din[4]) wr_seq <= SEQ_WR4_INT_VEC;
                        else             wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR4_PULSE_CTRL: begin
                        pulse_ctrl <= din;
                        if (int_ctrl[4]) wr_seq <= SEQ_WR4_INT_VEC;
                        else             wr_seq <= SEQ_BASE;
                    end
                    SEQ_WR4_INT_VEC: begin
                        int_vector <= din;
                        wr_seq     <= SEQ_BASE;
                    end

                    SEQ_WR6_READ_MASK: begin
                        read_mask <= din[6:0];
                        read_ptr  <= first_rr_ptr(din[6:0]);
                        wr_seq    <= SEQ_BASE;
                    end

                    default: wr_seq <= SEQ_BASE;
                endcase
            end else if (clken) begin
                case (dma_state)
                    DMA_IDLE: begin
                        if (dma_enabled && rdy_valid && !status_end_of_block && !(stop_on_match && status_match_found)) begin
                            dma_state <= DMA_BUS_REQ;
                        end
                    end

                    DMA_BUS_REQ: begin
                        if (!dma_enabled || (!rdy_valid && dma_mode != MODE_CONTINUOUS)) begin
                            dma_state <= DMA_IDLE;
                        end else if (bus_master) begin
                            dma_state <= DMA_RD_T1;
                        end
                    end

                                        DMA_RD_T1: begin
                        dma_state <= DMA_RD_T2;
                    end

                    DMA_RD_T2: begin
                        if (wait_n) begin
                            if (src_cyc_len == 2'b10) begin
                                data_latch <= din;
                                if (dma_func != FUNC_TRANSFER && byte_match) begin
                                    status_match_found <= 1'b1;
                                end
                                dma_state <= (dma_func == FUNC_SEARCH) ? DMA_BYTE_DONE : DMA_WR_T1;
                            end else begin
                                dma_state <= DMA_RD_T3;
                            end
                        end
                    end

                    DMA_RD_T3: begin
                        if (src_cyc_len == 2'b01 || src_cyc_len == 2'b00) begin
                            data_latch <= din;
                            if (dma_func != FUNC_TRANSFER && byte_match) begin
                                status_match_found <= 1'b1;
                            end
                            dma_state <= (dma_func == FUNC_SEARCH) ? DMA_BYTE_DONE : DMA_WR_T1;
                        end else begin
                            dma_state <= DMA_RD_T4;
                        end
                    end

                    DMA_RD_T4: begin
                        data_latch <= din;
                        if (dma_func != FUNC_TRANSFER && byte_match) begin
                            status_match_found <= 1'b1;
                        end
                        dma_state <= (dma_func == FUNC_SEARCH) ? DMA_BYTE_DONE : DMA_WR_T1;
                    end

                    DMA_WR_T1: begin
                        dma_state <= DMA_WR_T2;
                    end

                    DMA_WR_T2: begin
                        if (wait_n) begin
                            if (dst_cyc_len == 2'b10) begin
                                dma_state <= DMA_BYTE_DONE;
                            end else begin
                                dma_state <= DMA_WR_T3;
                            end
                        end
                    end

                    DMA_WR_T3: begin
                        if (dst_cyc_len == 2'b01 || dst_cyc_len == 2'b00) begin
                            dma_state <= DMA_BYTE_DONE;
                        end else begin
                            dma_state <= DMA_WR_T4;
                        end
                    end

                    DMA_WR_T4: begin
                        dma_state <= DMA_BYTE_DONE;
                    end

                    DMA_BYTE_DONE: begin
                        status_at_least_one <= 1'b1;
                        byte_counter        <= byte_counter + 16'd1;

                        if (port_a_dir == DIR_INC)      port_a_addr <= port_a_addr + 16'd1;
                        else if (port_a_dir == DIR_DEC) port_a_addr <= port_a_addr - 16'd1;

                        if (port_b_dir == DIR_INC)      port_b_addr <= port_b_addr + 16'd1;
                        else if (port_b_dir == DIR_DEC) port_b_addr <= port_b_addr - 16'd1;

                        if (byte_counter == block_length) begin
                            status_end_of_block <= 1'b1;
                            if (int_enable && int_ctrl[1]) begin
                                int_pending <= 1'b1;
                            end
                            if (auto_restart) begin
                                port_a_addr         <= port_a_start;
                                port_b_addr         <= port_b_start;
                                byte_counter        <= 16'h0000;
                                status_end_of_block <= 1'b0;
                                status_match_found  <= 1'b0;
                                dma_state           <= (dma_mode == MODE_BYTE) ? DMA_IDLE : DMA_RD_T1;
                            end else begin
                                dma_enabled <= 1'b0;
                                dma_state   <= DMA_IDLE;
                            end
                        end else if (stop_on_match && status_match_found) begin
                            if (int_enable && int_ctrl[0]) begin
                                int_pending <= 1'b1;
                            end
                            dma_enabled <= 1'b0;
                            dma_state   <= DMA_IDLE;
                        end else begin
                            if (dma_func != FUNC_TRANSFER && status_match_found && int_enable && int_ctrl[0]) begin
                                int_pending <= 1'b1;
                            end
                            if (dma_mode == MODE_BYTE) begin
                                dma_state <= DMA_IDLE;
                            end else if (dma_mode == MODE_BURST && !rdy_valid) begin
                                dma_state <= DMA_IDLE;
                            end else if (!dma_enabled) begin
                                dma_state <= DMA_IDLE;
                            end else begin
                                dma_state <= DMA_RD_T1;
                            end
                        end
                    end

                    default: dma_state <= DMA_IDLE;
                endcase
            end
        end
    end

    wire in_rd_cycle = (dma_state == DMA_RD_T1) || (dma_state == DMA_RD_T2) || (dma_state == DMA_RD_T3) || (dma_state == DMA_RD_T4);
    wire in_wr_cycle = (dma_state == DMA_WR_T1) || (dma_state == DMA_WR_T2) || (dma_state == DMA_WR_T3) || (dma_state == DMA_WR_T4);
    wire rd_strobe   = (dma_state == DMA_RD_T2) || (dma_state == DMA_RD_T3 && src_cyc_len == 2'b00);
    wire wr_strobe   = (dma_state == DMA_WR_T2) || (dma_state == DMA_WR_T3 && dst_cyc_len == 2'b00);

    assign busrq_n     = (dma_state != DMA_IDLE) ? 1'b0 : 1'b1;
    assign bao         = (!busak_n) && bai && (dma_state == DMA_IDLE);
    assign addr_en     = bus_master && (in_rd_cycle || in_wr_cycle);
    assign bus_ctrl_en = bus_master && (in_rd_cycle || in_wr_cycle);

    assign addr_out    = in_rd_cycle ? (src_is_a ? port_a_addr : port_b_addr) :
                         in_wr_cycle ? (src_is_a ? port_b_addr : port_a_addr) : 16'h0000;

    assign mreq_out_n  = in_rd_cycle ? (src_is_io ? 1'b1 : !rd_strobe) :
                         in_wr_cycle ? (dst_is_io ? 1'b1 : !wr_strobe) : 1'b1;

    assign iorq_out_n  = in_rd_cycle ? (!src_is_io ? 1'b1 : !rd_strobe) :
                         in_wr_cycle ? (!dst_is_io ? 1'b1 : !wr_strobe) : 1'b1;

    assign rd_out_n    = in_rd_cycle ? !rd_strobe : 1'b1;
    assign wr_out_n    = in_wr_cycle ? !wr_strobe : 1'b1;

    assign dout_en     = bus_read_raw || (int_ack_raw && (int_req_valid || ack_active)) || (bus_master && in_wr_cycle);

    always_comb begin
        dout = 8'hFF;
        if (bus_master && in_wr_cycle) begin
            dout = data_latch;
        end else if (bus_read_raw) begin
            case (read_ptr)
                3'd0: dout = rr0_status;
                3'd1: dout = byte_counter[7:0];
                3'd2: dout = byte_counter[15:8];
                3'd3: dout = port_a_addr[7:0];
                3'd4: dout = port_a_addr[15:8];
                3'd5: dout = port_b_addr[7:0];
                3'd6: dout = port_b_addr[15:8];
                default: dout = rr0_status;
            endcase
        end else if (int_ack_raw) begin
            if (ack_active) begin
                dout = ack_vector_latched;
            end else if (int_req_valid) begin
                dout = int_vector;
            end
        end
    end

    assign ieo   = iei && !int_in_service && !(int_ack_raw && int_req_valid);
    assign int_n = int_req_valid ? 1'b0 : 1'b1;

endmodule


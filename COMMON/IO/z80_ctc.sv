module z80_ctc (
    input  logic        clk,
    input  logic        clken,
    input  logic        reset_n,
    input  logic [1:0]  cs,
    input  logic        ce_n,
    input  logic        m1_n,
    input  logic        iorq_n,
    input  logic        rd_n,
    input  logic [7:0]  din,
    output logic [7:0]  dout,
    output logic        dout_en,
    input  logic [3:0]  clk_trg,
    output logic [2:0]  zc_to,
    input  logic        iei,
    output logic        ieo,
    output logic        int_n
);

    logic [7:0] interrupt_vector;
    logic       int_vector_loaded;
    logic [7:0] ack_vector_latched;
    logic       ack_active;

    typedef struct packed {
        logic interrupt_enable;
        logic mode;
        logic prescaler_range;
        logic slope;
        logic trigger;
        logic load_time_const;
        logic sw_reset;
        logic control_word_sel;
    } ctc_channel_ctrl_t;

    ctc_channel_ctrl_t [3:0] channel_control;

    logic [7:0] time_constant [3:0];
    logic [7:0] down_counter  [3:0];
    logic [7:0] prescaler     [3:0];
    logic [3:0] expect_time_constant;
    logic [3:0] channel_running;
    logic [3:0] wait_for_trigger;
    logic [3:0] zc_to_reg;
    logic [3:0] interrupt_pending;
    logic [3:0] interrupt_in_service;
    logic [7:0] max_prescale;

    logic [3:0] clk_trg_sync0, clk_trg_sync1, clk_trg_last, clk_trg_edge;

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            clk_trg_sync0 <= 4'b0;
            clk_trg_sync1 <= 4'b0;
            clk_trg_last  <= 4'b0;
        end else begin
            clk_trg_sync0 <= clk_trg;
            clk_trg_sync1 <= clk_trg_sync0;
            clk_trg_last  <= clk_trg_sync1;
        end
    end

    always_comb begin
        for (int i = 0; i < 4; i++) begin
            if (channel_control[i].slope)
                clk_trg_edge[i] = (clk_trg_sync1[i] && !clk_trg_last[i]);
            else
                clk_trg_edge[i] = (!clk_trg_sync1[i] && clk_trg_last[i]);
        end
    end

    wire bus_write_raw = (!iorq_n) && (!ce_n) && (rd_n) && (m1_n);
    wire bus_read_raw  = (!iorq_n) && (!ce_n) && (!rd_n) && (m1_n);
    wire int_ack_raw   = (!iorq_n) && (!m1_n);

    logic bus_write_d, int_ack_d;
    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            bus_write_d <= 1'b0;
            int_ack_d   <= 1'b0;
        end else begin
            bus_write_d <= bus_write_raw;
            int_ack_d   <= int_ack_raw;
        end
    end

    wire bus_write = bus_write_raw && !bus_write_d;
    wire int_ack   = int_ack_raw && !int_ack_d;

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
                if (din == 8'hED)
                    reti_prefix_ed <= 1'b1;
                else if (din != 8'h4D)
                    reti_prefix_ed <= 1'b0;
            end
        end
    end
    wire reti_detected = m1_read && !m1_read_d && reti_prefix_ed && (din == 8'h4D);

    logic int_req_valid;
    always_comb begin
        int_req_valid = 1'b0;
        if (iei && int_vector_loaded) begin
            if (interrupt_pending[0] && !interrupt_in_service[0])
                int_req_valid = 1'b1;
            else if (interrupt_pending[1] && !interrupt_in_service[0] && !interrupt_in_service[1])
                int_req_valid = 1'b1;
            else if (interrupt_pending[2] && !interrupt_in_service[0] && !interrupt_in_service[1] && !interrupt_in_service[2])
                int_req_valid = 1'b1;
            else if (interrupt_pending[3] && (interrupt_in_service == 4'b0000))
                int_req_valid = 1'b1;
        end
    end

    assign dout_en = bus_read_raw || (int_ack_raw && (int_req_valid || ack_active));
    assign zc_to   = zc_to_reg[2:0];

    always_comb begin
        dout = 8'hFF;
        if (bus_read_raw) begin
            dout = down_counter[cs];
        end else if (int_ack_raw) begin
            if (ack_active) begin
                dout = ack_vector_latched;
            end else if (int_req_valid) begin
                if      (interrupt_pending[0]) dout = {interrupt_vector[7:3], 3'b000};
                else if (interrupt_pending[1]) dout = {interrupt_vector[7:3], 3'b010};
                else if (interrupt_pending[2]) dout = {interrupt_vector[7:3], 3'b100};
                else if (interrupt_pending[3]) dout = {interrupt_vector[7:3], 3'b110};
            end
        end
    end

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            interrupt_vector     <= 8'h00;
            int_vector_loaded    <= 1'b0;
            ack_vector_latched   <= 8'h00;
            ack_active           <= 1'b0;
            expect_time_constant <= 4'b0000;
            channel_running      <= 4'b0000;
            wait_for_trigger     <= 4'b0000;
            zc_to_reg            <= 4'b0000;
            interrupt_pending    <= 4'b0000;
            interrupt_in_service <= 4'b0000;
            for (int i = 0; i < 4; i++) begin
                channel_control[i] <= 8'h03;
                time_constant[i]   <= 8'h00;
                down_counter[i]    <= 8'h00;
                prescaler[i]       <= 8'h00;
            end
        end else begin
            zc_to_reg <= 4'b0000;

            if (!int_ack_raw) begin
                ack_active <= 1'b0;
            end

            if (reti_detected && iei) begin
                if      (interrupt_in_service[0]) interrupt_in_service[0] <= 1'b0;
                else if (interrupt_in_service[1]) interrupt_in_service[1] <= 1'b0;
                else if (interrupt_in_service[2]) interrupt_in_service[2] <= 1'b0;
                else if (interrupt_in_service[3]) interrupt_in_service[3] <= 1'b0;
            end

            if (bus_write) begin
                if (expect_time_constant[cs]) begin
                    time_constant[cs]        <= din;
                    down_counter[cs]         <= din;
                    prescaler[cs]            <= 8'h00;
                    expect_time_constant[cs] <= 1'b0;
                    if (channel_control[cs].mode == 1'b0 && channel_control[cs].trigger == 1'b1) begin
                        wait_for_trigger[cs] <= 1'b1;
                        channel_running[cs]  <= 1'b0;
                    end else begin
                        wait_for_trigger[cs] <= 1'b0;
                        channel_running[cs]  <= 1'b1;
                    end
                end else if (din[0] == 1'b0) begin
                    if (cs == 2'b00) begin
                        interrupt_vector  <= {din[7:3], 3'b000};
                        int_vector_loaded <= 1'b1;
                    end
                end else begin
                    channel_control[cs] <= din;
                    if (!din[7]) begin
                        interrupt_pending[cs] <= 1'b0;
                    end
                    if (din[1]) begin
                        channel_running[cs]      <= 1'b0;
                        wait_for_trigger[cs]     <= 1'b0;
                        expect_time_constant[cs] <= din[2];
                    end else begin
                        expect_time_constant[cs] <= din[2];
                    end
                end
            end

            for (int i = 0; i < 4; i++) begin
                if (wait_for_trigger[i] && clk_trg_edge[i]) begin
                    wait_for_trigger[i] <= 1'b0;
                    channel_running[i]  <= 1'b1;
                end else if (channel_running[i]) begin
                    if (channel_control[i].mode == 1'b0) begin
                        max_prescale = channel_control[i].prescaler_range ? 8'd255 : 8'd15;
                        if (clken) begin
                            if (prescaler[i] >= max_prescale) begin
                                prescaler[i] <= 8'h00;
                                if (down_counter[i] == 8'd1) begin
                                    down_counter[i] <= time_constant[i];
                                    zc_to_reg[i]    <= 1'b1;
                                    if (channel_control[i].interrupt_enable)
                                        interrupt_pending[i] <= 1'b1;
                                end else begin
                                    down_counter[i] <= down_counter[i] - 8'd1;
                                end
                            end else begin
                                prescaler[i] <= prescaler[i] + 8'd1;
                            end
                        end
                    end else begin
                        if (clk_trg_edge[i]) begin
                            if (down_counter[i] == 8'd1) begin
                                down_counter[i] <= time_constant[i];
                                zc_to_reg[i]    <= 1'b1;
                                if (channel_control[i].interrupt_enable)
                                    interrupt_pending[i] <= 1'b1;
                            end else begin
                                down_counter[i] <= down_counter[i] - 8'd1;
                            end
                        end
                    end
                end
            end

            if (int_ack && int_req_valid) begin
                ack_active <= 1'b1;
                if (interrupt_pending[0]) begin
                    interrupt_pending[0]    <= 1'b0;
                    interrupt_in_service[0] <= 1'b1;
                    ack_vector_latched      <= {interrupt_vector[7:3], 3'b000};
                end else if (interrupt_pending[1]) begin
                    interrupt_pending[1]    <= 1'b0;
                    interrupt_in_service[1] <= 1'b1;
                    ack_vector_latched      <= {interrupt_vector[7:3], 3'b010};
                end else if (interrupt_pending[2]) begin
                    interrupt_pending[2]    <= 1'b0;
                    interrupt_in_service[2] <= 1'b1;
                    ack_vector_latched      <= {interrupt_vector[7:3], 3'b100};
                end else if (interrupt_pending[3]) begin
                    interrupt_pending[3]    <= 1'b0;
                    interrupt_in_service[3] <= 1'b1;
                    ack_vector_latched      <= {interrupt_vector[7:3], 3'b110};
                end
            end
        end
    end

    assign ieo   = iei && (interrupt_pending == 4'b0000) && (interrupt_in_service == 4'b0000);
    assign int_n = int_req_valid ? 1'b0 : 1'b1;

endmodule

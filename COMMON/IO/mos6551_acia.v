module mos6551_acia #(
    parameter bit EXT_CLK_115200 = 1'b1
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       clk_uart_1_8432m,
    input  wire       cs,
    input  wire       rw,
    input  wire [1:0] addr,
    input  wire [7:0] din,
    output reg  [7:0] dout,
    output wire       irq_n,
    output reg        txd,
    input  wire       rxd,
    output wire       rts,
    input  wire       cts,
    output wire       dtr,
    input  wire       dsr,
    input  wire       dcd
);

    reg [7:0] rdr;
    reg [7:0] tdr;
    reg [7:0] status;
    reg [7:0] command;
    reg [7:0] control;

    wire [3:0] word_length = 4'd8 - {2'b00, control[6:5]};
    wire       extra_stop  = control[7];
    wire       echo_mode   = command[4];
    wire       rx_irq_en   = !command[1] && !command[0];
    wire       tx_irq_en   = (command[3:2] == 2'b01) && !command[0];
    wire       brk_cond    = (command[3:2] == 2'b11);
    wire       parity_en   = command[5];
    wire [1:0] parity_type = command[7:6];

    reg irq_rx_ready;
    reg irq_tx_ready;
    reg irq_dcd;
    reg irq_dsr;
    reg tdre_internal;
    reg ovrn_pend;

    reg dcd_sync0, dcd_sync1, dcd_prev;
    reg dsr_sync0, dsr_sync1, dsr_prev;

    reg rx_done_sync0, rx_done_sync1, rx_done_prev;
    reg tx_loaded_sync0, tx_loaded_sync1, tx_loaded_prev;

    reg tx_data_pending;

    reg       tx_loaded_toggle;
    reg       rx_done_toggle;
    reg       rx_frame_err;
    reg       rx_parity_err;
    reg [7:0] rx_data_out;

    reg  cs_d;
    wire cs_pulse = cs && !cs_d;

    wire [7:0] status_read_val = {
        (irq_rx_ready || irq_tx_ready || irq_dcd || irq_dsr),
        dsr_sync1,
        dcd_sync1,
        (cts ? 1'b0 : tdre_internal),
        status[3:0]
    };

    assign irq_n = (irq_rx_ready || irq_tx_ready || irq_dcd || irq_dsr) ? 1'b0 : 1'b1;
    assign dtr   = !command[0];
    assign rts   = !((command[3:2] == 2'b01) || (command[3:2] == 2'b10) || (command[3:2] == 2'b11) || command[4]);

    always @(*) begin
        case (addr)
            2'b00: dout = rdr;
            2'b01: dout = status_read_val;
            2'b10: dout = command;
            2'b11: dout = control;
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cs_d            <= 1'b0;
            control         <= 8'h00;
            command         <= 8'h00;
            status          <= 8'h00;
            tdre_internal   <= 1'b1;
            ovrn_pend       <= 1'b0;
            rdr             <= 8'h00;
            tdr             <= 8'h00;
            irq_rx_ready    <= 1'b0;
            irq_tx_ready    <= 1'b0;
            irq_dcd         <= 1'b0;
            irq_dsr         <= 1'b0;
            tx_data_pending <= 1'b0;
            dcd_sync0       <= 1'b1;
            dcd_sync1       <= 1'b1;
            dcd_prev        <= 1'b1;
            dsr_sync0       <= 1'b1;
            dsr_sync1       <= 1'b1;
            dsr_prev        <= 1'b1;
            rx_done_sync0   <= 1'b0;
            rx_done_sync1   <= 1'b0;
            rx_done_prev    <= 1'b0;
            tx_loaded_sync0 <= 1'b0;
            tx_loaded_sync1 <= 1'b0;
            tx_loaded_prev  <= 1'b0;
        end else begin
            cs_d <= cs;

            dcd_sync0 <= dcd;
            dcd_sync1 <= dcd_sync0;
            dcd_prev  <= dcd_sync1;

            dsr_sync0 <= dsr;
            dsr_sync1 <= dsr_sync0;
            dsr_prev  <= dsr_sync1;

            rx_done_sync0 <= rx_done_toggle;
            rx_done_sync1 <= rx_done_sync0;
            rx_done_prev  <= rx_done_sync1;

            tx_loaded_sync0 <= tx_loaded_toggle;
            tx_loaded_sync1 <= tx_loaded_sync0;
            tx_loaded_prev  <= tx_loaded_sync1;

            if (!irq_dcd && (dcd_sync1 != dcd_prev) && !command[0])
                irq_dcd <= 1'b1;
            if (!irq_dsr && (dsr_sync1 != dsr_prev) && !command[0])
                irq_dsr <= 1'b1;

            if (tx_loaded_sync1 != tx_loaded_prev) begin
                tdre_internal   <= 1'b1;
                tx_data_pending <= 1'b0;
                if (tx_irq_en && !brk_cond)
                    irq_tx_ready <= 1'b1;
            end

            if (rx_done_sync1 != rx_done_prev) begin
                if (status[3]) begin
                    ovrn_pend <= 1'b1;
                end else begin
                    status[1] <= rx_frame_err;
                    status[0] <= rx_parity_err;
                    status[3] <= 1'b1;
                    case (control[6:5])
                        2'b00: rdr <= rx_data_out;
                        2'b01: rdr <= {1'b0, rx_data_out[6:0]};
                        2'b10: rdr <= {2'b00, rx_data_out[5:0]};
                        2'b11: rdr <= {3'b000, rx_data_out[4:0]};
                    endcase
                end
                if (rx_irq_en)
                    irq_rx_ready <= 1'b1;
            end

            if (cs_pulse && rw) begin
                case (addr)
                    2'b00: begin
                        status[1:0]  <= 2'b00;
                        if (ovrn_pend) begin
                            status[2] <= 1'b1;
                            status[3] <= 1'b0;
                            ovrn_pend <= 1'b0;
                        end else begin
                            status[3:2] <= 2'b00;
                        end
                        irq_rx_ready <= 1'b0;
                    end
                    2'b01: begin
                        irq_rx_ready <= 1'b0;
                        irq_tx_ready <= 1'b0;
                        irq_dcd      <= 1'b0;
                        irq_dsr      <= 1'b0;
                    end
                    default: ;
                endcase
            end

            if (cs_pulse && !rw) begin
                case (addr)
                    2'b00: begin
                        tdr             <= din;
                        tdre_internal   <= 1'b0;
                        tx_data_pending <= 1'b1;
                        irq_tx_ready    <= 1'b0;
                    end
                    2'b01: begin
                        status[2]       <= 1'b0;
                        ovrn_pend       <= 1'b0;
                        command[4:0]    <= 5'b00000;
                        tdre_internal   <= 1'b1;
                        tx_data_pending <= 1'b0;
                        irq_rx_ready    <= 1'b0;
                        irq_tx_ready    <= 1'b0;
                        irq_dcd         <= 1'b0;
                        irq_dsr         <= 1'b0;
                    end
                    2'b10: begin
                        command <= din;
                        if (din[1] || din[0])
                            irq_rx_ready <= 1'b0;
                        if ((din[3:2] != 2'b01) || din[0])
                            irq_tx_ready <= 1'b0;
                    end
                    2'b11: control <= din;
                endcase
            end
        end
    end

    reg [11:0] baud_divider;
    reg [11:0] baud_cnt;
    reg        baud_tick_16x;

    always @(*) begin
        case (control[3:0])
            4'h0:    baud_divider = EXT_CLK_115200 ? 12'd1 : 12'd16;
            4'h1:    baud_divider = 12'd2304;
            4'h2:    baud_divider = 12'd1536;
            4'h3:    baud_divider = 12'd1048;
            4'h4:    baud_divider = 12'd856;
            4'h5:    baud_divider = 12'd768;
            4'h6:    baud_divider = 12'd384;
            4'h7:    baud_divider = 12'd192;
            4'h8:    baud_divider = 12'd96;
            4'h9:    baud_divider = 12'd64;
            4'hA:    baud_divider = 12'd48;
            4'hB:    baud_divider = 12'd32;
            4'hC:    baud_divider = 12'd24;
            4'hD:    baud_divider = 12'd16;
            4'hE:    baud_divider = 12'd12;
            4'hF:    baud_divider = 12'd6;
        endcase
    end

    always @(posedge clk_uart_1_8432m or posedge rst) begin
        if (rst) begin
            baud_cnt      <= 12'd0;
            baud_tick_16x <= 1'b0;
        end else begin
            if (baud_cnt >= baud_divider - 12'd1) begin
                baud_cnt      <= 12'd0;
                baud_tick_16x <= 1'b1;
            end else begin
                baud_cnt      <= baud_cnt + 12'd1;
                baud_tick_16x <= 1'b0;
            end
        end
    end

    wire [4:0] stop_ticks = !extra_stop ? 5'd15 :
                            (word_length == 4'd5 && !parity_en) ? 5'd23 :
                            (word_length == 4'd8 && parity_en)  ? 5'd15 : 5'd31;

    reg [2:0] tx_state;
    reg [4:0] tx_counter;
    reg [3:0] tx_bits_sent;
    reg [7:0] tx_shift;
    reg       tx_parity_bit;
    reg       tx_pending_sync0, tx_pending_sync1;

    always @(posedge clk_uart_1_8432m or posedge rst) begin
        if (rst) begin
            tx_state         <= 3'd0;
            tx_counter       <= 5'd0;
            tx_bits_sent     <= 4'd0;
            tx_shift         <= 8'h00;
            tx_parity_bit    <= 1'b0;
            txd              <= 1'b1;
            tx_loaded_toggle <= 1'b0;
            tx_pending_sync0 <= 1'b0;
            tx_pending_sync1 <= 1'b0;
        end else begin
            tx_pending_sync0 <= tx_data_pending;
            tx_pending_sync1 <= tx_pending_sync0;

            if (command[0]) begin
                txd      <= 1'b1;
                tx_state <= 3'd0;
            end else if (brk_cond) begin
                txd      <= 1'b0;
                tx_state <= 3'd0;
            end else if (echo_mode) begin
                txd <= status[2] ? 1'b1 : rxd;
            end else if (baud_tick_16x) begin
                case (tx_state)
                    3'd0: begin
                        txd <= 1'b1;
                        if (tx_pending_sync1 && !cts && !rts) begin
                            tx_shift         <= tdr;
                            tx_parity_bit    <= 1'b0;
                            tx_counter       <= 5'd0;
                            tx_loaded_toggle <= !tx_loaded_toggle;
                            tx_state         <= 3'd1;
                        end
                    end
                    3'd1: begin
                        if (cts) begin
                            txd      <= 1'b1;
                            tx_state <= 3'd0;
                        end else begin
                            txd <= 1'b0;
                            if (tx_counter == 5'd15) begin
                                tx_counter   <= 5'd0;
                                tx_bits_sent <= 4'd0;
                                tx_state     <= 3'd2;
                            end else begin
                                tx_counter <= tx_counter + 5'd1;
                            end
                        end
                    end
                    3'd2: begin
                        if (cts) begin
                            txd      <= 1'b1;
                            tx_state <= 3'd0;
                        end else begin
                            txd <= tx_shift[0];
                            if (tx_counter == 5'd15) begin
                                tx_counter    <= 5'd0;
                                tx_parity_bit <= tx_parity_bit ^ tx_shift[0];
                                tx_shift      <= {1'b1, tx_shift[7:1]};
                                if (tx_bits_sent == word_length - 4'd1)
                                    tx_state <= parity_en ? 3'd3 : 3'd4;
                                else
                                    tx_bits_sent <= tx_bits_sent + 4'd1;
                            end else begin
                                tx_counter <= tx_counter + 5'd1;
                            end
                        end
                    end
                    3'd3: begin
                        if (cts) begin
                            txd      <= 1'b1;
                            tx_state <= 3'd0;
                        end else begin
                            case (parity_type)
                                2'b00: txd <= !tx_parity_bit;
                                2'b01: txd <= tx_parity_bit;
                                2'b10: txd <= 1'b1;
                                2'b11: txd <= 1'b0;
                            endcase
                            if (tx_counter == 5'd15) begin
                                tx_counter <= 5'd0;
                                tx_state   <= 3'd4;
                            end else begin
                                tx_counter <= tx_counter + 5'd1;
                            end
                        end
                    end
                    3'd4: begin
                        txd <= 1'b1;
                        if (tx_counter == stop_ticks) begin
                            tx_counter <= 5'd0;
                            if (tx_pending_sync1 && !cts && !rts) begin
                                tx_shift         <= tdr;
                                tx_parity_bit    <= 1'b0;
                                tx_loaded_toggle <= !tx_loaded_toggle;
                                tx_state         <= 3'd1;
                            end else begin
                                tx_state <= 3'd0;
                            end
                        end else begin
                            tx_counter <= tx_counter + 5'd1;
                        end
                    end
                    default: tx_state <= 3'd0;
                endcase
            end
        end
    end

    reg [2:0] rx_state;
    reg [3:0] rx_counter;
    reg [3:0] rx_bits_recv;
    reg [7:0] rx_shift_reg;
    reg       rx_parity_calc;

    always @(posedge clk_uart_1_8432m or posedge rst) begin
        if (rst) begin
            rx_state       <= 3'd0;
            rx_counter     <= 4'd0;
            rx_bits_recv   <= 4'd0;
            rx_shift_reg   <= 8'h00;
            rx_parity_calc <= 1'b0;
            rx_frame_err   <= 1'b0;
            rx_parity_err  <= 1'b0;
            rx_data_out    <= 8'h00;
            rx_done_toggle <= 1'b0;
        end else if (baud_tick_16x) begin
            case (rx_state)
                3'd0: begin
                    if (!rxd && !command[0]) begin
                        if (rx_counter == 4'd7) begin
                            if (!rxd) begin
                                rx_counter     <= 4'd0;
                                rx_bits_recv   <= 4'd0;
                                rx_parity_calc <= 1'b0;
                                rx_shift_reg   <= 8'h00;
                                rx_state       <= 3'd1;
                            end else begin
                                rx_counter <= 4'd0;
                            end
                        end else begin
                            rx_counter <= rx_counter + 4'd1;
                        end
                    end else begin
                        rx_counter <= 4'd0;
                    end
                end
                3'd1: begin
                    if (rx_counter == 4'd15) begin
                        rx_counter     <= 4'd0;
                        rx_parity_calc <= rx_parity_calc ^ rxd;
                        case (word_length)
                            4'd5:    rx_shift_reg <= {3'b000, rxd, rx_shift_reg[4:1]};
                            4'd6:    rx_shift_reg <= {2'b00, rxd, rx_shift_reg[5:1]};
                            4'd7:    rx_shift_reg <= {1'b0, rxd, rx_shift_reg[6:1]};
                            default: rx_shift_reg <= {rxd, rx_shift_reg[7:1]};
                        endcase
                        if (rx_bits_recv == word_length - 4'd1)
                            rx_state <= parity_en ? 3'd2 : 3'd3;
                        else
                            rx_bits_recv <= rx_bits_recv + 4'd1;
                    end else begin
                        rx_counter <= rx_counter + 4'd1;
                    end
                end
                3'd2: begin
                    if (rx_counter == 4'd15) begin
                        rx_counter <= 4'd0;
                        case (parity_type)
                            2'b00: rx_parity_err <= (rxd == rx_parity_calc);
                            2'b01: rx_parity_err <= (rxd != rx_parity_calc);
                            2'b10: rx_parity_err <= 1'b0;
                            2'b11: rx_parity_err <= 1'b0;
                        endcase
                        rx_state <= 3'd3;
                    end else begin
                        rx_counter <= rx_counter + 4'd1;
                    end
                end
                3'd3: begin
                    if (rx_counter == 4'd15) begin
                        rx_counter     <= 4'd0;
                        rx_frame_err   <= !rxd;
                        if (!parity_en)
                            rx_parity_err <= 1'b0;
                        rx_data_out    <= rx_shift_reg;
                        rx_done_toggle <= !rx_done_toggle;
                        rx_state       <= 3'd0;
                    end else begin
                        rx_counter <= rx_counter + 4'd1;
                    end
                end
                default: rx_state <= 3'd0;
            endcase
        end
    end

endmodule

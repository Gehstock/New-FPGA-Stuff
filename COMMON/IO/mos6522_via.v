module mos6522_via (
    input  logic       clk,
    input  logic       clk_en,
    input  logic       reset,

    input  logic       cs,
    input  logic       rw_n,
    input  logic [3:0] rs,
    input  logic [7:0] data_in,
    output logic [7:0] data_out,
    output logic       irq_n,

    input  logic [7:0] pa_i,
    output logic [7:0] pa_o,
    output logic [7:0] pa_oe,
    input  logic [7:0] pb_i,
    output logic [7:0] pb_o,
    output logic [7:0] pb_oe,

    input  logic       ca1_i,
    input  logic       ca2_i,
    output logic       ca2_o,
    output logic       ca2_oe,

    input  logic       cb1_i,
    output logic       cb1_o,
    output logic       cb1_oe,
    input  logic       cb2_i,
    output logic       cb2_o,
    output logic       cb2_oe
);

    localparam [3:0] VIA_PB   = 4'h0;
    localparam [3:0] VIA_PA   = 4'h1;
    localparam [3:0] VIA_DDRB = 4'h2;
    localparam [3:0] VIA_DDRA = 4'h3;
    localparam [3:0] VIA_T1CL = 4'h4;
    localparam [3:0] VIA_T1CH = 4'h5;
    localparam [3:0] VIA_T1LL = 4'h6;
    localparam [3:0] VIA_T1LH = 4'h7;
    localparam [3:0] VIA_T2CL = 4'h8;
    localparam [3:0] VIA_T2CH = 4'h9;
    localparam [3:0] VIA_SR   = 4'hA;
    localparam [3:0] VIA_ACR  = 4'hB;
    localparam [3:0] VIA_PCR  = 4'hC;
    localparam [3:0] VIA_IFR  = 4'hD;
    localparam [3:0] VIA_IER  = 4'hE;
    localparam [3:0] VIA_PANH = 4'hF;

    logic [7:0] m_out_a, m_out_b;
    logic [7:0] m_ddr_a, m_ddr_b;
    logic [7:0] m_latch_a, m_latch_b;
    logic [7:0] m_t1ll, m_t1lh;
    logic [7:0] m_t2ll;
    logic [7:0] m_t1cl, m_t1ch;
    logic [7:0] m_t2cl, m_t2ch;
    logic [7:0] m_sr, m_pcr, m_acr;
    logic [6:0] m_ifr, m_ier;

    logic       m_t1_active, m_t2_active, m_t1_pb7;
    logic [4:0] m_shift_counter;
    logic       m_out_ca2, m_out_cb1, m_out_cb2;

    logic [1:0] ca2_pulse_timer;
    logic [1:0] cb2_pulse_timer;
    logic [1:0] shift_irq_delay;

    wire pa_latch_en   = m_acr[0];
    wire pb_latch_en   = m_acr[1];
    wire t1_continuous = m_acr[6];
    wire t1_set_pb7    = m_acr[7];
    wire t2_count_pb6  = m_acr[5];

    wire sr_disabled   = (m_acr[4:2] == 3'b000);
    wire si_t2_ctrl    = (m_acr[4:2] == 3'b001);
    wire si_o2_ctrl    = (m_acr[4:2] == 3'b010);
    wire si_ext_ctrl   = (m_acr[4:2] == 3'b011);
    wire so_t2_rate    = (m_acr[4:2] == 3'b100);
    wire so_t2_ctrl    = (m_acr[4:2] == 3'b101);
    wire so_o2_ctrl    = (m_acr[4:2] == 3'b110);
    wire so_ext_ctrl   = (m_acr[4:2] == 3'b111);
    wire sr_uses_t2    = si_t2_ctrl || so_t2_rate || so_t2_ctrl;
    wire sr_ext_clk    = si_ext_ctrl || so_ext_ctrl;
    wire sr_out_mode   = m_acr[4];

    wire ca2_input     = !m_pcr[3];
    wire ca2_ind_irq   = ((m_pcr & 8'h0A) == 8'h02);
    wire ca2_pulse_out = ((m_pcr & 8'h0E) == 8'h0A);
    wire ca2_auto_hs   = ((m_pcr & 8'h0C) == 8'h08);

    wire cb2_input     = !m_pcr[7];
    wire cb2_ind_irq   = ((m_pcr & 8'hA0) == 8'h20);
    wire cb2_pulse_out = ((m_pcr & 8'hE0) == 8'hA0);
    wire cb2_auto_hs   = ((m_pcr & 8'hC0) == 8'h80);

    wire [7:0] input_pa     = (m_out_a & m_ddr_a) | (pa_i & ~m_ddr_a);
    wire [7:0] input_pb_raw = (m_out_b & m_ddr_b) | (pb_i & ~m_ddr_b);
    wire [7:0] input_pb     = t1_set_pb7 ? ((input_pb_raw & 8'h7F) | {m_t1_pb7, 7'h00}) : input_pb_raw;

    assign pa_oe  = m_ddr_a;
    assign pb_oe  = t1_set_pb7 ? (m_ddr_b | 8'h80) : m_ddr_b;
    assign pa_o   = m_out_a | ~pa_oe;
    assign pb_o   = (t1_set_pb7 ? {m_t1_pb7, m_out_b[6:0]} : m_out_b) | ~pb_oe;

    assign ca2_o  = ((m_pcr & 8'h0C) == 8'h0C) ? m_pcr[1] : m_out_ca2;
    assign ca2_oe = m_pcr[3];
    assign cb1_o  = m_out_cb1;
    assign cb1_oe = !sr_disabled && !sr_ext_clk;
    assign cb2_o  = ((m_pcr & 8'hC0) == 8'hC0) ? m_pcr[5] : m_out_cb2;
    assign cb2_oe = (!sr_disabled && sr_out_mode) ? 1'b1 : m_pcr[7];

    wire master_irq = |(m_ier & m_ifr);
    assign irq_n = ~master_irq;

    always_comb begin
        case (rs)
            VIA_PB:   data_out = (pb_latch_en && m_ifr[4]) ? m_latch_b : input_pb;
            VIA_PA:   data_out = (pa_latch_en && m_ifr[1]) ? m_latch_a : input_pa;
            VIA_PANH: data_out = (pa_latch_en && m_ifr[1]) ? m_latch_a : input_pa;
            VIA_DDRB: data_out = m_ddr_b;
            VIA_DDRA: data_out = m_ddr_a;
            VIA_T1CL: data_out = m_t1cl;
            VIA_T1CH: data_out = m_t1ch;
            VIA_T1LL: data_out = m_t1ll;
            VIA_T1LH: data_out = m_t1lh;
            VIA_T2CL: data_out = m_t2cl;
            VIA_T2CH: data_out = m_t2ch;
            VIA_SR:   data_out = m_sr;
            VIA_ACR:  data_out = m_acr;
            VIA_PCR:  data_out = m_pcr;
            VIA_IFR:  data_out = {master_irq, m_ifr};
            VIA_IER:  data_out = {1'b1, m_ier};
        endcase
    end

    logic ca1_d, ca2_d, cb1_d, cb2_d, pb6_d;

    wire ca1_edge    = m_pcr[0] ? (ca1_i && !ca1_d) : (!ca1_i && ca1_d);
    wire ca2_edge    = ((m_pcr & 8'h0C) == 8'h04) ? (ca2_i && !ca2_d) : (!ca2_i && ca2_d);
    wire cb1_edge    = m_pcr[4] ? (cb1_i && !cb1_d) : (!cb1_i && cb1_d);
    wire cb2_edge    = ((m_pcr & 8'hC0) == 8'h40) ? (cb2_i && !cb2_d) : (!cb2_i && cb2_d);
    wire pb6_falling = (!pb_i[6] && pb6_d);
    wire cb1_falling = (!cb1_i && cb1_d);
    wire cb1_rising  = (cb1_i && !cb1_d);

    wire t2_sr_tick = clk_en && !t2_count_pb6 && sr_uses_t2 && (m_t2cl == 8'h00);
    wire do_shift   = (si_o2_ctrl || so_o2_ctrl) ? clk_en :
                      sr_uses_t2                 ? t2_sr_tick :
                      si_ext_ctrl                ? cb1_rising :
                      so_ext_ctrl                ? cb1_falling : 1'b0;

    wire wr_en = clk_en && cs && !rw_n;
    wire rd_en = clk_en && cs &&  rw_n;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            m_out_a         <= 8'h00;
            m_out_b         <= 8'h00;
            m_ddr_a         <= 8'h00;
            m_ddr_b         <= 8'h00;
            m_latch_a       <= 8'h00;
            m_latch_b       <= 8'h00;
            m_sr            <= 8'h00;
            m_pcr           <= 8'h00;
            m_acr           <= 8'h00;
            m_ifr           <= 7'h00;
            m_ier           <= 7'h00;
            m_t1ll          <= 8'hFF;
            m_t1lh          <= 8'hFF;
            m_t2ll          <= 8'hFF;
            m_t1cl          <= 8'hFF;
            m_t1ch          <= 8'hFF;
            m_t2cl          <= 8'hFF;
            m_t2ch          <= 8'hFF;
            m_t1_active     <= 1'b0;
            m_t2_active     <= 1'b0;
            m_t1_pb7        <= 1'b1;
            m_out_ca2       <= 1'b1;
            m_out_cb1       <= 1'b1;
            m_out_cb2       <= 1'b1;
            m_shift_counter <= 5'h0F;
            ca2_pulse_timer <= 2'd0;
            cb2_pulse_timer <= 2'd0;
            shift_irq_delay <= 2'd0;
            ca1_d           <= ca1_i;
            ca2_d           <= ca2_i;
            cb1_d           <= cb1_i;
            cb2_d           <= cb2_i;
            pb6_d           <= pb_i[6];
        end else begin
            ca1_d <= ca1_i;
            ca2_d <= ca2_i;
            cb1_d <= cb1_i;
            cb2_d <= cb2_i;
            pb6_d <= pb_i[6];

            if (ca1_edge) begin
                if (pa_latch_en && !m_ifr[1])
                    m_latch_a <= input_pa;
                m_ifr[1] <= 1'b1;
                if (ca2_auto_hs && !ca2_pulse_out)
                    m_out_ca2 <= 1'b1;
            end
            if (ca2_edge && ca2_input)
                m_ifr[0] <= 1'b1;

            if (cb1_edge) begin
                if (pb_latch_en && !m_ifr[4])
                    m_latch_b <= input_pb;
                m_ifr[4] <= 1'b1;
                if (cb2_auto_hs && !cb2_pulse_out)
                    m_out_cb2 <= 1'b1;
            end
            if (cb2_edge && cb2_input)
                m_ifr[3] <= 1'b1;

            if (clk_en) begin
                if (ca2_pulse_timer > 2'd0) begin
                    ca2_pulse_timer <= ca2_pulse_timer - 2'd1;
                    if (ca2_pulse_timer == 2'd1)
                        m_out_ca2 <= 1'b1;
                end
                if (cb2_pulse_timer > 2'd0) begin
                    cb2_pulse_timer <= cb2_pulse_timer - 2'd1;
                    if (cb2_pulse_timer == 2'd1)
                        m_out_cb2 <= 1'b1;
                end

                if (shift_irq_delay > 2'd0) begin
                    shift_irq_delay <= shift_irq_delay - 2'd1;
                    if (shift_irq_delay == 2'd1)
                        m_ifr[2] <= 1'b1;
                end

                if (m_t1_active) begin
                    if ({m_t1ch, m_t1cl} == 16'h0000) begin
                        m_ifr[6] <= 1'b1;
                        if (t1_continuous) begin
                            if ({m_t1lh, m_t1ll} > 16'h0000)
                                m_t1_pb7 <= !m_t1_pb7;
                            {m_t1ch, m_t1cl} <= {m_t1lh, m_t1ll};
                        end else begin
                            m_t1_pb7    <= 1'b1;
                            m_t1_active <= 1'b0;
                        end
                    end else begin
                        if (m_t1cl == 8'h00) begin
                            m_t1cl <= 8'hFF;
                            m_t1ch <= m_t1ch - 8'd1;
                        end else begin
                            m_t1cl <= m_t1cl - 8'd1;
                        end
                    end
                end

                if (!t2_count_pb6) begin
                    if (sr_uses_t2) begin
                        if (m_t2cl == 8'h00)
                            m_t2cl <= m_t2ll;
                        else
                            m_t2cl <= m_t2cl - 8'd1;
                    end else begin
                        if ({m_t2ch, m_t2cl} == 16'h0000) begin
                            if (m_t2_active) begin
                                m_ifr[5]    <= 1'b1;
                                m_t2_active <= 1'b0;
                            end
                            {m_t2ch, m_t2cl} <= 16'hFFFF;
                        end else begin
                            if (m_t2cl == 8'h00) begin
                                m_t2cl <= 8'hFF;
                                m_t2ch <= m_t2ch - 8'd1;
                            end else begin
                                m_t2cl <= m_t2cl - 8'd1;
                            end
                        end
                    end
                end

                if (wr_en) begin
                    case (rs)
                        VIA_PB: begin
                            m_out_b  <= data_in;
                            m_ifr[4] <= 1'b0;
                            if (!cb2_ind_irq)
                                m_ifr[3] <= 1'b0;
                            if (m_out_cb2 && (cb2_pulse_out || cb2_auto_hs))
                                m_out_cb2 <= 1'b0;
                            if (cb2_pulse_out)
                                cb2_pulse_timer <= 2'd1;
                        end
                        VIA_PA: begin
                            m_out_a  <= data_in;
                            m_ifr[1] <= 1'b0;
                            if (!ca2_ind_irq)
                                m_ifr[0] <= 1'b0;
                            if (m_out_ca2 && (ca2_pulse_out || ca2_auto_hs))
                                m_out_ca2 <= 1'b0;
                            if (ca2_pulse_out)
                                ca2_pulse_timer <= 2'd1;
                        end
                        VIA_PANH: m_out_a <= data_in;
                        VIA_DDRB: m_ddr_b <= data_in;
                        VIA_DDRA: m_ddr_a <= data_in;
                        VIA_T1CL, VIA_T1LL: m_t1ll <= data_in;
                        VIA_T1LH: begin
                            m_t1lh   <= data_in;
                            m_ifr[6] <= 1'b0;
                        end
                        VIA_T1CH: begin
                            m_t1ch      <= data_in;
                            m_t1lh      <= data_in;
                            m_t1cl      <= m_t1ll;
                            m_ifr[6]    <= 1'b0;
                            m_t1_pb7    <= 1'b0;
                            m_t1_active <= 1'b1;
                        end
                        VIA_T2CL: m_t2ll <= data_in;
                        VIA_T2CH: begin
                            m_t2ch      <= data_in;
                            m_t2cl      <= m_t2ll;
                            m_ifr[5]    <= 1'b0;
                            m_t2_active <= 1'b1;
                        end
                        VIA_SR: begin
                            m_sr     <= data_in;
                            m_ifr[2] <= 1'b0;
                            if (!sr_ext_clk) begin
                                m_out_cb1 <= 1'b1;
                                if (!so_t2_rate)
                                    m_shift_counter <= 5'h0F;
                            end else begin
                                m_shift_counter <= 5'h0F;
                            end
                        end
                        VIA_ACR: begin
                            m_acr <= data_in;
                            if (data_in[4:2] == 3'b000)
                                m_shift_counter <= 5'h0F;
                        end
                        VIA_PCR: begin
                            m_pcr <= data_in;
                            if ((data_in & 8'h0C) == 8'h0C)
                                m_out_ca2 <= data_in[1];
                            if ((data_in & 8'hC0) == 8'hC0)
                                m_out_cb2 <= data_in[5];
                        end
                        VIA_IFR: m_ifr <= m_ifr & ~data_in[6:0];
                        VIA_IER: m_ier <= data_in[7] ? (m_ier | data_in[6:0]) : (m_ier & ~data_in[6:0]);
                    endcase
                end

                if (rd_en) begin
                    case (rs)
                        VIA_PB: begin
                            m_ifr[4] <= 1'b0;
                            if (!cb2_ind_irq)
                                m_ifr[3] <= 1'b0;
                        end
                        VIA_PA: begin
                            m_ifr[1] <= 1'b0;
                            if (!ca2_ind_irq)
                                m_ifr[0] <= 1'b0;
                            if (m_out_ca2 && (ca2_pulse_out || ca2_auto_hs))
                                m_out_ca2 <= 1'b0;
                            if (ca2_pulse_out)
                                ca2_pulse_timer <= 2'd1;
                        end
                        VIA_T1CL: m_ifr[6] <= 1'b0;
                        VIA_T2CL: m_ifr[5] <= 1'b0;
                        VIA_SR: begin
                            m_ifr[2] <= 1'b0;
                            if (!sr_ext_clk) begin
                                m_out_cb1       <= 1'b1;
                                m_shift_counter <= 5'h0F;
                            end else begin
                                m_shift_counter <= 5'h0F;
                            end
                        end
                        default: ;
                    endcase
                end
            end

            if (t2_count_pb6 && pb6_falling) begin
                if ({m_t2ch, m_t2cl} == 16'h0000) begin
                    if (m_t2_active) begin
                        m_ifr[5]    <= 1'b1;
                        m_t2_active <= 1'b0;
                    end
                end else begin
                    if (m_t2cl == 8'h00) begin
                        m_t2cl <= 8'hFF;
                        m_t2ch <= m_t2ch - 8'd1;
                    end else begin
                        m_t2cl <= m_t2cl - 8'd1;
                    end
                end
            end

            if (!sr_disabled && do_shift) begin
                if (so_t2_rate || (m_shift_counter < 5'h10)) begin
                    if (!sr_ext_clk)
                        m_out_cb1 <= !m_out_cb1;

                    if (sr_out_mode) begin
                        if (sr_ext_clk || m_shift_counter[0]) begin
                            m_out_cb2 <= m_sr[7];
                            m_sr      <= {m_sr[6:0], m_sr[7]};
                            if (sr_ext_clk) begin
                                if (m_shift_counter == 5'd8)
                                    m_ifr[2] <= 1'b1;
                                m_shift_counter <= m_shift_counter - 5'd1;
                            end else begin
                                m_shift_counter <= {1'b0, (m_shift_counter[3:0] - 4'd1)};
                            end
                        end else begin
                            if (!so_t2_rate && m_shift_counter == 5'd0)
                                m_ifr[2] <= 1'b1;
                            m_shift_counter <= {1'b0, (m_shift_counter[3:0] - 4'd1)};
                        end
                    end else begin
                        if (sr_ext_clk) begin
                            m_sr <= {m_sr[6:0], cb2_i};
                            if (m_shift_counter == 5'd8)
                                m_ifr[2] <= 1'b1;
                            m_shift_counter <= m_shift_counter - 5'd1;
                        end else begin
                            if (!m_shift_counter[0]) begin
                                m_sr <= {m_sr[6:0], cb2_i};
                                if (m_shift_counter == 5'd0)
                                    shift_irq_delay <= 2'd2;
                            end
                            m_shift_counter <= {1'b0, (m_shift_counter[3:0] - 4'd1)};
                        end
                    end
                end
            end
        end
    end

endmodule

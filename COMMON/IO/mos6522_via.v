module mos6522_via (
    input wire clk,
    input wire clk_en,
    input wire rst,
    input wire cs,
    input wire rw,
    input wire [3:0] addr,
    input wire [7:0] din,
    output reg [7:0] dout,
    output wire irq_n,
    input wire [7:0] pa_in,
    output wire [7:0] pa_out,
    input wire [7:0] pb_in,
    output wire [7:0] pb_out,
    input wire ca1_in,
    input wire ca2_in,
    output reg ca2_out,
    input wire cb1_in,
    output reg cb1_out,
    input wire cb2_in,
    output reg cb2_out
);

    localparam VIA_PB   = 4'h0;
    localparam VIA_PA   = 4'h1;
    localparam VIA_DDRB = 4'h2;
    localparam VIA_DDRA = 4'h3;
    localparam VIA_T1CL = 4'h4;
    localparam VIA_T1CH = 4'h5;
    localparam VIA_T1LL = 4'h6;
    localparam VIA_T1LH = 4'h7;
    localparam VIA_T2CL = 4'h8;
    localparam VIA_T2CH = 4'h9;
    localparam VIA_SR   = 4'hA;
    localparam VIA_ACR  = 4'hB;
    localparam VIA_PCR  = 4'hC;
    localparam VIA_IFR  = 4'hD;
    localparam VIA_IER  = 4'hE;
    localparam VIA_PANH = 4'hF;

    reg [7:0] m_out_a, m_out_b;
    reg [7:0] m_ddr_a, m_ddr_b;
    reg [7:0] m_latch_a, m_latch_b;
    reg [7:0] m_t1ll, m_t1lh;
    reg [7:0] m_t2ll;
    reg [7:0] m_t1cl, m_t1ch;
    reg [7:0] m_t2cl, m_t2ch;
    reg [7:0] m_sr, m_pcr, m_acr;
    reg [6:0] m_ifr, m_ier;

    reg m_t1_active, m_t2_active, m_t1_pb7;
    reg [4:0] m_shift_counter;
    reg m_out_ca2, m_out_cb1, m_out_cb2;

    reg [1:0] ca2_pulse_timer;
    reg [1:0] cb2_pulse_timer;
    reg [1:0] shift_irq_delay;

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

    wire ca2_input     = !m_pcr[3];
    wire ca2_ind_irq   = ((m_pcr & 8'h0A) == 8'h02);
    wire ca2_pulse_out = ((m_pcr & 8'h0E) == 8'h0A);
    wire ca2_auto_hs   = ((m_pcr & 8'h0C) == 8'h08);

    wire cb2_input     = !m_pcr[7];
    wire cb2_ind_irq   = ((m_pcr & 8'hA0) == 8'h20);
    wire cb2_pulse_out = ((m_pcr & 8'hE0) == 8'hA0);
    wire cb2_auto_hs   = ((m_pcr & 8'hC0) == 8'h80);

    // Fix 3: Exakte 6522 Port-A/B-Input-Formel
    wire [7:0] input_pa     = (m_out_a & m_ddr_a) | (pa_in & ~m_ddr_a);
    wire [7:0] input_pb_raw = (m_out_b & m_ddr_b) | (pb_in & ~m_ddr_b);
    wire [7:0] input_pb     = t1_set_pb7 ? ((input_pb_raw & 8'h7F) | {m_t1_pb7, 7'h00}) : input_pb_raw;

    assign pa_out = (m_out_a & m_ddr_a) | ~m_ddr_a;
    assign pb_out = t1_set_pb7 ? ((m_out_b & m_ddr_b & 8'h7F) | (~m_ddr_b & 8'h7F) | {m_t1_pb7, 7'h00})
                               : ((m_out_b & m_ddr_b) | ~m_ddr_b);

    wire master_irq = |(m_ier & m_ifr);
    assign irq_n = master_irq ? 1'b0 : 1'b1;

    reg ca1_d, ca2_d, cb1_d, cb2_d, pb6_d;
    always @(posedge clk) begin
        ca1_d <= ca1_in;
        ca2_d <= ca2_in;
        cb1_d <= cb1_in;
        cb2_d <= cb2_in;
        pb6_d <= pb_in[6];
    end

    wire ca1_edge    = m_pcr[0] ? (ca1_in && !ca1_d) : (!ca1_in && ca1_d);
    wire ca2_edge    = ((m_pcr & 8'h0C) == 8'h04) ? (ca2_in && !ca2_d) : (!ca2_in && ca2_d);
    wire cb1_edge    = m_pcr[4] ? (cb1_in && !cb1_d) : (!cb1_in && cb1_d);
    wire cb2_edge    = ((m_pcr & 8'hC0) == 8'h40) ? (cb2_in && !cb2_d) : (!cb2_in && cb2_d);
    wire pb6_falling = (!pb_in[6] && pb6_d);

    reg [3:0] shift_clk_div;
    reg shift_edge_tick;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            shift_clk_div   <= 4'd0;
            shift_edge_tick <= 1'b0;
        end else if (clk_en) begin
            shift_clk_div   <= shift_clk_div + 4'd1;
            shift_edge_tick <= (shift_clk_div == 4'd7);
        end else begin
            shift_edge_tick <= 1'b0;
        end
    end

    wire do_shift = (si_o2_ctrl || so_o2_ctrl) ? shift_edge_tick :
                    (si_t2_ctrl || so_t2_ctrl || so_t2_rate) ? (clk_en && m_t2_active && m_t2cl == 8'h00 && m_t2ch == 8'h00) :
                    (si_ext_ctrl || so_ext_ctrl) ? cb1_edge : 1'b0;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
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
            m_t1ll          <= 8'hF3;
            m_t1lh          <= 8'hB5;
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
            dout            <= 8'h00;
        end else begin
            // Fix 2: Latch nur bei noch nicht gesetztem IFR überschreiben
            if (ca1_edge) begin
                if (pa_latch_en && !m_ifr[1]) m_latch_a <= input_pa;
                m_ifr[1] <= 1'b1;
                if (ca2_auto_hs && !ca2_pulse_out) m_out_ca2 <= 1'b1;
            end
            if (ca2_edge && ca2_input) begin
                m_ifr[0] <= 1'b1;
            end
            if (cb1_edge) begin
                if (pb_latch_en && !m_ifr[4]) m_latch_b <= input_pb;
                m_ifr[4] <= 1'b1;
                if (cb2_auto_hs && !cb2_pulse_out) m_out_cb2 <= 1'b1;
            end
            if (cb2_edge && cb2_input) begin
                m_ifr[3] <= 1'b1;
            end

            // Datenbus-Ausgabe sofort für T65 bereitstellen
            if (cs && rw) begin
                case (addr & 4'hF)
                    VIA_PB:   dout <= (pb_latch_en && m_ifr[4]) ? m_latch_b : input_pb;
                    VIA_PA:   dout <= (pa_latch_en && m_ifr[1]) ? m_latch_a : input_pa;
                    VIA_PANH: dout <= (pa_latch_en && m_ifr[1]) ? m_latch_a : input_pa;
                    VIA_DDRB: dout <= m_ddr_b;
                    VIA_DDRA: dout <= m_ddr_a;
                    VIA_T1CL: dout <= m_t1cl;
                    VIA_T1CH: dout <= m_t1ch;
                    VIA_T1LL: dout <= m_t1ll;
                    VIA_T1LH: dout <= m_t1lh;
                    VIA_T2CL: dout <= m_t2cl;
                    VIA_T2CH: dout <= m_t2ch;
                    VIA_SR:   dout <= m_sr;
                    VIA_ACR:  dout <= m_acr;
                    VIA_PCR:  dout <= m_pcr;
                    VIA_IFR:  dout <= {master_irq, m_ifr};
                    VIA_IER:  dout <= {1'b1, m_ier};
                endcase
            end

            // Interne Timer & Bus-Zustandsänderungen 1x pro CPU-Zyklus (clk_en)
            if (clk_en) begin
                if (ca2_pulse_timer > 2'd0) begin
                    ca2_pulse_timer <= ca2_pulse_timer - 2'd1;
                    if (ca2_pulse_timer == 2'd1) m_out_ca2 <= 1'b1;
                end
                if (cb2_pulse_timer > 2'd0) begin
                    cb2_pulse_timer <= cb2_pulse_timer - 2'd1;
                    if (cb2_pulse_timer == 2'd1) m_out_cb2 <= 1'b1;
                end

                if (shift_irq_delay > 2'd0) begin
                    shift_irq_delay <= shift_irq_delay - 2'd1;
                    if (shift_irq_delay == 2'd1) m_ifr[2] <= 1'b1;
                end

                if (m_t1_active) begin
                    if ({m_t1ch, m_t1cl} == 16'h0000) begin
                        m_ifr[6] <= 1'b1;
                        if (t1_continuous) begin
                            if ({m_t1lh, m_t1ll} > 16'h0000) m_t1_pb7 <= !m_t1_pb7;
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

                if (cs && !rw) begin
                    case (addr & 4'hF)
                        VIA_PB: begin
                            m_out_b  <= din;
                            m_ifr[4] <= 1'b0;
                            if (!cb2_ind_irq) m_ifr[3] <= 1'b0;
                            if (m_out_cb2 && (cb2_pulse_out || cb2_auto_hs)) m_out_cb2 <= 1'b0;
                            if (cb2_pulse_out) cb2_pulse_timer <= 2'd1;
                        end
                        VIA_PA: begin
                            m_out_a  <= din;
                            m_ifr[1] <= 1'b0;
                            if (!ca2_ind_irq) m_ifr[0] <= 1'b0;
                            if (m_out_ca2 && (ca2_pulse_out || ca2_auto_hs)) m_out_ca2 <= 1'b0;
                            if (ca2_pulse_out) ca2_pulse_timer <= 2'd1;
                        end
                        VIA_PANH: m_out_a <= din;
                        VIA_DDRB: m_ddr_b <= din;
                        VIA_DDRA: m_ddr_a <= din;
                        VIA_T1CL, VIA_T1LL: m_t1ll <= din;
                        VIA_T1LH: begin
                            m_t1lh   <= din;
                            m_ifr[6] <= 1'b0;
                        end
                        VIA_T1CH: begin
                            m_t1ch      <= din;
                            m_t1lh      <= din;
                            m_t1cl      <= m_t1ll;
                            m_ifr[6]    <= 1'b0;
                            m_t1_pb7    <= 1'b0;
                            m_t1_active <= 1'b1;
                        end
                        VIA_T2CL: m_t2ll <= din;
                        VIA_T2CH: begin
                            m_t2ch      <= din;
                            m_t2cl      <= m_t2ll;
                            m_ifr[5]    <= 1'b0;
                            m_t2_active <= 1'b1;
                        end
                        VIA_SR: begin
                            m_sr     <= din;
                            m_ifr[2] <= 1'b0;
                            if (!(si_ext_ctrl || so_ext_ctrl)) begin
                                m_out_cb1 <= 1'b1;
                                if (!so_t2_rate) m_shift_counter <= 5'h0F;
                            end else begin
                                m_shift_counter <= cb1_in ? 5'h0F : 5'h10;
                            end
                        end
                        VIA_ACR: begin
                            m_acr <= din;
                            if (din[4:2] == 3'b000) m_shift_counter <= 5'h0F;
                        end
                        VIA_PCR: begin
                            m_pcr <= din;
                            if ((din & 8'h0C) == 8'h0C) m_out_ca2 <= din[1];
                            if ((din & 8'hC0) == 8'hC0) m_out_cb2 <= din[5];
                        end
                        VIA_IFR: m_ifr <= m_ifr & ~din[6:0];
                        VIA_IER: m_ier <= din[7] ? (m_ier | din[6:0]) : (m_ier & ~din[6:0]);
                    endcase
                end

                if (cs && rw) begin
                    case (addr & 4'hF)
                        VIA_PB: begin
                            m_ifr[4] <= 1'b0;
                            if (!cb2_ind_irq) m_ifr[3] <= 1'b0;
                        end
                        VIA_PA: begin
                            m_ifr[1] <= 1'b0;
                            if (!ca2_ind_irq) m_ifr[0] <= 1'b0;
                            if (m_out_ca2 && (ca2_pulse_out || ca2_auto_hs)) m_out_ca2 <= 1'b0;
                            if (ca2_pulse_out) ca2_pulse_timer <= 2'd1;
                        end
                        VIA_T1CL: m_ifr[6] <= 1'b0;
                        VIA_T2CL: m_ifr[5] <= 1'b0;
                        VIA_SR: begin
                            m_ifr[2] <= 1'b0;
                            if (!(si_ext_ctrl || so_ext_ctrl)) begin
                                m_out_cb1       <= 1'b1;
                                m_shift_counter <= 5'h0F;
                            end else begin
                                m_shift_counter <= cb1_in ? 5'h0F : 5'h10;
                            end
                        end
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
                    if (!(si_ext_ctrl || so_ext_ctrl)) m_out_cb1 <= !m_out_cb1;

                    if (so_t2_rate || so_t2_ctrl || so_o2_ctrl || so_ext_ctrl) begin
                        if (m_shift_counter[0]) begin
                            m_out_cb2 <= m_sr[7];
                            m_sr      <= {m_sr[6:0], m_sr[7]};
                            if (m_shift_counter == 5'd1 && so_ext_ctrl) m_ifr[2] <= 1'b1;
                        end else begin
                            if (!so_t2_rate && m_shift_counter == 5'd0 && (so_o2_ctrl || so_t2_ctrl)) m_ifr[2] <= 1'b1;
                        end
                        m_shift_counter <= {1'b0, (m_shift_counter[3:0] - 4'd1)};
                    end

                    if (si_t2_ctrl || si_o2_ctrl || si_ext_ctrl) begin
                        if (!m_shift_counter[0]) begin
                            m_sr <= {m_sr[6:0], cb2_in};
                            if (m_shift_counter == 5'd0) begin
                                if (si_ext_ctrl) m_ifr[2] <= 1'b1;
                                else shift_irq_delay <= 2'd2;
                            end
                        end
                        m_shift_counter <= {1'b0, (m_shift_counter[3:0] - 4'd1)};
                    end
                end
            end
        end
    end

    always @(*) begin
        ca2_out = ((m_pcr & 8'h0C) == 8'h0C) ? m_pcr[1] : m_out_ca2;
        cb1_out = m_out_cb1;
        cb2_out = ((m_pcr & 8'hC0) == 8'hC0) ? m_pcr[5] : m_out_cb2;
    end

endmodule

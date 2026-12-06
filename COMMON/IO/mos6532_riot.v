module mos6532_riot (
    input  wire       clk,
    input  wire       clk_en,
    input  wire       rst,
    input  wire       cs_ram,
    input  wire       cs_io,
    input  wire       rw,
    input  wire [6:0] addr,
    input  wire [7:0] din,
    output reg  [7:0] dout,
    output wire       irq_n,
    input  wire [7:0] pa_in,
    output wire [7:0] pa_out,
    input  wire [7:0] pb_in,
    output wire [7:0] pb_out
);

    reg [7:0] ram [0:127];

    reg [7:0] m_ora, m_orb;
    reg [7:0] m_ddra, m_ddrb;

    reg [7:0] m_timer;
    reg [9:0] m_prescaler;
    reg [9:0] m_prescaler_reload;
    reg       m_timer_irq_en;
    reg       m_timer_irq;
    reg       m_timer_underflow;

    reg       m_pa7_irq_en;
    reg       m_pa7_neg_edge; // 6532 Datenblatt: A0=0 -> steigende Flanke, A0=1 -> fallende Flanke!
    reg       m_pa7_irq;

    wire [7:0] pa_pin = (m_ora & m_ddra) | (pa_in & ~m_ddra);
    wire [7:0] pb_pin = (m_orb & m_ddrb) | (pb_in & ~m_ddrb);

    assign pa_out = (m_ora & m_ddra) | ~m_ddra;
    assign pb_out = (m_orb & m_ddrb) | ~m_ddrb;

    assign irq_n = ~((m_timer_irq & m_timer_irq_en) | (m_pa7_irq & m_pa7_irq_en));

    reg pa7_d;
    wire pa7_edge = m_pa7_neg_edge ? (!pa_pin[7] && pa7_d) : (pa_pin[7] && !pa7_d);

    always @(posedge clk) begin
        pa7_d <= pa_pin[7];
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            m_ora              <= 8'h00;
            m_orb              <= 8'h00;
            m_ddra             <= 8'h00;
            m_ddrb             <= 8'h00;
            m_timer            <= 8'hFF;
            m_prescaler        <= 10'd0;
            m_prescaler_reload <= 10'd0;
            m_timer_irq_en     <= 1'b0;
            m_timer_irq        <= 1'b0;
            m_timer_underflow  <= 1'b0;
            m_pa7_irq_en       <= 1'b0;
            m_pa7_neg_edge     <= 1'b0;
            m_pa7_irq          <= 1'b0;
            dout               <= 8'h00;
        end else begin
            // PA7-Flanke jederzeit sofort erfassen (unabhängig von m_pa7_irq_en)
            if (pa7_edge) begin
                m_pa7_irq <= 1'b1;
            end

            // Datenbus-Ausgabe sofort für T65 bereitstellen
            if (cs_ram && rw) begin
                dout <= ram[addr];
            end else if (cs_io && rw) begin
                if (!addr[2]) begin
                    case (addr[1:0])
                        2'b00: dout <= pa_pin;
                        2'b01: dout <= m_ddra;
                        2'b10: dout <= pb_pin;
                        2'b11: dout <= m_ddrb;
                    endcase
                end else begin
                    if (!addr[0]) dout <= m_timer;
                    else          dout <= {m_timer_irq, m_pa7_irq, 6'b000000};
                end
            end

            // Timer-Takt & alle CPU-Bus-Seiteneffekte 1x pro CPU-Zyklus (clk_en)
            if (clk_en) begin
                if (m_timer_underflow) begin
                    m_timer <= m_timer - 8'd1;
                end else if (m_prescaler == 10'd0) begin
                    if (m_timer == 8'h00) begin
                        m_timer           <= 8'hFF;
                        m_timer_underflow <= 1'b1;
                        m_timer_irq       <= 1'b1;
                    end else begin
                        m_timer <= m_timer - 8'd1;
                    end
                    m_prescaler <= m_prescaler_reload;
                end else begin
                    m_prescaler <= m_prescaler - 10'd1;
                end

                if (cs_ram && !rw) begin
                    ram[addr] <= din;
                end else if (cs_io) begin
                    if (!rw) begin
                        if (!addr[2]) begin
                            case (addr[1:0])
                                2'b00: m_ora  <= din;
                                2'b01: m_ddra <= din;
                                2'b10: m_orb  <= din;
                                2'b11: m_ddrb <= din;
                            endcase
                        end else begin
                            if (addr[4]) begin
                                m_timer           <= din - 8'd1; // 6532 lädt d - 1 und startet sofort
                                m_timer_irq_en    <= addr[3];
                                m_timer_irq       <= 1'b0;
                                m_timer_underflow <= 1'b0;
                                case (addr[1:0])
                                    2'b00: begin
                                        m_prescaler        <= 10'd0;
                                        m_prescaler_reload <= 10'd0;
                                    end
                                    2'b01: begin
                                        m_prescaler        <= 10'd7;
                                        m_prescaler_reload <= 10'd7;
                                    end
                                    2'b10: begin
                                        m_prescaler        <= 10'd63;
                                        m_prescaler_reload <= 10'd63;
                                    end
                                    2'b11: begin
                                        m_prescaler        <= 10'd1023;
                                        m_prescaler_reload <= 10'd1023;
                                    end
                                endcase
                            end else begin
                                m_pa7_neg_edge <= addr[0];
                                m_pa7_irq_en   <= addr[1];
                            end
                        end
                    end else if (addr[2]) begin
                        if (!addr[0]) begin
                            m_timer_irq_en <= addr[3];
                            m_timer_irq    <= 1'b0;
                        end else begin
                            m_pa7_irq <= 1'b0;
                        end
                    end
                end
            end
        end
    end

endmodule

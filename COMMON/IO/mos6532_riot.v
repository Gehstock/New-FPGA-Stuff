module mos6532_riot (
    input  logic       clk,
    input  logic       clk_en,
    input  logic       rst,
    input  logic       cs_ram,
    input  logic       cs_io,
    input  logic       rw,
    input  logic [6:0] addr,
    input  logic [7:0] din,
    output logic [7:0] dout,
    output logic       irq_n,
    input  logic [7:0] pa_in,
    output logic [7:0] pa_out,
    input  logic [7:0] pb_in,
    output logic [7:0] pb_out
);

    logic [7:0] ram [0:127];
    logic [7:0] ram_q;

    logic [7:0] m_ora, m_orb;
    logic [7:0] m_ddra, m_ddrb;

    logic [7:0] tval;
    logic [9:0] pcnt;
    logic [1:0] psel;
    logic       spinning;
    logic       irq_timer, ie_timer;
    logic       irq_edge, ie_edge, edge_pos;
    logic       pa7_d;

    function automatic [9:0] presc_max(input [1:0] s);
        case (s)
            2'd0:    presc_max = 10'd0;
            2'd1:    presc_max = 10'd7;
            2'd2:    presc_max = 10'd63;
            default: presc_max = 10'd1023;
        endcase
    endfunction

    wire [7:0] pa_pin = (m_ora & m_ddra) | (pa_in & ~m_ddra);
    wire [7:0] pb_pin = (m_orb & m_ddrb) | (pb_in & ~m_ddrb);

    assign pa_out = (m_ora & m_ddra) | ~m_ddra;
    assign pb_out = (m_orb & m_ddrb) | ~m_ddrb;

    assign irq_n = ~((irq_timer & ie_timer) | (irq_edge & ie_edge));

    wire wr_io    = clk_en && cs_io && !rw;
    wire rd_io    = clk_en && cs_io &&  rw;
    wire wr_port  = wr_io && !addr[2];
    wire wr_timer = wr_io &&  addr[2] &&  addr[4];
    wire wr_edge  = wr_io &&  addr[2] && !addr[4];
    wire rd_timer = rd_io &&  addr[2] && !addr[0];
    wire rd_flags = rd_io &&  addr[2] &&  addr[0];

    wire tick      = clk_en && (spinning || (pcnt == 10'd0));
    wire underflow = tick && (tval == 8'h00);
    wire pa7       = pa_pin[7];

    always_ff @(posedge clk) begin
        if (clk_en && cs_ram && !rw)
            ram[addr] <= din;
        ram_q <= ram[addr];
    end

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            m_ora     <= 8'h00;
            m_orb     <= 8'h00;
            m_ddra    <= 8'h00;
            m_ddrb    <= 8'h00;
            tval      <= 8'hFF;
            pcnt      <= 10'd1023;
            psel      <= 2'd3;
            spinning  <= 1'b0;
            irq_timer <= 1'b0;
            ie_timer  <= 1'b0;
            irq_edge  <= 1'b0;
            ie_edge   <= 1'b0;
            edge_pos  <= 1'b0;
            pa7_d     <= 1'b1;
        end else begin
            if (clk_en) begin
                pa7_d <= pa7;
                if (tick) begin
                    tval <= tval - 8'd1;
                    if (!spinning)
                        pcnt <= presc_max(psel);
                    if (tval == 8'h00) begin
                        irq_timer <= 1'b1;
                        spinning  <= 1'b1;
                    end
                end else if (!spinning) begin
                    pcnt <= pcnt - 10'd1;
                end
            end

            if (rd_timer) begin
                ie_timer <= addr[3];
                if (!underflow) begin
                    irq_timer <= 1'b0;
                    if (spinning) begin
                        spinning <= 1'b0;
                        pcnt     <= presc_max(psel);
                    end
                end
            end

            if (wr_timer) begin
                tval      <= din;
                psel      <= addr[1:0];
                pcnt      <= presc_max(addr[1:0]);
                spinning  <= 1'b0;
                irq_timer <= 1'b0;
                ie_timer  <= addr[3];
            end

            if (wr_edge) begin
                edge_pos <= addr[0];
                ie_edge  <= addr[1];
            end

            if (rd_flags)
                irq_edge <= 1'b0;

            if (clk_en && (pa7 != pa7_d) && (pa7 == edge_pos))
                irq_edge <= 1'b1;

            if (wr_port) begin
                case (addr[1:0])
                    2'd0: m_ora  <= din;
                    2'd1: m_ddra <= din;
                    2'd2: m_orb  <= din;
                    2'd3: m_ddrb <= din;
                endcase
            end
        end
    end

    always_comb begin
        if (cs_ram) begin
            dout = ram_q;
        end else if (!addr[2]) begin
            case (addr[1:0])
                2'd0: dout = pa_pin;
                2'd1: dout = m_ddra;
                2'd2: dout = pb_pin;
                2'd3: dout = m_ddrb;
            endcase
        end else if (!addr[0]) begin
            dout = tval;
        end else begin
            dout = {irq_timer, irq_edge, 6'b000000};
        end
    end

endmodule

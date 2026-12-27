module pia6821 (
    input  logic       clk,
    input  logic       ce,
    input  logic       reset,

    input  logic [1:0] rs,
    input  logic       cs,
    input  logic       rw_n,
    input  logic [7:0] data_in,
    output logic [7:0] data_out,

    input  logic [7:0] pa_i,
    output logic [7:0] pa_o,
    output logic [7:0] pa_oe,
    input  logic       ca1_i,
    input  logic       ca2_i,
    output logic       ca2_o,
    output logic       ca2_oe,
    output logic       irqa_n,

    input  logic [7:0] pb_i,
    output logic [7:0] pb_o,
    output logic [7:0] pb_oe,
    input  logic       cb1_i,
    input  logic       cb2_i,
    output logic       cb2_o,
    output logic       cb2_oe,
    output logic       irqb_n
);

    logic [7:0] ora, ddra;
    logic [5:0] cra;
    logic [7:0] orb, ddrb;
    logic [5:0] crb;

    logic       irqa1, irqa2;
    logic       irqb1, irqb2;

    logic       ca1_d, ca2_d;
    logic       cb1_d, cb2_d;

    logic       ca2_out_reg;
    logic       cb2_out_reg;
    logic       ca2_pulse;
    logic       cb2_pulse;

    wire wr_en = ce && cs && !rw_n;
    wire rd_en = ce && cs &&  rw_n;

    wire rd_pa = rd_en && (rs == 2'b00) && cra[2];
    wire rd_pb = rd_en && (rs == 2'b10) && crb[2];
    wire wr_pb = wr_en && (rs == 2'b10) && crb[2];

    wire ca1_edge = cra[1] ? (ca1_i && !ca1_d) : (!ca1_i && ca1_d);
    wire ca2_edge = cra[4] ? (ca2_i && !ca2_d) : (!ca2_i && ca2_d);
    wire cb1_edge = crb[1] ? (cb1_i && !cb1_d) : (!cb1_i && cb1_d);
    wire cb2_edge = crb[4] ? (cb2_i && !cb2_d) : (!cb2_i && cb2_d);

    assign pa_o  = ora;
    assign pa_oe = ddra;
    assign pb_o  = orb;
    assign pb_oe = ddrb;

    assign ca2_oe = cra[5];
    assign ca2_o  = cra[4] ? cra[3] : ca2_out_reg;

    assign cb2_oe = crb[5];
    assign cb2_o  = crb[4] ? crb[3] : cb2_out_reg;

    assign irqa_n = ~((irqa1 & cra[0]) | (irqa2 & cra[3] & ~cra[5]));
    assign irqb_n = ~((irqb1 & crb[0]) | (irqb2 & crb[3] & ~crb[5]));

    wire [7:0] pa_read_val = (ora & ddra) | (pa_i & ~ddra);
    wire [7:0] pb_read_val = (orb & ddrb) | (pb_i & ~ddrb);

    always_comb begin
        case (rs)
            2'b00: data_out = cra[2] ? pa_read_val : ddra;
            2'b01: data_out = {irqa1, irqa2 & ~cra[5], cra};
            2'b10: data_out = crb[2] ? pb_read_val : ddrb;
            2'b11: data_out = {irqb1, irqb2 & ~crb[5], crb};
        endcase
    end

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            ora         <= 8'h00;
            ddra        <= 8'h00;
            cra         <= 6'h00;
            orb         <= 8'h00;
            ddrb        <= 8'h00;
            crb         <= 6'h00;
            irqa1       <= 1'b0;
            irqa2       <= 1'b0;
            irqb1       <= 1'b0;
            irqb2       <= 1'b0;
            ca1_d       <= 1'b1;
            ca2_d       <= 1'b1;
            cb1_d       <= 1'b1;
            cb2_d       <= 1'b1;
            ca2_out_reg <= 1'b1;
            cb2_out_reg <= 1'b1;
            ca2_pulse   <= 1'b0;
            cb2_pulse   <= 1'b0;
        end else begin
            ca1_d <= ca1_i;
            ca2_d <= ca2_i;
            cb1_d <= cb1_i;
            cb2_d <= cb2_i;

            if (rd_pa) begin
                irqa1 <= 1'b0;
                irqa2 <= 1'b0;
            end
            if (rd_pb) begin
                irqb1 <= 1'b0;
                irqb2 <= 1'b0;
            end

            if (ca1_edge)
                irqa1 <= 1'b1;
            if (!cra[5] && ca2_edge)
                irqa2 <= 1'b1;

            if (cb1_edge)
                irqb1 <= 1'b1;
            if (!crb[5] && cb2_edge)
                irqb2 <= 1'b1;

            if (cra[5] && !cra[4]) begin
                if (ce && ca2_pulse) begin
                    ca2_out_reg <= 1'b1;
                    ca2_pulse   <= 1'b0;
                end else if (rd_pa) begin
                    ca2_out_reg <= 1'b0;
                    ca2_pulse   <= cra[3];
                end else if (!cra[3] && ca1_edge) begin
                    ca2_out_reg <= 1'b1;
                end
            end

            if (crb[5] && !crb[4]) begin
                if (ce && cb2_pulse) begin
                    cb2_out_reg <= 1'b1;
                    cb2_pulse   <= 1'b0;
                end else if (wr_pb) begin
                    cb2_out_reg <= 1'b0;
                    cb2_pulse   <= crb[3];
                end else if (!crb[3] && cb1_edge) begin
                    cb2_out_reg <= 1'b1;
                end
            end

            if (wr_en) begin
                case (rs)
                    2'b00: begin
                        if (cra[2])
                            ora <= data_in;
                        else
                            ddra <= data_in;
                    end
                    2'b01: begin
                        cra <= data_in[5:0];
                        if (data_in[5]) begin
                            ca2_out_reg <= data_in[4] ? data_in[3] : 1'b1;
                            ca2_pulse   <= 1'b0;
                            irqa2       <= 1'b0;
                        end
                    end
                    2'b10: begin
                        if (crb[2])
                            orb <= data_in;
                        else
                            ddrb <= data_in;
                    end
                    2'b11: begin
                        crb <= data_in[5:0];
                        if (data_in[5]) begin
                            cb2_out_reg <= data_in[4] ? data_in[3] : 1'b1;
                            cb2_pulse   <= 1'b0;
                            irqb2       <= 1'b0;
                        end
                    end
                endcase
            end
        end
    end

endmodule

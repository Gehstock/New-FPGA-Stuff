module i8255_ppi (
    input  wire       clk,
    input  wire       reset,
    input  wire       cs,
    input  wire       rd,
    input  wire       wr,
    input  wire [1:0] addr,
    input  wire [7:0] din,
    output reg  [7:0] dout,
    input  wire [7:0] pa_in,
    output wire [7:0] pa_out,
    input  wire [7:0] pb_in,
    output wire [7:0] pb_out,
    input  wire [7:0] pc_in,
    output wire [7:0] pc_out
);

    reg [7:0] port_a;
    reg [7:0] port_b;
    reg [7:0] port_c;
    reg [7:0] ctrl;

    assign pa_out = ctrl[4] ? 8'hFF : port_a;
    assign pb_out = ctrl[1] ? 8'hFF : port_b;
    assign pc_out[3:0] = ctrl[0] ? 4'hF : port_c[3:0];
    assign pc_out[7:4] = ctrl[3] ? 4'hF : port_c[7:4];

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            port_a <= 8'h00;
            port_b <= 8'h00;
            port_c <= 8'h00;
            ctrl   <= 8'h9B;
        end else if (cs && wr) begin
            case (addr)
                2'd0: port_a <= din;
                2'd1: port_b <= din;
                2'd2: port_c <= din;
                2'd3: begin
                    if (din[7]) begin
                        ctrl   <= din;
                        port_a <= 8'h00;
                        port_b <= 8'h00;
                        port_c <= 8'h00;
                    end else begin
                        port_c[din[3:1]] <= din[0];
                    end
                end
            endcase
        end
    end

    always @(*) begin
        case (addr)
            2'd0: dout = ctrl[4] ? pa_in : port_a;
            2'd1: dout = ctrl[1] ? pb_in : port_b;
            2'd2: dout = {ctrl[3] ? pc_in[7:4] : port_c[7:4], ctrl[0] ? pc_in[3:0] : port_c[3:0]};
            2'd3: dout = ctrl;
        endcase
    end

endmodule

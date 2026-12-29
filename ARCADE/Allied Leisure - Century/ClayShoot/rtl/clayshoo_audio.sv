module clayshoo_audio (
    input  wire       clk,
    input  wire       pit_clk_en,
    input  wire       reset,
    input  wire       cs,
    input  wire       rd,
    input  wire       wr,
    input  wire [1:0] addr,
    input  wire [7:0] din,
    output wire [7:0] dout,
    output wire [9:0] audio_out
);

    wire [2:0] pit_out;

    pit8253 #(
        .PIT8254(1'b0)
    ) pit_inst (
        .clk     (clk),
        .reset   (reset),
        .cs      (cs),
        .wr      (wr),
        .rd      (rd),
        .rs      (addr),
        .data_in (din),
        .data_out(dout),
        .clk_ce  ({3{pit_clk_en}}),
        .gate_in (3'b111),
        .out     (pit_out)
    );

    assign audio_out = (~pit_out[0]) ? 10'd256 : 10'd0;

endmodule

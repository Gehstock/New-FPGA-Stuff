module ram (
    input            clk,
    input            enable,
    input            we_n,
    input      [5:0] A,
    input      [7:0] DI,
    output reg [7:0] DO,
    output reg       OE
);

  logic [7:0] RAM64 [63:0];
  reg   [7:0] reg_data;

  always_ff @(posedge clk) begin
    if (enable) begin
      if (!we_n) begin
        RAM64[A] <= DI;
      end
      reg_data <= RAM64[A];
    end
  end

  always_comb begin
    if (enable && we_n) begin
      OE = 1'b1;
      DO = reg_data;
    end else begin
      OE = 1'b0;
      DO = 8'h00;
    end
  end

endmodule

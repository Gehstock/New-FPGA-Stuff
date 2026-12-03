module rom #(
    parameter ROM_CHIP_VERSION = 2
) (
    input            clk,
    input            enable,
    input      [9:0] A,
    output reg       OE,
    output reg [7:0] DO
);

   (* romstyle = "auto" *) logic [7:0] ROM1K [1023:0];
  reg   [7:0] reg_data;

  generate
    if (ROM_CHIP_VERSION == 2) begin : gen_rom2
      initial $readmemh("roms/6530-002.hex", ROM1K);
    end else begin : gen_rom3
      initial $readmemh("roms/6530-003.hex", ROM1K);
    end
  endgenerate

  always_ff @(posedge clk) begin
    if (enable) begin
      reg_data <= ROM1K[A];
    end
  end

  always_comb begin
    if (enable) begin
      OE = 1'b1;
      DO = reg_data;
    end else begin
      OE = 1'b0;
      DO = 8'h00;
    end
  end

endmodule

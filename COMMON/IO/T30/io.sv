module io (
    input            clk,
    input            rst_n,
    input            enable,
    input            we_n,
    input      [2:0] A,
    output reg [7:0] PAO,
    input      [7:0] PAI,
    output reg [7:0] PBO,
    input      [7:0] PBI,
    output reg [7:0] PAOE,
    output reg [7:0] PBOE,
    input      [7:0] DI,
    output reg [7:0] DO,
    output reg       OE
);

  logic [7:0] PAI_int;
  logic [7:0] PBI_int;
  reg   [7:0] reg_data;

  always_comb begin
    for (int i = 0; i < 8; i++) begin
      PAI_int[i] = PAOE[i] ? PAO[i] : PAI[i];
      PBI_int[i] = PBOE[i] ? PBO[i] : PBI[i];
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      PAO      <= 8'd0;
      PAOE     <= 8'd0;
      PBO      <= 8'd0;
      PBOE     <= 8'd0;
      reg_data <= 8'd0;
    end else if (enable) begin
      if (!we_n) begin
        case (A[1:0])
          2'b00: PAO  <= DI;
          2'b01: PAOE <= DI;
          2'b10: PBO  <= DI;
          2'b11: PBOE <= DI;
        endcase
      end else begin
        case (A[1:0])
          2'b00: reg_data <= PAI_int;
          2'b01: reg_data <= PAOE;
          2'b10: reg_data <= PBI_int;
          2'b11: reg_data <= PBOE;
        endcase
      end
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

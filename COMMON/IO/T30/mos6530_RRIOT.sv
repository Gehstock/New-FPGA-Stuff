module mos6530_RRIOT #(
    parameter CHIP_VERSION = 2
) (
    input            phi2,
    input            rst_n,
    input            we_n,
    input      [9:0] A,
    input      [7:0] DI,
    output reg [7:0] DO,
    output reg       OE,
    input            RS0,
    output reg [7:0] PAO,
    input      [7:0] PAI,
    output reg [7:0] PBO,
    input      [7:0] PBI,
    output reg [7:0] DDRA,
    output reg [7:0] DDRB,
    input            CS1,
    output           IRQ,
    output           IRQ_EN
);

  logic ram_enable;
  logic rom_enable;
  logic timer_enable;
  logic io_enable;

  wire [7:0] rom_do;
  wire [7:0] ram_do;
  wire [7:0] io_do;
  wire [7:0] timer_do;
  wire rom_oe;
  wire ram_oe;
  wire io_oe;
  wire timer_oe;

  always_comb begin
    rom_enable   = 1'b0;
    ram_enable   = 1'b0;
    io_enable    = 1'b0;
    timer_enable = 1'b0;

    if (rst_n) begin
      rom_enable = !RS0 & CS1;

      if (RS0 & !CS1) begin
        if (CHIP_VERSION == 2) begin
          ram_enable   = (A[9:6] == 4'b1111);
          io_enable    = (A[9:6] == 4'b1101) & !A;
          timer_enable = (A[9:6] == 4'b1101) & A;
        end else begin
          ram_enable   = (A[9:6] == 4'b1110);
          io_enable    = (A[9:6] == 4'b1100) & !A;
          timer_enable = (A[9:6] == 4'b1100) & A;
        end
      end
    end
  end

  ram ram0 (
      .clk(phi2),
      .enable(ram_enable),
      .we_n(we_n),
      .A(A[5:0]),
      .DI(DI),
      .DO(ram_do),
      .OE(ram_oe)
  );

  generate
    if (CHIP_VERSION == 2) begin : _gen_rom2
      rom #(
          .ROM_CHIP_VERSION(2)
      ) rom0 (
          .clk(phi2),
          .enable(rom_enable),
          .A(A),
          .DO(rom_do),
          .OE(rom_oe)
      );
    end else begin : _gen_rom3
      rom #(
          .ROM_CHIP_VERSION(3)
      ) rom0 (
          .clk(phi2),
          .enable(rom_enable),
          .A(A),
          .DO(rom_do),
          .OE(rom_oe)
      );
    end
  endgenerate

  timer timer0 (
      .clk(phi2),
      .enable(timer_enable),
      .rst_n(rst_n),
      .we_n(we_n),
      .A({A, A[1:0]}),
      .DI(DI),
      .DO(timer_do),
      .OE(timer_oe),
      .irq(IRQ),
      .irq_en(IRQ_EN)
  );

  io io0 (
      .clk(phi2),
      .enable(io_enable),
      .rst_n(rst_n),
      .we_n(we_n),
      .A(A[2:0]),
      .DI(DI),
      .DO(io_do),
      .PBO(PBO),
      .PBI(PBI),
      .PAI(PAI),
      .PAO(PAO),
      .PAOE(DDRA),
      .PBOE(DDRB),
      .OE(io_oe)
  );

  always_comb begin
    if (ram_enable) begin
      DO = ram_do;
      OE = ram_oe;
    end else if (rom_enable) begin
      DO = rom_do;
      OE = rom_oe;
    end else if (timer_enable) begin
      DO = timer_do;
      OE = timer_oe;
    end else if (io_enable) begin
      DO = io_do;
      OE = io_oe;
    end else begin
      DO = 8'h00;
      OE = 1'b0;
    end
  end

endmodule

module timer (
    input            enable,
    input            clk,
    input            rst_n,
    input            we_n,
    input      [2:0] A,
    input      [7:0] DI,
    output reg [7:0] DO,
    output reg       OE,
    output reg       irq,
    output reg       irq_en
);

  reg [9:0] timer_divider;
  reg [9:0] timer_count;
  reg [7:0] timer;
  reg [7:0] reg_data;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      timer_divider <= 10'd0;
      timer_count   <= 10'd0;
      timer         <= 8'd0;
      irq           <= 1'b0;
      irq_en        <= 1'b0;
      reg_data      <= 8'd0;
    end else begin
      if (enable) begin
        irq <= 1'b0;
        if (!we_n) begin
          timer  <= DI - 8'd1;
          irq_en <= A[2];
          case (A[1:0])
            2'b00: timer_divider <= 10'd0;
            2'b01: timer_divider <= 10'd7;
            2'b10: timer_divider <= 10'd63;
            2'b11: timer_divider <= 10'd1023;
          endcase
        end else begin
          if (!A[0]) begin
            reg_data <= timer;
          end else begin
            reg_data <= {irq, 7'd0};
          end
        end
      end

      if (timer == 8'd0) begin
        if (enable && we_n) begin
          irq <= 1'b0;
        end else begin
          irq <= irq_en;
        end
      end

      if (timer_count == timer_divider) begin
        timer       <= timer - 8'd1;
        timer_count <= 10'd0;
      end else begin
        timer_count <= timer_count + 10'd1;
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

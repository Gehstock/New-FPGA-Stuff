module dc_blocker #(
    parameter int WIDTH     = 8,
    parameter bit IS_SIGNED = 1'b0
)(
    input  logic                    clk_i,
    input  logic                    rst_i,
    input  logic                    ce_i,
    input  logic [WIDTH-1:0]        data_i,
    output logic signed [WIDTH-1:0] data_o
);

    localparam int FRAC_BITS = 10;
    localparam int ACC_WIDTH = WIDTH + FRAC_BITS + 1;

    logic signed [ACC_WIDTH-1:0] acc_reg;
    logic signed [ACC_WIDTH-1:0] err_reg;
    logic signed [ACC_WIDTH-1:0] sum_val;
    logic signed [WIDTH:0]       offset_est;
    logic signed [WIDTH:0]       sample_in;
    logic signed [WIDTH:0]       delta_val;

    localparam logic signed [WIDTH:0] SAT_MAX = {2'b00, {(WIDTH-1){1'b1}}};
    localparam logic signed [WIDTH:0] SAT_MIN = {2'b11, {(WIDTH-1){1'b0}}};

    assign sample_in  = IS_SIGNED ? {data_i[WIDTH-1], data_i} : {1'b0, data_i};
    assign sum_val    = acc_reg + err_reg;
    assign offset_est = sum_val[ACC_WIDTH-1:FRAC_BITS];
    assign delta_val  = sample_in - offset_est;

    always_comb begin
        if (delta_val > SAT_MAX)
            data_o = SAT_MAX[WIDTH-1:0];
        else if (delta_val < SAT_MIN)
            data_o = SAT_MIN[WIDTH-1:0];
        else
            data_o = delta_val[WIDTH-1:0];
    end

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            acc_reg <= '0;
            err_reg <= '0;
        end else if (ce_i) begin
            acc_reg <= acc_reg + ACC_WIDTH'(delta_val);
            err_reg <= sum_val - {offset_est, {FRAC_BITS{1'b0}}};
        end
    end

endmodule

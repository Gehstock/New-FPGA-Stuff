module Ssrj_Audio (
    input  logic               clk,
    input  logic               rst_n,

    input  logic               cs,
    input  logic               wr,
    input  logic               rd,
    input  logic               addr_a0,
    input  logic [7:0]         din,
    output logic [7:0]         dout,

    input  logic [7:0]         dsw3_in,

    output logic signed [9:0] audio
);

    logic [4:0] div_1_6mhz = 5'd0;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            div_1_6mhz <= 5'd0;
        else
            div_1_6mhz <= (div_1_6mhz == 5'd29) ? 5'd0 : div_1_6mhz + 5'd1;
    end

    wire ce_1_6mhz = (div_1_6mhz == 5'd0);

    wire       ay_bdir = cs && wr;
    wire       ay_bc1  = cs && ((wr && !addr_a0) || (rd && addr_a0));
    wire [7:0] ay_dout;
    wire [9:0] ay_audio;

    YM2149 #(
        .MIXER_VOLTABLE (1'b0),
        .IO_OUT_READ_IN (1'b1)
    ) ym2149_inst (
        .I_DA       (din),
        .O_DA       (ay_dout),
        .O_DA_OE_L  (),
        .I_A9_L     (1'b0),
        .I_A8       (1'b1),
        .I_BDIR     (ay_bdir),
        .I_BC2      (1'b1),
        .I_BC1      (ay_bc1),
        .I_SEL_L    (1'b1),
        .I_STEREO   (1'b0),
        .O_AUDIO    (),
        .O_CHAN     (),
        .O_AUDIO_L  (audio),
        .O_AUDIO_R  (),
        .I_IOA      (8'hFF),
        .O_IOA      (),
        .O_IOA_OE_L (),
        .I_IOB      (dsw3_in),
        .O_IOB      (),
        .O_IOB_OE_L (),
        .ENA        (ce_1_6mhz),
        .RESET_L    (rst_n),
        .CLK        (clk)
    );

    assign dout = ay_dout;


endmodule

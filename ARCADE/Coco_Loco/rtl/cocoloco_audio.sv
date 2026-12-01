module cocoloco_audio (
    input  wire        clk,
    input  wire        clk_snd_en,
    input  wire        reset,
    input  wire        psg_rd,
    input  wire        psg_wr,
    input  wire        psg_ad,
    input  wire [7:0]  dsw1,
    input  wire [7:0]  dsw2,
    
    input  wire [7:0]  data_in,
    output wire [7:0]  data_out,
    output reg  [9:0]  audio_out
);

    logic psg_bc1;
    logic psg_bdir;

    always_comb begin
        psg_bc1  = 1'b0;
        psg_bdir = 1'b0;
        
        if (psg_ad) begin
            psg_bc1  = 1'b1; 
            psg_bdir = 1'b1;
        end else if (psg_wr) begin
            psg_bc1  = 1'b0; 
            psg_bdir = 1'b1;
        end else if (psg_rd) begin
            psg_bc1  = 1'b1; 
            psg_bdir = 1'b0;
        end
    end

    wire [7:0] ym_din;
    wire [7:0] ym_dout;
    wire       ym_dout_oe_l;
    wire [9:0] ym_audio_l;

    assign ym_din   = psg_ad ? {4'h0, data_in[3:0]} : data_in;
    assign data_out = (!ym_dout_oe_l) ? ym_dout : 8'hFF;

    YM2149 #(
        .MIXER_VOLTABLE (1'b1),
        .IO_OUT_READ_IN (1'b1)
    ) sound_chip (
        .I_DA       (ym_din),
        .O_DA       (ym_dout),
        .O_DA_OE_L  (ym_dout_oe_l),
        .I_A9_L     (1'b0),
        .I_A8       (1'b1),
        .I_BDIR     (psg_bdir),
        .I_BC2      (1'b1),
        .I_BC1      (psg_bc1),
        .I_SEL_L    (1'b1),
        .I_STEREO   (1'b0),
        .O_AUDIO    (),
        .O_CHAN     (),
        .O_AUDIO_L  (ym_audio_l),
        .O_AUDIO_R  (),
        .I_IOA      (dsw1),
        .O_IOA      (),
        .O_IOA_OE_L (),
        .I_IOB      (dsw2),
        .O_IOB      (),
        .O_IOB_OE_L (),
        .ENA        (clk_snd_en),
        .RESET_L    (~reset),
        .CLK        (clk)
    );

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            audio_out <= 10'd0;
        end else begin
            audio_out <= ym_audio_l;
        end
    end

endmodule

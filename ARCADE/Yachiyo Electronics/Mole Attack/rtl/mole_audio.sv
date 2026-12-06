module mole_audio (
    input  logic        clk_sys,
    input  logic        rst_n,
    input  logic        cpu_en,
    input  logic [15:0] cpu_addr,
    input  logic [7:0]  cpu_dout,
    input  logic        cpu_rw_n,
    
    output logic [7:0]  sound_dout,
    output logic        sound_ack,
    output logic [9:0]  audio
);

    logic is_ay_zone;
    assign is_ay_zone = (cpu_addr == 16'h8C00 || cpu_addr == 16'h8C01);
    assign sound_ack  = is_ay_zone;

    logic [3:0] clk_2mhz_div;
    logic       ym_clk_en;
    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            clk_2mhz_div <= 4'd0;
            ym_clk_en    <= 1'b0;
        end else begin
            if (clk_2mhz_div == 4'd9) begin
                clk_2mhz_div <= 4'd0;
            end else begin
                clk_2mhz_div <= clk_2mhz_div + 4'd1;
            end
            ym_clk_en <= (clk_2mhz_div == 4'd0);
        end
    end

    logic bdir;
    logic bc1;
    always_comb begin
        bdir = 1'b0;
        bc1  = 1'b0;
        if (is_ay_zone && cpu_en) begin
            if (cpu_addr[0] && !cpu_rw_n) begin
                bdir = 1'b1;
                bc1  = 1'b1;
            end else if (!cpu_addr[0] && !cpu_rw_n) begin
                bdir = 1'b1;
                bc1  = 1'b0;
            end else if (!cpu_addr[0] && cpu_rw_n) begin
                bdir = 1'b0;
                bc1  = 1'b1;
            end
        end
    end

    logic [7:0] ym_din;
    assign ym_din = cpu_addr[0] ? {4'h0, cpu_dout[3:0]} : cpu_dout;

    logic [7:0] ym_dout;
    logic       ym_dout_oe_l;
    assign sound_dout = (!ym_dout_oe_l) ? ym_dout : 8'hFF;

    YM2149 #(
        .MIXER_VOLTABLE (1'b0),
        .IO_OUT_READ_IN (1'b1)
    ) u_ym2149 (
        .I_DA       (ym_din),
        .O_DA       (ym_dout),
        .O_DA_OE_L  (ym_dout_oe_l),
        .I_A9_L     (1'b0),
        .I_A8       (is_ay_zone),
        .I_BDIR     (bdir),
        .I_BC2      (1'b1),
        .I_BC1      (bc1),
        .I_SEL_L    (1'b1),
        .I_STEREO   (1'b0),
        .O_AUDIO    (),
        .O_CHAN     (),
        .O_AUDIO_L  (audio),
        .O_AUDIO_R  (),
        .I_IOA      (8'hFF),
        .O_IOA      (),
        .O_IOA_OE_L (),
        .I_IOB      (8'hFF),
        .O_IOB      (),
        .O_IOB_OE_L (),
        .ENA        (ym_clk_en),
        .RESET_L    (rst_n),
        .CLK        (clk_sys)
    );

endmodule

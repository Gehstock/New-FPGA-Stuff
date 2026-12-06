module killcom_audio (
    input  wire        clk,
    input  wire        cpu_en,
    input  wire        ay_en,
    input  wire        reset,
    output wire [11:0] snd_rom_addr,
    input  wire [7:0]  snd_rom_do,
    input  wire [6:0]  audio_cmd,
    input  wire        audio_trig,
    output wire [7:0]  audio_status,
    input  wire [7:0]  dsw_a,
    input  wire [7:0]  dsw_b,
    output wire [9:0]  audio_out
);

    wire [23:0] cpu_addr_full;
    wire [15:0] cpu_addr = cpu_addr_full[15:0];
    wire [7:0]  cpu_do;
    reg  [7:0]  cpu_di;
    wire        cpu_rw_n;
    wire        riot_irq_n;

    wire cs_riot_ram = (cpu_addr[15:13] == 3'b000) && !cpu_addr[9] && !cpu_addr[7];
    wire cs_riot_io  = (cpu_addr[15:13] == 3'b000) &&  cpu_addr[9];
    wire cs_ay       = (cpu_addr[15:13] == 3'b101);
    wire cs_rom      = (cpu_addr[15:13] == 3'b111);

    wire [7:0] riot_do;
    wire [7:0] ay_do;
    wire [7:0] rom_do;

    always @(*) begin
        cpu_di = 8'hFF;
        if (cs_riot_ram || cs_riot_io) cpu_di = riot_do;
        else if (cs_ay)                cpu_di = ay_do;
        else if (cs_rom)               cpu_di = snd_rom_do;
    end

    T65 audio_cpu (
        .Mode(2'b00),
        .BCD_en(1'b1),
        .Res_n(~reset),
        .Enable(cpu_en),
        .Clk(clk),
        .Rdy(1'b1),
        .Abort_n(1'b1),
        .IRQ_n(riot_irq_n),
        .NMI_n(1'b1),
        .SO_n(1'b1),
        .R_W_n(cpu_rw_n),
        .A(cpu_addr_full),
        .DI(cpu_di),
        .DO(cpu_do)
    );

    mos6532_riot riot_inst (
        .clk(clk),
        .clk_en(cpu_en),
        .rst(reset),
        .cs_ram(cs_riot_ram),
        .cs_io(cs_riot_io),
        .rw(cpu_rw_n),
        .addr(cpu_addr[6:0]),
        .din(cpu_do),
        .dout(riot_do),
        .irq_n(riot_irq_n),
        .pa_in({audio_trig, audio_cmd}),
        .pa_out(),
        .pb_in(8'hFF),
        .pb_out(audio_status)
    );

    // Standard AY-3-8910 / YM2149 Bus-Dekodierung:
    // 0xA000 Write (addr[1:0]=00): BDIR=1, BC2=1, BC1=1 -> Latch Address
    // 0xA001 Read  (addr[1:0]=01): BDIR=0, BC2=1, BC1=1 -> Read Data
    // 0xA002 Write (addr[1:0]=10): BDIR=1, BC2=1, BC1=0 -> Write Data
    wire ay_bdir = cs_ay && !cpu_rw_n && !cpu_addr[0];
    wire ay_bc2  = 1'b1;
    wire ay_bc1  = cs_ay && !cpu_addr[1];

    wire [7:0] ay_audio_mono;
    wire [9:0] ay_audio_l;

    YM2149 #(
        .MIXER_VOLTABLE(1'b0),
        .IO_OUT_READ_IN(1'b1)
    ) ay_inst (
        .I_DA(cpu_do),
        .O_DA(ay_do),
        .O_DA_OE_L(),
        .I_A9_L(1'b0),
        .I_A8(1'b1),
        .I_BDIR(ay_bdir),
        .I_BC2(ay_bc2),
        .I_BC1(ay_bc1),
        .I_SEL_L(1'b1),
        .I_STEREO(1'b0),
        .O_AUDIO(ay_audio_mono),
        .O_CHAN(),
        .O_AUDIO_L(ay_audio_l),
        .O_AUDIO_R(),
        .I_IOA(dsw_a),
        .O_IOA(),
        .O_IOA_OE_L(),
        .I_IOB(dsw_b),
        .O_IOB(),
        .O_IOB_OE_L(),
        .ENA(ay_en),
        .RESET_L(~reset),
        .CLK(clk)
    );

    assign audio_out = (ay_audio_l != 10'd0) ? ay_audio_l : {ay_audio_mono, 2'b00};
    assign snd_rom_addr = cpu_addr[11:0];

endmodule

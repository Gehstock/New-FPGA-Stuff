module Ssrj_Top (
    input  logic               clk,
    input  logic               rst_n,

    input  logic [7:0]         in0_din,
    input  logic [7:0]         wheel_pos,
    input  logic [7:0]         in2_din,
    input  logic [7:0]         dsw3_din,

    input  logic               cpu_wait_n,
    output logic [14:0]        main_rom_addr,
    output logic               main_rom_cs,
    input  logic [7:0]         main_rom_do,

    output logic               bg_req,
    output logic [12:0]        bg_addr,
    input  logic [31:0]        bg_q,
    input  logic               bg_rdy,

    output logic               sp_req,
    output logic [12:0]        sp_addr,
    input  logic [31:0]        sp_q,
    input  logic               sp_rdy,

    output logic [3:0]         Video_R,
    output logic [3:0]         Video_G,
    output logic [3:0]         Video_B,
    output logic               Video_HS,
    output logic               Video_VS,
    output logic               Video_HB,
    output logic               Video_VB,

    output logic signed [9:0] audio
);

    logic [3:0] div_4mhz = 4'd0;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            div_4mhz <= 4'd0;
        else
            div_4mhz <= (div_4mhz == 4'd11) ? 4'd0 : div_4mhz + 4'd1;
    end

    wire ce_4mhz = (div_4mhz == 4'd0);

    logic [15:0] cpu_addr;
    logic [7:0]  cpu_di, cpu_dout;
    logic        cpu_mreq_n, cpu_iorq_n, cpu_rd_n, cpu_wr_n, cpu_rfsh_n, cpu_m1_n;

    assign main_rom_addr = cpu_addr[14:0];

    wire cpu_mreq   = !cpu_mreq_n && cpu_rfsh_n;
    wire cpu_rd     = cpu_mreq && !cpu_rd_n;
    wire cpu_wr     = cpu_mreq && !cpu_wr_n;
    wire cpu_intack = !cpu_m1_n && !cpu_iorq_n;

    logic cpu_rd_d;
    always_ff @(posedge clk) cpu_rd_d <= cpu_rd;
    wire cpu_rd_stb = cpu_rd && !cpu_rd_d;

    wire sel_rom      = !cpu_addr[15];
    wire sel_vram     = (cpu_addr[15:13] == 3'b110);
    wire sel_work_ram = (cpu_addr[15:11] == 5'b11100);
    wire sel_scrl_ram = (cpu_addr[15:11] == 5'b11101);
    wire sel_in0      = (cpu_addr == 16'hF000);
    wire sel_wheel    = (cpu_addr == 16'hF001);
    wire sel_in2      = (cpu_addr == 16'hF002);
    wire sel_ay       = (cpu_addr[15:1] == 15'h7A00);

    assign main_rom_cs = cpu_mreq && sel_rom;

    logic [7:0] work_ram_q;
    spram #(.address_width(11), .data_width(8)) work_ram (
        .clk    (clk),
        .enable (sel_work_ram),
        .addr   (cpu_addr[10:0]),
        .din    (cpu_dout),
        .dout   (work_ram_q),
        .we     (cpu_wr && sel_work_ram)
    );

    logic signed [8:0] wheel_prev  = 9'sd0;
    logic [7:0]        wheel_delta = 8'd0;
    wire  signed [8:0] wheel_cur   = $signed({1'b0, wheel_pos}) - 9'sd128;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wheel_prev  <= 9'sd0;
            wheel_delta <= 8'd0;
        end else if (cpu_rd_stb && sel_wheel) begin
            wheel_delta <= wheel_cur[7:0] - wheel_prev[7:0];
            wheel_prev  <= wheel_cur;
        end
    end

    wire [7:0] wheel_dout = (cpu_rd_stb && sel_wheel) ? (wheel_cur[7:0] - wheel_prev[7:0]) : wheel_delta;

    wire [7:0] vram_dout, scrl_dout, ay_dout;

    always_comb begin
        cpu_di = 8'h00;
        if (cpu_intack)        cpu_di = 8'hFF;
        else if (sel_rom)      cpu_di = main_rom_do;
        else if (sel_vram)     cpu_di = vram_dout;
        else if (sel_work_ram) cpu_di = work_ram_q;
        else if (sel_scrl_ram) cpu_di = scrl_dout;
        else if (sel_in0)      cpu_di = in0_din;
        else if (sel_wheel)    cpu_di = wheel_dout;
        else if (sel_in2)      cpu_di = in2_din;
        else if (sel_ay)       cpu_di = ay_dout;
    end

    wire  vblank_irq;
    logic cpu_irq = 1'b0;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)          cpu_irq <= 1'b0;
        else if (vblank_irq) cpu_irq <= 1'b1;
        else if (cpu_intack) cpu_irq <= 1'b0;
    end

    T80se main_cpu (
        .RESET_n (rst_n),
        .CLK_n   (clk),
        .CLKEN   (ce_4mhz),
        .WAIT_n  (cpu_wait_n),
        .INT_n   (!cpu_irq),
        .NMI_n   (1'b1),
        .BUSRQ_n (1'b1),
        .MREQ_n  (cpu_mreq_n),
        .IORQ_n  (cpu_iorq_n),
        .RD_n    (cpu_rd_n),
        .WR_n    (cpu_wr_n),
        .RFSH_n  (cpu_rfsh_n),
        .M1_n    (cpu_m1_n),
        .A       (cpu_addr),
        .DI      (cpu_di),
        .DO      (cpu_dout)
    );

    Ssrj_Video video_inst (
        .clk           (clk),
        .rst_n         (rst_n),
        .cpu_vram_we   (cpu_wr && sel_vram),
        .cpu_vram_addr (cpu_addr[12:0]),
        .cpu_vram_din  (cpu_dout),
        .cpu_vram_dout (vram_dout),
        .cpu_scrl_we   (cpu_wr && sel_scrl_ram),
        .cpu_scrl_addr (cpu_addr[10:0]),
        .cpu_scrl_din  (cpu_dout),
        .cpu_scrl_dout (scrl_dout),
        .vblank_irq    (vblank_irq),
        .bg_req        (bg_req),
        .bg_addr       (bg_addr),
        .bg_q          (bg_q),
        .bg_rdy        (bg_rdy),
        .sp_req        (sp_req),
        .sp_addr       (sp_addr),
        .sp_q          (sp_q),
        .sp_rdy        (sp_rdy),
        .Video_R       (Video_R),
        .Video_G       (Video_G),
        .Video_B       (Video_B),
        .Video_HS      (Video_HS),
        .Video_VS      (Video_VS),
        .Video_HB      (Video_HB),
        .Video_VB      (Video_VB)
    );

    Ssrj_Audio audio_inst (
        .clk     (clk),
        .rst_n   (rst_n),
        .cs      (cpu_mreq && sel_ay),
        .wr      (cpu_wr),
        .rd      (cpu_rd),
        .addr_a0 (cpu_addr[0]),
        .din     (cpu_dout),
        .dout    (ay_dout),
        .dsw3_in (dsw3_din),
        .audio   (audio)
    );

endmodule

module DottoriKun_Top (
    input  logic        clk,          // 24 MHz
    input  logic        reset,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic [7:0]  inputs,       // Active High: {Coin, Start, Btn2, Btn1, Right, Left, Down, Up}
    output logic        ce_pix,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB,
    output logic [5:0]  Video_R,
    output logic [5:0]  Video_G,
    output logic [5:0]  Video_B
);

    // 4 MHz CPU-Clock-Enable (24 MHz / 6)
    logic [2:0] cpu_div;
    logic       cen_p, cen_n;

    always_ff @(posedge clk) begin
        if (reset)
            cpu_div <= 3'd0;
        else if (cpu_div == 3'd5)
            cpu_div <= 3'd0;
        else
            cpu_div <= cpu_div + 3'd1;
    end

    assign cen_p = (cpu_div == 3'd0);
    assign cen_n = (cpu_div == 3'd3);

    logic [15:0] cpu_addr;
    logic [7:0]  cpu_din;
    logic [7:0]  cpu_dout;
    logic        m1_n, mreq_n, iorq_n, rd_n, wr_n;
    logic        int_n, int_ack;

    assign int_ack = !iorq_n && !m1_n;

    T80pa cpu (
        .RESET_n (!reset),
        .CLK     (clk),
        .CEN_p   (cen_p),
        .CEN_n   (cen_n),
        .WAIT_n  (1'b1),
        .INT_n   (int_n),
        .NMI_n   (1'b1),
        .BUSRQ_n (1'b1),
        .M1_n    (m1_n),
        .MREQ_n  (mreq_n),
        .IORQ_n  (iorq_n),
        .RD_n    (rd_n),
        .WR_n    (wr_n),
        .RFSH_n  (),
        .HALT_n  (),
        .BUSAK_n (),
        .A       (cpu_addr),
        .DI      (cpu_din),
        .DO      (cpu_dout)
    );

    // Memory Map: 0x0000-0x3FFF ROM (16 KB), 0x8000-0xFFFF RAM (2 KB gespiegelt)
    logic cs_rom, cs_ram;
    assign cs_rom = !mreq_n && (cpu_addr[15:14] == 2'b00);
    assign cs_ram = !mreq_n && cpu_addr[15];

    // 16 KB Program ROM
    logic [7:0] rom_dout;
    dpram #(14, 8) rom_inst (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr < 25'h04000)),
        .addr_a   (ioctl_addr[13:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (cpu_addr[13:0]),
        .din_b    (8'h00),
        .dout_b   (rom_dout)
    );

    // 2 KB Dual-Port RAM (Work RAM + 128x96 Framebuffer)
    logic [7:0]  ram_cpu_dout;
    logic [10:0] vram_vid_addr;
    logic [7:0]  vram_vid_dout;

    dpram #(11, 8) ram_inst (
        .clk_a    (clk),
        .enable_a (cs_ram),
        .we_a     (cs_ram && !wr_n),
        .addr_a   (cpu_addr[10:0]),
        .din_a    (cpu_dout),
        .dout_a   (ram_cpu_dout),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (vram_vid_addr),
        .din_b    (8'h00),
        .dout_b   (vram_vid_dout)
    );

    // I/O Port 0x00 Write: Vordergrund-/Hintergrundfarbe
    logic [7:0] color_reg;
    always_ff @(posedge clk) begin
        if (reset)
            color_reg <= 8'h07; // Weiß auf Schwarz beim Start
        else if (cen_p && !iorq_n && !wr_n && (cpu_addr[7:0] == 8'h00))
            color_reg <= cpu_dout;
    end

    // CPU Data-In Multiplexer
    always_comb begin
        if (!iorq_n && !rd_n && (cpu_addr[7:0] == 8'h00))
            cpu_din = ~inputs; // Active Low
        else if (cs_rom)
            cpu_din = rom_dout;
        else if (cs_ram)
            cpu_din = ram_cpu_dout;
        else
            cpu_din = 8'hFF;
    end

    DottoriKun_Video video_inst (
        .clk       (clk),
        .reset     (reset),
        .ce_pix    (ce_pix),
        .vram_addr (vram_vid_addr),
        .vram_dout (vram_vid_dout),
        .color_reg (color_reg),
        .int_n     (int_n),
        .int_ack   (int_ack),
        .Video_HS  (Video_HS),
        .Video_VS  (Video_VS),
        .Video_HB  (Video_HB),
        .Video_VB  (Video_VB),
        .Video_R   (Video_R),
        .Video_G   (Video_G),
        .Video_B   (Video_B)
    );

endmodule

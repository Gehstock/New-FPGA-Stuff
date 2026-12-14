module MiniVadr_Top (
    input  logic        clk,
    input  logic        reset,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        in_left,
    input  logic        in_right,
    input  logic        in_fire,
    input  logic        in_coin,
    output logic        ce_pix,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB,
    output logic [2:0]  Video_R,
    output logic [2:0]  Video_G,
    output logic [2:0]  Video_B
);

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

    // Z80 Bus-Signale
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

    logic cs_rom, cs_vram, cs_in;
    assign cs_rom  = !mreq_n && (cpu_addr[15:13] == 3'b000);
    assign cs_vram = !mreq_n && (cpu_addr[15:13] == 3'b101);
    assign cs_in   = !mreq_n && (cpu_addr == 16'hE008);
    logic [7:0] rom_dout;
    dpram #(13, 8) rom_inst (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr < 25'h02000)),
        .addr_a   (ioctl_addr[12:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (cpu_addr[12:0]),
        .din_b    (8'h00),
        .dout_b   (rom_dout)
    );

    logic [7:0]  vram_cpu_dout;
    logic [12:0] vram_vid_addr;
    logic [7:0]  vram_vid_dout;

    dpram #(13, 8) vram_inst (
        .clk_a    (clk),
        .enable_a (cs_vram),
        .we_a     (cs_vram && !wr_n),
        .addr_a   (cpu_addr[12:0]),
        .din_a    (cpu_dout),
        .dout_a   (vram_cpu_dout),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (vram_vid_addr),
        .din_b    (8'h00),
        .dout_b   (vram_vid_dout)
    );

    logic [7:0] inputs_dout;
    assign inputs_dout = {4'b1111, ~in_coin, ~in_fire, ~in_right, ~in_left};

    always_comb begin
        if (cs_rom)
            cpu_din = rom_dout;
        else if (cs_vram)
            cpu_din = vram_cpu_dout;
        else if (cs_in)
            cpu_din = inputs_dout;
        else
            cpu_din = 8'hFF;
    end

    logic video_pix;
    MiniVadr_Video video_inst (
        .clk         (clk),
        .reset       (reset),
        .ce_pix      (ce_pix),
        .vram_addr   (vram_vid_addr),
        .vram_dout   (vram_vid_dout),
        .int_n       (int_n),
        .int_ack     (int_ack),
        .Video_HS    (Video_HS),
        .Video_VS    (Video_VS),
        .Video_HB    (Video_HB),
        .Video_VB    (Video_VB),
        .Video_Pixel (video_pix)
    );

    // Schwarz / Weiß Ausgabe (optional später Grün/Rot-Overlay per OSD möglich)
    assign Video_R = video_pix ? 3'h07 : 3'h00;
    assign Video_G = video_pix ? 3'h07 : 3'h00;
    assign Video_B = video_pix ? 3'h07 : 3'h00;

endmodule

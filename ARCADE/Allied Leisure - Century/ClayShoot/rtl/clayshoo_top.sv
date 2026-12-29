module clayshoo_top (
    input  wire        clk_sys,
    input  wire        hw_reset,
    output wire [14:0] cpu_rom_addr,
    input  wire [7:0]  cpu_rom_do,
    input  wire [7:0]  in0,
    input  wire [7:0]  in1,
    input  wire [7:0]  in2,
    input  wire [7:0]  in3,
    input  wire [3:0]  an0,
    input  wire [3:0]  an1,
    output wire [3:0]  r,
    output wire [3:0]  g,
    output wire [3:0]  b,
    output wire        hsync,
    output wire        vsync,
    output wire        hblank,
    output wire        vblank,
    output wire [9:0]  audio
);

    reg [2:0] pix_div;
    reg       pix_en;
    always @(posedge clk_sys or posedge hw_reset) begin
        if (hw_reset) begin
            pix_div <= 3'd0;
            pix_en  <= 1'b0;
        end else if (pix_div == 3'd7) begin
            pix_div <= 3'd0;
            pix_en  <= 1'b1;
        end else begin
            pix_div <= pix_div + 3'd1;
            pix_en  <= 1'b0;
        end
    end

    reg [3:0] cpu_div;
    reg       cpu_en;
    always @(posedge clk_sys or posedge hw_reset) begin
        if (hw_reset) begin
            cpu_div <= 4'd0;
            cpu_en  <= 1'b0;
        end else if (cpu_div == 4'd15) begin
            cpu_div <= 4'd0;
            cpu_en  <= 1'b1;
        end else begin
            cpu_div <= cpu_div + 4'd1;
            cpu_en  <= 1'b0;
        end
    end

    wire [15:0] cpu_addr;
    wire [7:0]  cpu_do;
    reg  [7:0]  cpu_di;
    wire        mreq_n;
    wire        iorq_n;
    wire        rd_n;
    wire        wr_n;
    wire        m1_n;

    wire mem_rd = !mreq_n && !rd_n;
    wire mem_wr = !mreq_n && !wr_n;
    wire io_rd  = !iorq_n && !rd_n && m1_n;
    wire io_wr  = !iorq_n && !wr_n && m1_n;

    wire cs_rom0   = (cpu_addr[15:13] == 3'b000);
    wire cs_ram    = (cpu_addr[15:10] == 6'b001000);
    wire cs_rom1   = (cpu_addr[15:11] == 5'b01000);
    wire cs_vram   = (cpu_addr >= 16'h8000) && (cpu_addr <= 16'h97FF);
    wire cs_analog = (cpu_addr == 16'hC800);

    wire cs_ppi0   = (cpu_addr[7:2] == 6'b001000);
    wire cs_ppi1   = (cpu_addr[7:2] == 6'b001100);
    wire cs_pit    = (cpu_addr[7:2] == 6'b010000);

    assign cpu_rom_addr = cpu_addr[14] ? {4'b0010, cpu_addr[10:0]} : {2'b00, cpu_addr[12:0]};

    wire [7:0] ram_do;
    wire [7:0] vram_cpu_do;
    wire [7:0] ppi0_do;
    wire [7:0] ppi1_do;
    wire [7:0] pit_do;

    reg vblank_d;
    reg irq_n;
    always @(posedge clk_sys or posedge hw_reset) begin
        if (hw_reset) begin
            vblank_d <= 1'b0;
            irq_n    <= 1'b1;
        end else begin
            vblank_d <= vblank;
            if (vblank && !vblank_d) begin
                irq_n <= 1'b0;
            end else if (!iorq_n && !m1_n) begin
                irq_n <= 1'b1;
            end
        end
    end

    T80se #(
        .Mode   (0),
        .T2Write(0),
        .IOWait (1)
    ) main_cpu (
        .RESET_n(~hw_reset),
        .CLK_n  (clk_sys),
        .CLKEN  (cpu_en),
        .WAIT_n (1'b1),
        .INT_n  (irq_n),
        .NMI_n  (1'b1),
        .BUSRQ_n(1'b1),
        .M1_n   (m1_n),
        .MREQ_n (mreq_n),
        .IORQ_n (iorq_n),
        .RD_n   (rd_n),
        .WR_n   (wr_n),
        .RFSH_n (),
        .HALT_n (),
        .BUSAK_n(),
        .A      (cpu_addr),
        .DI     (cpu_di),
        .DO     (cpu_do)
    );

    spram #(10,8) main_ram (
        .clk   (clk_sys),
        .enable(1'b1),
        .addr  (cpu_addr[9:0]),
        .din   (cpu_do),
        .we    (cs_ram && mem_wr && cpu_en),
        .dout  (ram_do)
    );

    reg [1:0]  analog_val;
    reg [10:0] analog_cnt0;
    reg [10:0] analog_cnt1;

    always @(posedge clk_sys or posedge hw_reset) begin
        if (hw_reset) begin
            analog_val  <= 2'b11;
            analog_cnt0 <= 11'd0;
            analog_cnt1 <= 11'd0;
        end else begin
            if (cs_analog && mem_wr && cpu_en) begin
                analog_val  <= 2'b11;
                analog_cnt0 <= an0 * 11'd58;
                analog_cnt1 <= an1 * 11'd58;
            end else if (cpu_en) begin
                if (analog_cnt0 != 11'd0) begin
                    analog_cnt0 <= analog_cnt0 - 11'd1;
                end else begin
                    analog_val[1] <= 1'b0;
                end

                if (analog_cnt1 != 11'd0) begin
                    analog_cnt1 <= analog_cnt1 - 11'd1;
                end else begin
                    analog_val[0] <= 1'b0;
                end
            end
        end
    end

    i8255_ppi ppi0 (
        .clk   (clk_sys),
        .reset (hw_reset),
        .cs    (cs_ppi0 && cpu_en),
        .rd    (io_rd),
        .wr    (io_wr),
        .addr  (cpu_addr[1:0]),
        .din   (cpu_do),
        .dout  (ppi0_do),
        .pa_in (8'hFF),
        .pa_out(),
        .pb_in (8'hFF),
        .pb_out(),
        .pc_in (8'hFF),
        .pc_out()
    );

    wire [7:0] ppi1_pa_out;
    wire [7:0] io_mux = (ppi1_pa_out[0] ? in0 : 8'hFF) &
                        (ppi1_pa_out[1] ? in1 : 8'hFF) &
                        (ppi1_pa_out[2] ? in2 : 8'hFF) &
                        (ppi1_pa_out[3] ? in3 : 8'hFF);

    i8255_ppi ppi1 (
        .clk   (clk_sys),
        .reset (hw_reset),
        .cs    (cs_ppi1 && cpu_en),
        .rd    (io_rd),
        .wr    (io_wr),
        .addr  (cpu_addr[1:0]),
        .din   (cpu_do),
        .dout  (ppi1_do),
        .pa_in (8'hFF),
        .pa_out(ppi1_pa_out),
        .pb_in (io_mux),
        .pb_out(),
        .pc_in (8'hFF),
        .pc_out()
    );

    always @(*) begin
        cpu_di = 8'hFF;
        if (!mreq_n) begin
            if (cs_rom0 || cs_rom1) cpu_di = cpu_rom_do;
            else if (cs_ram)        cpu_di = ram_do;
            else if (cs_vram)       cpu_di = vram_cpu_do;
            else if (cs_analog)     cpu_di = {6'b111111, analog_val};
        end else if (!iorq_n) begin
            if (cs_ppi0)            cpu_di = ppi0_do;
            else if (cs_ppi1)       cpu_di = ppi1_do;
            else if (cs_pit)        cpu_di = pit_do;
        end
    end

    clayshoo_video video_inst (
        .clk       (clk_sys),
        .pix_en    (pix_en),
        .reset     (hw_reset),
        .vram_addr (cpu_addr[12:0]),
        .vram_din  (cpu_do),
        .vram_we   (cs_vram && mem_wr && cpu_en),
        .vram_dout (vram_cpu_do),
        .r         (r),
        .g         (g),
        .b         (b),
        .hsync     (hsync),
        .vsync     (vsync),
        .hblank    (hblank),
        .vblank    (vblank)
    );

    clayshoo_audio audio_inst (
        .clk       (clk_sys),
        .pit_clk_en(cpu_en),
        .reset     (hw_reset),
        .cs        (cs_pit && cpu_en),
        .rd        (io_rd),
        .wr        (io_wr),
        .addr      (cpu_addr[1:0]),
        .din       (cpu_do),
        .dout      (pit_do),
        .audio_out (audio)
    );

endmodule

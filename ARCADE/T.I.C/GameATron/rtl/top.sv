module top (
    input  logic        clk,
    input  logic        clk_fpga,
    input  logic        reset,

    input  logic        ioctl_download,
    input  logic [7:0]  ioctl_index,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  in0,
    input  logic [7:0]  in1,

    input  logic        nvram_wr,
    input  logic [10:0] nvram_addr,
    input  logic [7:0]  nvram_din,
    output logic [7:0]  nvram_dout,

    output logic [6:0]  lamps0,
    output logic [1:0]  lamps1,

    output logic [2:0]  video_r,
    output logic [2:0]  video_g,
    output logic [2:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb,

    output logic [15:0] audio_out
);

    logic       pix_div;
    logic [2:0] psg_div;
    logic [4:0] cpu_div;

    logic pix_en;
    logic psg_en;
    logic cpu_ce;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            pix_div <= 1'b0;
            psg_div <= 3'd0;
            cpu_div <= 5'd0;
            pix_en  <= 1'b0;
            psg_en  <= 1'b0;
            cpu_ce  <= 1'b0;
        end else begin
            pix_div <= ~pix_div;
            pix_en  <= pix_div;

            psg_div <= psg_div + 3'd1;
            psg_en  <= (psg_div == 3'd7);

            if (cpu_div == 5'd23) begin
                cpu_div <= 5'd0;
                cpu_ce  <= 1'b1;
            end else begin
                cpu_div <= cpu_div + 5'd1;
                cpu_ce  <= 1'b0;
            end
        end
    end

    wire rom_we   = ioctl_download && ioctl_wr && (ioctl_index == 8'd0) && (ioctl_addr < 25'h4000);
    wire gfx_b_we = ioctl_download && ioctl_wr && (ioctl_index == 8'd0) && (ioctl_addr >= 25'h4000) && (ioctl_addr < 25'h5000);
    wire gfx_g_we = ioctl_download && ioctl_wr && (ioctl_index == 8'd0) && (ioctl_addr >= 25'h5000) && (ioctl_addr < 25'h6000);
    wire gfx_r_we = ioctl_download && ioctl_wr && (ioctl_index == 8'd0) && (ioctl_addr >= 25'h6000) && (ioctl_addr < 25'h7000);

    wire [13:0] rom_addr;
    wire [7:0]  rom_data;

    dpram #(14, 8) u_prg_rom (
        .clk_a    (clk_fpga),
        .enable_a (1'b1),
        .we_a     (rom_we),
        .addr_a   (ioctl_addr[13:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (rom_addr),
        .din_b    (8'd0),
        .dout_b   (rom_data)
    );

    wire [11:0] gfx_addr;
    wire [7:0]  gfx_b_data;
    wire [7:0]  gfx_g_data;
    wire [7:0]  gfx_r_data;

    dpram #(12, 8) u_gfx_b_rom (
        .clk_a    (clk_fpga),
        .enable_a (1'b1),
        .we_a     (gfx_b_we),
        .addr_a   (ioctl_addr[11:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (gfx_addr),
        .din_b    (8'd0),
        .dout_b   (gfx_b_data)
    );

    dpram #(12, 8) u_gfx_g_rom (
        .clk_a    (clk_fpga),
        .enable_a (1'b1),
        .we_a     (gfx_g_we),
        .addr_a   (ioctl_addr[11:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (gfx_addr),
        .din_b    (8'd0),
        .dout_b   (gfx_g_data)
    );

    dpram #(12, 8) u_gfx_r_rom (
        .clk_a    (clk_fpga),
        .enable_a (1'b1),
        .we_a     (gfx_r_we),
        .addr_a   (ioctl_addr[11:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (gfx_addr),
        .din_b    (8'd0),
        .dout_b   (gfx_r_data)
    );

    logic [7:0] vram [0:1023];
    wire  [9:0] vram_vid_addr;
    logic [7:0] vram_vid_data;

    always_ff @(posedge clk) begin
        vram_vid_data <= vram[vram_vid_addr];
    end

    video u_video (
        .clk        (clk),
        .reset      (reset),
        .pix_en     (pix_en),
        .vram_addr  (vram_vid_addr),
        .vram_data  (vram_vid_data),
        .gfx_addr   (gfx_addr),
        .gfx_b_data (gfx_b_data),
        .gfx_g_data (gfx_g_data),
        .gfx_r_data (gfx_r_data),
        .video_r    (video_r),
        .video_g    (video_g),
        .video_b    (video_b),
        .video_hs   (video_hs),
        .video_vs   (video_vs),
        .video_hb   (video_hb),
        .video_vb   (video_vb)
    );

    logic [15:0] cpu_a;
    logic [7:0]  cpu_di, cpu_do;
    logic        m1_n, mreq_n, iorq_n, rd_n, wr_n, rfsh_n;
    logic        nmi_n;
    logic        vb_d;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            vb_d  <= 1'b0;
            nmi_n <= 1'b1;
        end else begin
            if (pix_en) begin
                vb_d <= video_vb;
                if (video_vb && !vb_d)
                    nmi_n <= 1'b0;
            end
            if (cpu_ce && !m1_n && !mreq_n && (cpu_a == 16'h0066))
                nmi_n <= 1'b1;
        end
    end

    T80se #(
        .Mode    (0),
        .T2Write (0),
        .IOWait  (1)
    ) u_cpu (
        .RESET_n (~reset),
        .CLK_n   (clk),
        .CLKEN   (cpu_ce),
        .WAIT_n  (1'b1),
        .INT_n   (1'b1),
        .NMI_n   (nmi_n),
        .BUSRQ_n (1'b1),
        .M1_n    (m1_n),
        .MREQ_n  (mreq_n),
        .IORQ_n  (iorq_n),
        .RD_n    (rd_n),
        .WR_n    (wr_n),
        .RFSH_n  (rfsh_n),
        .HALT_n  (),
        .BUSAK_n (),
        .A       (cpu_a),
        .DI      (cpu_di),
        .DO      (cpu_do)
    );

    wire mem_wr = !mreq_n && !wr_n && rfsh_n;
    wire io_rd  = !iorq_n && !rd_n && m1_n;
    wire io_wr  = !iorq_n && !wr_n && m1_n;

    wire cs_rom   = (cpu_a[15:13] <= 3'd2);
    wire cs_vram  = (cpu_a[15:11] == 5'b01100);
    wire cs_nvram = (cpu_a[15:11] == 5'b10000);
    wire cs_psg   = (cpu_a == 16'hA000);
    wire cs_out0  = (cpu_a == 16'hE000);
    wire cs_ppi   = (cpu_a[7:2] == 6'b000000);

    assign rom_addr = cpu_a[13:0];

    logic [7:0] vram_cpu_q;
    always_ff @(posedge clk) begin
        if (cpu_ce && mem_wr && cs_vram && !cpu_a[10])
            vram[cpu_a[9:0]] <= cpu_do;
        vram_cpu_q <= vram[cpu_a[9:0]];
    end

    logic [7:0] nvram [0:2047] = '{default:8'h00};
    logic [7:0] nvram_cpu_q;

    always_ff @(posedge clk) begin
        if (nvram_wr)
            nvram[nvram_addr] <= nvram_din;
        else if (cpu_ce && mem_wr && cs_nvram)
            nvram[cpu_a[10:0]] <= cpu_do;

        nvram_cpu_q <= nvram[cpu_a[10:0]];
        nvram_dout  <= nvram[nvram_addr];
    end

    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            lamps0 <= 7'd0;
        else if (cpu_ce && mem_wr && cs_out0)
            lamps0 <= cpu_do[6:0];
    end

    wire [7:0] ppi_dout;
    wire [7:0] ppi_pc_out;

    i8255_ppi u_ppi (
        .clk    (clk),
        .reset  (reset),
        .cs     (cs_ppi && cpu_ce),
        .rd     (io_rd),
        .wr     (io_wr),
        .addr   (cpu_a[1:0]),
        .din    (cpu_do),
        .dout   (ppi_dout),
        .pa_in  (in0),
        .pa_out (),
        .pb_in  (in1),
        .pb_out (),
        .pc_in  (8'hFF),
        .pc_out (ppi_pc_out)
    );

    assign lamps1 = ppi_pc_out[1:0];

    always_comb begin
        if (io_rd && cs_ppi)
            cpu_di = ppi_dout;
        else if (cs_rom)
            cpu_di = rom_data;
        else if (cs_vram)
            cpu_di = vram_cpu_q;
        else if (cs_nvram)
            cpu_di = nvram_cpu_q;
        else
            cpu_di = 8'hFF;
    end

    wire signed [10:0] psg_sound;

    sn76489 u_audio (
        .rst    (reset),
        .clk    (clk),
        .clk_en (psg_en),
        .wr_n   (!(cpu_ce && mem_wr && cs_psg)),
        .din    (cpu_do),
        .sound  (psg_sound),
        .ready  ()
    );

    assign audio_out = {~psg_sound[10], psg_sound[9:0], 5'b00000};

endmodule

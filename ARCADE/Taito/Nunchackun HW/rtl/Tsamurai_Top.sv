module Tsamurai_Top (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    output logic [15:0] main_rom_addr,
    input  logic [7:0]  main_rom_q,
    output logic [15:0] aud1_rom_addr,
    input  logic [7:0]  aud1_rom_q,
    output logic [15:0] aud2_rom_addr,
    input  logic [7:0]  aud2_rom_q,
    output logic [14:0] aud3_rom_addr,
    input  logic [7:0]  aud3_rom_q,
    output logic [13:0] bg_gfx_addr,
    input  logic [23:0] bg_gfx_q,
    output logic [12:0] fg_gfx_addr,
    input  logic [23:0] fg_gfx_q,
    output logic [13:0] sp_gfx_addr,
    input  logic [23:0] sp_gfx_q,
    input  logic [7:0]  in_p1,
    input  logic [7:0]  in_p2,
    input  logic [7:0]  in_sys,
    input  logic [7:0]  in_dsw1,
    input  logic [7:0]  in_dsw2,
    input  logic        flip_dip,
    output logic [5:0]  Video_R,
    output logic [5:0]  Video_G,
    output logic [5:0]  Video_B,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB,
    output logic [15:0] audio_out
);

    logic is_m660;
    logic is_the26thz;
    logic is_vsgongf;
    logic is_ringfgt;
    assign is_m660     = (core_mod == 4'd1) || (core_mod == 4'd2);
    assign is_the26thz = (core_mod == 4'd2);
    assign is_vsgongf  = (core_mod == 4'd3) || (core_mod == 4'd5);
    assign is_ringfgt  = (core_mod == 4'd5);

    logic [2:0] clk_div;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) clk_div <= 3'd0;
        else        clk_div <= clk_div + 3'd1;
    end

    logic ce_6m;
    logic ce_3m;
    assign ce_6m = (clk_div[1:0] == 2'b11);
    assign ce_3m = (clk_div == 3'b111);

    logic [15:0] cpu_addr;
    assign main_rom_addr = cpu_addr;

    logic [7:0]  work_ram_q;
    logic        work_ram_we;
    logic [7:0]  cpu_dout;

    spram #(12,8) work_ram_inst (
        .clk(clk),
        .enable(1'b1),
        .addr(is_vsgongf ? {1'b0, cpu_addr[10:0]} : cpu_addr[11:0]),
        .din(cpu_dout),
        .dout(work_ram_q),
        .we(work_ram_we)
    );

    logic [9:0]  vid_fg_vram_addr;
    logic [7:0]  vid_fg_vram_q;
    logic [7:0]  cpu_fg_vram_q;
    logic        fg_vram_we;

    dpram #(10,8) fg_vram_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(fg_vram_we),
        .addr_a(cpu_addr[9:0]),
        .din_a(cpu_dout),
        .dout_a(cpu_fg_vram_q),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(vid_fg_vram_addr),
        .din_b(8'h00),
        .dout_b(vid_fg_vram_q)
    );

    logic [5:0]  vid_fg_cram_addr;
    logic [7:0]  vid_fg_cram_q;
    logic [7:0]  cpu_fg_cram_q;
    logic        fg_cram_we;

    dpram #(10,8) fg_cram_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(fg_cram_we),
        .addr_a(cpu_addr[9:0]),
        .din_a(cpu_dout),
        .dout_a(cpu_fg_cram_q),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b({4'd0, vid_fg_cram_addr}),
        .din_b(8'h00),
        .dout_b(vid_fg_cram_q)
    );

    logic [10:0] vid_bg_vram_addr;
    logic [7:0]  vid_bg_vram_q;
    logic [7:0]  cpu_bg_vram_q;
    logic        bg_vram_we;

    dpram #(11,8) bg_vram_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(bg_vram_we),
        .addr_a(cpu_addr[10:0]),
        .din_a(cpu_dout),
        .dout_a(cpu_bg_vram_q),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(vid_bg_vram_addr),
        .din_b(8'h00),
        .dout_b(vid_bg_vram_q)
    );

    logic [6:0]  vid_spr_ram_addr;
    logic [7:0]  vid_spr_ram_q;
    logic [7:0]  cpu_spr_ram_q;
    logic        spr_ram_we;

    dpram #(10,8) spr_ram_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(spr_ram_we),
        .addr_a(is_vsgongf ? {3'd0, cpu_addr[6:0]} : cpu_addr[9:0]),
        .din_a(cpu_dout),
        .dout_a(cpu_spr_ram_q),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b({3'd0, vid_spr_ram_addr}),
        .din_b(8'h00),
        .dout_b(vid_spr_ram_q)
    );
    logic        cpu_mreq_n, cpu_iorq_n, cpu_rd_n, cpu_wr_n;
    logic        sel_rom, sel_wram, sel_fg_vram, sel_fg_cram, sel_bg_vram, sel_spr_ram;
    logic        sel_prot, sel_io_rd, sel_io_wr, sel_latch;
    logic [7:0]  prot_dout, io_dout;

    always_comb begin
        sel_rom     = 1'b0;
        sel_wram    = 1'b0;
        sel_fg_vram = 1'b0;
        sel_fg_cram = 1'b0;
        sel_bg_vram = 1'b0;
        sel_spr_ram = 1'b0;
        sel_prot    = 1'b0;
        sel_io_rd   = 1'b0;
        sel_io_wr   = 1'b0;
        sel_latch   = 1'b0;
        prot_dout   = 8'hFF;
        io_dout     = 8'hFF;

        if (!cpu_mreq_n) begin
            if (is_vsgongf) begin
                if (!cpu_addr[15]) begin
                    sel_rom = 1'b1;
                end else if (cpu_addr == 16'hA006) begin
                    sel_prot  = 1'b1;
                    prot_dout = 8'h80;
                end else if (cpu_addr == 16'hA100) begin
                    sel_prot  = 1'b1;
                    prot_dout = is_ringfgt ? 8'h63 : 8'hAA;
                end else if (cpu_addr[15:11] == 5'b1100_0) begin
                    sel_wram = 1'b1;
                end else if (cpu_addr[15:10] == 6'b1110_00) begin
                    sel_fg_vram = 1'b1;
                end else if (cpu_addr[15:10] == 6'b1110_01) begin
                    sel_spr_ram = 1'b1;
                end else if (cpu_addr[15:10] == 6'b1111_10) begin
                    sel_io_rd = 1'b1;
                    unique case (cpu_addr[2:0])
                        3'd0: io_dout = in_p1;
                        3'd1: io_dout = in_p2;
                        3'd2: io_dout = in_sys;
                        3'd4: io_dout = in_dsw1;
                        3'd5: io_dout = in_dsw2;
                        default: io_dout = 8'hFF;
                    endcase
                end else if (cpu_addr[15:3] == 13'b1111_1100_0000_0) begin
                    sel_latch = 1'b1;
                end
            end else begin
                if (cpu_addr < 16'hC000) begin
                    sel_rom = 1'b1;
                end else if (cpu_addr[15:12] == 4'hC) begin
                    sel_wram = 1'b1;
                end else if ((cpu_addr == 16'hD803) || (cpu_addr == 16'hD806) || (cpu_addr == 16'hD900) || (cpu_addr == 16'hD938)) begin
                    sel_prot = 1'b1;
                    unique case (cpu_addr)
                        16'hD803: prot_dout = (is_m660 && !is_the26thz) ? 8'h53 : 8'h6B;
                        16'hD806: prot_dout = 8'h40;
                        16'hD900: prot_dout = 8'h6A;
                        16'hD938: prot_dout = 8'hFB;
                        default:  prot_dout = 8'hFF;
                    endcase
                end else if (cpu_addr[15:10] == 6'b1110_00) begin
                    sel_fg_vram = 1'b1;
                end else if (cpu_addr[15:10] == 6'b1110_01) begin
                    sel_fg_cram = 1'b1;
                end else if (cpu_addr[15:11] == 5'b1110_1) begin
                    sel_bg_vram = 1'b1;
                end else if (cpu_addr[15:10] == 6'b1111_00) begin
                    sel_spr_ram = 1'b1;
                end else if (cpu_addr[15:10] == 6'b1111_10) begin
                    sel_io_rd = 1'b1;
                    unique case (cpu_addr[2:0])
                        3'd0: io_dout = in_p1;
                        3'd1: io_dout = in_p2;
                        3'd2: io_dout = in_sys;
                        3'd4: io_dout = in_dsw1;
                        3'd5: io_dout = in_dsw2;
                        default: io_dout = 8'hFF;
                    endcase
                end else if (cpu_addr[15:3] == 13'b1111_1100_0000_0) begin
                    sel_latch = 1'b1;
                end
            end
        end
    end

    assign work_ram_we = sel_wram    && (!cpu_wr_n);
    assign fg_vram_we  = sel_fg_vram && (!cpu_wr_n);
    assign fg_cram_we  = sel_fg_cram && (!cpu_wr_n);
    assign bg_vram_we  = sel_bg_vram && (!cpu_wr_n);
    assign spr_ram_we  = sel_spr_ram && (!cpu_wr_n);

    logic [7:0] cpu_din;
    always_comb begin
        if (sel_rom)          cpu_din = main_rom_q;
        else if (sel_wram)    cpu_din = work_ram_q;
        else if (sel_fg_vram) cpu_din = cpu_fg_vram_q;
        else if (sel_fg_cram) cpu_din = cpu_fg_cram_q;
        else if (sel_bg_vram) cpu_din = cpu_bg_vram_q;
        else if (sel_spr_ram) cpu_din = cpu_spr_ram_q;
        else if (sel_prot)    cpu_din = prot_dout;
        else if (sel_io_rd)   cpu_din = io_dout;
        else                  cpu_din = 8'hFF;
    end

    logic [7:0] mainlatch;
    logic [7:0] bg_color_reg;
    logic [7:0] bg_scroll_x_reg;
    logic [7:0] bg_scroll_y_reg;
    logic [7:0] vsgongf_color_reg;

    logic [7:0] cmd1_data, cmd2_data, cmd3_data;
    logic       cmd1_wr, cmd2_wr, cmd3_wr;

    logic       vblank_irq;
    logic       vblank_d;
    logic       nmi_pending;
    logic [4:0] nmi_cnt;

    logic       nmi_enabled;
    logic       flip_screen_latch;
    logic       textbank1;
    logic       textbank2;

    assign flip_screen_latch = is_vsgongf ? 1'b0         : mainlatch[0];
    assign nmi_enabled       = mainlatch[1];
    assign textbank1         = is_vsgongf ? mainlatch[4] : mainlatch[2];
    assign textbank2         = is_m660    ? mainlatch[7] : 1'b0;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mainlatch         <= 8'd0;
            bg_color_reg      <= 8'd0;
            bg_scroll_x_reg   <= 8'd0;
            bg_scroll_y_reg   <= 8'd0;
            vsgongf_color_reg <= 8'd0;
            cmd1_data         <= 8'd0;
            cmd2_data         <= 8'd0;
            cmd3_data         <= 8'd0;
            cmd1_wr           <= 1'b0;
            cmd2_wr           <= 1'b0;
            cmd3_wr           <= 1'b0;
            vblank_d          <= 1'b0;
            nmi_pending       <= 1'b0;
            nmi_cnt           <= 5'd0;
        end else begin
            cmd1_wr  <= 1'b0;
            cmd2_wr  <= 1'b0;
            cmd3_wr  <= 1'b0;
            vblank_d <= vblank_irq;

            if (ce_3m && !cpu_mreq_n && !cpu_wr_n) begin
                if (sel_latch) begin
                    mainlatch[cpu_addr[2:0]] <= cpu_dout[0];
                end

                if (is_vsgongf) begin
                    if (cpu_addr == 16'hE800) begin
                        cmd1_data <= cpu_dout;
                        cmd1_wr   <= 1'b1;
                    end else if (cpu_addr == 16'hF000) begin
                        vsgongf_color_reg <= cpu_dout;
                    end
                end else begin
                    if (cpu_addr == 16'hF801) bg_color_reg    <= cpu_dout;
                    if (cpu_addr == 16'hF802) bg_scroll_y_reg <= cpu_dout;
                    if (cpu_addr == 16'hF803) bg_scroll_x_reg <= cpu_dout;

                    if (is_m660) begin
                        if (cpu_addr == 16'hF401) begin cmd3_data <= cpu_dout; cmd3_wr <= 1'b1; end
                        if (cpu_addr == 16'hF402) begin cmd2_data <= cpu_dout; cmd2_wr <= 1'b1; end
                        if (cpu_addr == 16'hF403) begin cmd1_data <= cpu_dout; cmd1_wr <= 1'b1; end
                    end else begin
                        if (cpu_addr == 16'hF401) begin cmd1_data <= cpu_dout; cmd1_wr <= 1'b1; end
                        if (cpu_addr == 16'hF402) begin cmd2_data <= cpu_dout; cmd2_wr <= 1'b1; end
                    end
                end
            end

            if (vblank_irq && !vblank_d && nmi_enabled) begin
                nmi_pending <= 1'b1;
                nmi_cnt     <= 5'd0;
            end else if (ce_3m && nmi_pending) begin
                if (nmi_cnt == 5'd16) begin
                    nmi_pending <= 1'b0;
                    nmi_cnt     <= 5'd0;
                end else begin
                    nmi_cnt <= nmi_cnt + 5'd1;
                end
            end
        end
    end

    T80s #(
        .Mode(0),
        .T2Write(1),
        .IOWait(1)
    ) z80_main (
        .RESET_n(rst_n),
        .CLK(clk),
        .CEN(ce_3m),
        .WAIT_n(1'b1),
        .INT_n(1'b1),
        .NMI_n(~nmi_pending),
        .BUSRQ_n(1'b1),
        .M1_n(),
        .MREQ_n(cpu_mreq_n),
        .IORQ_n(cpu_iorq_n),
        .RD_n(cpu_rd_n),
        .WR_n(cpu_wr_n),
        .RFSH_n(),
        .HALT_n(),
        .BUSAK_n(),
        .A(cpu_addr),
        .DI(cpu_din),
        .DO(cpu_dout)
    );

    logic main_ay_wr;
     assign main_ay_wr = (!cpu_iorq_n) && (!cpu_wr_n) && (cpu_addr[7:1] == 7'd0);


    Tsamurai_Audio audio_inst (
        .clk(clk),
        .rst_n(rst_n),
        .core_mod(core_mod),
        .ce_3m(ce_3m),
        .vblank_irq(vblank_irq),
        .aud1_rom_addr(aud1_rom_addr),
        .aud1_rom_q(aud1_rom_q),
        .aud2_rom_addr(aud2_rom_addr),
        .aud2_rom_q(aud2_rom_q),
        .aud3_rom_addr(aud3_rom_addr),
        .aud3_rom_q(aud3_rom_q),
        .cmd1_data(cmd1_data),
        .cmd1_wr(cmd1_wr),
        .cmd2_data(cmd2_data),
        .cmd2_wr(cmd2_wr),
        .cmd3_data(cmd3_data),
        .cmd3_wr(cmd3_wr),
        .main_ay_wr(main_ay_wr),
        .main_ay_addr(cpu_addr[0]),
        .main_ay_dout(cpu_dout),
        .audio_out(audio_out)
    );

    Tsamurai_Video video_inst (
        .clk(clk),
        .rst_n(rst_n),
        .core_mod(core_mod),
        .ce_6m(ce_6m),
        .ioctl_clk(ioctl_clk),
        .ioctl_wr(ioctl_wr),
        .ioctl_addr(ioctl_addr),
        .ioctl_dout(ioctl_dout),
        .bg_gfx_addr(bg_gfx_addr),
        .bg_gfx_q(bg_gfx_q),
        .fg_gfx_addr(fg_gfx_addr),
        .fg_gfx_q(fg_gfx_q),
        .sp_gfx_addr(sp_gfx_addr),
        .sp_gfx_q(sp_gfx_q),
        .flip_screen(flip_screen_latch ^ flip_dip),
        .textbank1(textbank1),
        .textbank2(textbank2),
        .bg_scroll_x(bg_scroll_x_reg),
        .bg_scroll_y(bg_scroll_y_reg),
        .bg_color(bg_color_reg),
        .vsgongf_color(vsgongf_color_reg),
        .bg_vram_addr(vid_bg_vram_addr),
.bg_vram_q(vid_bg_vram_q),
.fg_vram_addr(vid_fg_vram_addr),
.fg_vram_q(vid_fg_vram_q),
.fg_cram_addr(vid_fg_cram_addr),
.fg_cram_q(vid_fg_cram_q),
.spr_ram_addr(vid_spr_ram_addr),
.spr_ram_q(vid_spr_ram_q),
.Video_R(Video_R),
.Video_G(Video_G),
.Video_B(Video_B),
.Video_HS(Video_HS),
.Video_VS(Video_VS),
.Video_HB(Video_HB),
.Video_VB(Video_VB),
.vblank_irq(vblank_irq)
);
endmodule
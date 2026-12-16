module Tsamurai_Audio (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    input  logic        ce_3m,
    input  logic        vblank_irq,
    output logic [15:0] aud1_rom_addr,
    input  logic [7:0]  aud1_rom_q,
    output logic [15:0] aud2_rom_addr,
    input  logic [7:0]  aud2_rom_q,
    output logic [14:0] aud3_rom_addr,
    input  logic [7:0]  aud3_rom_q,
    input  logic [7:0]  cmd1_data,
    input  logic        cmd1_wr,
    input  logic [7:0]  cmd2_data,
    input  logic        cmd2_wr,
    input  logic [7:0]  cmd3_data,
    input  logic        cmd3_wr,
    input  logic        main_ay_wr,
    input  logic        main_ay_addr,
    input  logic [7:0]  main_ay_dout,
    output logic [15:0] audio_out
);

    logic is_m660;
    logic is_vsgongf;
    assign is_m660    = (core_mod == 4'd1) || (core_mod == 4'd2);
    assign is_vsgongf = (core_mod == 4'd3) || (core_mod == 4'd5);

    logic [7:0] latch1, latch2, latch3;
    logic       irq1, irq2, irq3;
    logic       nmi1_vsgongf;
    logic       vsgongf_nmi_en;

    logic [10:0] ram1_addr, ram2_addr, ram3_addr;
    logic [7:0]  ram1_q, ram2_q, ram3_q;
    logic        ram1_we, ram2_we, ram3_we;
    logic [7:0]  cpu1_dout, cpu2_dout, cpu3_dout;

    spram #(11,8) audio_ram1_inst (
        .clk(clk),
        .enable(1'b1),
        .addr(ram1_addr),
        .din(cpu1_dout),
        .dout(ram1_q),
        .we(ram1_we)
    );

    spram #(11,8) audio_ram2_inst (
        .clk(clk),
        .enable(1'b1),
        .addr(ram2_addr),
        .din(cpu2_dout),
        .dout(ram2_q),
        .we(ram2_we)
    );

    spram #(11,8) audio_ram3_inst (
        .clk(clk),
        .enable(1'b1),
        .addr(ram3_addr),
        .din(cpu3_dout),
        .dout(ram3_q),
        .we(ram3_we)
    );

    logic [15:0] cpu1_addr, cpu2_addr, cpu3_addr;
    logic        cpu1_mreq_n, cpu1_iorq_n, cpu1_rd_n, cpu1_wr_n, cpu1_m1_n;
    logic        cpu2_mreq_n, cpu2_iorq_n, cpu2_rd_n, cpu2_wr_n, cpu2_m1_n;
    logic        cpu3_mreq_n, cpu3_iorq_n, cpu3_rd_n, cpu3_wr_n, cpu3_m1_n;

    assign aud1_rom_addr = {2'b00, cpu1_addr[13:0]};
    assign aud2_rom_addr = {2'b00, cpu2_addr[13:0]};
    assign aud3_rom_addr = cpu3_addr[14:0];

    assign ram1_addr = is_vsgongf ? {1'b0, cpu1_addr[9:0]} : (is_m660 ? cpu1_addr[10:0] : {3'b000, cpu1_addr[7:0]});
    assign ram2_addr = is_m660    ? cpu2_addr[10:0] : {3'b000, cpu2_addr[7:0]};
    assign ram3_addr = (cpu3_addr[15:2] == 14'h3FFF) ? {9'd0, cpu3_addr[1:0]} : cpu3_addr[10:0];

    logic sel1_rom, sel1_ram, sel1_cmd, sel1_clr, sel1_dac;
    always_comb begin
        sel1_rom = (!cpu1_mreq_n) && (cpu1_addr[15:14] == 2'b00);
        sel1_ram = 1'b0;
        sel1_cmd = 1'b0;
        sel1_clr = 1'b0;
        sel1_dac = 1'b0;
        if (!cpu1_mreq_n) begin
        if (is_vsgongf) begin
                sel1_ram = (cpu1_addr[15:10] == 6'b0110_00);
                sel1_cmd = (cpu1_addr == 16'h8000);
                sel1_clr = (cpu1_addr == 16'h8001);
                sel1_dac = (cpu1_addr == 16'hA000);
            end else if (is_m660) begin
                sel1_ram = (cpu1_addr[15:11] == 5'b1000_0);
                sel1_cmd = (cpu1_addr == 16'hC000);
                sel1_clr = (cpu1_addr == 16'hC001);
                sel1_dac = (cpu1_addr == 16'hC002);
            end else begin
                sel1_ram = (cpu1_addr[15:8] == 8'h7F);
                sel1_cmd = (cpu1_addr == 16'h6000);
                sel1_clr = (cpu1_addr == 16'h6001);
                sel1_dac = (cpu1_addr == 16'h6002);
            end
        end
    end

    assign ram1_we = sel1_ram && (!cpu1_wr_n);

    logic [7:0] cpu1_din;
    always_comb begin
        if (sel1_rom)      cpu1_din = aud1_rom_q;
        else if (sel1_ram) cpu1_din = ram1_q;
        else if (sel1_cmd) cpu1_din = latch1;
        else               cpu1_din = 8'hFF;
    end

    logic sel2_rom, sel2_ram, sel2_cmd, sel2_clr, sel2_dac;
    always_comb begin
        sel2_rom = (!cpu2_mreq_n) && (cpu2_addr[15:14] == 2'b00);
        sel2_ram = 1'b0;
        sel2_cmd = 1'b0;
        sel2_clr = 1'b0;
        sel2_dac = 1'b0;
        if (!cpu2_mreq_n && !is_vsgongf) begin
            if (is_m660) begin
                sel2_ram = (cpu2_addr[15:11] == 5'b1000_0);
                sel2_cmd = (cpu2_addr == 16'hC000);
                sel2_clr = (cpu2_addr == 16'hC001);
                sel2_dac = (cpu2_addr == 16'hC002);
            end else begin
                sel2_ram = (cpu2_addr[15:8] == 8'h7F);
                sel2_cmd = (cpu2_addr == 16'h6000);
                sel2_clr = (cpu2_addr == 16'h6001);
                sel2_dac = (cpu2_addr == 16'h6002);
            end
        end
    end

    assign ram2_we = sel2_ram && (!cpu2_wr_n);

    logic [7:0] cpu2_din;
    always_comb begin
        if (sel2_rom)      cpu2_din = aud2_rom_q;
        else if (sel2_ram) cpu2_din = ram2_q;
        else if (sel2_cmd) cpu2_din = latch2;
        else               cpu2_din = 8'hFF;
    end

    logic sel3_rom, sel3_ram, sel3_cmd, sel3_clr;
    always_comb begin
        sel3_rom = (!cpu3_mreq_n) && (!cpu3_addr[15]);
        sel3_ram = (!cpu3_mreq_n) && ((cpu3_addr[15:11] == 5'b1000_0) || (cpu3_addr[15:2] == 14'h3FFF));
        sel3_cmd = (!cpu3_mreq_n) && (cpu3_addr == 16'hC000);
        sel3_clr = (!cpu3_mreq_n) && (cpu3_addr == 16'hC001);
    end

    assign ram3_we = sel3_ram && (!cpu3_wr_n);

    logic [7:0] cpu3_din;
    always_comb begin
        if (sel3_rom)      cpu3_din = aud3_rom_q;
        else if (sel3_ram) cpu3_din = ram3_q;
        else if (sel3_cmd) cpu3_din = latch3;
        else               cpu3_din = 8'hFF;
    end
    logic [7:0]  dac1_reg, dac2_reg;
    logic [7:0]  vsgongf_nmi_cnt;
    logic        vblank_d;

    logic [14:0] nmi_180hz_cnt;
    logic        tick_180hz;
    logic        nmi3_m660;
    logic [4:0]  nmi3_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            nmi_180hz_cnt <= 15'd0;
            tick_180hz    <= 1'b0;
        end else if (ce_3m) begin
            if (nmi_180hz_cnt == 15'd16665) begin
                nmi_180hz_cnt <= 15'd0;
                tick_180hz    <= 1'b1;
            end else begin
                nmi_180hz_cnt <= nmi_180hz_cnt + 15'd1;
                tick_180hz    <= 1'b0;
            end
        end else begin
            tick_180hz <= 1'b0;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            latch1          <= 8'd0;
            latch2          <= 8'd0;
            latch3          <= 8'd0;
            irq1            <= 1'b0;
            irq2            <= 1'b0;
            irq3            <= 1'b0;
            nmi1_vsgongf    <= 1'b0;
            vsgongf_nmi_en  <= 1'b0;
            vsgongf_nmi_cnt <= 8'd0;
            nmi3_m660       <= 1'b0;
            nmi3_cnt        <= 5'd0;
            vblank_d        <= 1'b0;
            dac1_reg        <= 8'h80;
            dac2_reg        <= 8'h80;
        end else begin
            vblank_d <= vblank_irq;

            if (cmd1_wr) begin
                latch1 <= cmd1_data;
                if (is_vsgongf) begin
                    nmi1_vsgongf    <= 1'b1;
                    vsgongf_nmi_cnt <= 8'd0;
                end else begin
                    irq1 <= 1'b1;
                end
            end
            if (cmd2_wr) begin
                latch2 <= cmd2_data;
                irq2   <= 1'b1;
            end
            if (cmd3_wr) begin
                latch3 <= cmd3_data;
                irq3   <= 1'b1;
            end

            if (ce_3m) begin
                if (!cpu1_iorq_n && !cpu1_m1_n) irq1 <= 1'b0;
                if (!cpu2_iorq_n && !cpu2_m1_n) irq2 <= 1'b0;
                if (!cpu3_iorq_n && !cpu3_m1_n) irq3 <= 1'b0;
                if (sel1_clr && !cpu1_wr_n)     irq1 <= 1'b0;
                if (sel2_clr && !cpu2_wr_n)     irq2 <= 1'b0;
                if (sel3_clr && !cpu3_wr_n)     irq3 <= 1'b0;

                if (sel1_dac && !cpu1_wr_n)     dac1_reg <= cpu1_dout;
                if (sel2_dac && !cpu2_wr_n)     dac2_reg <= cpu2_dout;
            if (is_vsgongf && sel1_cmd && !cpu1_wr_n) begin
                vsgongf_nmi_en <= cpu1_dout[0];
            end


            end
            if (is_vsgongf && tick_180hz && vsgongf_nmi_en) begin
                nmi1_vsgongf    <= 1'b1;
                vsgongf_nmi_cnt <= 8'd0;
            end else if (ce_3m && nmi1_vsgongf) begin
                if (vsgongf_nmi_cnt == 8'd16) begin
                    nmi1_vsgongf    <= 1'b0;
                    vsgongf_nmi_cnt <= 8'd0;
                end else begin
                    vsgongf_nmi_cnt <= vsgongf_nmi_cnt + 8'd1;
                end
            end
            if (vblank_irq && !vblank_d) begin
                nmi3_m660 <= 1'b1;
                nmi3_cnt  <= 5'd0;
            end else if (ce_3m && nmi3_m660) begin
                if (nmi3_cnt == 5'd16) begin
                    nmi3_m660 <= 1'b0;
                    nmi3_cnt  <= 5'd0;
                end else begin
                    nmi3_cnt <= nmi3_cnt + 5'd1;
                end
            end
        end
    end

    T80s #(
        .Mode(0),
        .T2Write(1),
        .IOWait(1)
    ) z80_audio1 (
        .RESET_n(rst_n),
        .CLK(clk),
        .CEN(ce_3m),
        .WAIT_n(1'b1),
        .INT_n(is_vsgongf ? 1'b1 : ~irq1),
        .NMI_n(is_vsgongf ? ~nmi1_vsgongf : 1'b1),
        .BUSRQ_n(1'b1),
        .M1_n(cpu1_m1_n),
        .MREQ_n(cpu1_mreq_n),
        .IORQ_n(cpu1_iorq_n),
        .RD_n(cpu1_rd_n),
        .WR_n(cpu1_wr_n),
        .RFSH_n(),
        .HALT_n(),
        .BUSAK_n(),
        .A(cpu1_addr),
        .DI(cpu1_din),
        .DO(cpu1_dout)
    );

    T80s #(
        .Mode(0),
        .T2Write(1),
        .IOWait(1)
    ) z80_audio2 (
        .RESET_n(rst_n && !is_vsgongf),
        .CLK(clk),
        .CEN(ce_3m),
        .WAIT_n(1'b1),
        .INT_n(~irq2),
        .NMI_n(1'b1),
        .BUSRQ_n(1'b1),
        .M1_n(cpu2_m1_n),
        .MREQ_n(cpu2_mreq_n),
        .IORQ_n(cpu2_iorq_n),
        .RD_n(cpu2_rd_n),
        .WR_n(cpu2_wr_n),
        .RFSH_n(),
        .HALT_n(),
        .BUSAK_n(),
        .A(cpu2_addr),
        .DI(cpu2_din),
        .DO(cpu2_dout)
    );

    T80s #(
        .Mode(0),
        .T2Write(1),
        .IOWait(1)
    ) z80_audio3 (
        .RESET_n(rst_n && is_m660),
        .CLK(clk),
        .CEN(ce_3m),
        .WAIT_n(1'b1),
        .INT_n(~irq3),
        .NMI_n(~nmi3_m660),
        .BUSRQ_n(1'b1),
        .M1_n(cpu3_m1_n),
        .MREQ_n(cpu3_mreq_n),
        .IORQ_n(cpu3_iorq_n),
        .RD_n(cpu3_rd_n),
        .WR_n(cpu3_wr_n),
        .RFSH_n(),
        .HALT_n(),
        .BUSAK_n(),
        .A(cpu3_addr),
        .DI(cpu3_din),
        .DO(cpu3_dout)
    );

    logic       ay_bdir, ay_bc1;
    logic [7:0] ay_din;
    logic [9:0] ay_sound;

always_comb begin
    if (is_m660) begin
        ay_bdir = (!cpu3_iorq_n) && (!cpu3_wr_n) && (cpu3_addr[7:1] == 7'd0);
        ay_bc1  = (!cpu3_iorq_n) && (!cpu3_wr_n) && (cpu3_addr[7:0] == 8'd0);
        ay_din  = cpu3_dout;
    end else if (is_vsgongf) begin
        ay_bdir = (!cpu1_iorq_n) && (!cpu1_wr_n) && (cpu1_addr[7:1] == 7'd0);
        ay_bc1  = (!cpu1_iorq_n) && (!cpu1_wr_n) && (cpu1_addr[7:0] == 8'd0);
        ay_din  = cpu1_dout;
    end else begin
        ay_bdir = main_ay_wr;
        ay_bc1  = main_ay_wr && (!main_ay_addr);
        ay_din  = main_ay_dout;
    end
end


    YM2149 #(
        .MIXER_VOLTABLE(1'b1),
        .IO_OUT_READ_IN(1'b1)
    ) ym2149_inst (
        .I_DA(ay_din),
        .O_DA(),
        .O_DA_OE_L(),
        .I_A9_L(1'b0),
        .I_A8(1'b1),
        .I_BDIR(ay_bdir),
        .I_BC2(1'b1),
        .I_BC1(ay_bc1),
        .I_SEL_L(1'b1),
        .I_STEREO(1'b0),
        .O_AUDIO(),
        .O_CHAN(),
        .O_AUDIO_L(ay_sound),
        .O_AUDIO_R(),
        .I_IOA(8'hFF),
        .O_IOA(),
        .O_IOA_OE_L(),
        .I_IOB(8'hFF),
        .O_IOB(),
        .O_IOB_OE_L(),
        .ENA(ce_3m),
        .RESET_L(rst_n),
        .CLK(clk)
    );

    logic signed [15:0] dac1_s, dac2_s, ay_s;
assign dac1_s = {{3{~dac1_reg[7]}}, dac1_reg[6:0], 6'd0}; // -8192 bis +8128
assign dac2_s = is_vsgongf ? 16'sd0 : {{3{~dac2_reg[7]}}, dac2_reg[6:0], 6'd0}; // -8192 bis +8128
assign ay_s   = {3'b000, ay_sound, 3'd0}; // 0 bis +8184 (halbe Lautstärke)


    assign audio_out = dac1_s + dac2_s + ay_s;

endmodule

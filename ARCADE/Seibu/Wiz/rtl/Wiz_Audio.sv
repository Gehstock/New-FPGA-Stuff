module Wiz_Audio (
    input  logic        clk_sys,
    input  logic        rst_n,
    input  logic [2:0]  core_mod,
    input  logic        ce_cpu,
    input  logic        ce_ay,

    input  logic [7:0]  sound_latch,
    input  logic        snd_wr_pulse,
    input  logic        disc_exp_pulse,
    input  logic        disc_shot_pulse,

    output logic [12:0] srom_addr,
    input  logic [7:0]  srom_q,

    output logic signed [15:0] audio_out
);

    logic [15:0] a_addr;
    logic [7:0]  a_dout;
    logic [7:0]  a_din;
    logic        a_mreq_n;
    logic        a_iorq_n;
    logic        a_rd_n;
    logic        a_wr_n;
    logic        a_rfsh_n;
    logic        a_nmi_n;

    assign srom_addr = a_addr[12:0];

    logic [13:0] nmi_cnt;
    logic        sound_nmi_mask;

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            nmi_cnt <= 14'd0;
            a_nmi_n <= 1'b1;
        end else if (ce_cpu) begin
            if (!sound_nmi_mask) begin
                a_nmi_n <= 1'b1;
                nmi_cnt <= 14'd0;
            end else if (nmi_cnt == 14'd12799) begin
                nmi_cnt <= 14'd0;
                a_nmi_n <= 1'b0;
            end else begin
                nmi_cnt <= nmi_cnt + 14'd1;
                if (nmi_cnt == 14'd15)
                    a_nmi_n <= 1'b1;
            end
        end
    end

    logic [7:0] ram_q;
    wire        mem_cs   = a_rfsh_n && !a_mreq_n;
    wire        srom_cs  = mem_cs && (a_addr[14:13] == 2'b00);
    wire        sram_cs  = mem_cs && (a_addr[14:10] == 5'b01000);
    wire        io_map   = mem_cs;
    wire is_wiz   = (core_mod >= 3'd2);
    wire has_disc = (core_mod == 3'd0);

    dpram #(10, 8) aud_ram_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(sram_cs && !a_wr_n && ce_cpu),
        .addr_a(a_addr[9:0]), .din_a(a_dout), .dout_a(ram_q),
        .clk_b(clk_sys), .enable_b(1'b0), .we_b(1'b0), .addr_b(10'd0), .din_b(8'd0), .dout_b()
    );

    wire latch_rd_cs = io_map && !a_rd_n && (is_wiz ? (a_addr[14:12] == 3'd7) : (a_addr[14:12] == 3'd3));
    wire latch_wr_cs = io_map && !a_wr_n && (is_wiz ? (a_addr[14:12] == 3'd7) : (a_addr[14:12] == 3'd3));

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            sound_nmi_mask <= 1'b0;
        end else if (ce_cpu && latch_wr_cs) begin
            sound_nmi_mask <= a_dout[0];
        end
    end

    always_comb begin
        a_din = 8'hFF;
        if (srom_cs)          a_din = srom_q;
        else if (sram_cs)     a_din = ram_q;
        else if (latch_rd_cs) a_din = sound_latch;
    end

    T80se #(.T2Write(1)) aud_cpu (
        .RESET_n (rst_n),
        .CLK_n   (clk_sys),
        .CLKEN   (ce_cpu),
        .WAIT_n  (1'b1),
        .INT_n   (1'b1),
        .NMI_n   (a_nmi_n),
        .BUSRQ_n (1'b1),
        .M1_n    (),
        .MREQ_n  (a_mreq_n),
        .IORQ_n  (a_iorq_n),
        .RD_n    (a_rd_n),
        .WR_n    (a_wr_n),
        .RFSH_n  (a_rfsh_n),
        .HALT_n  (),
        .BUSAK_n (),
        .A       (a_addr),
        .DI      (a_din),
        .DO      (a_dout)
    );

    wire ay_wr    = io_map && !a_wr_n;
    wire ay1_bdir = ay_wr && (a_addr[14:12] == 3'd5) && !a_addr[1];
    wire ay2_bdir = ay_wr && (a_addr[14:12] == 3'd6) && !a_addr[1];
    wire ay3_bdir = ay_wr && is_wiz && (a_addr[14:12] == 3'd4) && !a_addr[1];
    wire ay_bc1   = !a_addr[0];

    logic [9:0] ay1_out, ay2_out, ay3_out;

    YM2149 #(.MIXER_VOLTABLE(1'b1)) u_ay1 (
        .CLK(clk_sys), .ENA(ce_ay), .RESET_L(rst_n),
        .I_BDIR(ay1_bdir), .I_BC2(1'b1), .I_BC1(ay_bc1),
        .I_DA(a_dout), .O_DA(), .O_DA_OE_L(),
        .I_A9_L(1'b0), .I_A8(1'b1), .I_SEL_L(1'b1), .I_STEREO(1'b0),
        .O_AUDIO(), .O_CHAN(), .O_AUDIO_L(ay1_out), .O_AUDIO_R(),
        .I_IOA(8'hFF), .O_IOA(), .O_IOA_OE_L(),
        .I_IOB(8'hFF), .O_IOB(), .O_IOB_OE_L()
    );

    YM2149 #(.MIXER_VOLTABLE(1'b1)) u_ay2 (
        .CLK(clk_sys), .ENA(ce_ay), .RESET_L(rst_n),
        .I_BDIR(ay2_bdir), .I_BC2(1'b1), .I_BC1(ay_bc1),
        .I_DA(a_dout), .O_DA(), .O_DA_OE_L(),
        .I_A9_L(1'b0), .I_A8(1'b1), .I_SEL_L(1'b1), .I_STEREO(1'b0),
        .O_AUDIO(), .O_CHAN(), .O_AUDIO_L(ay2_out), .O_AUDIO_R(),
        .I_IOA(8'hFF), .O_IOA(), .O_IOA_OE_L(),
        .I_IOB(8'hFF), .O_IOB(), .O_IOB_OE_L()
    );

    YM2149 #(.MIXER_VOLTABLE(1'b1)) u_ay3 (
        .CLK(clk_sys), .ENA(ce_ay), .RESET_L(rst_n),
        .I_BDIR(ay3_bdir), .I_BC2(1'b1), .I_BC1(ay_bc1),
        .I_DA(a_dout), .O_DA(), .O_DA_OE_L(),
        .I_A9_L(1'b0), .I_A8(1'b1), .I_SEL_L(1'b1), .I_STEREO(1'b0),
        .O_AUDIO(), .O_CHAN(), .O_AUDIO_L(ay3_out), .O_AUDIO_R(),
        .I_IOA(8'hFF), .O_IOA(), .O_IOA_OE_L(),
        .I_IOB(8'hFF), .O_IOB(), .O_IOB_OE_L()
    );

    logic [15:0] lfsr;
    logic [11:0] noise_div;
    logic [3:0]  rc_div;
    logic        dsc0;
    logic        dsc1;
    logic [11:0] shot_env0;
    logic [11:0] shot_env1;
    logic [11:0] boom_env0;
    logic [11:0] boom_env1;
    logic [11:0] shot_mod;
    logic [11:0] boom_mod;
    logic [19:0] shot_phase;
    logic [19:0] shot_step;

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            lfsr       <= 16'd0;
            noise_div  <= 12'd0;
            rc_div     <= 4'd0;
            dsc0       <= 1'b1;
            dsc1       <= 1'b1;
            shot_env0  <= 12'd0;
            shot_env1  <= 12'd0;
            boom_env0  <= 12'd0;
            boom_env1  <= 12'd0;
            shot_phase <= 20'd0;
        end else begin
            if (disc_shot_pulse) begin
                if (dsc0) shot_env0 <= 12'd4095;
                else      shot_env1 <= 12'd4095;
                dsc0 <= ~dsc0;
            end

            if (disc_exp_pulse) begin
                if (dsc1) boom_env0 <= 12'd4095;
                else      boom_env1 <= 12'd4095;
                dsc1 <= ~dsc1;
            end

            if (ce_ay) begin
                if (noise_div == 12'd852) begin
                    noise_div <= 12'd0;
                    lfsr      <= {lfsr[14:0], ~(lfsr[6] ^ lfsr[14])};
                    if (rc_div == 4'd4) begin
                        rc_div <= 4'd0;
                        if (shot_env0 > 12'd16) shot_env0 <= shot_env0 - {5'd0, shot_env0[11:5]} - 12'd1;
                        else                    shot_env0 <= 12'd0;

                        if (shot_env1 > 12'd16) shot_env1 <= shot_env1 - {5'd0, shot_env1[11:5]} - 12'd1;
                        else                    shot_env1 <= 12'd0;

                        if (boom_env0 > 12'd16) boom_env0 <= boom_env0 - {6'd0, boom_env0[11:6]} - 12'd1;
                        else                    boom_env0 <= 12'd0;

                        if (boom_env1 > 12'd16) boom_env1 <= boom_env1 - {6'd0, boom_env1[11:6]} - 12'd1;
                        else                    boom_env1 <= 12'd0;
                    end else begin
                        rc_div <= rc_div + 4'd1;
                    end
                end else begin
                    noise_div <= noise_div + 12'd1;
                end

                shot_phase <= shot_phase + shot_step;
            end
        end
    end

    assign shot_mod  = dsc0 ? shot_env1 : shot_env0;
    assign boom_mod  = dsc1 ? boom_env1 : boom_env0;
    assign shot_step = {9'd0, shot_mod[11:1]};
    wire signed [13:0] shot_sig = (has_disc && (shot_mod != 12'd0))
                                ? (shot_phase[19] ? $signed({4'd0, shot_mod[11:2]}) : -$signed({4'd0, shot_mod[11:2]}))
                                : 14'sd0;
    wire signed [13:0] boom_sig = (has_disc && (boom_mod != 12'd0))
                                ? (lfsr[15] ? $signed({3'd0, boom_mod[11:1]}) : -$signed({3'd0, boom_mod[11:1]}))
                                : 14'sd0;
    wire [11:0] ay_sum   = {2'd0, ay1_out} + {2'd0, ay2_out} + (is_wiz ? {2'd0, ay3_out} : 12'd0);
    wire signed [16:0] ay_signed = $signed({1'b0, ay_sum, 3'd0}) - 17'sd12288;
    wire signed [16:0] disc_sum  = $signed({{3{shot_sig[13]}}, shot_sig}) + $signed({{3{boom_sig[13]}}, boom_sig});
    wire signed [17:0] total_mix = $signed({ay_signed[16], ay_signed}) + $signed({disc_sum[16], disc_sum});

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n)
            audio_out <= 16'sd0;
        else if (total_mix > 18'sd32767)
            audio_out <= 16'sh7FFF;
        else if (total_mix < -18'sd32768)
            audio_out <= -16'sh8000;
        else
            audio_out <= total_mix[15:0];
    end

endmodule

module RollRace_Audio (
    input  logic        clk_sys,
    input  logic        cen_snd,
    input  logic        reset,

    input  logic        ioctl_clk,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  soundlatch_din,
    input  logic        soundlatch_wr,
    input  logic [15:0] ec_active,
    input  logic [15:0] ec_wr,

    output logic signed [15:0] audio_l,
    output logic signed [15:0] audio_r
);

    logic [15:0] cpu_addr;
    logic [7:0]  cpu_dout;
    logic [7:0]  cpu_din;
    logic        mreq_n;
    logic        iorq_n;
    logic        rd_n;
    logic        wr_n;
    logic        m1_n;
    logic        nmi_n;

    logic [7:0]  soundlatch;
    logic        soundlatch_wr_d;
    logic        sound_nmi_mask;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            soundlatch      <= 8'd0;
            soundlatch_wr_d <= 1'b0;
            sound_nmi_mask  <= 1'b0;
        end else begin
            soundlatch_wr_d <= soundlatch_wr;
            if (!soundlatch_wr_d && soundlatch_wr) begin
                soundlatch <= soundlatch_din;
            end

            if (cen_snd && !mreq_n && !wr_n && (cpu_addr == 16'h3000)) begin
                sound_nmi_mask <= cpu_dout[0];
            end
        end
    end

    logic [12:0] nmi_cnt;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            nmi_cnt <= 13'd0;
            nmi_n   <= 1'b1;
        end else if (cen_snd) begin
            nmi_n <= 1'b1;
            if (nmi_cnt >= 13'd6249) begin
                nmi_cnt <= 13'd0;
                if (sound_nmi_mask) begin
                    nmi_n <= 1'b0;
                end
            end else begin
                nmi_cnt <= nmi_cnt + 13'd1;
            end
        end
    end

    T80s #(
        .Mode    ( 0 ),
        .T2Write ( 1 ),
        .IOWait  ( 1 )
    ) snd_cpu (
        .RESET_n ( ~reset   ),
        .CLK     ( clk_sys  ),
        .CEN     ( cen_snd  ),
        .WAIT_n  ( 1'b1     ),
        .INT_n   ( 1'b1     ),
        .NMI_n   ( nmi_n    ),
        .BUSRQ_n ( 1'b1     ),
        .M1_n    ( m1_n     ),
        .MREQ_n  ( mreq_n   ),
        .IORQ_n  ( iorq_n   ),
        .RD_n    ( rd_n     ),
        .WR_n    ( wr_n     ),
        .RFSH_n  (),
        .HALT_n  (),
        .BUSAK_n (),
        .A       ( cpu_addr ),
        .DI      ( cpu_din  ),
        .DO      ( cpu_dout )
    );

    logic        snd_rom_we;
    logic [7:0]  snd_rom_q;

    assign snd_rom_we = ioctl_downl && ioctl_wr && (ioctl_addr >= 25'h1E300) && (ioctl_addr < 25'h1F300);

    dpram #(12, 8) snd_rom_inst (
        .clk_a    ( ioctl_clk                  ),
        .enable_a ( 1'b1                       ),
        .we_a     ( snd_rom_we                 ),
        .addr_a   ( ioctl_addr[11:0] - 12'h300 ),
        .din_a    ( ioctl_dout                 ),
        .dout_a   (),
        .clk_b    ( clk_sys                    ),
        .enable_b ( 1'b1                       ),
        .we_b     ( 1'b0                       ),
        .addr_b   ( cpu_addr[11:0]             ),
        .din_b    ( 8'd0                       ),
        .dout_b   ( snd_rom_q                  )
    );

    logic rom_cs, ram_cs, latch_cs, ay1_cs, ay2_cs, ay3_cs;

    assign rom_cs   = !mreq_n && (cpu_addr[15:12] == 4'h0);
    assign ram_cs   = !mreq_n && (cpu_addr[15:12] == 4'h2);
    assign latch_cs = !mreq_n && (cpu_addr == 16'h3000);
    assign ay1_cs   = !mreq_n && (cpu_addr[15:1] == 15'h2000);
    assign ay2_cs   = !mreq_n && (cpu_addr[15:1] == 15'h2800);
    assign ay3_cs   = !mreq_n && (cpu_addr[15:1] == 15'h3000);

    logic [7:0] ram_q;

    spram #(12, 8) snd_ram (
        .clk    ( clk_sys        ),
        .enable ( ram_cs         ),
        .we     ( ram_cs && !wr_n),
        .addr   ( cpu_addr[11:0] ),
        .din    ( cpu_dout       ),
        .dout   ( ram_q          )
    );

    always_comb begin
        cpu_din = 8'hFF;
        if (!rd_n) begin
            if (rom_cs)        cpu_din = snd_rom_q;
            else if (ram_cs)   cpu_din = ram_q;
            else if (latch_cs) cpu_din = soundlatch;
        end
    end

    logic ay1_wr, ay2_wr, ay3_wr;
    assign ay1_wr = ay1_cs && !wr_n;
    assign ay2_wr = ay2_cs && !wr_n;
    assign ay3_wr = ay3_cs && !wr_n;

    logic [9:0] ay1_out, ay2_out, ay3_out;

    YM2149 #(
        .MIXER_VOLTABLE ( 1'b0 ),
        .IO_OUT_READ_IN ( 1'b1 )
    ) ay1 (
        .I_DA       ( cpu_dout               ),
        .O_DA       (),
        .O_DA_OE_L  (),
        .I_A9_L     ( 1'b0                   ),
        .I_A8       ( 1'b1                   ),
        .I_BDIR     ( ay1_wr                 ),
        .I_BC2      ( 1'b1                   ),
        .I_BC1      ( ay1_wr && !cpu_addr[0] ),
        .I_SEL_L    ( 1'b1                   ),
        .I_STEREO   ( 1'b0                   ),
        .O_AUDIO    (),
        .O_CHAN     (),
        .O_AUDIO_L  ( ay1_out                ),
        .O_AUDIO_R  (),
        .I_IOA      ( 8'hFF                  ),
        .O_IOA      (),
        .O_IOA_OE_L (),
        .I_IOB      ( 8'hFF                  ),
        .O_IOB      (),
        .O_IOB_OE_L (),
        .ENA        ( cen_snd                ),
        .RESET_L    ( ~reset                 ),
        .CLK        ( clk_sys                )
    );

    YM2149 #(
        .MIXER_VOLTABLE ( 1'b0 ),
        .IO_OUT_READ_IN ( 1'b1 )
    ) ay2 (
        .I_DA       ( cpu_dout               ),
        .O_DA       (),
        .O_DA_OE_L  (),
        .I_A9_L     ( 1'b0                   ),
        .I_A8       ( 1'b1                   ),
        .I_BDIR     ( ay2_wr                 ),
        .I_BC2      ( 1'b1                   ),
        .I_BC1      ( ay2_wr && !cpu_addr[0] ),
        .I_SEL_L    ( 1'b1                   ),
        .I_STEREO   ( 1'b0                   ),
        .O_AUDIO    (),
        .O_CHAN     (),
        .O_AUDIO_L  ( ay2_out                ),
        .O_AUDIO_R  (),
        .I_IOA      ( 8'hFF                  ),
        .O_IOA      (),
        .O_IOA_OE_L (),
        .I_IOB      ( 8'hFF                  ),
        .O_IOB      (),
        .O_IOB_OE_L (),
        .ENA        ( cen_snd                ),
        .RESET_L    ( ~reset                 ),
        .CLK        ( clk_sys                )
    );

    YM2149 #(
        .MIXER_VOLTABLE ( 1'b0 ),
        .IO_OUT_READ_IN ( 1'b1 )
    ) ay3 (
        .I_DA       ( cpu_dout               ),
        .O_DA       (),
        .O_DA_OE_L  (),
        .I_A9_L     ( 1'b0                   ),
        .I_A8       ( 1'b1                   ),
        .I_BDIR     ( ay3_wr                 ),
        .I_BC2      ( 1'b1                   ),
        .I_BC1      ( ay3_wr && !cpu_addr[0] ),
        .I_SEL_L    ( 1'b1                   ),
        .I_STEREO   ( 1'b0                   ),
        .O_AUDIO    (),
        .O_CHAN     (),
        .O_AUDIO_L  ( ay3_out                ),
        .O_AUDIO_R  (),
        .I_IOA      ( 8'hFF                  ),
        .O_IOA      (),
        .O_IOA_OE_L (),
        .I_IOB      ( 8'hFF                  ),
        .O_IOB      (),
        .O_IOB_OE_L (),
        .ENA        ( cen_snd                ),
        .RESET_L    ( ~reset                 ),
        .CLK        ( clk_sys                )
    );

    logic [15:0] lfsr;
    logic [2:0]  lfsr_div;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            lfsr     <= 16'hACE1;
            lfsr_div <= 3'd0;
        end else if (cen_snd) begin
            lfsr_div <= lfsr_div + 3'd1;
            if (lfsr_div == 3'd0) begin
                lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
            end
        end
    end

    logic [16:0] rattle_cnt;
    logic [16:0] rattle_period;
    logic [9:0]  click_timer;
    logic [7:0]  skate_out;

    assign rattle_period = 17'd24000 + {3'd0, lfsr[13:0]};

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            rattle_cnt  <= 17'd0;
            click_timer <= 10'd0;
            skate_out   <= 8'd0;
        end else if (cen_snd) begin
            if (ec_active[0]) begin
                if (rattle_cnt >= rattle_period) begin
                    rattle_cnt  <= 17'd0;
                    click_timer <= 10'd220;
                end else begin
                    rattle_cnt <= rattle_cnt + 17'd1;
                end
            end else begin
                rattle_cnt <= 17'd0;
            end
            if (click_timer != 10'd0) begin
                click_timer <= click_timer - 10'd1;
                skate_out   <= lfsr[0] ? {2'd0, click_timer[7:2]} : 8'd0;
            end else begin
                skate_out   <= 8'd0;
            end
        end
    end

    logic [15:0] vco_cnt;
    logic [15:0] vco_period;
    logic        vco_dir_down;
    logic [12:0] vco_div;
    logic [9:0]  vco_env;
    logic        vco_sq;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            vco_cnt      <= 16'd0;
            vco_period   <= 16'd2200;
            vco_dir_down <= 1'b1;
            vco_div      <= 13'd0;
            vco_env      <= 10'd0;
            vco_sq       <= 1'b0;
        end else begin
            if (ec_wr[7] || ec_wr[8] || ec_wr[9]) begin
                vco_period   <= 16'd1600;
                vco_dir_down <= 1'b1;
                vco_env      <= 10'd600;
                vco_div      <= 13'd0;
                vco_cnt      <= 16'd0;
            end else if (ec_wr[3] || ec_wr[4]) begin
                vco_period   <= 16'd4200;
                vco_dir_down <= 1'b0;
                vco_env      <= 10'd560;
                vco_div      <= 13'd0;
                vco_cnt      <= 16'd0;
            end else if (cen_snd && (vco_env != 10'd0)) begin
                if (vco_cnt >= vco_period) begin
                    vco_cnt <= 16'd0;
                    vco_sq  <= ~vco_sq;
                end else begin
                    vco_cnt <= vco_cnt + 16'd1;
                end

                if (vco_div >= 13'd1800) begin
                    vco_div <= 13'd0;
                    if (vco_dir_down) begin
                        if (vco_period < 16'd11000) vco_period <= vco_period + 16'd70;
                    end else begin
                        if (vco_period > 16'd1400)  vco_period <= vco_period - 16'd80;
                    end
                    if (vco_env > 10'd4) vco_env <= vco_env - 10'd4;
                    else vco_env <= 10'd0;
                end else begin
                    vco_div <= vco_div + 13'd1;
                end
            end
        end
    end

    logic [9:0]  hit_env;
    logic [11:0] hit_div;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            hit_env <= 10'd0;
            hit_div <= 12'd0;
        end else begin
            if (ec_wr[1] || ec_wr[2] || ec_wr[5] || ec_wr[6]) begin
                hit_env <= 10'd700;
                hit_div <= 12'd0;
            end else if (cen_snd && (hit_env != 10'd0)) begin
                if (hit_div >= 12'd2600) begin
                    hit_div <= 12'd0;
                    if (hit_env > 10'd4) hit_env <= hit_env - 10'd4;
                    else hit_env <= 10'd0;
                end else begin
                    hit_div <= hit_div + 12'd1;
                end
            end
        end
    end


    logic [10:0] analog_sum;
    assign analog_sum = {2'd0, skate_out, 1'b0} +
                        ((vco_env != 10'd0 && vco_sq) ? {1'b0, vco_env} : 11'd0) +
                        ((hit_env != 10'd0 && lfsr[0]) ? {1'b0, hit_env} : 11'd0);

    logic [12:0] mix_l;
    logic [12:0] mix_r;

    assign mix_l = {3'd0, ay3_out} + {4'd0, analog_sum[10:2]};
    assign mix_r = {3'd0, ay1_out} + {3'd0, ay2_out} + {4'd0, analog_sum[10:2]};
    assign audio_l = {1'b0, mix_l, 2'd0};
    assign audio_r = {1'b0, mix_r, 2'd0};

endmodule

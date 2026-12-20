module Wiz_Top (
    input  logic        clk_sys,
    input  logic        rst_n,
    input  logic [2:0]  core_mod,

    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    output logic [15:0] mrom_addr,
    input  logic [7:0]  mrom_q,
    output logic [12:0] srom_addr,
    input  logic [7:0]  srom_q,

    output logic [14:2] gfx1_addr,
    input  logic [31:0] gfx1_q,
    output logic [15:2] gfx2_addr,
    input  logic [31:0] gfx2_q,
    output logic [16:2] sp_addr,
    input  logic [31:0] sp_q,

    input  logic [7:0]  in0_din,
    input  logic [7:0]  in1_din,
    input  logic [7:0]  dsw0_din,
    input  logic [7:0]  dsw1_din,

    output logic        video_vb,
    output logic        video_hb,
    output logic        video_vs,
    output logic        video_hs,
    output logic [5:0]  video_r,
    output logic [5:0]  video_g,
    output logic [5:0]  video_b,

    output logic signed [15:0] audio_out
);

    logic [3:0] clk_div;
    logic       ce_pix;
    logic       ce_cpu;
    logic       ce_ay;

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            clk_div <= 4'd0;
        end else if (clk_div == 4'd11) begin
            clk_div <= 4'd0;
        end else begin
            clk_div <= clk_div + 4'd1;
        end
    end

    assign ce_pix = (clk_div == 4'd5) || (clk_div == 4'd11);
    assign ce_cpu = (clk_div == 4'd11);

    logic ay_tog;
    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n)      ay_tog <= 1'b0;
        else if (ce_cpu) ay_tog <= ~ay_tog;
    end
    assign ce_ay = ce_cpu && ay_tog;

    logic [7:0] in0_s0, in0_s1;
    logic [7:0] in1_s0, in1_s1;
    logic [7:0] dsw0_s0, dsw0_s1;
    logic [7:0] dsw1_s0, dsw1_s1;

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            in0_s0  <= 8'h00; in0_s1  <= 8'h00;
            in1_s0  <= 8'h00; in1_s1  <= 8'h00;
            dsw0_s0 <= 8'h00; dsw0_s1 <= 8'h00;
            dsw1_s0 <= 8'h00; dsw1_s1 <= 8'h00;
        end else begin
            in0_s0  <= in0_din;  in0_s1  <= in0_s0;
            in1_s0  <= in1_din;  in1_s1  <= in1_s0;
            dsw0_s0 <= dsw0_din; dsw0_s1 <= dsw0_s0;
            dsw1_s0 <= dsw1_din; dsw1_s1 <= dsw1_s0;
        end
    end

    logic [15:0] z_addr;
    logic [7:0]  z_dout;
    logic [7:0]  z_din;
    logic        z_mreq_n;
    logic        z_iorq_n;
    logic        z_rd_n;
    logic        z_wr_n;
    logic        z_m1_n;
    logic        z_rfsh_n;
    logic        z_nmi_n;

    assign mrom_addr = z_addr;

    function automatic [7:0] stinger_dec(input [7:0] s, input [15:0] a);
        logic [1:0] row;
        if (a[13] || a[6]) begin
            stinger_dec = s;
        end else begin
            row = {a[5], a[3]};
            case (row)
                2'd0: stinger_dec = {s[7], s[6], s[3], s[4], s[5], s[2], s[1], s[0]} ^ 8'hA0;
                2'd1: stinger_dec = {s[3], s[6], s[7], s[4], s[5], s[2], s[1], s[0]} ^ 8'h88;
                2'd2: stinger_dec = {s[5], s[6], s[3], s[4], s[7], s[2], s[1], s[0]} ^ 8'h80;
                2'd3: stinger_dec = {s[5], s[6], s[7], s[4], s[3], s[2], s[1], s[0]} ^ 8'h28;
            endcase
        end
    endfunction

    logic [7:0] main_rom_dec;
    assign main_rom_dec = ((core_mod == 3'd0) && !z_m1_n) ? stinger_dec(mrom_q, z_addr) : mrom_q;

    logic main_cs, wram_cs;
    logic vram1_cs, cram1_cs, attr1_cs, spr1_cs;
    logic vram0_cs, cram0_cs, attr0_cs, spr0_cs;
    logic io_rd_cs, io_wr_cs;

    always_comb begin
        main_cs  = 1'b0;
        wram_cs  = 1'b0;
        vram1_cs = 1'b0;
        cram1_cs = 1'b0;
        attr1_cs = 1'b0;
        spr1_cs  = 1'b0;
        vram0_cs = 1'b0;
        cram0_cs = 1'b0;
        attr0_cs = 1'b0;
        spr0_cs  = 1'b0;
        io_rd_cs = 1'b0;
        io_wr_cs = 1'b0;

        if (z_rfsh_n && !z_mreq_n) begin
            casez (z_addr[15:12])
                4'b0???, 4'b10??: main_cs = 1'b1;
                4'hC: begin
                    if (!z_addr[11]) wram_cs  = 1'b1;
                    else             io_wr_cs = 1'b1;
                end
                4'hD: begin
                    case (z_addr[11:10])
                        2'b00: vram1_cs = 1'b1;
                        2'b01: cram1_cs = 1'b1;
                        2'b10: begin
                            if (z_addr[9:6] == 4'd0)      attr1_cs = 1'b1;
                            else if (z_addr[9:5] == 5'd2) spr1_cs  = 1'b1;
                        end
                        default: ;
                    endcase
                end
                4'hE: begin
                    case (z_addr[11:10])
                        2'b00: vram0_cs = 1'b1;
                        2'b01: cram0_cs = 1'b1;
                        2'b10: begin
                            if (z_addr[9:6] == 4'd0)      attr0_cs = 1'b1;
                            else if (z_addr[9:5] == 5'd2) spr0_cs  = 1'b1;
                        end
                        default: ;
                    endcase
                end

                4'hF: begin
                    if (!z_rd_n) io_rd_cs = 1'b1;
                    if (!z_wr_n) io_wr_cs = 1'b1;
                end
                default: ;
            endcase
        end
    end

    logic        flipx, flipy;
    logic [7:0]  bgcolor;
    logic [1:0]  charbank;
    logic [1:0]  palbank;
    logic        main_nmi_mask;
    logic        sprite_bank;
    logic [7:0]  sound_latch;
    logic        snd_wr_pulse;
    logic        disc_exp_pulse;
    logic        disc_shot_pulse;
    logic [7:0]  cram1_byte0;

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            flipx           <= 1'b0;
            flipy           <= 1'b0;
            bgcolor         <= 8'd0;
            charbank        <= 2'b00;
            palbank         <= 2'b00;
            main_nmi_mask   <= 1'b0;
            sprite_bank     <= 1'b0;
            sound_latch     <= 8'd0;
            snd_wr_pulse    <= 1'b0;
            disc_exp_pulse  <= 1'b0;
            disc_shot_pulse <= 1'b0;
            cram1_byte0     <= 8'd0;
        end else begin
            snd_wr_pulse    <= 1'b0;
            disc_exp_pulse  <= 1'b0;
            disc_shot_pulse <= 1'b0;

            if (ce_cpu && cram1_cs && !z_wr_n && (z_addr[9:0] == 10'd0)) begin
                cram1_byte0 <= z_dout;
            end

            if (ce_cpu && io_wr_cs && !z_wr_n) begin
                case (z_addr[15:0])
                    16'hF000: if (core_mod == 3'd4) sprite_bank <= z_dout[0];
                    16'hF001: main_nmi_mask <= z_dout[0];
                    16'hF002: palbank[0]    <= z_dout[0];
                    16'hF003: palbank[1]    <= z_dout[0];
                    16'hF004: charbank[0]   <= z_dout[0];
                    16'hF005: charbank[1]   <= z_dout[0];
                    16'hF006: flipx         <= z_dout[0];
                    16'hF007: flipy         <= z_dout[0];
                    16'hF800: begin
                        sound_latch  <= z_dout;
                        snd_wr_pulse <= 1'b1;
                    end
                    16'hF808: if (core_mod <= 3'd1) disc_exp_pulse  <= 1'b1;
                    16'hF80A: if (core_mod <= 3'd1) disc_shot_pulse <= 1'b1;
                    16'hF818: bgcolor <= z_dout;
                    default: ;
                endcase
            end
        end
    end

    logic [7:0] prot_dout;
    always_comb begin
        prot_dout = cram1_byte0;
        if (core_mod == 3'd4) begin
            case (cram1_byte0)
                8'h35: prot_dout = 8'h25;
                8'h8F: prot_dout = 8'h1F;
                8'hA0: prot_dout = 8'h00;
                default: prot_dout = cram1_byte0;
            endcase
        end else if (core_mod == 3'd3) begin
            case (cram1_byte0)
                8'h3A: prot_dout = 8'h0A;
                8'h5A: prot_dout = 8'hDA;
                8'h7A: prot_dout = 8'hFA;
                8'hAA: prot_dout = 8'h0A;
                8'hBA: prot_dout = 8'h0A;
                8'hCA: prot_dout = 8'hCA;
                8'hFF: prot_dout = 8'hFF;
                default: prot_dout = cram1_byte0;
            endcase
        end
    end
    logic [7:0] wram_q;
    logic [7:0] vram1_cpu_q, cram1_cpu_q, attr1_cpu_q, spr1_cpu_q;
    logic [7:0] vram0_cpu_q, cram0_cpu_q, attr0_cpu_q, spr0_cpu_q;

    logic [9:0] vram0_vid_addr, vram1_vid_addr;
    logic [7:0] vram0_vid_q, vram1_vid_q;
    logic [7:0] cram0_vid_q, cram1_vid_q;
    logic [5:0] attr0_vid_addr, attr1_vid_addr;
    logic [7:0] attr0_vid_q, attr1_vid_q;
    logic [4:0] spr0_vid_addr, spr1_vid_addr;
    logic [7:0] spr0_vid_q, spr1_vid_q;

    dpram #(11, 8) wram_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(wram_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[10:0]), .din_a(z_dout), .dout_a(wram_q),
        .clk_b(clk_sys), .enable_b(1'b0), .we_b(1'b0), .addr_b(11'd0), .din_b(8'd0), .dout_b()
    );

    dpram #(10, 8) vram1_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(vram1_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[9:0]), .din_a(z_dout), .dout_a(vram1_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(vram1_vid_addr), .din_b(8'd0), .dout_b(vram1_vid_q)
    );

    dpram #(10, 8) cram1_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(cram1_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[9:0]), .din_a(z_dout), .dout_a(cram1_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(vram1_vid_addr), .din_b(8'd0), .dout_b(cram1_vid_q)
    );

    dpram #(6, 8) attr1_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(attr1_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[5:0]), .din_a(z_dout), .dout_a(attr1_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(attr1_vid_addr), .din_b(8'd0), .dout_b(attr1_vid_q)
    );

    dpram #(5, 8) spr1_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(spr1_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[4:0]), .din_a(z_dout), .dout_a(spr1_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(spr1_vid_addr), .din_b(8'd0), .dout_b(spr1_vid_q)
    );

    dpram #(10, 8) vram0_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(vram0_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[9:0]), .din_a(z_dout), .dout_a(vram0_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(vram0_vid_addr), .din_b(8'd0), .dout_b(vram0_vid_q)
    );

    dpram #(10, 8) cram0_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(cram0_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[9:0]), .din_a(z_dout), .dout_a(cram0_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(vram0_vid_addr), .din_b(8'd0), .dout_b(cram0_vid_q)
    );

    dpram #(6, 8) attr0_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(attr0_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[5:0]), .din_a(z_dout), .dout_a(attr0_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(attr0_vid_addr), .din_b(8'd0), .dout_b(attr0_vid_q)
    );

    dpram #(5, 8) spr0_inst (
        .clk_a(clk_sys), .enable_a(1'b1), .we_a(spr0_cs && !z_wr_n && ce_cpu),
        .addr_a(z_addr[4:0]), .din_a(z_dout), .dout_a(spr0_cpu_q),
        .clk_b(clk_sys), .enable_b(1'b1), .we_b(1'b0), .addr_b(spr0_vid_addr), .din_b(8'd0), .dout_b(spr0_vid_q)
    );

    always_comb begin
        z_din = 8'hFF;
        if (main_cs) begin
            z_din = main_rom_dec;
        end else if (wram_cs) begin
            z_din = wram_q;
        end else if (vram1_cs) begin
            z_din = vram1_cpu_q;
        end else if (cram1_cs) begin
            if ((z_addr[9:0] == 10'd0) && ((core_mod == 3'd3) || (core_mod == 3'd4)))
                z_din = prot_dout;
            else
                z_din = cram1_cpu_q;
        end else if (attr1_cs) begin
            z_din = attr1_cpu_q;
        end else if (spr1_cs) begin
            z_din = spr1_cpu_q;
        end else if (vram0_cs) begin
            z_din = vram0_cpu_q;
        end else if (cram0_cs) begin
            z_din = cram0_cpu_q;
        end else if (attr0_cs) begin
            z_din = attr0_cpu_q;
        end else if (spr0_cs) begin
            z_din = spr0_cpu_q;
        end else if (io_rd_cs) begin
            case (z_addr[15:0])
                16'hF000: z_din = dsw0_s1;
                16'hF008: z_din = dsw1_s1;
                16'hF010: z_din = in0_s1;
                16'hF018: z_din = in1_s1;
                default:  z_din = 8'hFF;
            endcase
        end
    end

    logic vb_d1;
    logic [3:0] nmi_cnt;

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            vb_d1   <= 1'b0;
            z_nmi_n <= 1'b1;
            nmi_cnt <= 4'd0;
        end else begin
            vb_d1 <= video_vb;
            if (!main_nmi_mask) begin
                z_nmi_n <= 1'b1;
                nmi_cnt <= 4'd0;
            end else if (video_vb && !vb_d1) begin
                z_nmi_n <= 1'b0;
                nmi_cnt <= 4'd15;
            end else if (ce_cpu && (nmi_cnt != 4'd0)) begin
                nmi_cnt <= nmi_cnt - 4'd1;
                if (nmi_cnt == 4'd1)
                    z_nmi_n <= 1'b1;
            end
        end
    end

    T80se #(.T2Write(1)) main_cpu (
        .RESET_n (rst_n),
        .CLK_n   (clk_sys),
        .CLKEN   (ce_cpu),
        .WAIT_n  (1'b1),
        .INT_n   (1'b1),
        .NMI_n   (z_nmi_n),
        .BUSRQ_n (1'b1),
        .M1_n    (z_m1_n),
        .MREQ_n  (z_mreq_n),
        .IORQ_n  (z_iorq_n),
        .RD_n    (z_rd_n),
        .WR_n    (z_wr_n),
        .RFSH_n  (z_rfsh_n),
        .HALT_n  (),
        .BUSAK_n (),
        .A       (z_addr),
        .DI      (z_din),
        .DO      (z_dout)
    );

    Wiz_Audio audio_inst (
        .clk_sys         (clk_sys),
        .rst_n           (rst_n),
        .core_mod        (core_mod),
        .ce_cpu          (ce_cpu),
        .ce_ay           (ce_ay),
        .sound_latch     (sound_latch),
        .snd_wr_pulse    (snd_wr_pulse),
        .disc_exp_pulse  (disc_exp_pulse),
        .disc_shot_pulse (disc_shot_pulse),
        .srom_addr       (srom_addr),
        .srom_q          (srom_q),
        .audio_out       (audio_out)
    );

    Wiz_Video video_inst (
        .clk_sys        (clk_sys),
        .rst_n          (rst_n),
        .core_mod       (core_mod),
        .ce_pix         (ce_pix),
        .ioctl_clk      (ioctl_clk),
        .ioctl_wr       (ioctl_wr),
        .ioctl_addr     (ioctl_addr),
        .ioctl_dout     (ioctl_dout),
        .flipx          (flipx),
        .flipy          (flipy),
        .bgcolor        (bgcolor),
        .charbank       (charbank),
        .palbank        (palbank),
        .sprite_bank    (sprite_bank),
        .vram0_vid_addr (vram0_vid_addr),
        .vram0_vid_q    (vram0_vid_q),
        .cram0_vid_q    (cram0_vid_q),
        .attr0_vid_addr (attr0_vid_addr),
        .attr0_vid_q    (attr0_vid_q),
        .spr0_vid_addr  (spr0_vid_addr),
        .spr0_vid_q     (spr0_vid_q),
        .vram1_vid_addr (vram1_vid_addr),
        .vram1_vid_q    (vram1_vid_q),
        .cram1_vid_q    (cram1_vid_q),
        .attr1_vid_addr (attr1_vid_addr),
        .attr1_vid_q    (attr1_vid_q),
        .spr1_vid_addr  (spr1_vid_addr),
        .spr1_vid_q     (spr1_vid_q),
        .gfx1_addr      (gfx1_addr),
        .gfx1_q         (gfx1_q),
        .gfx2_addr      (gfx2_addr),
        .gfx2_q         (gfx2_q),
        .sp_addr        (sp_addr),
        .sp_q           (sp_q),
        .video_vb       (video_vb),
        .video_hb       (video_hb),
        .video_vs       (video_vs),
        .video_hs       (video_hs),
        .video_r        (video_r),
        .video_g        (video_g),
        .video_b        (video_b)
    );

endmodule

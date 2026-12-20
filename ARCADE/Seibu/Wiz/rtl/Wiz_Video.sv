module Wiz_Video (
    input  logic        clk_sys,
    input  logic        rst_n,
    input  logic [2:0]  core_mod,
    input  logic        ce_pix,

    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic        flipx,
    input  logic        flipy,
    input  logic [7:0]  bgcolor,
    input  logic [1:0]  charbank,
    input  logic [1:0]  palbank,
    input  logic        sprite_bank,

    output logic [9:0]  vram0_vid_addr,
    input  logic [7:0]  vram0_vid_q,
    input  logic [7:0]  cram0_vid_q,
    output logic [5:0]  attr0_vid_addr,
    input  logic [7:0]  attr0_vid_q,
    output logic [4:0]  spr0_vid_addr,
    input  logic [7:0]  spr0_vid_q,

    output logic [9:0]  vram1_vid_addr,
    input  logic [7:0]  vram1_vid_q,
    input  logic [7:0]  cram1_vid_q,
    output logic [5:0]  attr1_vid_addr,
    input  logic [7:0]  attr1_vid_q,
    output logic [4:0]  spr1_vid_addr,
    input  logic [7:0]  spr1_vid_q,

    output logic [14:2] gfx1_addr,
    input  logic [31:0] gfx1_q,
    output logic [15:2] gfx2_addr,
    input  logic [31:0] gfx2_q,
    output logic [16:2] sp_addr,
    input  logic [31:0] sp_q,

    output logic        video_vb,
    output logic        video_hb,
    output logic        video_vs,
    output logic        video_hs,
    output logic [5:0]  video_r,
    output logic [5:0]  video_g,
    output logic [5:0]  video_b
);

    logic [8:0] hcnt;
    logic [8:0] vcnt;
    logic       fill_req;
    logic [7:0] fill_line;
    logic       fill_buf;

    always_ff @(posedge clk_sys or negedge rst_n) begin
        if (!rst_n) begin
            hcnt      <= 9'd0;
            vcnt      <= 9'd0;
            fill_req  <= 1'b0;
            fill_line <= 8'd0;
            fill_buf  <= 1'b0;
            video_hb  <= 1'b0;
            video_vb  <= 1'b0;
            video_hs  <= 1'b1;
            video_vs  <= 1'b1;
        end else if (ce_pix) begin
            if (hcnt == 9'd0) begin
                if (vcnt == 9'd263) begin
                    fill_line <= 8'd0;
                    fill_buf  <= 1'b0;
                    fill_req  <= ~fill_req;
                end else if (vcnt < 9'd255) begin
                    fill_line <= vcnt[7:0] + 8'd1;
                    fill_buf  <= ~vcnt[0];
                    fill_req  <= ~fill_req;
                end
            end

            video_hb <= (hcnt >= 9'd256) || ((core_mod == 3'd1) && (hcnt < 9'd16));
            video_vb <= (vcnt < 9'd16) || (vcnt >= 9'd240);
            video_hs <= !(hcnt >= 9'd295 && hcnt < 9'd327);
            video_vs <= !(vcnt >= 9'd248 && vcnt < 9'd251);

            if (hcnt == 9'd383) begin
                hcnt <= 9'd0;
                if (vcnt == 9'd263) vcnt <= 9'd0;
                else                vcnt <= vcnt + 9'd1;
            end else begin
                hcnt <= hcnt + 9'd1;
            end
        end
    end

    logic [7:0] tile0_pix;
    logic [7:0] tile1_pix;
    logic [7:0] spr_pix;

    Wiz_Tiles tiles_inst (
        .clk            (clk_sys),
        .rst_n          (rst_n),
        .core_mod       (core_mod),
        .hcnt           (hcnt),
        .vcnt           (vcnt),
        .fill_req       (fill_req),
        .fill_line      (fill_line),
        .fill_buf       (fill_buf),
        .flipx          (flipx),
        .flipy          (flipy),
        .charbank       (charbank),
        .palbank        (palbank),
        .vram0_vid_addr (vram0_vid_addr),
        .vram0_vid_q    (vram0_vid_q),
        .cram0_vid_q    (cram0_vid_q),
        .attr0_vid_addr (attr0_vid_addr),
        .attr0_vid_q    (attr0_vid_q),
        .vram1_vid_addr (vram1_vid_addr),
        .vram1_vid_q    (vram1_vid_q),
        .cram1_vid_q    (cram1_vid_q),
        .attr1_vid_addr (attr1_vid_addr),
        .attr1_vid_q    (attr1_vid_q),
        .gfx1_addr      (gfx1_addr),
        .gfx1_q         (gfx1_q),
        .gfx2_addr      (gfx2_addr),
        .gfx2_q         (gfx2_q),
        .tile0_pix      (tile0_pix),
        .tile1_pix      (tile1_pix)
    );

    Wiz_Sprites sprites_inst (
        .clk           (clk_sys),
        .rst_n         (rst_n),
        .core_mod      (core_mod),
        .hcnt          (hcnt),
        .vcnt          (vcnt),
        .fill_req      (fill_req),
        .fill_line     (fill_line),
        .fill_buf      (fill_buf),
        .flipx         (flipx),
        .flipy         (flipy),
        .palbank       (palbank),
        .sprite_bank   (sprite_bank),
        .spr0_vid_addr (spr0_vid_addr),
        .spr0_vid_q    (spr0_vid_q),
        .spr1_vid_addr (spr1_vid_addr),
        .spr1_vid_q    (spr1_vid_q),
        .sp_addr       (sp_addr),
        .sp_q          (sp_q),
        .spr_pix       (spr_pix)
    );

    logic spr_clip;
    always_comb begin
        spr_clip = 1'b0;
        if (core_mod == 3'd4) begin
            if (flipx) spr_clip = (hcnt >= 9'd240);
            else       spr_clip = (hcnt < 9'd16);
        end
    end

    logic [7:0] pal_idx;
    always_comb begin
        pal_idx = bgcolor;
        if (tile0_pix[2:0] != 3'd0)
            pal_idx = tile0_pix;
        if (tile1_pix[2:0] != 3'd0)
            pal_idx = tile1_pix;
        if (!spr_clip && (spr_pix[2:0] != 3'd0))
            pal_idx = spr_pix;
    end

    logic [7:0] prom_r_q, prom_g_q, prom_b_q;
    wire [24:0] prom_dl = ioctl_addr - 25'h26000;

    dpram #(8, 8) u_prom_r (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr >= 25'h26000) && (ioctl_addr < 25'h26100)),
        .addr_a   (prom_dl[7:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk_sys),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (pal_idx),
        .din_b    (8'd0),
        .dout_b   (prom_r_q)
    );

    dpram #(8, 8) u_prom_g (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr >= 25'h26100) && (ioctl_addr < 25'h26200)),
        .addr_a   (prom_dl[7:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk_sys),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (pal_idx),
        .din_b    (8'd0),
        .dout_b   (prom_g_q)
    );

    dpram #(8, 8) u_prom_b (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr >= 25'h26200) && (ioctl_addr < 25'h26300)),
        .addr_a   (prom_dl[7:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk_sys),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (pal_idx),
        .din_b    (8'd0),
        .dout_b   (prom_b_q)
    );

    function automatic [5:0] res_weight(input [3:0] p);
        case (p)
            4'h0: res_weight = 6'd0;
            4'h1: res_weight = 6'd4;
            4'h2: res_weight = 6'd8;
            4'h3: res_weight = 6'd11;
            4'h4: res_weight = 6'd16;
            4'h5: res_weight = 6'd20;
            4'h6: res_weight = 6'd24;
            4'h7: res_weight = 6'd27;
            4'h8: res_weight = 6'd36;
            4'h9: res_weight = 6'd39;
            4'hA: res_weight = 6'd43;
            4'hB: res_weight = 6'd47;
            4'hC: res_weight = 6'd52;
            4'hD: res_weight = 6'd55;
            4'hE: res_weight = 6'd59;
            4'hF: res_weight = 6'd63;
        endcase
    endfunction


    always_comb begin
        if (video_hb || video_vb) begin
            video_r = 6'd0;
            video_g = 6'd0;
            video_b = 6'd0;
        end else begin
            video_r = res_weight(prom_r_q[3:0]);
            video_g = res_weight(prom_g_q[3:0]);
            video_b = res_weight(prom_b_q[3:0]);
        end
    end

endmodule

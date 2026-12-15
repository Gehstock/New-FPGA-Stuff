module Tsamurai_Video (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    input  logic        ce_6m,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    output logic [13:0] bg_gfx_addr,
    input  logic [23:0] bg_gfx_q,
    output logic [12:0] fg_gfx_addr,
    input  logic [23:0] fg_gfx_q,
    output logic [13:0] sp_gfx_addr,
    input  logic [23:0] sp_gfx_q,
    input  logic        flip_screen,
    input  logic        textbank1,
    input  logic        textbank2,
    input  logic [7:0]  bg_scroll_x,
    input  logic [7:0]  bg_scroll_y,
    input  logic [7:0]  bg_color,
    input  logic [7:0]  vsgongf_color,
    output logic [10:0] bg_vram_addr,
    input  logic [7:0]  bg_vram_q,
    output logic [9:0]  fg_vram_addr,
    input  logic [7:0]  fg_vram_q,
    output logic [5:0]  fg_cram_addr,
    input  logic [7:0]  fg_cram_q,
    output logic [6:0]  spr_ram_addr,
    input  logic [7:0]  spr_ram_q,
    output logic [5:0]  Video_R,
    output logic [5:0]  Video_G,
    output logic [5:0]  Video_B,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB,
    output logic        vblank_irq
);

    logic is_vsgongf;
    assign is_vsgongf = (core_mod == 4'd3) || (core_mod == 4'd5);

    logic [8:0] h_cnt;
    logic [8:0] v_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            h_cnt <= 9'd0;
            v_cnt <= 9'd0;
        end else if (ce_6m) begin
            if (h_cnt == 9'd383) begin
                h_cnt <= 9'd0;
                if (v_cnt == 9'd263) begin
                    v_cnt <= 9'd0;
                end else begin
                    v_cnt <= v_cnt + 9'd1;
                end
            end else begin
                h_cnt <= h_cnt + 9'd1;
            end
        end
    end

    assign Video_HB   = (h_cnt >= 9'd256);
    assign Video_VB   = (v_cnt < 9'd16) || (v_cnt >= 9'd240);
    assign Video_HS   = (h_cnt >= 9'd296) && (h_cnt < 9'd328);
    assign Video_VS   = (v_cnt >= 9'd248) && (v_cnt < 9'd251);
    assign vblank_irq = (v_cnt == 9'd240) && (h_cnt == 9'd0);

    logic [7:0] bg_pixel, fg_pixel, spr_pixel;
    logic       bg_transparent, fg_transparent, spr_transparent;

    Tsamurai_Tiles tiles_inst (
        .clk(clk),
        .rst_n(rst_n),
        .core_mod(core_mod),
        .bg_gfx_addr(bg_gfx_addr),
        .bg_gfx_q(bg_gfx_q),
        .fg_gfx_addr(fg_gfx_addr),
        .fg_gfx_q(fg_gfx_q),
        .h_cnt(h_cnt),
        .v_cnt(v_cnt),
        .flip_screen(flip_screen),
        .textbank1(textbank1),
        .textbank2(textbank2),
        .bg_scroll_x(bg_scroll_x),
        .bg_scroll_y(bg_scroll_y),
        .vsgongf_color(vsgongf_color),
        .bg_vram_addr(bg_vram_addr),
        .bg_vram_q(bg_vram_q),
        .fg_vram_addr(fg_vram_addr),
        .fg_vram_q(fg_vram_q),
        .fg_cram_addr(fg_cram_addr),
        .fg_cram_q(fg_cram_q),
        .bg_pixel(bg_pixel),
        .bg_transparent(bg_transparent),
        .fg_pixel(fg_pixel),
        .fg_transparent(fg_transparent)
    );

    Tsamurai_Sprites sprites_inst (
        .clk(clk),
        .rst_n(rst_n),
        .core_mod(core_mod),
        .ce_6m(ce_6m),
        .sp_gfx_addr(sp_gfx_addr),
        .sp_gfx_q(sp_gfx_q),
        .h_cnt(h_cnt),
        .v_cnt(v_cnt),
        .flip_screen(flip_screen),
        .spr_ram_addr(spr_ram_addr),
        .spr_ram_q(spr_ram_q),
        .spr_pixel(spr_pixel),
        .spr_transparent(spr_transparent)
    );

    logic [7:0] final_pen;
    always_comb begin
        if (is_vsgongf) begin
            if (!spr_transparent) final_pen = spr_pixel;
            else                  final_pen = fg_pixel;
        end else begin
            if (!fg_transparent)       final_pen = fg_pixel;
            else if (!spr_transparent) final_pen = spr_pixel;
            else if (!bg_transparent)  final_pen = bg_pixel;
            else                       final_pen = bg_color;
        end
    end

    logic [7:0] prom_r_q, prom_g_q, prom_b_q;
    logic [24:0] dl_prom_r, dl_prom_g, dl_prom_b;
    assign dl_prom_r = ioctl_addr - 25'h3A000;
    assign dl_prom_g = ioctl_addr - 25'h3A100;
    assign dl_prom_b = ioctl_addr - 25'h3A200;

    dpram #(8,8) prom_r_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h3A000) && (ioctl_addr <= 25'h3A0FF)),
        .addr_a(dl_prom_r[7:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(final_pen),
        .din_b(8'h00),
        .dout_b(prom_r_q)
    );

    dpram #(8,8) prom_g_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h3A100) && (ioctl_addr <= 25'h3A1FF)),
        .addr_a(dl_prom_g[7:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(final_pen),
        .din_b(8'h00),
        .dout_b(prom_g_q)
    );

    dpram #(8,8) prom_b_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h3A200) && (ioctl_addr <= 25'h3A2FF)),
        .addr_a(dl_prom_b[7:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(final_pen),
        .din_b(8'h00),
        .dout_b(prom_b_q)
    );

    always_ff @(posedge clk) begin
        if (Video_HB || Video_VB) begin
            Video_R <= 6'd0;
            Video_G <= 6'd0;
            Video_B <= 6'd0;
        end else begin
            Video_R <= {prom_r_q[3:0], prom_r_q[3:2]};
            Video_G <= {prom_g_q[3:0], prom_g_q[3:2]};
            Video_B <= {prom_b_q[3:0], prom_b_q[3:2]};
        end
    end

endmodule

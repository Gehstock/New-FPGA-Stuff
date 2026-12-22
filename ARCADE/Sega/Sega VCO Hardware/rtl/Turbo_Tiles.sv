module Roundup_Tiles (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        gfx_bank,
    input  logic [8:0]  h_cnt,
    input  logic [8:0]  v_cnt,
    input  logic        flip_x,
    input  logic        flip_y,
    output logic [4:0]  scroll_col,
    input  logic [7:0]  scroll_q,
    output logic [9:0]  vram_addr,
    input  logic [7:0]  vram_q,
    input  logic [7:0]  cram_q,
    output logic [4:0]  tile_pixel,
    output logic        tile_transparent,
    output logic [5:0]  solid_pixel,
    output logic        solid_prio
);

    logic is_suprmous;
    assign is_suprmous = (core_mod == 4'd5);

    logic [7:0] eff_x, eff_y;
    assign eff_x = flip_x ? (8'd255 - h_cnt[7:0]) : h_cnt[7:0];
    assign eff_y = flip_y ? (8'd255 - v_cnt[7:0]) : v_cnt[7:0];

    assign scroll_col = eff_x[7:3];

    logic [7:0] scrolled_y;
    assign scrolled_y = eff_y + scroll_q;

    assign vram_addr = {scrolled_y[7:3], eff_x[7:3]};

    logic [2:0] scrolled_y_d1;
    logic [2:0] eff_x_d1, eff_x_d2;
    logic [7:0] cram_d1;

    always_ff @(posedge clk) begin
        scrolled_y_d1 <= scrolled_y[2:0];
        eff_x_d1      <= eff_x[2:0];
        eff_x_d2      <= eff_x_d1;
        cram_d1       <= cram_q;
    end

    logic [11:0] gfx_addr;
    assign gfx_addr = {gfx_bank, vram_q, scrolled_y_d1};

    logic [24:0] gfx_dl_addr;
    assign gfx_dl_addr = ioctl_addr - 25'h0A000;

    logic [7:0] gfx_p0_q, gfx_p1_q, gfx_p2_q;

    dpram #(12,8) gfx_p0_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h0A000) && (ioctl_addr <= 25'h0AFFF)),
        .addr_a(gfx_dl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(gfx_addr),
        .din_b(8'h00),
        .dout_b(gfx_p0_q)
    );

    dpram #(12,8) gfx_p1_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h0B000) && (ioctl_addr <= 25'h0BFFF)),
        .addr_a(gfx_dl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(gfx_addr),
        .din_b(8'h00),
        .dout_b(gfx_p1_q)
    );

    dpram #(12,8) gfx_p2_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h0C000) && (ioctl_addr <= 25'h0CFFF)),
        .addr_a(gfx_dl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(gfx_addr),
        .din_b(8'h00),
        .dout_b(gfx_p2_q)
    );

    logic [2:0] bit_sel;
    assign bit_sel = 3'd7 - eff_x_d2;

    logic [2:0] back_color;
    assign back_color = cram_d1[6:4];

    logic p0, p1, p2;
    assign p0 = gfx_p0_q[bit_sel];
    assign p1 = gfx_p1_q[bit_sel];
    assign p2 = gfx_p2_q[bit_sel];

    assign tile_pixel       = is_suprmous ? {cram_d1[1:0], p2, p1, p0} : {cram_d1[2:0], p1, p0};
    assign tile_transparent = is_suprmous ? ({p2, p1, p0} == 3'b000)   : ({p1, p0} == 2'b00);
    assign solid_pixel      = (core_mod == 4'd2) ? 6'b100_000 : {3'b100, back_color};
    assign solid_prio       = (core_mod == 4'd2) ? 1'b0       : ((back_color != 3'b000) && (cram_d1[7] == 1'b0));

endmodule

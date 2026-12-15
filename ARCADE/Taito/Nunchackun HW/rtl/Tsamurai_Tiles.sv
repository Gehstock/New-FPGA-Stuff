module Tsamurai_Tiles (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    output logic [13:0] bg_gfx_addr,
    input  logic [23:0] bg_gfx_q,
    input  logic [8:0]  h_cnt,
    input  logic [8:0]  v_cnt,
    input  logic        flip_screen,
    input  logic        textbank1,
    input  logic        textbank2,
    input  logic [7:0]  bg_scroll_x,
    input  logic [7:0]  bg_scroll_y,
    input  logic [7:0]  vsgongf_color,
    output logic [10:0] bg_vram_addr,
    input  logic [7:0]  bg_vram_q,
    output logic [9:0]  fg_vram_addr,
    input  logic [7:0]  fg_vram_q,
    output logic [5:0]  fg_cram_addr,
    input  logic [7:0]  fg_cram_q,
    output logic [7:0]  bg_pixel,
    output logic        bg_transparent,
    output logic [7:0]  fg_pixel,
    output logic        fg_transparent
);

    logic is_m660;
    logic is_vsgongf;
    assign is_m660    = (core_mod == 4'd1) || (core_mod == 4'd2);
    assign is_vsgongf = (core_mod == 4'd3);

    logic [7:0] eff_x, eff_y;
    assign eff_x = flip_screen ? (8'd255 - h_cnt[7:0]) : h_cnt[7:0];
    assign eff_y = flip_screen ? (8'd255 - v_cnt[7:0]) : v_cnt[7:0];

    logic [7:0] bg_scroll_x_lat, bg_scroll_y_lat;
    always_ff @(posedge clk) begin
        if (h_cnt == 9'd368) begin
            bg_scroll_x_lat <= bg_scroll_x;
            bg_scroll_y_lat <= bg_scroll_y;
        end
    end

    logic [7:0] h_pre_8;
    assign h_pre_8 = (h_cnt >= 9'd376) ? (h_cnt[7:0] - 8'd120) : (h_cnt[7:0] + 8'd8);

    logic [7:0] pre_x;
    assign pre_x = flip_screen ? (8'd255 - h_pre_8) : h_pre_8;

    logic [7:0] bg_cur_x, bg_pre_x, bg_y;
    assign bg_cur_x = eff_x + bg_scroll_x_lat;
    assign bg_pre_x = pre_x + bg_scroll_x_lat;
    assign bg_y     = eff_y + bg_scroll_y_lat;

    logic [2:0] bg_phase;
    assign bg_phase = flip_screen ? (3'd7 - bg_pre_x[2:0]) : bg_pre_x[2:0];

    assign bg_vram_addr = {bg_y[7:3], bg_pre_x[7:3], bg_phase[1]};

    logic [7:0]  bg_code_reg;
    logic [7:0]  bg_attr_next, bg_attr_cur;
    logic [23:0] bg_gfx_cur;

    always_ff @(posedge clk) begin
        if (bg_phase == 3'd1) begin
            bg_code_reg <= bg_vram_q;
        end else if (bg_phase == 3'd3) begin
            bg_attr_next <= bg_vram_q;
            bg_gfx_addr  <= {is_m660 ? bg_vram_q[5] : 1'b0, bg_vram_q[7:6], bg_code_reg, bg_y[2:0]};
        end

        if (bg_phase == 3'd7) begin
            bg_gfx_cur  <= bg_gfx_q;
            bg_attr_cur <= bg_attr_next;
        end
    end

    logic [7:0] bg_p0_q, bg_p1_q, bg_p2_q;
    assign bg_p0_q = bg_gfx_cur[7:0];
    assign bg_p1_q = bg_gfx_cur[15:8];
    assign bg_p2_q = bg_gfx_cur[23:16];

    logic [2:0] bg_bit_sel;
    assign bg_bit_sel = 3'd7 - bg_cur_x[2:0];

    logic [2:0] bg_col_bits;
    assign bg_col_bits = {bg_p2_q[bg_bit_sel], bg_p1_q[bg_bit_sel], bg_p0_q[bg_bit_sel]};

    assign bg_pixel       = {bg_attr_cur[4:0], bg_col_bits};
    assign bg_transparent = is_vsgongf || (bg_col_bits == 3'b000);

    logic [12:0] fg_gfx_addr;
    logic [7:0]  fg_p0_q, fg_p1_q, fg_p2_q;
    logic [24:0] dl_fg_p0, dl_fg_p1, dl_fg_p2;
    assign dl_fg_p0 = ioctl_addr - 25'h28000;
    assign dl_fg_p1 = ioctl_addr - 25'h2A000;
    assign dl_fg_p2 = ioctl_addr - 25'h2C000;

    dpram #(13,8) fg_p0_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h28000) && (ioctl_addr <= 25'h29FFF)),
        .addr_a(dl_fg_p0[12:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(fg_gfx_addr),
        .din_b(8'h00),
        .dout_b(fg_p0_q)
    );

    dpram #(13,8) fg_p1_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h2A000) && (ioctl_addr <= 25'h2BFFF)),
        .addr_a(dl_fg_p1[12:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(fg_gfx_addr),
        .din_b(8'h00),
        .dout_b(fg_p1_q)
    );

    dpram #(13,8) fg_p2_inst (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr >= 25'h2C000) && (ioctl_addr <= 25'h2DFFF)),
        .addr_a(dl_fg_p2[12:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(fg_gfx_addr),
        .din_b(8'h00),
        .dout_b(fg_p2_q)
    );

    logic [2:0] fg_phase;
    assign fg_phase = flip_screen ? (3'd7 - pre_x[2:0]) : pre_x[2:0];

    assign fg_cram_addr = {pre_x[7:3], fg_phase[1]};

    logic [7:0] fg_col_scroll_reg;
    logic [4:0] fg_pal_next, fg_pal_cur;
    logic [7:0] fg_p0_cur, fg_p1_cur, fg_p2_cur;

    logic [7:0] fg_y;
    assign fg_y = is_vsgongf ? eff_y : (eff_y + fg_col_scroll_reg);
    assign fg_vram_addr = {fg_y[7:3], pre_x[7:3]};

    always_ff @(posedge clk) begin
        if (fg_phase == 3'd1) begin
            fg_col_scroll_reg <= fg_cram_q;
        end else if (fg_phase == 3'd3) begin
            fg_pal_next <= fg_cram_q[4:0];
            fg_gfx_addr <= {is_m660 ? textbank2 : 1'b0, textbank1, fg_vram_q, fg_y[2:0]};
        end

        if (fg_phase == 3'd7) begin
            fg_p0_cur  <= fg_p0_q;
            fg_p1_cur  <= fg_p1_q;
            fg_p2_cur  <= fg_p2_q;
            fg_pal_cur <= fg_pal_next;
        end
    end

    logic [2:0] fg_bit_sel;
    assign fg_bit_sel = 3'd7 - eff_x[2:0];

    logic [2:0] fg_col_bits;
    assign fg_col_bits = {fg_p2_cur[fg_bit_sel], fg_p1_cur[fg_bit_sel], fg_p0_cur[fg_bit_sel]};

    logic [4:0] fg_palette;
    assign fg_palette = is_vsgongf ? vsgongf_color[4:0] : fg_pal_cur;

    assign fg_pixel       = {fg_palette, fg_col_bits};
    assign fg_transparent = is_vsgongf ? 1'b0 : (fg_col_bits == 3'b000);

endmodule
 
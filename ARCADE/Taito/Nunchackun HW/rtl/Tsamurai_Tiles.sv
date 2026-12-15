module Tsamurai_Tiles (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    output logic [13:0] bg_gfx_addr,
    input  logic [23:0] bg_gfx_q,
    output logic [12:0] fg_gfx_addr,
    input  logic [23:0] fg_gfx_q,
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
    assign is_vsgongf = (core_mod == 4'd3) || (core_mod == 4'd5);

    logic        bg_lb_we_a;
    logic [7:0]  bg_lb_addr_a;
    logic [8:0]  bg_lb_din_a;
    logic [8:0]  bg_lb_dout_b;

    logic        fg_lb_we_a;
    logic [7:0]  fg_lb_addr_a;
    logic [8:0]  fg_lb_din_a;
    logic [8:0]  fg_lb_dout_b;

    always_ff @(posedge clk) begin
        if (h_cnt < 9'd256) begin
            {bg_transparent, bg_pixel} <= bg_lb_dout_b;
            {fg_transparent, fg_pixel} <= fg_lb_dout_b;
        end else begin
            bg_transparent <= 1'b1;
            bg_pixel       <= 8'd0;
            fg_transparent <= 1'b1;
            fg_pixel       <= 8'd0;
        end
    end

    dpram #(8,9) bg_linebuf_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(bg_lb_we_a),
        .addr_a(bg_lb_addr_a),
        .din_a(bg_lb_din_a),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(h_cnt[7:0]),
        .din_b(9'd0),
        .dout_b(bg_lb_dout_b)
    );

    dpram #(8,9) fg_linebuf_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(fg_lb_we_a),
        .addr_a(fg_lb_addr_a),
        .din_a(fg_lb_din_a),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(h_cnt[7:0]),
        .din_b(9'd0),
        .dout_b(fg_lb_dout_b)
    );

    logic [8:0] next_v;
    assign next_v = (v_cnt == 9'd263) ? 9'd0 : (v_cnt + 9'd1);

    logic [7:0] next_eff_y;
    assign next_eff_y = flip_screen ? (8'd255 - next_v[7:0]) : next_v[7:0];

    logic [7:0] bg_scroll_x_lat, bg_scroll_y_lat;
    always_ff @(posedge clk) begin
        if (h_cnt < 9'd256) begin
            bg_scroll_x_lat <= bg_scroll_x;
            bg_scroll_y_lat <= bg_scroll_y;
        end
    end

    logic [7:0] bg_y_next;
    assign bg_y_next = next_eff_y + bg_scroll_y_lat;

    logic [5:0] tile_col;
    logic [3:0] bg_step;
    logic [7:0] bg_code_r, bg_attr_r;

    logic [4:0] fetch_tile_x;
    assign fetch_tile_x = bg_scroll_x_lat[7:3] + tile_col[4:0];
    assign bg_vram_addr = {bg_y_next[7:3], fetch_tile_x, bg_step[0]};

    logic        wr_active;
    logic [2:0]  wr_px;
    logic [23:0] wr_gfx;
    logic [4:0]  wr_pal;
    logic [5:0]  wr_col_idx;

    logic [2:0]  wr_bit_sel;
    logic [2:0]  wr_col_bits;
    logic signed [9:0] wr_x_raw;
    logic [7:0]  wr_x_screen;

    wire [7:0] wr_p0 = wr_gfx[7:0];
    wire [7:0] wr_p1 = wr_gfx[15:8];
    wire [7:0] wr_p2 = wr_gfx[23:16];

    assign wr_bit_sel  = 3'd7 - wr_px;
    assign wr_col_bits = {wr_p2[wr_bit_sel], wr_p1[wr_bit_sel], wr_p0[wr_bit_sel]};
    assign wr_x_raw    = ({4'd0, wr_col_idx} << 3) + {7'd0, wr_px} - {7'd0, bg_scroll_x_lat[2:0]};
    assign wr_x_screen = flip_screen ? (8'd255 - wr_x_raw[7:0]) : wr_x_raw[7:0];

    always_comb begin
        bg_lb_we_a   = (h_cnt >= 9'd256) && wr_active && (wr_x_raw >= 10'sd0) && (wr_x_raw < 10'sd256);
        bg_lb_addr_a = wr_x_screen;
        bg_lb_din_a  = {is_vsgongf || (wr_col_bits == 3'b000), wr_pal, wr_col_bits};
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tile_col  <= 6'd0;
            bg_step   <= 4'd0;
            wr_active <= 1'b0;
            wr_px     <= 3'd0;
        end else if (h_cnt < 9'd256) begin
            tile_col  <= 6'd0;
            bg_step   <= 4'd0;
            wr_active <= 1'b0;
            wr_px     <= 3'd0;
        end else begin
            if (wr_active) begin
                if (wr_px == 3'd7) begin
                    wr_active <= 1'b0;
                    wr_px     <= 3'd0;
                end else begin
                    wr_px <= wr_px + 3'd1;
                end
            end

            if (tile_col <= 6'd32) begin
                case (bg_step)
                    4'd0: begin
                        bg_step <= 4'd1;
                    end
                    4'd1: begin
                        bg_code_r <= bg_vram_q;
                        bg_step   <= 4'd2;
                    end
                    4'd2: begin
                        bg_attr_r   <= bg_vram_q;
                        bg_gfx_addr <= {is_m660 ? bg_vram_q[5] : 1'b0, bg_vram_q[7:6], bg_code_r, bg_y_next[2:0]};
                        bg_step     <= 4'd3;
                    end
                    4'd9: begin
                        wr_gfx     <= bg_gfx_q;
                        wr_pal     <= bg_attr_r[4:0];
                        wr_col_idx <= tile_col;
                        wr_active  <= 1'b1;
                        wr_px      <= 3'd0;
                        tile_col   <= tile_col + 6'd1;
                        bg_step    <= 4'd0;
                    end
                    default: bg_step <= bg_step + 4'd1;
                endcase
            end
        end
    end

    logic [5:0] fg_col;
    logic [3:0] fg_step;
    logic [7:0] fg_scroll_r, fg_attr_r;
    logic [7:0] fg_y_next;

    assign fg_y_next    = is_vsgongf ? next_eff_y : (next_eff_y + fg_scroll_r);
    assign fg_cram_addr = {fg_col[4:0], fg_step[0]};
    assign fg_vram_addr = {fg_y_next[7:3], fg_col[4:0]};

    logic        fg_wr_active;
    logic [2:0]  fg_wr_px;
    logic [23:0] fg_wr_gfx;
    logic [4:0]  fg_wr_pal;
    logic [4:0]  fg_wr_col_idx;

    logic [2:0]  fg_wr_bit_sel;
    logic [2:0]  fg_wr_col_bits;
    logic [7:0]  fg_wr_x_raw;
    logic [7:0]  fg_wr_x_screen;

    wire [7:0] fg_wr_p0 = fg_wr_gfx[7:0];
    wire [7:0] fg_wr_p1 = fg_wr_gfx[15:8];
    wire [7:0] fg_wr_p2 = fg_wr_gfx[23:16];

    assign fg_wr_bit_sel  = 3'd7 - fg_wr_px;
    assign fg_wr_col_bits = {fg_wr_p2[fg_wr_bit_sel], fg_wr_p1[fg_wr_bit_sel], fg_wr_p0[fg_wr_bit_sel]};
    assign fg_wr_x_raw    = {fg_wr_col_idx, fg_wr_px};
    assign fg_wr_x_screen = flip_screen ? (8'd255 - fg_wr_x_raw) : fg_wr_x_raw;

    always_comb begin
        fg_lb_we_a   = (h_cnt >= 9'd256) && fg_wr_active;
        fg_lb_addr_a = fg_wr_x_screen;
        fg_lb_din_a  = {is_vsgongf ? 1'b0 : (fg_wr_col_bits == 3'b000), fg_wr_pal, fg_wr_col_bits};
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fg_col       <= 6'd0;
            fg_step      <= 4'd0;
            fg_wr_active <= 1'b0;
            fg_wr_px     <= 3'd0;
        end else if (h_cnt < 9'd256) begin
            fg_col       <= 6'd0;
            fg_step      <= 4'd0;
            fg_wr_active <= 1'b0;
            fg_wr_px     <= 3'd0;
        end else begin
            if (fg_wr_active) begin
                if (fg_wr_px == 3'd7) begin
                    fg_wr_active <= 1'b0;
                    fg_wr_px     <= 3'd0;
                end else begin
                    fg_wr_px <= fg_wr_px + 3'd1;
                end
            end

            if (fg_col <= 6'd31) begin
                case (fg_step)
                    4'd0: begin
                        fg_step <= 4'd1;
                    end
                    4'd1: begin
                        fg_scroll_r <= fg_cram_q;
                        fg_step     <= 4'd2;
                    end
                    4'd2: begin
                        fg_attr_r <= fg_cram_q;
                        fg_step   <= 4'd3;
                    end
                    4'd3: begin
                        fg_gfx_addr <= {is_m660 ? textbank2 : 1'b0, textbank1, fg_vram_q, fg_y_next[2:0]};
                        fg_step     <= 4'd4;
                    end
                    4'd10: begin
                        fg_wr_gfx     <= fg_gfx_q;
                        fg_wr_pal     <= is_vsgongf ? vsgongf_color[4:0] : fg_attr_r[4:0];
                        fg_wr_col_idx <= fg_col[4:0];
                        fg_wr_active  <= 1'b1;
                        fg_wr_px      <= 3'd0;
                        fg_col        <= fg_col + 6'd1;
                        fg_step       <= 4'd0;
                    end
                    default: fg_step <= fg_step + 4'd1;
                endcase
            end
        end
    end

endmodule

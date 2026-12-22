module Roundup_Sprites (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    input  logic        clk_pix,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        gfx_bank,
    input  logic [8:0]  h_cnt,
    input  logic [8:0]  v_cnt,
    input  logic        flip_x,
    input  logic        flip_y,
    output logic [7:0]  aram_addr,
    input  logic [7:0]  aram_q,
    output logic [4:0]  spr_pixel,
    output logic        spr_transparent,
    output logic        spr_prio
);

    logic is_suprmous;
    assign is_suprmous = (core_mod == 4'd5);

    logic [11:0] gfx_addr;
    logic [7:0]  gfx_p0_q, gfx_p1_q, gfx_p2_q;
    logic [24:0] gfx_dl_addr;
    assign gfx_dl_addr = ioctl_addr - 25'h0A000;

    dpram #(12,8) spr_gfx_p0_inst (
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

    dpram #(12,8) spr_gfx_p1_inst (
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

    dpram #(12,8) spr_gfx_p2_inst (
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

    logic [6:0] linebuf [0:255];

    always_ff @(posedge clk) begin
        if (clk_pix) begin
            if (h_cnt < 9'd256) begin
                {spr_transparent, spr_prio, spr_pixel} <= linebuf[h_cnt[7:0]];
                linebuf[h_cnt[7:0]] <= 7'b1_0_00000;
            end else begin
                spr_transparent <= 1'b1;
                spr_prio        <= 1'b0;
                spr_pixel       <= 5'd0;
            end
        end
    end

    logic [2:0] spr_idx;
    logic [4:0] step;
    logic [7:0] spr_b0, spr_b1, spr_b2, spr_b3;

    logic [8:0] next_v;
    assign next_v = (v_cnt == 9'd263) ? 9'd0 : (v_cnt + 9'd1);

    logic [7:0] raw_y, base_y, spr_y, raw_x, spr_x;
    assign raw_y  = 8'd240 - spr_b0;
    assign base_y = flip_y ? (8'd240 - raw_y) : raw_y;
    assign spr_y  = (spr_idx < 3'd4) ? (base_y + 8'd1) : base_y;

    assign raw_x  = spr_b3 + 8'd1;
    assign spr_x  = flip_x ? (8'd242 - raw_x) : raw_x;

    logic       s_flipx, s_flipy, s_prio;
    logic [5:0] s_code;
    logic [2:0] s_color;

    assign s_flipx = spr_b1[6] ^ flip_x;
    assign s_flipy = spr_b1[7] ^ flip_y;
    assign s_code  = spr_b1[5:0];
    assign s_color = spr_b2[2:0];
    assign s_prio  = is_suprmous ? ~spr_b2[3] : spr_b2[3];

    logic [7:0] dy;
    logic       y_hit;
    logic [3:0] row;

    assign dy    = next_v[7:0] - spr_y;
    assign y_hit = (spr_b0 != 8'd0) && (spr_b3 != 8'd0) && (dy < 8'd16);
    assign row   = s_flipy ? (4'd15 - dy[3:0]) : dy[3:0];

    logic [7:0] p0_left, p1_left, p2_left, p0_right, p1_right, p2_right;
    logic [3:0] px, src_px;
    logic       b0, b1, b2;
    logic [8:0] dst_x_full;
    logic [7:0] dst_x;
    logic [4:0] pix_val;
    logic       pix_trans;

    assign px         = step[3:0] - 4'd11;
    assign src_px     = s_flipx ? (4'd15 - px) : px;
    assign b0         = src_px[3] ? p0_right[3'd7 - src_px[2:0]] : p0_left[3'd7 - src_px[2:0]];
    assign b1         = src_px[3] ? p1_right[3'd7 - src_px[2:0]] : p1_left[3'd7 - src_px[2:0]];
    assign b2         = src_px[3] ? p2_right[3'd7 - src_px[2:0]] : p2_left[3'd7 - src_px[2:0]];
    assign dst_x_full = {1'b0, spr_x} + {5'd0, px};
    assign dst_x      = dst_x_full[7:0];
    assign pix_val   = is_suprmous ? {s_color[1:0], b2, b1, b0} : {s_color, b1, b0};
    assign pix_trans = is_suprmous ? ({b2, b1, b0} == 3'b000)   : ({b1, b0} == 2'b00);



    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            spr_idx <= 3'd7;
            step    <= 5'd0;
        end else if (h_cnt < 9'd256) begin
            spr_idx <= 3'd7;
            step    <= 5'd0;
        end else begin
            case (step)
                5'd0: begin aram_addr <= {3'b010, spr_idx, 2'b00}; step <= 5'd1; end
                5'd1: begin aram_addr <= {3'b010, spr_idx, 2'b01}; step <= 5'd2; end
                5'd2: begin spr_b0 <= aram_q; aram_addr <= {3'b010, spr_idx, 2'b10}; step <= 5'd3; end
                5'd3: begin spr_b1 <= aram_q; aram_addr <= {3'b010, spr_idx, 2'b11}; step <= 5'd4; end
                5'd4: begin spr_b2 <= aram_q; step <= 5'd5; end
                5'd5: begin spr_b3 <= aram_q; step <= 5'd6; end
                5'd6: begin
                    if (!y_hit) begin
                        step <= 5'd31;
                    end else begin
                        gfx_addr <= {gfx_bank, s_code, row[3], 1'b0, row[2:0]};
                        step     <= 5'd7;
                    end
                end
                5'd7: step <= 5'd8;
                5'd8: begin
                    p0_left  <= gfx_p0_q;
                    p1_left  <= gfx_p1_q;
                    p2_left  <= gfx_p2_q;
                    gfx_addr <= {gfx_bank, s_code, row[3], 1'b1, row[2:0]};
                    step     <= 5'd9;
                end
                5'd9: step <= 5'd10;
                5'd10: begin
                    p0_right <= gfx_p0_q;
                    p1_right <= gfx_p1_q;
                    p2_right <= gfx_p2_q;
                    step     <= 5'd11;
                end
                5'd11, 5'd12, 5'd13, 5'd14, 5'd15, 5'd16, 5'd17, 5'd18,
                5'd19, 5'd20, 5'd21, 5'd22, 5'd23, 5'd24, 5'd25, 5'd26: begin
                    if (!pix_trans && !dst_x_full[8]) begin
                        linebuf[dst_x] <= {1'b0, s_prio, pix_val};
                    end
                    step <= step + 5'd1;
                end
                5'd27: step <= 5'd31;
                5'd31: begin
                    if (spr_idx != 3'd0) begin
                        spr_idx <= spr_idx - 3'd1;
                        step    <= 5'd0;
                    end
                end
                default: step <= step + 5'd1;
            endcase
        end
    end

endmodule

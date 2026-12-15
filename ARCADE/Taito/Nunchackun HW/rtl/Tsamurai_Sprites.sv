module Tsamurai_Sprites (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [3:0]  core_mod,
    input  logic        ce_6m,
    output logic [13:0] sp_gfx_addr,
    input  logic [23:0] sp_gfx_q,
    input  logic [8:0]  h_cnt,
    input  logic [8:0]  v_cnt,
    input  logic        flip_screen,
    output logic [6:0]  spr_ram_addr,
    input  logic [7:0]  spr_ram_q,
    output logic [7:0]  spr_pixel,
    output logic        spr_transparent
);

    logic        lb_we_a;
    logic [7:0]  lb_addr_a;
    logic [8:0]  lb_din_a;
    logic [8:0]  lb_dout_b;

    logic        ce_6m_d;
    logic [7:0]  h_cnt_d;

    always_ff @(posedge clk) begin
        ce_6m_d <= ce_6m && (h_cnt < 9'd256);
        h_cnt_d <= h_cnt[7:0];
        if (ce_6m) begin
            if (h_cnt < 9'd256) begin
                {spr_transparent, spr_pixel} <= lb_dout_b;
            end else begin
                spr_transparent <= 1'b1;
                spr_pixel       <= 8'd0;
            end
        end
    end

    dpram #(8,9) linebuf_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(lb_we_a),
        .addr_a(lb_addr_a),
        .din_a(lb_din_a),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(h_cnt[7:0]),
        .din_b(9'd0),
        .dout_b(lb_dout_b)
    );

    logic [4:0] spr_idx;
    logic [6:0] step;
    logic [7:0] spr_b0, spr_b1, spr_b2, spr_b3;

    logic [8:0] next_v;
    assign next_v = (v_cnt == 9'd263) ? 9'd0 : (v_cnt + 9'd1);

    logic signed [9:0] sy_raw, sx_raw, sy, sx;
    assign sy_raw = 10'sd240 - {2'b00, spr_b0};
    assign sx_raw = {2'b00, spr_b3} - 10'sd16;

    assign sy = flip_screen ? (10'sd224 - sy_raw) : sy_raw;
    assign sx = flip_screen ? (10'sd224 - sx_raw) : sx_raw;

    logic       s_flipx, s_flipy;
    logic [6:0] s_code;
    logic [4:0] s_color;

    assign s_flipx = flip_screen;
    assign s_flipy = flip_screen ? ~spr_b1[7] : spr_b1[7];
    assign s_code  = spr_b1[6:0];
    assign s_color = spr_b2[4:0];

    logic signed [9:0] dy_full;
    logic              y_hit;
    logic [4:0]        row;

    assign dy_full = {2'b00, next_v[7:0]} - sy;
    assign y_hit   = (dy_full >= 10'sd0) && (dy_full < 10'sd32);
    assign row     = s_flipy ? (5'd31 - dy_full[4:0]) : dy_full[4:0];

    logic [7:0] p0_b0, p1_b0, p2_b0;
    logic [7:0] p0_b1, p1_b1, p2_b1;
    logic [7:0] p0_b2, p1_b2, p2_b2;
    logic [7:0] p0_b3, p1_b3, p2_b3;

    logic [4:0] px, src_px;
    logic       b0, b1, b2;
    logic [2:0] bit_sel;
    logic signed [9:0] dst_x_full;
    logic [7:0] dst_x;
    logic [2:0] pix_col;

    assign px      = step[4:0] - 5'd30;
    assign src_px  = s_flipx ? (5'd31 - px) : px;
    assign bit_sel = 3'd7 - src_px[2:0];

    always_comb begin
        unique case (src_px[4:3])
            2'd0: begin b0 = p0_b0[bit_sel]; b1 = p1_b0[bit_sel]; b2 = p2_b0[bit_sel]; end
            2'd1: begin b0 = p0_b1[bit_sel]; b1 = p1_b1[bit_sel]; b2 = p2_b1[bit_sel]; end
            2'd2: begin b0 = p0_b2[bit_sel]; b1 = p1_b2[bit_sel]; b2 = p2_b2[bit_sel]; end
            2'd3: begin b0 = p0_b3[bit_sel]; b1 = p1_b3[bit_sel]; b2 = p2_b3[bit_sel]; end
        endcase
    end

    assign pix_col    = {b2, b1, b0};
    assign dst_x_full = sx + {5'd0, px};
    assign dst_x      = dst_x_full[7:0];

    always_comb begin
        if (h_cnt < 9'd256) begin
            lb_we_a   = ce_6m_d;
            lb_addr_a = h_cnt_d;
            lb_din_a  = 9'b1_00000000;
        end else begin
            lb_we_a   = 1'b0;
            lb_addr_a = dst_x;
            lb_din_a  = {1'b0, s_color, pix_col};
            if ((step >= 7'd30) && (step <= 7'd61)) begin
                if ((pix_col != 3'b000) && (dst_x_full >= 10'sd0) && (dst_x_full < 10'sd256)) begin
                    lb_we_a = 1'b1;
                end
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            spr_idx <= 5'd31;
            step    <= 7'd0;
        end else if (h_cnt < 9'd256) begin
            spr_idx <= 5'd31;
            step    <= 7'd0;
        end else begin
            case (step)
                7'd0:  begin spr_ram_addr <= {spr_idx, 2'b00}; step <= 7'd1; end
                7'd1:  begin spr_ram_addr <= {spr_idx, 2'b01}; step <= 7'd2; end
                7'd2:  begin spr_b0 <= spr_ram_q; spr_ram_addr <= {spr_idx, 2'b10}; step <= 7'd3; end
                7'd3:  begin spr_b1 <= spr_ram_q; spr_ram_addr <= {spr_idx, 2'b11}; step <= 7'd4; end
                7'd4:  begin spr_b2 <= spr_ram_q; step <= 7'd5; end
                7'd5:  begin spr_b3 <= spr_ram_q; step <= 7'd6; end
                7'd6: begin
                    if (!y_hit) begin
                        step <= 7'd127;
                    end else begin
                        sp_gfx_addr <= {s_code, row[4:3], 2'd0, row[2:0]};
                        step        <= 7'd7;
                    end
                end
                7'd12: begin
                    p0_b0 <= sp_gfx_q[7:0]; p1_b0 <= sp_gfx_q[15:8]; p2_b0 <= sp_gfx_q[23:16];
                    sp_gfx_addr <= {s_code, row[4:3], 2'd1, row[2:0]};
                    step <= 7'd13;
                end
                7'd18: begin
                    p0_b1 <= sp_gfx_q[7:0]; p1_b1 <= sp_gfx_q[15:8]; p2_b1 <= sp_gfx_q[23:16];
                    sp_gfx_addr <= {s_code, row[4:3], 2'd2, row[2:0]};
                    step <= 7'd19;
                end
                7'd24: begin
                    p0_b2 <= sp_gfx_q[7:0]; p1_b2 <= sp_gfx_q[15:8]; p2_b2 <= sp_gfx_q[23:16];
                    sp_gfx_addr <= {s_code, row[4:3], 2'd3, row[2:0]};
                    step <= 7'd25;
                end
                7'd30: begin
                    p0_b3 <= sp_gfx_q[7:0]; p1_b3 <= sp_gfx_q[15:8]; p2_b3 <= sp_gfx_q[23:16];
                    step <= 7'd31;
                end
                7'd62: step <= 7'd127;
                7'd127: begin
                    if (spr_idx != 5'd0) begin
                        spr_idx <= spr_idx - 5'd1;
                        step    <= 7'd0;
                    end
                end
                default: step <= step + 7'd1;
            endcase
        end
    end

endmodule

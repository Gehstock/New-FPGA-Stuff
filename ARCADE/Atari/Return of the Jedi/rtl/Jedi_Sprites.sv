module Jedi_Sprites (
    input  logic        clk_sys,
    input  logic        cen_video,
    input  logic        reset,
    input  logic [8:0]  h_cnt,
    input  logic [8:0]  v_cnt,

    input  logic [11:0] cpu_addr,
    input  logic [7:0]  cpu_din,
    input  logic        sprram_we,
    output logic [7:0]  sprram_dout,

    output logic        sp_req,
    input  logic        sp_ack,
    output logic [18:2] sp_addr,
    input  logic [31:0] sp_q,

    output logic [3:0]  sp_pen_out
);

    logic [7:0] spr_ram [0:1023];
    logic [9:0] spr_cpu_addr;
    assign spr_cpu_addr = cpu_addr[9:0];

    always_ff @(posedge clk_sys) begin
        if (sprram_we)
            spr_ram[spr_cpu_addr] <= cpu_din;
        sprram_dout <= spr_ram[spr_cpu_addr];
    end

    logic [3:0] line_buf_0 [0:511];
    logic [3:0] line_buf_1 [0:511];
    logic       buf_sel;
    assign buf_sel = v_cnt[0];

    logic [5:0]  spr_idx;
    logic [4:0]  spr_y_off;
    logic [2:0]  spr_pix_x;
    logic [3:0]  spr_state;
    logic [8:0]  last_v_cnt;
    logic [31:0] spr_gfx_latch1, spr_gfx_latch2;

    logic [7:0]  s_pic, s_flags, s_ypos, s_xpos;
    logic        s_flipx, s_flipy, s_tall;
    logic [10:0] s_code;
    logic [8:0]  s_y_start, s_y_diff;
    logic [8:0]  s_x_base;
    logic [4:0]  s_y_size;

    logic [9:0] idx_pic, idx_flags, idx_ypos, idx_xpos;
    assign idx_pic   = 10'h3C0 + {4'd0, spr_idx};
    assign idx_flags = 10'h000 + {4'd0, spr_idx};
    assign idx_ypos  = 10'h040 + {4'd0, spr_idx};
    assign idx_xpos  = 10'h0C0 + {4'd0, spr_idx};

    always_comb begin
        s_pic   = spr_ram[idx_pic];
        s_flags = spr_ram[idx_flags];
        s_ypos  = spr_ram[idx_ypos];
        s_xpos  = spr_ram[idx_xpos];

        s_flipx = s_flags[4];
        s_flipy = s_flags[5];
        s_tall  = s_flags[3];
        s_code  = {s_flags[2], s_flags[6], s_flags[1], s_pic};
        if (s_tall)
            s_code[0] = 1'b0;

        s_y_size  = s_tall ? 5'd31 : 5'd15;
        s_y_start = (9'd241 - {1'b0, s_ypos}) - (s_tall ? 9'd16 : 9'd0);
        s_y_diff  = v_cnt - s_y_start;
        s_x_base  = {s_flags[0], s_xpos} + 9'd22;
    end

    logic [4:0]  eff_y;
    logic [10:0] eff_code;
    assign eff_y    = s_flipy ? (s_y_size - spr_y_off) : spr_y_off;
    assign eff_code = s_tall ? {s_code[10:1], eff_y[4]} : s_code;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            spr_idx        <= 6'd0;
            spr_y_off      <= 5'd0;
            spr_pix_x      <= 3'd0;
            spr_state      <= 4'd0;
            last_v_cnt     <= 9'h1FF;
            sp_req         <= 1'b0;
            sp_addr        <= 17'd0;
            spr_gfx_latch1 <= 32'd0;
            spr_gfx_latch2 <= 32'd0;
        end else begin
            if (v_cnt != last_v_cnt) begin
                last_v_cnt <= v_cnt;
                spr_idx    <= 6'd0;
                spr_pix_x  <= 3'd0;
                spr_state  <= 4'd1;
            end else begin
                case (spr_state)
                    4'd1: begin
                        if (spr_idx < 6'd48) begin
                            if (s_y_diff <= {4'd0, s_y_size}) begin
                                spr_y_off <= s_y_diff[4:0];
                                spr_state <= 4'd2;
                            end else begin
                                spr_idx <= spr_idx + 6'd1;
                            end
                        end else begin
                            spr_state <= 4'd0;
                        end
                    end
                    4'd2: begin
                        if (sp_req == sp_ack) begin
                            sp_addr   <= 17'h04000 + {3'd0, eff_code, eff_y[3:1]};
                            sp_req    <= ~sp_req;
                            spr_state <= 4'd3;
                        end
                    end
                    4'd3: begin
                        spr_state <= 4'd4;
                    end
                    4'd4: begin
                        if (sp_req == sp_ack) begin
                            spr_gfx_latch1 <= sp_q;
                            sp_addr        <= 17'h08000 + {3'd0, eff_code, eff_y[3:1]};
                            sp_req         <= ~sp_req;
                            spr_state      <= 4'd5;
                        end
                    end
                    4'd5: begin
                        spr_state <= 4'd6;
                    end
                    4'd6: begin
                        if (sp_req == sp_ack) begin
                            spr_gfx_latch2 <= sp_q;
                            spr_pix_x      <= 3'd0;
                            spr_state      <= 4'd7;
                        end
                    end
                    4'd7: begin
                        logic [15:0] w1, w2;
                        logic [7:0]  d1, d2;
                        logic [3:0]  col;
                        logic [8:0]  draw_x;

                        w1 = eff_y[0] ? spr_gfx_latch1[31:16] : spr_gfx_latch1[15:0];
                        w2 = eff_y[0] ? spr_gfx_latch2[31:16] : spr_gfx_latch2[15:0];
                        d1 = spr_pix_x[2] ? w1[15:8] : w1[7:0];
                        d2 = spr_pix_x[2] ? w2[15:8] : w2[7:0];

                        case (spr_pix_x[1:0])
                            2'd0: col = {d1[7], d1[3], d2[7], d2[3]};
                            2'd1: col = {d1[6], d1[2], d2[6], d2[2]};
                            2'd2: col = {d1[5], d1[1], d2[5], d2[1]};
                            2'd3: col = {d1[4], d1[0], d2[4], d2[0]};
                        endcase

                        draw_x = s_flipx ? (s_x_base + 9'd7 - {6'd0, spr_pix_x}) : (s_x_base + {6'd0, spr_pix_x});

                        if (col != 4'd0) begin
                            if (!buf_sel)
                                line_buf_0[draw_x] <= col;
                            else
                                line_buf_1[draw_x] <= col;
                        end

                        if (spr_pix_x == 3'd7) begin
                            spr_idx   <= spr_idx + 6'd1;
                            spr_state <= 4'd1;
                        end else begin
                            spr_pix_x <= spr_pix_x + 3'd1;
                        end
                    end
                    default: spr_state <= 4'd0;
                endcase
            end
        end
    end

    always_ff @(posedge clk_sys) begin
        if (cen_video) begin
            if (!buf_sel) begin
                sp_pen_out        <= line_buf_1[h_cnt];
                line_buf_1[h_cnt] <= 4'd0;
            end else begin
                sp_pen_out        <= line_buf_0[h_cnt];
                line_buf_0[h_cnt] <= 4'd0;
            end
        end
    end

endmodule

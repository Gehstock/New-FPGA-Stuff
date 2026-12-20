module Wiz_Sprites (
    input  logic        clk,
    input  logic        rst_n,
    input  logic [2:0]  core_mod,

    input  logic [8:0]  hcnt,
    input  logic [8:0]  vcnt,
    input  logic        fill_req,
    input  logic [7:0]  fill_line,
    input  logic        fill_buf,

    input  logic        flipx,
    input  logic        flipy,
    input  logic [1:0]  palbank,
    input  logic        sprite_bank,

    output logic [4:0]  spr0_vid_addr,
    input  logic [7:0]  spr0_vid_q,
    output logic [4:0]  spr1_vid_addr,
    input  logic [7:0]  spr1_vid_q,

    output logic [16:2] sp_addr,
    input  logic [31:0] sp_q,

    output logic [7:0]  spr_pix
);

    wire [8:0] lb_ra = {vcnt[0], hcnt[7:0]};
    wire [7:0] lb_q;
    logic [8:0] lb_wa;
    logic [7:0] lb_din;
    logic       lb_we;

    dpram #(9, 8) u_sbuf (
        .clk_a(clk), .enable_a(1'b1), .we_a(lb_we), .addr_a(lb_wa), .din_a(lb_din), .dout_a(),
        .clk_b(clk), .enable_b(1'b1), .we_b(1'b0),  .addr_b(lb_ra), .din_b(8'd0),   .dout_b(lb_q)
    );

    logic [3:0]  sp_state;
    logic        sp_busy, sp_req_d;
    logic        sp_set;
    logic [4:0]  sp_offs;
    logic [7:0]  sp_b0, sp_b1, sp_b2;
    logic [7:0]  sp_sx;
    logic [3:0]  sp_py, sp_px;
    logic [31:0] sp_word;
    logic [3:0]  sp_wait;
    logic [8:0]  sp_clr_x;
    logic [14:0] sp_addr_r;

    wire [7:0] sp_w_b0 = sp_word[7:0];
    wire [7:0] sp_w_b1 = sp_word[15:8];
    wire [7:0] sp_w_b2 = sp_word[23:16];

    assign sp_addr = sp_addr_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sp_state      <= 4'd0;
            sp_busy       <= 1'b0;
            sp_req_d      <= 1'b0;
            sp_set        <= 1'b1;
            sp_offs       <= 5'd28;
            sp_b0         <= 8'd0;
            sp_b1         <= 8'd0;
            sp_b2         <= 8'd0;
            sp_sx         <= 8'd0;
            sp_py         <= 4'd0;
            sp_px         <= 4'd0;
            sp_word       <= 32'd0;
            sp_wait       <= 4'd0;
            sp_clr_x      <= 9'd0;
            lb_we         <= 1'b0;
            lb_wa         <= 9'd0;
            lb_din        <= 8'd0;
            spr0_vid_addr <= 5'd0;
            spr1_vid_addr <= 5'd0;
            sp_addr_r     <= 15'd0;
        end else begin
            lb_we <= 1'b0;
            case (sp_state)
                4'd0: begin
                    if (fill_req != sp_req_d && !sp_busy) begin
                        sp_req_d <= fill_req;
                        sp_busy  <= 1'b1;
                        sp_clr_x <= 9'd0;
                        sp_state <= 4'd1;
                    end
                end
                4'd1: begin
                    lb_wa  <= {fill_buf, sp_clr_x[7:0]};
                    lb_din <= 8'd0;
                    lb_we  <= 1'b1;
                    if (sp_clr_x == 9'd255) begin
                        sp_set   <= 1'b1;
                        sp_offs  <= 5'd28;
                        sp_state <= 4'd2;
                    end else begin
                        sp_clr_x <= sp_clr_x + 9'd1;
                    end
                end
                4'd2: begin
                    if (sp_set) spr1_vid_addr <= sp_offs;
                    else        spr0_vid_addr <= sp_offs;
                    sp_state <= 4'd3;
                end
                4'd3: begin
                    if (sp_set) spr1_vid_addr <= sp_offs + 5'd1;
                    else        spr0_vid_addr <= sp_offs + 5'd1;
                    sp_state <= 4'd4;
                end
                4'd4: begin
                    sp_b0 <= sp_set ? spr1_vid_q : spr0_vid_q;
                    if (sp_set) spr1_vid_addr <= sp_offs + 5'd2;
                    else        spr0_vid_addr <= sp_offs + 5'd2;
                    sp_state <= 4'd5;
                end
                4'd5: begin
                    sp_b1 <= sp_set ? spr1_vid_q : spr0_vid_q;
                    if (sp_set) spr1_vid_addr <= sp_offs + 5'd3;
                    else        spr0_vid_addr <= sp_offs + 5'd3;
                    sp_state <= 4'd6;
                end
                4'd6: begin
                    sp_b2    <= sp_set ? spr1_vid_q : spr0_vid_q;
                    sp_state <= 4'd7;
                end
                4'd7: begin
                    logic [7:0] raw_sx;
                    logic [7:0] sy_adj;
                    logic [7:0] eff_sy;
                    logic [7:0] eff_sx;
                    logic [8:0] dy;

                    raw_sx = sp_set ? spr1_vid_q : spr0_vid_q;

                    if (raw_sx == 8'd0 || sp_b0 == 8'd0) begin
                        sp_state <= 4'd11;
                    end else begin
                        sy_adj = sp_b0;
                        if (!sp_set && (sp_offs <= 5'd8))
                            sy_adj = flipy ? (sp_b0 + 8'd1) : (sp_b0 - 8'd1);

                        eff_sy = flipy ? sy_adj : (8'd240 - sy_adj);
                        eff_sx = flipx ? (8'd240 - raw_sx) : raw_sx;
                        dy     = {1'b0, fill_line} - {1'b0, eff_sy};

                        if (dy < 9'd16) begin
                            sp_sx    <= eff_sx;
                            sp_py    <= flipy ? (4'd15 - dy[3:0]) : dy[3:0];
                            sp_px    <= 4'd0;
                            sp_state <= 4'd8;
                        end else begin
                            sp_state <= 4'd11;
                        end
                    end
                end
                4'd8: begin
                    logic        col_half;
                    logic        row_half;
                    logic [12:0] spr_word_off;

                    col_half     = flipx ? ~sp_px[3] : sp_px[3];
                    row_half     = sp_py[3];
                    spr_word_off = {sp_b1, row_half, col_half, sp_py[2:0]};

                    if (sp_set) begin
                        sp_addr_r <= {1'b0, 1'b0, spr_word_off};
                    end else begin
                        if ((core_mod == 3'd4) && sprite_bank)
                            sp_addr_r <= {1'b1, 1'b0, spr_word_off} + 15'h3000;
                        else
                            sp_addr_r <= {1'b1, 1'b0, spr_word_off};
                    end

                    sp_wait  <= 4'd0;
                    sp_state <= 4'd9;
                end
                4'd9: begin
                    if (sp_wait == 4'd14) begin
                        sp_word  <= sp_q;
                        sp_state <= 4'd10;
                    end else begin
                        sp_wait <= sp_wait + 4'd1;
                    end
                end
                4'd10: begin
                    logic [2:0] bit_idx;
                    logic [2:0] pix;
                    logic [8:0] dst_x;
                        bit_idx = flipx ? sp_px[2:0] : (3'd7 - sp_px[2:0]);
                        pix     = {sp_w_b2[bit_idx], sp_w_b1[bit_idx], sp_w_b0[bit_idx]};
                        dst_x   = {1'b0, sp_sx} + {5'd0, sp_px};
                    if ((dst_x < 9'd256) && (pix != 3'd0)) begin
                        lb_wa  <= {fill_buf, dst_x[7:0]};
                        lb_din <= {palbank, sp_b2[2:0], pix};
                        lb_we  <= 1'b1;
                    end

                    if (sp_px == 4'd15) begin
                        sp_state <= 4'd11;
                    end else if (sp_px == 4'd7) begin
                        sp_px    <= 4'd8;
                        sp_state <= 4'd8;
                    end else begin
                        sp_px <= sp_px + 4'd1;
                    end
                end
                4'd11: begin
                    if (sp_offs == 5'd0) begin
                        if (sp_set) begin
                            sp_set   <= 1'b0;
                            sp_offs  <= 5'd28;
                            sp_state <= 4'd2;
                        end else begin
                            sp_busy  <= 1'b0;
                            sp_state <= 4'd0;
                        end
                    end else begin
                        sp_offs  <= sp_offs - 5'd4;
                        sp_state <= 4'd2;
                    end
                end
                default: ;
            endcase
        end
    end

    assign spr_pix = lb_q;

endmodule

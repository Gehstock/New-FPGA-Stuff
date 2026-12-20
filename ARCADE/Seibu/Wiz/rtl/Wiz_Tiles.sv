module Wiz_Tiles (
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
    input  logic [1:0]  charbank,
    input  logic [1:0]  palbank,

    output logic [9:0]  vram0_vid_addr,
    input  logic [7:0]  vram0_vid_q,
    input  logic [7:0]  cram0_vid_q,
    output logic [5:0]  attr0_vid_addr,
    input  logic [7:0]  attr0_vid_q,

    output logic [9:0]  vram1_vid_addr,
    input  logic [7:0]  vram1_vid_q,
    input  logic [7:0]  cram1_vid_q,
    output logic [5:0]  attr1_vid_addr,
    input  logic [7:0]  attr1_vid_q,

    output logic [14:2] gfx1_addr,
    input  logic [31:0] gfx1_q,
    output logic [15:2] gfx2_addr,
    input  logic [31:0] gfx2_q,

    output logic [7:0]  tile0_pix,
    output logic [7:0]  tile1_pix
);

    wire [8:0] lb_ra = {vcnt[0], hcnt[7:0]};
    wire [7:0] lb0_q, lb1_q;

    logic [8:0] lb0_wa, lb1_wa;
    logic [7:0] lb0_din, lb1_din;
    logic       lb0_we, lb1_we;

    dpram #(9, 8) u_t0buf (
        .clk_a(clk), .enable_a(1'b1), .we_a(lb0_we), .addr_a(lb0_wa), .din_a(lb0_din), .dout_a(),
        .clk_b(clk), .enable_b(1'b1), .we_b(1'b0),   .addr_b(lb_ra),  .din_b(8'd0),    .dout_b(lb0_q)
    );

    dpram #(9, 8) u_t1buf (
        .clk_a(clk), .enable_a(1'b1), .we_a(lb1_we), .addr_a(lb1_wa), .din_a(lb1_din), .dout_a(),
        .clk_b(clk), .enable_b(1'b1), .we_b(1'b0),   .addr_b(lb_ra),  .din_b(8'd0),    .dout_b(lb1_q)
    );

    logic [3:0]  t0_state;
    logic [4:0]  t0_sx;
    logic [7:0]  t0_attr;
    logic [7:0]  t0_code;
    logic [2:0]  t0_py;
    logic [2:0]  t0_px;
    logic [31:0] t0_word;
    logic        t0_busy, t0_req_d;
    logic [3:0]  t0_wait;
    logic [13:0] gfx2_addr_r;

    wire [7:0] t0_b0 = t0_word[7:0];
    wire [7:0] t0_b1 = t0_word[15:8];
    wire [7:0] t0_b2 = t0_word[23:16];

    assign gfx2_addr = gfx2_addr_r;

    logic [1:0] l0_bank;
    always_comb begin
        if (core_mod == 3'd4)
            l0_bank = {charbank[0], charbank[1]};
        else
            l0_bank = {1'b0, charbank[0]};
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            t0_state       <= 4'd0;
            t0_busy        <= 1'b0;
            t0_req_d       <= 1'b0;
            t0_sx          <= 5'd0;
            t0_attr        <= 8'd0;
            t0_code        <= 8'd0;
            t0_py          <= 3'd0;
            t0_px          <= 3'd0;
            t0_word        <= 32'd0;
            t0_wait        <= 4'd0;
            lb0_we         <= 1'b0;
            lb0_wa         <= 9'd0;
            lb0_din        <= 8'd0;
            vram0_vid_addr <= 10'd0;
            attr0_vid_addr <= 6'd0;
            gfx2_addr_r    <= 14'd0;
        end else begin
            lb0_we <= 1'b0;
            case (t0_state)
                4'd0: begin
                    if (fill_req != t0_req_d && !t0_busy) begin
                        t0_req_d <= fill_req;
                        t0_busy  <= 1'b1;
                        t0_sx    <= 5'd0;
                        t0_state <= 4'd1;
                    end
                end
                4'd1: begin
                    attr0_vid_addr <= {t0_sx, 1'b0};
                    t0_state       <= 4'd2;
                end
                4'd2: begin
                    attr0_vid_addr <= {t0_sx, 1'b1};
                    t0_state       <= 4'd3;
                end
                4'd3: begin
                    logic [7:0] y_pos;
                    logic [7:0] sy_t;
                    y_pos          = flipy ? (8'd248 - fill_line) : fill_line;
                    sy_t           = y_pos + attr0_vid_q;
                    t0_py          <= sy_t[2:0];
                    vram0_vid_addr <= {sy_t[7:3], t0_sx};
                    t0_state       <= 4'd4;
                end
                4'd4: begin
                    t0_attr  <= attr0_vid_q;
                    t0_state <= 4'd5;
                end
                4'd5: begin
                    logic [11:0] base_off;
                    logic [11:0] tile_idx;
                    t0_code  <= vram0_vid_q;
                    if (core_mod == 3'd4) begin
                        case (l0_bank)
                            2'd0: base_off = 12'hC00;
                            2'd1: base_off = 12'h000;
                            2'd2: base_off = 12'h100;
                            2'd3: base_off = 12'hD00;
                        endcase
                    end else begin
                        case (l0_bank)
                            2'd0:    base_off = 12'h000;
                            2'd1:    base_off = 12'h100;
                            default: base_off = 12'h000;
                        endcase
                    end

                    tile_idx    = base_off + {4'd0, vram0_vid_q};
                    gfx2_addr_r <= {tile_idx[10:0], t0_py};
                    t0_wait     <= 4'd0;
                    t0_state    <= 4'd6;
                end
                4'd6: begin
                    if (t0_wait == 4'd9) begin
                        t0_word  <= gfx2_q;
                        t0_px    <= 3'd0;
                        t0_state <= 4'd7;
                    end else begin
                        t0_wait <= t0_wait + 4'd1;
                    end
                end
                4'd7: begin
                    logic [2:0] bit_idx;
                    logic [2:0] pix;
                    logic [2:0] col;
                    logic [4:0] dst_col;
                    logic [2:0] dst_px;

                    bit_idx = 3'd7 - t0_px;
                    pix = {t0_b2[bit_idx], t0_b1[bit_idx], t0_b0[bit_idx]};
                    if (core_mod >= 3'd2)
                        col = (t0_attr[2:0] & 3'd4) | (t0_code[1:0]);
                    else
                        col = t0_attr[2:0];

                    dst_col = flipx ? (5'd31 - t0_sx) : t0_sx;
                    dst_px  = flipx ? (3'd7 - t0_px)  : t0_px;

                    lb0_wa  <= {fill_buf, dst_col, dst_px};
                    lb0_din <= {palbank, col, pix};
                    lb0_we  <= 1'b1;

                    if (t0_px == 3'd7) begin
                        if (t0_sx == 5'd31) begin
                            t0_busy  <= 1'b0;
                            t0_state <= 4'd0;
                        end else begin
                            t0_sx    <= t0_sx + 5'd1;
                            t0_state <= 4'd1;
                        end
                    end else begin
                        t0_px <= t0_px + 3'd1;
                    end
                end
                default: ;
            endcase
        end
    end
    logic [3:0]  t1_state;
    logic [4:0]  t1_sx;
    logic [7:0]  t1_attr;
    logic [7:0]  t1_cram;
    logic [2:0]  t1_py;
    logic [2:0]  t1_px;
    logic [31:0] t1_word;
    logic        t1_busy, t1_req_d;
    logic [3:0]  t1_wait;
    logic [12:0] gfx1_addr_r;

    wire [7:0] t1_b0 = t1_word[7:0];
    wire [7:0] t1_b1 = t1_word[15:8];
    wire [7:0] t1_b2 = t1_word[23:16];

    assign gfx1_addr = gfx1_addr_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            t1_state       <= 4'd0;
            t1_busy        <= 1'b0;
            t1_req_d       <= 1'b0;
            t1_sx          <= 5'd0;
            t1_attr        <= 8'd0;
            t1_cram        <= 8'd0;
            t1_py          <= 3'd0;
            t1_px          <= 3'd0;
            t1_word        <= 32'd0;
            t1_wait        <= 4'd0;
            lb1_we         <= 1'b0;
            lb1_wa         <= 9'd0;
            lb1_din        <= 8'd0;
            vram1_vid_addr <= 10'd0;
            attr1_vid_addr <= 6'd0;
            gfx1_addr_r    <= 13'd0;
        end else begin
            lb1_we <= 1'b0;
            case (t1_state)
                4'd0: begin
                    if (fill_req != t1_req_d && !t1_busy) begin
                        t1_req_d <= fill_req;
                        t1_busy  <= 1'b1;
                        t1_sx    <= 5'd0;
                        t1_state <= 4'd1;
                    end
                end
                4'd1: begin
                    attr1_vid_addr <= {t1_sx, 1'b0};
                    t1_state       <= 4'd2;
                end
                4'd2: begin
                    attr1_vid_addr <= {t1_sx, 1'b1};
                    t1_state       <= 4'd3;
                end
                4'd3: begin
                    logic [7:0] y_pos;
                    logic [7:0] sy_t;
                    y_pos          = flipy ? (8'd248 - fill_line) : fill_line;
                    sy_t           = y_pos + attr1_vid_q;
                    t1_py          <= sy_t[2:0];
                    vram1_vid_addr <= {sy_t[7:3], t1_sx};
                    t1_state       <= 4'd4;
                end
                4'd4: begin
                    t1_attr  <= attr1_vid_q;
                    t1_state <= 4'd5;
                end
                4'd5: begin
                    logic [9:0] base_off1;
                    t1_cram     <= cram1_vid_q;
                    base_off1   = charbank[1] ? 10'h100 : 10'h000;
                    gfx1_addr_r <= {(base_off1 + {2'd0, vram1_vid_q}), t1_py};
                    t1_wait     <= 4'd0;
                    t1_state    <= 4'd6;
                end
                4'd6: begin
                    if (t1_wait == 4'd9) begin
                        t1_word  <= gfx1_q;
                        t1_px    <= 3'd0;
                        t1_state <= 4'd7;
                    end else begin
                        t1_wait <= t1_wait + 4'd1;
                    end
                end
                4'd7: begin
                    logic [2:0] bit_idx;
                    logic [2:0] pix;
                    logic [2:0] col;
                    logic [4:0] dst_col;
                    logic [2:0] dst_px;

                    bit_idx = 3'd7 - t1_px;
                    pix = {t1_b2[bit_idx], t1_b1[bit_idx], t1_b0[bit_idx]};
                    if (core_mod >= 3'd2)
                        col = t1_cram[2:0];
                    else
                        col = t1_attr[2:0];

                    dst_col = flipx ? (5'd31 - t1_sx) : t1_sx;
                    dst_px  = flipx ? (3'd7 - t1_px)  : t1_px;

                    lb1_wa  <= {fill_buf, dst_col, dst_px};
                    lb1_din <= {palbank, col, pix};
                    lb1_we  <= 1'b1;

                    if (t1_px == 3'd7) begin
                        if (t1_sx == 5'd31) begin
                            t1_busy  <= 1'b0;
                            t1_state <= 4'd0;
                        end else begin
                            t1_sx    <= t1_sx + 5'd1;
                            t1_state <= 4'd1;
                        end
                    end else begin
                        t1_px <= t1_px + 3'd1;
                    end
                end
                default: ;
            endcase
        end
    end

    assign tile0_pix = lb0_q;
    assign tile1_pix = lb1_q;

endmodule

module Jedi_Tiles (
    input  logic        clk_sys,
    input  logic        cen_video,
    input  logic        reset,
    input  logic        ioctl_download,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [8:0]  h_cnt,
    input  logic [8:0]  v_cnt,
    input  logic        hblank,
    input  logic        vblank,
    input  logic [8:0]  vscroll,
    input  logic [8:0]  hscroll,
    input  logic        foreground_bank,
    input  logic [1:0]  smoothing_sel,

    input  logic [10:0] cpu_addr,
    input  logic [7:0]  cpu_din,
    input  logic        bgram_we,
    output logic [7:0]  bgram_dout,
    input  logic        fgram_we,
    output logic [7:0]  fgram_dout,

    output logic        bg_req,
    input  logic        bg_ack,
    output logic [18:2] bg_addr,
    input  logic [31:0] bg_q,

    output logic [3:0]  bg_pen_out,
    output logic [1:0]  tx_pen_out
);

    logic tx_gfx_we;
    assign tx_gfx_we = ioctl_download && ioctl_wr && (ioctl_addr >= 25'h04C000) && (ioctl_addr < 25'h04E000);

    logic prom1_we, prom2_we;
    assign prom1_we = ioctl_download && ioctl_wr && (ioctl_addr >= 25'h04E000) && (ioctl_addr < 25'h04E400);
    assign prom2_we = ioctl_download && ioctl_wr && (ioctl_addr >= 25'h04E800) && (ioctl_addr < 25'h04EC00);

    logic [10:0] fg_vid_addr;
    logic [7:0]  fg_vid_q;

    dpram #(11, 8) fg_ram_inst (
        .clk_a    ( clk_sys     ),
        .enable_a ( 1'b1        ),
        .we_a     ( fgram_we    ),
        .addr_a   ( cpu_addr    ),
        .din_a    ( cpu_din     ),
        .dout_a   ( fgram_dout  ),
        .clk_b    ( clk_sys     ),
        .enable_b ( 1'b1        ),
        .we_b     ( 1'b0        ),
        .addr_b   ( fg_vid_addr ),
        .din_b    ( 8'h00       ),
        .dout_b   ( fg_vid_q    )
    );

    logic [9:0] bg_vid_addr;
    logic [7:0] bg_lo_cpu_q, bg_hi_cpu_q;
    logic [7:0] bg_lo_vid_q, bg_hi_vid_q;

    dpram #(10, 8) bg_ram_lo (
        .clk_a    ( clk_sys                   ),
        .enable_a ( 1'b1                      ),
        .we_a     ( bgram_we && !cpu_addr[10] ),
        .addr_a   ( cpu_addr[9:0]             ),
        .din_a    ( cpu_din                   ),
        .dout_a   ( bg_lo_cpu_q               ),
        .clk_b    ( clk_sys                   ),
        .enable_b ( 1'b1                      ),
        .we_b     ( 1'b0                      ),
        .addr_b   ( bg_vid_addr               ),
        .din_b    ( 8'h00                     ),
        .dout_b   ( bg_lo_vid_q               )
    );

    dpram #(10, 8) bg_ram_hi (
        .clk_a    ( clk_sys                   ),
        .enable_a ( 1'b1                      ),
        .we_a     ( bgram_we &&  cpu_addr[10] ),
        .addr_a   ( cpu_addr[9:0]             ),
        .din_a    ( cpu_din                   ),
        .dout_a   ( bg_hi_cpu_q               ),
        .clk_b    ( clk_sys                   ),
        .enable_b ( 1'b1                      ),
        .we_b     ( 1'b0                      ),
        .addr_b   ( bg_vid_addr               ),
        .din_b    ( 8'h00                     ),
        .dout_b   ( bg_hi_vid_q               )
    );

    assign bgram_dout = cpu_addr[10] ? bg_hi_cpu_q : bg_lo_cpu_q;

    logic [12:0] tx_gfx_addr;
    logic [7:0]  tx_gfx_q;

    spram #(13, 8) tx_gfx_rom (
        .clk    ( clk_sys                                    ),
        .enable ( 1'b1                                       ),
        .addr   ( tx_gfx_we ? ioctl_addr[12:0] : tx_gfx_addr ),
        .din    ( ioctl_dout                                 ),
        .we     ( tx_gfx_we                                  ),
        .dout   ( tx_gfx_q                                   )
    );

    logic [8:0] scr_x;
    assign scr_x       = h_cnt - 9'd24;
    assign fg_vid_addr = {v_cnt[7:3], scr_x[8:3]};

    logic [8:0] tx_code;
    assign tx_code     = {foreground_bank, fg_vid_q};
    assign tx_gfx_addr = {tx_code, v_cnt[2:0], scr_x[2]};

    logic [7:0] row_buf_q;
    logic [3:0] bg_col_raw;
    logic [7:0] row_buf_wr_addr;
    logic [7:0] row_buf_wr_data;
    logic       row_buf_we;

    dpram #(8, 8) row_raw_buf_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( row_buf_we      ),
        .addr_a   ( row_buf_wr_addr ),
        .din_a    ( row_buf_wr_data ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( scr_x[8:1]      ),
        .din_b    ( 8'h00           ),
        .dout_b   ( row_buf_q       )
    );

    assign bg_col_raw = row_buf_q[3:0];

    logic [8:0]  v_cnt_next, sy, fetch_sx;
    logic [4:0]  fetch_tile_cnt;
    logic [2:0]  fetch_pix_cnt;
    logic [3:0]  fetch_state;
    logic [8:0]  last_fetch_v;
    logic [31:0] f_rom0, f_rom1;
    logic [10:0] f_code;
    logic        f_flipx;

    assign v_cnt_next  = (v_cnt == 9'd261) ? 9'd0 : (v_cnt + 9'd1);
    assign sy          = v_cnt_next + vscroll;
    assign fetch_sx    = hscroll + {fetch_tile_cnt, 4'd0};
    assign bg_vid_addr = {sy[8:4], fetch_sx[8:4]};

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            bg_req          <= 1'b0;
            bg_addr         <= 17'd0;
            fetch_tile_cnt  <= 5'd0;
            fetch_pix_cnt   <= 3'd0;
            fetch_state     <= 4'd0;
            last_fetch_v    <= 9'h1FF;
            f_rom0          <= 32'd0;
            f_rom1          <= 32'd0;
            f_code          <= 11'd0;
            f_flipx         <= 1'b0;
            row_buf_wr_addr <= 8'd0;
            row_buf_wr_data <= 8'd0;
            row_buf_we      <= 1'b0;
        end else begin
            row_buf_we <= 1'b0;
            if ((h_cnt == 9'd320) && (v_cnt_next != last_fetch_v)) begin
                last_fetch_v   <= v_cnt_next;
                fetch_tile_cnt <= 5'd0;
                fetch_state    <= 4'd1;
            end else begin
                case (fetch_state)
                    4'd1: begin
                        fetch_state <= 4'd2;
                    end
                    4'd2: begin
                        f_code      <= {bg_hi_vid_q[1], bg_hi_vid_q[3], bg_hi_vid_q[0], bg_lo_vid_q};
                        f_flipx     <= bg_hi_vid_q[2];
                        fetch_state <= 4'd3;
                    end
                    4'd3: begin
                        if (bg_req == bg_ack) begin
                            bg_addr     <= {4'b0000, f_code, sy[3:2]};
                            bg_req      <= ~bg_req;
                            fetch_state <= 4'd4;
                        end
                    end
                    4'd4: begin
                        fetch_state <= 4'd5;
                    end
                    4'd5: begin
                        if (bg_req == bg_ack) begin
                            f_rom0      <= bg_q;
                            bg_addr     <= {4'b0001, f_code, sy[3:2]};
                            bg_req      <= ~bg_req;
                            fetch_state <= 4'd6;
                        end
                    end
                    4'd6: begin
                        fetch_state <= 4'd7;
                    end
                    4'd7: begin
                        if (bg_req == bg_ack) begin
                            f_rom1        <= bg_q;
                            fetch_pix_cnt <= 3'd0;
                            fetch_state   <= 4'd8;
                        end
                    end
                    4'd8: begin
                        logic [15:0] w0, w1;
                        logic [7:0]  d1, d2;
                        logic [3:0]  pcol;
                        logic [2:0]  eff_px;

                        eff_px = f_flipx ? (3'd7 - fetch_pix_cnt) : fetch_pix_cnt;
                        w0     = sy[1] ? f_rom0[31:16] : f_rom0[15:0];
                        w1     = sy[1] ? f_rom1[31:16] : f_rom1[15:0];
                        d1     = eff_px[2] ? w0[15:8] : w0[7:0];
                        d2     = eff_px[2] ? w1[15:8] : w1[7:0];

                        case (eff_px[1:0])
                            2'd0: pcol = {d1[7], d1[3], d2[7], d2[3]};
                            2'd1: pcol = {d1[6], d1[2], d2[6], d2[2]};
                            2'd2: pcol = {d1[5], d1[1], d2[5], d2[1]};
                            2'd3: pcol = {d1[4], d1[0], d2[4], d2[0]};
                        endcase

                        row_buf_wr_addr <= {fetch_tile_cnt, fetch_pix_cnt} - {5'd0, hscroll[3:1]};
                        row_buf_wr_data <= {pcol, pcol};
                        row_buf_we      <= 1'b1;

                        if (fetch_pix_cnt == 3'd7) begin
                            if (fetch_tile_cnt == 5'd20) begin
                                fetch_state <= 4'd0;
                            end else begin
                                fetch_tile_cnt <= fetch_tile_cnt + 5'd1;
                                fetch_state    <= 4'd1;
                            end
                        end else begin
                            fetch_pix_cnt <= fetch_pix_cnt + 3'd1;
                        end
                    end
                    default: fetch_state <= 4'd0;
                endcase
            end
        end
    end

    logic [2:0] sub_cnt;
    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset)
            sub_cnt <= 3'd0;
        else if (cen_video)
            sub_cnt <= 3'd0;
        else
            sub_cnt <= sub_cnt + 3'd1;
    end

    logic [3:0] bg_col_reg;
    logic [3:0] bg_last_col;
    logic [3:0] prev_line_col;
    logic [7:0] line_buf_q;
    logic [9:0] prom1_addr, prom2_addr;
    logic [7:0] prom1_q, prom2_q;
    logic       pix_odd;

    assign pix_odd    = scr_x[0];
    assign prom1_addr = {smoothing_sel, bg_last_col, bg_col_reg};
    assign prom1_addr = {smoothing_sel, bg_last_col, bg_col_reg};
    assign prom2_addr = {smoothing_sel, prev_line_col, pix_odd ? bg_col_reg : prom1_q[3:0]};

    spram #(10, 8) smooth_prom1 (
        .clk    ( clk_sys                                 ),
        .enable ( 1'b1                                    ),
        .addr   ( prom1_we ? ioctl_addr[9:0] : prom1_addr ),
        .din    ( ioctl_dout                              ),
        .we     ( prom1_we                                ),
        .dout   ( prom1_q                                 )
    );

    spram #(10, 8) smooth_prom2 (
        .clk    ( clk_sys                                 ),
        .enable ( 1'b1                                    ),
        .addr   ( prom2_we ? ioctl_addr[9:0] : prom2_addr ),
        .din    ( ioctl_dout                              ),
        .we     ( prom2_we                                ),
        .dout   ( prom2_q                                 )
    );

    logic [3:0] line_buf_din;
    logic       line_buf_we;

    assign line_buf_din = vblank ? 4'd0 : (pix_odd ? bg_col_reg : prom1_q[3:0]);
    assign line_buf_we  = (sub_cnt == 3'd4) && !hblank;

    dpram #(9, 8) bg_line_buf (
        .clk_a    ( clk_sys              ),
        .enable_a ( 1'b1                 ),
        .we_a     ( line_buf_we          ),
        .addr_a   ( scr_x                ),
        .din_a    ( {4'd0, line_buf_din} ),
        .dout_a   (                      ),
        .clk_b    ( clk_sys              ),
        .enable_b ( 1'b1                 ),
        .we_b     ( 1'b0                 ),
        .addr_b   ( scr_x                ),
        .din_b    ( 8'h00                ),
        .dout_b   ( line_buf_q           )
    );

    logic [1:0] tx_pix_comb;
    always_comb begin
        case (scr_x[1:0])
            2'd0: tx_pix_comb = tx_gfx_q[7:6];
            2'd1: tx_pix_comb = tx_gfx_q[5:4];
            2'd2: tx_pix_comb = tx_gfx_q[3:2];
            2'd3: tx_pix_comb = tx_gfx_q[1:0];
        endcase
    end

    logic [3:0] bg_pen_stage;
    logic [1:0] tx_pen_stage;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            bg_col_reg    <= 4'd0;
            bg_last_col   <= 4'd0;
            prev_line_col <= 4'd0;
            bg_pen_stage  <= 4'd0;
            tx_pen_stage  <= 2'd0;
            bg_pen_out    <= 4'd0;
            tx_pen_out    <= 2'd0;
        end else begin
            if (sub_cnt == 3'd1) begin
                bg_col_reg    <= bg_col_raw;
                prev_line_col <= line_buf_q[3:0];
            end
            if (sub_cnt == 3'd4) begin
                tx_pen_stage <= tx_pix_comb;
                bg_pen_stage <= prom2_q[3:0];
            end
            if (sub_cnt == 3'd6) begin
                if (hblank)
                    bg_last_col <= 4'd0;
                else if (pix_odd)
                    bg_last_col <= bg_col_reg;
            end
            if (cen_video) begin
                bg_pen_out <= bg_pen_stage;
                tx_pen_out <= tx_pen_stage;
            end
        end
    end

endmodule

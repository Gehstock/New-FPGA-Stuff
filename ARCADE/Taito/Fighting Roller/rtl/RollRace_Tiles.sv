module RollRace_Tiles (
    input  logic        clk_sys,
    input  logic        cen_video,

    input  logic        ioctl_clk,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [9:0]  vram_addr,
    input  logic [7:0]  vram_din,
    input  logic        vram_we,
    output logic [7:0]  vram_dout,

    input  logic [6:0]  cram_addr,
    input  logic [7:0]  cram_din,
    input  logic        cram_we,
    output logic [7:0]  cram_dout,

    input  logic [8:0]  hcnt,
    input  logic [7:0]  x_pos,
    input  logic [7:0]  y_pos,

    input  logic [4:0]  bkgpage,
    input  logic        bkgflip,
    input  logic [1:0]  chrbank,
    input  logic [7:0]  bkgcol,
    input  logic        flipy,
    input  logic        flipx,

    output logic [17:0] tile_rom_addr,
    input  logic [7:0]  tile_rom_data,

    output logic [14:0] road_lay_addr,
    input  logic [7:0]  road_lay_data,

    output logic [7:0]  fg_out,
    output logic [7:0]  bg_out
);

    logic        bg_we_p0, bg_we_p1, bg_we_p2;
    logic [12:0] bg_rom_b_addr;
    logic [7:0]  bg_rom_q0, bg_rom_q1, bg_rom_q2;

    assign bg_we_p0 = ioctl_downl && ioctl_wr && (ioctl_addr >= 25'h18000) && (ioctl_addr < 25'h1A000);
    assign bg_we_p1 = ioctl_downl && ioctl_wr && (ioctl_addr >= 25'h1A000) && (ioctl_addr < 25'h1C000);
    assign bg_we_p2 = ioctl_downl && ioctl_wr && (ioctl_addr >= 25'h1C000) && (ioctl_addr < 25'h1E000);

    dpram #(13, 8) bg_rom_p0 (
        .clk_a    ( ioctl_clk           ),
        .enable_a ( 1'b1              ),
        .we_a     ( bg_we_p0          ),
        .addr_a   ( ioctl_addr[12:0]  ),
        .din_a    ( ioctl_dout        ),
        .dout_a   (),
        .clk_b    ( clk_sys           ),
        .enable_b ( 1'b1              ),
        .we_b     ( 1'b0              ),
        .addr_b   ( bg_rom_b_addr     ),
        .din_b    ( 8'd0              ),
        .dout_b   ( bg_rom_q0         )
    );

    dpram #(13, 8) bg_rom_p1 (
        .clk_a    ( ioctl_clk           ),
        .enable_a ( 1'b1              ),
        .we_a     ( bg_we_p1          ),
        .addr_a   ( ioctl_addr[12:0]  ),
        .din_a    ( ioctl_dout        ),
        .dout_a   (),
        .clk_b    ( clk_sys           ),
        .enable_b ( 1'b1              ),
        .we_b     ( 1'b0              ),
        .addr_b   ( bg_rom_b_addr     ),
        .din_b    ( 8'd0              ),
        .dout_b   ( bg_rom_q1         )
    );

    dpram #(13, 8) bg_rom_p2 (
        .clk_a    ( ioctl_clk           ),
        .enable_a ( 1'b1              ),
        .we_a     ( bg_we_p2          ),
        .addr_a   ( ioctl_addr[12:0]  ),
        .din_a    ( ioctl_dout        ),
        .dout_a   (),
        .clk_b    ( clk_sys           ),
        .enable_b ( 1'b1              ),
        .we_b     ( 1'b0              ),
        .addr_b   ( bg_rom_b_addr     ),
        .din_b    ( 8'd0              ),
        .dout_b   ( bg_rom_q2         )
    );

    logic [6:0] cram_b_addr;
    logic [7:0] cram_b_q;

    dpram #(7, 8) cram_inst (
        .clk_a    ( clk_sys     ),
        .enable_a ( 1'b1        ),
        .we_a     ( cram_we     ),
        .addr_a   ( cram_addr   ),
        .din_a    ( cram_din    ),
        .dout_a   ( cram_dout   ),
        .clk_b    ( clk_sys     ),
        .enable_b ( 1'b1        ),
        .we_b     ( 1'b0        ),
        .addr_b   ( cram_b_addr ),
        .din_b    ( 8'd0        ),
        .dout_b   ( cram_b_q    )
    );

    logic [9:0] vram_b_addr;
    logic [7:0] vram_b_q;

    dpram #(10, 8) vram_inst (
        .clk_a    ( clk_sys     ),
        .enable_a ( 1'b1        ),
        .we_a     ( vram_we     ),
        .addr_a   ( vram_addr   ),
        .din_a    ( vram_din    ),
        .dout_a   ( vram_dout   ),
        .clk_b    ( clk_sys     ),
        .enable_b ( 1'b1        ),
        .we_b     ( 1'b0        ),
        .addr_b   ( vram_b_addr ),
        .din_b    ( 8'd0        ),
        .dout_b   ( vram_b_q    )
    );

    logic        tlb_we_a;
    logic [8:0]  tlb_addr_a;
    logic [15:0] tlb_din_a;
    logic [15:0] tlb_dout_b;

    dpram #(9, 16) tile_linebuf_inst (
        .clk_a    ( clk_sys           ),
        .enable_a ( 1'b1              ),
        .we_a     ( tlb_we_a          ),
        .addr_a   ( tlb_addr_a        ),
        .din_a    ( tlb_din_a         ),
        .dout_a   (),
        .clk_b    ( clk_sys           ),
        .enable_b ( 1'b1              ),
        .we_b     ( 1'b0              ),
        .addr_b   ( {y_pos[0], x_pos} ),
        .din_b    ( 16'd0             ),
        .dout_b   ( tlb_dout_b        )
    );

    assign fg_out = tlb_dout_b[15:8];
    assign bg_out = tlb_dout_b[7:0];

    logic [7:0] render_y;
    assign render_y = y_pos + 8'd1;

    logic [5:0] t_state;
    logic [4:0] col_idx;
    logic [2:0] pix_idx;

    logic [7:0] fg_x;
    logic [7:0] fg_scroll_val;
    logic [7:0] fg_color_attr;
    logic [7:0] y_flipped;
    logic [7:0] fg_y;
    logic [2:0] fg_py;
    logic [2:0] fg_px;

    logic [4:0] bg_sx;
    logic [4:0] bg_sy;
    logic [4:0] bg_row;
    logic [2:0] bg_py;
    logic [2:0] bg_px;

    logic [7:0] road_lo_reg;
    logic [7:0] road_hi_reg;
    logic [9:0] bg_tile_code;

    logic [7:0] fg_p0, fg_p1, fg_p2;

    assign fg_x         = flipx ? (8'd255 - {col_idx, pix_idx}) : {col_idx, pix_idx};
    assign y_flipped    = flipx ? (8'd255 - render_y) : render_y;
    assign fg_y         = y_flipped + fg_scroll_val;
    assign fg_py        = flipx ? fg_y[2:0] : ~fg_y[2:0];
    assign fg_px        = 3'd7 - fg_x[2:0];

    assign bg_sx        = flipx ? (5'd31 - col_idx) : col_idx;
    assign bg_sy        = flipy ? (5'd31 - render_y[7:3]) : render_y[7:3];
    assign bg_row       = (!bkgflip) ? (5'd31 - bg_sy) : bg_sy;
    assign bg_py        = (bkgflip ^ flipy) ? render_y[2:0] : ~render_y[2:0];
    assign bg_px        = flipx ? pix_idx : (3'd7 - pix_idx);
    assign bg_tile_code = {road_hi_reg[7:6], road_lo_reg};

    logic [2:0] fg_pix;
    logic [2:0] bg_pix;
    assign fg_pix = {fg_p2[fg_px], fg_p1[fg_px], fg_p0[fg_px]};
    assign bg_pix = {bg_rom_q0[bg_px], bg_rom_q1[bg_px], bg_rom_q2[bg_px]};

    always_ff @(posedge clk_sys) begin
        tlb_we_a <= 1'b0;

        if (cen_video && (hcnt == 9'd0)) begin
            col_idx <= 5'd0;
            pix_idx <= 3'd0;
            t_state <= 6'd1;
        end else begin
            case (t_state)
                6'd0: begin
                end
                6'd1: begin
                    cram_b_addr   <= {fg_x[7:3], 1'b0};
                    road_lay_addr <= {bkgpage, bg_row, bg_sx};
                    t_state       <= 6'd2;
                end
                6'd3: begin
                    fg_scroll_val <= cram_b_q;
                    cram_b_addr   <= {fg_x[7:3], 1'b1};
                    t_state       <= 6'd4;
                end
                6'd5: begin
                    fg_color_attr <= cram_b_q;
                    vram_b_addr   <= {fg_y[7:3], fg_x[7:3]};
                    t_state       <= 6'd6;
                end
                6'd7: begin
                    tile_rom_addr <= 18'h0A000 + {3'd0, 2'd0, chrbank, vram_b_q, fg_py};
                    t_state       <= 6'd8;
                end
                6'd11: begin
                    road_lo_reg   <= road_lay_data;
                    road_lay_addr <= {bkgpage, bg_row, bg_sx} + 15'h4000;
                    t_state       <= 6'd12;
                end
                6'd15: begin
                    fg_p2         <= tile_rom_data;
                    tile_rom_addr <= 18'h0A000 + {3'd0, 2'd1, chrbank, vram_b_q, fg_py};
                    t_state       <= 6'd16;
                end
                6'd21: begin
                    road_hi_reg   <= road_lay_data;
                    t_state       <= 6'd22;
                end
                6'd23: begin
                    fg_p1         <= tile_rom_data;
                    tile_rom_addr <= 18'h0A000 + {3'd0, 2'd2, chrbank, vram_b_q, fg_py};
                    bg_rom_b_addr <= {bg_tile_code, bg_py};
                    t_state       <= 6'd24;
                end
                6'd31: begin
                    fg_p0   <= tile_rom_data;
                    pix_idx <= 3'd0;
                    t_state <= 6'd32;
                end
                6'd32: begin
                    tlb_we_a   <= 1'b1;
                    tlb_addr_a <= {render_y[0], col_idx, pix_idx};
                    tlb_din_a  <= {fg_color_attr[4:0], fg_pix, bkgcol[4:0], bg_pix};
                    if (pix_idx == 3'd7) begin
                        pix_idx <= 3'd0;
                        if (col_idx == 5'd31) begin
                            t_state <= 6'd0;
                        end else begin
                            col_idx <= col_idx + 5'd1;
                            t_state <= 6'd1;
                        end
                    end else begin
                        pix_idx <= pix_idx + 3'd1;
                    end
                end
                default: begin
                    t_state <= t_state + 6'd1;
                end
            endcase
        end
    end

endmodule

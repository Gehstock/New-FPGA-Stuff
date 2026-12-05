module ZeroHour_sprite (
    input  wire        clk_vid,
    input  wire        ce_pix,
    input  wire        rst_n,
    input  wire        core_mod,
    input  wire        gfxbank,
    input  wire        flip_screen,

    input  wire        ioctl_wr,
    input  wire [24:0] ioctl_addr,
    input  wire [7:0]  ioctl_dout,
    input  wire [7:0]  ioctl_index,

    input  wire [8:0]  h_cnt,
    input  wire [8:0]  v_cnt,
    output reg  [9:0]  sram_addr,
    input  wire [7:0]  sram_data,
    output wire [16:2] sp_rom_addr,
    input  wire [31:0] sp_rom_data,
    output wire [5:0]  sp_pix_out
);

    assign sp_rom_addr = 15'h0E00;

    reg [7:0] sp_bram [0:8191];

    always @(posedge ioctl_wr) begin
        if (ioctl_index == 8'd0) begin
            if ((ioctl_addr >= 25'h3800) && (ioctl_addr < 25'h5800)) begin
                sp_bram[ioctl_addr[12:0] - 13'd6144] <= ioctl_dout;
            end
        end
    end

    reg [5:0] line_buf [0:511];

    wire       buf_sel = v_cnt[0:0];
    wire [7:0] vis_x   = h_cnt[7:0] - 8'd8;
    wire [7:0] rd_x    = flip_screen ? ~vis_x : vis_x;

    assign sp_pix_out = ((h_cnt < 9'd8) || (h_cnt >= 9'd248)) ? 6'd0 : line_buf[{~buf_sel, rd_x}];

    reg [4:0] state;
    reg [4:0] blk_idx;
    reg [2:0] sub_idx;
    reg [7:0] b0, b1, b2, b3;
    reg [4:0] draw_x;
    reg [7:0] clr_x;

    wire [8:0] next_v   = (v_cnt == 9'd261) ? 9'd0 : (v_cnt + 9'd1);
    wire [7:0] cur_y    = flip_screen ? ~next_v[7:0] : next_v[7:0];
    wire [7:0] base_y   = {blk_idx, 3'd0} + {5'd0, b0[2:0]} - 8'd16;
    wire [7:0] dy       = cur_y - base_y;

    wire [1:0] sp_size  = b0[4:3];
    wire [4:0] sp_w     = (sp_size == 2'd1) ? 5'd8 :
                          (sp_size == 2'd2) ? 5'd16 :
                          (sp_size == 2'd3) ? 5'd24 : 5'd0;
    wire [4:0] sp_h     = sp_w;

    wire       y_hit    = b0[7:7] && (sp_size != 2'd0) && (dy < {3'd0, sp_h});
    wire [3:0] sp_col   = {b2[5:5], b2[2:0]};

    // 8x8 Sprites
    wire [8:0]  code8   = {gfxbank, b1[7:0]};
    wire [12:0] raw8    = {code8, 3'd7 - dy[2:0], draw_x[2:2]};
    wire [12:0] addr8   = {raw8[12:6], raw8[3:1], raw8[5:4], raw8[0:0]};

    // 16x16 Sprites
    wire [4:0]  code16  = {gfxbank, b1[7:4]};
    wire [4:0]  row16   = dy[3:3] ? (5'd7 - {2'd0, dy[2:0]}) : (5'd23 - {2'd0, dy[2:0]});
    wire [12:0] addr16  = {code16, 8'd0} + {5'd0, row16, 3'd0} + (draw_x[3:3] ? 13'd70 : 13'd6) + {12'd0, draw_x[2:2]};

    // 24x24 Sprites
    wire [4:0]  code24  = {gfxbank, b1[7:4]};
    wire [4:0]  row24   = (dy < 8'd8)  ? (5'd23 - {2'd0, dy[2:0]}) :
                          (dy < 8'd16) ? (5'd15 - {2'd0, dy[2:0]}) :
                                         (5'd7  - {2'd0, dy[2:0]});
    wire [12:0] addr24  = {code24, 8'd0} + {5'd0, row24, 3'd0} + {10'd0, draw_x[4:2]};

    // 16x16bis Sprites
    wire [5:0]  code16b = {gfxbank, b1[7:3]};
    wire [3:0]  row16b  = dy[3:3] ? (4'd7 - {1'd0, dy[2:0]}) : (4'd15 - {1'd0, dy[2:0]});
    wire [12:0] addr16b = {code16b, 7'd0} + {6'd0, row16b, 3'd0}
                        + (b1[1:1] ? 13'd4 : 13'd0)
                        + {11'd0, draw_x[3:2]};
    wire [12:0] raw_byte_addr = (sp_size == 2'd1) ? addr8 :
                                (sp_size == 2'd2) ? (b0[5:5] ? addr16b : addr16) :
                                                    addr24;

    reg [7:0] cur_byte;
    always @(posedge clk_vid) begin
        cur_byte <= sp_bram[{core_mod & raw_byte_addr[12], raw_byte_addr[11:0]}];
    end

    wire [1:0]  final_pix     = (draw_x[1:0] == 2'd0) ? {cur_byte[6], cur_byte[7]} :
                                (draw_x[1:0] == 2'd1) ? {cur_byte[4], cur_byte[5]} :
                                (draw_x[1:0] == 2'd2) ? {cur_byte[2], cur_byte[3]} :
                                                        {cur_byte[0], cur_byte[1]};

    wire [7:0]  wr_x          = flip_screen ? (b3 + {3'd0, sp_w - 5'd1 - draw_x}) : (b3 + {3'd0, draw_x});

    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n) begin
            state     <= 5'd0;
            blk_idx   <= 5'd31;
            sub_idx   <= 3'd0;
            sram_addr <= 10'd0;
            draw_x    <= 5'd0;
            clr_x     <= 8'd0;
        end else begin
            if (ce_pix && (h_cnt == 9'd0)) begin
                state   <= 5'd1;
                clr_x   <= 8'd0;
                blk_idx <= 5'd31;
                sub_idx <= 3'd0;
            end else begin
                case (state)
    5'd1: begin
        line_buf[{buf_sel, clr_x[6:0], 1'b0}] <= 6'd0;
        line_buf[{buf_sel, clr_x[6:0], 1'b1}] <= 6'd0;
        if (clr_x == 8'd127) begin
            sram_addr <= {blk_idx, 3'd0, 2'd0};
            state     <= 5'd2;
        end else begin
            clr_x <= clr_x + 8'd1;
        end
    end

                    5'd2: begin
                        state <= 5'd3;
                    end
                    5'd3: begin
                        if (sram_data == 8'd0) begin
                            if (sub_idx == 3'd0) begin
                                if (blk_idx == 5'd0) state <= 5'd0;
                                else begin
                                    blk_idx   <= blk_idx - 5'd1;
                                    sub_idx   <= 3'd0;
                                    sram_addr <= {blk_idx - 5'd1, 5'd0};
                                    state     <= 5'd2;
                                end
                            end else begin
                                sub_idx   <= sub_idx - 3'd1;
                                sram_addr <= {blk_idx, sub_idx - 3'd1, 2'd0};
                                state     <= 5'd4;
                            end
                        end else if (sub_idx == 3'd7) begin
                            sram_addr <= {blk_idx, 3'd7, 2'd0};
                            state     <= 5'd4;
                        end else begin
                            sub_idx   <= sub_idx + 3'd1;
                            sram_addr <= {blk_idx, sub_idx + 3'd1, 2'd0};
                            state     <= 5'd2;
                        end
                    end
                    5'd4: begin
                        sram_addr <= {blk_idx, sub_idx, 2'd1};
                        state     <= 5'd5;
                    end
                    5'd5: begin
                        b0        <= sram_data;
                        sram_addr <= {blk_idx, sub_idx, 2'd2};
                        state     <= 5'd6;
                    end
                    5'd6: begin
                        b1        <= sram_data;
                        sram_addr <= {blk_idx, sub_idx, 2'd3};
                        state     <= 5'd7;
                    end
                    5'd7: begin
                        b2    <= sram_data;
                        state <= 5'd8;
                    end
                    5'd8: begin
                        b3    <= sram_data;
                        state <= 5'd9;
                    end
                    5'd9: begin
                        if (y_hit) begin
                            draw_x <= 5'd0;
                            state  <= 5'd10;
                        end else begin
                            state <= 5'd14;
                        end
                    end
                    5'd10: begin
                        state <= 5'd13;
                    end
                    5'd13: begin
                        if (final_pix != 2'd0) begin
                            line_buf[{buf_sel, wr_x}] <= {sp_col, final_pix};
                        end
                        if (draw_x == (sp_w - 5'd1)) begin
                            state <= 5'd14;
                        end else begin
                            draw_x <= draw_x + 5'd1;
                            if (draw_x[1:0] == 2'd3) state <= 5'd10;
                        end
                    end
                    5'd14: begin
                        if (sub_idx == 3'd0) begin
                            if (blk_idx == 5'd0) begin
                                state <= 5'd0;
                            end else begin
                                blk_idx   <= blk_idx - 5'd1;
                                sub_idx   <= 3'd0;
                                sram_addr <= {blk_idx - 5'd1, 5'd0};
                                state     <= 5'd2;
                            end
                        end else begin
                            sub_idx   <= sub_idx - 3'd1;
                            sram_addr <= {blk_idx, sub_idx - 3'd1, 2'd0};
                            state     <= 5'd4;
                        end
                    end
                    default: state <= 5'd0;
                endcase
            end
        end
    end

endmodule

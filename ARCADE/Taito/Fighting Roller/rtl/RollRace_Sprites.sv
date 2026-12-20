module RollRace_Sprites (
    input  logic        clk_sys,
    input  logic        cen_video,
    input  logic        reset,

    input  logic [7:0]  spriteram_addr,
    input  logic [7:0]  spriteram_din,
    input  logic        spriteram_we,
    output logic [7:0]  spriteram_dout,

    input  logic [8:0]  hcnt,
    input  logic [7:0]  x_pos,
    input  logic [7:0]  y_pos,
    input  logic        hblank,

    input  logic        flipy,
    input  logic        flipx,
    input  logic        spritebank,

    output logic [16:0] sp_rom_addr,
    input  logic [7:0]  sp_rom_data_0,
    input  logic [7:0]  sp_rom_data_1,
    input  logic [7:0]  sp_rom_data_2,

    output logic [7:0]  sp_out
);

    logic [7:0] sp_ram_b_addr;
    logic [7:0] sp_ram_b_q;

    dpram #(8, 8) spriteram_inst (
        .clk_a    ( clk_sys        ),
        .enable_a ( 1'b1           ),
        .we_a     ( spriteram_we   ),
        .addr_a   ( spriteram_addr ),
        .din_a    ( spriteram_din  ),
        .dout_a   ( spriteram_dout ),
        .clk_b    ( clk_sys        ),
        .enable_b ( 1'b1           ),
        .we_b     ( 1'b0           ),
        .addr_b   ( sp_ram_b_addr  ),
        .din_b    ( 8'd0           ),
        .dout_b   ( sp_ram_b_q     )
    );

    logic        lb_we_a;
    logic [8:0]  lb_addr_a;
    logic [7:0]  lb_din_a;

    logic        lb_we_b;
    logic [8:0]  lb_addr_b;
    logic [7:0]  lb_dout_b;

    dpram #(9, 8) linebuf_inst (
        .clk_a    ( clk_sys   ),
        .enable_a ( 1'b1      ),
        .we_a     ( lb_we_a   ),
        .addr_a   ( lb_addr_a ),
        .din_a    ( lb_din_a  ),
        .dout_a   (),
        .clk_b    ( clk_sys   ),
        .enable_b ( 1'b1      ),
        .we_b     ( lb_we_b   ),
        .addr_b   ( lb_addr_b ),
        .din_b    ( 8'd0      ),
        .dout_b   ( lb_dout_b )
    );

    logic [255:0]       sp_occ;
    logic [4:0]         sp_idx;
    logic [3:0]         sp_state;
    logic [7:0]         sp_b0, sp_b1, sp_b2, sp_b3;
    logic signed [9:0]  sp_sy, sp_sx;
    logic [4:0]         sp_dy, sp_dx;
    logic [1:0]         sp_bank;
    logic               sp_flipy;
    logic [4:0]         sp_row_y;
    logic [4:0]         sp_col_x;
    logic [2:0]         sp_pix;

    logic [3:0]         sp_fetch_cnt;
    logic [7:0]         sp_p0_reg, sp_p1_reg, sp_p2_reg;
    logic [16:0]        sp_base_addr;

    logic [7:0]         render_y;
    assign render_y = y_pos + 8'd1;

    always_comb begin
        case (sp_bank)
            2'd0:    sp_base_addr = 17'h00000;
            2'd1:    sp_base_addr = 17'h06000;
            2'd2:    sp_base_addr = 17'h0C000;
            default: sp_base_addr = 17'h00000;
        endcase
    end

    logic signed [9:0] draw_x;
    assign draw_x = sp_sx + $signed({5'd0, sp_dx});

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            sp_state      <= 4'd0;
            sp_idx        <= 5'd0;
            sp_ram_b_addr <= 8'd0;
            sp_rom_addr   <= 17'd0;
            sp_fetch_cnt  <= 4'd0;
            sp_p0_reg     <= 8'd0;
            sp_p1_reg     <= 8'd0;
            sp_p2_reg     <= 8'd0;
            sp_sy         <= 10'sd0;
            sp_sx         <= 10'sd0;
            lb_we_a       <= 1'b0;
            lb_addr_a     <= 9'd0;
            lb_din_a      <= 8'd0;
            sp_occ        <= 256'd0;
        end else begin
            lb_we_a <= 1'b0;

            if (cen_video && (hcnt == 9'd0)) begin
                sp_idx        <= 5'd0;
                sp_ram_b_addr <= 8'd0;
                sp_state      <= 4'd1;
                sp_occ        <= 256'd0;
            end else begin
                case (sp_state)
                    4'd0: begin
                    end
                    4'd1: begin
                        sp_state <= 4'd2;
                    end
                    4'd2: begin
                        sp_b0         <= sp_ram_b_q;
                        sp_ram_b_addr <= {sp_idx, 2'd1};
                        sp_state      <= 4'd3;
                    end
                    4'd3: begin
                        sp_state <= 4'd4;
                    end
                    4'd4: begin
                        sp_b1         <= sp_ram_b_q;
                        sp_ram_b_addr <= {sp_idx, 2'd2};
                        sp_state      <= 4'd5;
                    end
                    4'd5: begin
                        sp_state <= 4'd6;
                    end
                    4'd6: begin
                        sp_b2         <= sp_ram_b_q;
                        sp_ram_b_addr <= {sp_idx, 2'd3};
                        sp_state      <= 4'd7;
                    end
                    4'd7: begin
                        sp_state <= 4'd8;
                    end
                    4'd8: begin
                        sp_b3    <= sp_ram_b_q;
                        sp_state <= 4'd9;
                    end
                    4'd9: begin
                        if ((sp_b0 != 8'd16) && (sp_b3 != 8'd16)) begin
                            sp_sy    <= flipy ? (10'sd240 - $signed({2'd0, sp_b0})) : ($signed({2'd0, sp_b0}) - 10'sd16);
                            sp_sx    <= flipx ? (10'sd240 - $signed({2'd0, sp_b3})) : ($signed({2'd0, sp_b3}) - 10'sd16);
                            sp_state <= 4'd10;
                        end else begin
                            sp_state <= 4'd12;
                        end
                    end
                    4'd10: begin
                        if (($signed({2'd0, render_y}) >= sp_sy) && ($signed({2'd0, render_y}) < (sp_sy + 10'sd32))) begin
                            sp_dy        <= render_y[4:0] - sp_sy[4:0];
                            sp_flipy     <= sp_b1[7];
                            sp_bank      <= sp_b1[6] ? (2'd1 + {1'b0, spritebank}) : 2'd0;
                            sp_dx        <= 5'd0;
                            sp_fetch_cnt <= 4'd0;
                            sp_state     <= 4'd11;
                        end else begin
                            sp_state <= 4'd12;
                        end
                    end
                    4'd11: begin
                        sp_row_y = (!(sp_flipy ^ flipy)) ? ~sp_dy : sp_dy;
                        sp_col_x = flipx ? ~sp_dx : sp_dx;

                        case (sp_fetch_cnt)
                            4'd0: begin
                                sp_rom_addr  <= sp_base_addr + {4'd0, sp_b1[5:0], sp_row_y[4:3], sp_col_x[4:3], sp_row_y[2:0]};
                                sp_fetch_cnt <= 4'd1;
                            end
                            4'd4: begin
                                sp_p0_reg    <= sp_rom_data_0;
                                sp_rom_addr  <= sp_base_addr + 17'h02000 + {4'd0, sp_b1[5:0], sp_row_y[4:3], sp_col_x[4:3], sp_row_y[2:0]};
                                sp_fetch_cnt <= 4'd5;
                            end
                            4'd8: begin
                                sp_p1_reg    <= sp_rom_data_1;
                                sp_rom_addr  <= sp_base_addr + 17'h04000 + {4'd0, sp_b1[5:0], sp_row_y[4:3], sp_col_x[4:3], sp_row_y[2:0]};
                                sp_fetch_cnt <= 4'd9;
                            end
                            4'd12: begin
                                sp_p2_reg    <= sp_rom_data_2;
                                sp_fetch_cnt <= 4'd13;
                            end
                            4'd13: begin
                                sp_pix = {sp_p2_reg[3'd7 - sp_col_x[2:0]],
                                          sp_p1_reg[3'd7 - sp_col_x[2:0]],
                                          sp_p0_reg[3'd7 - sp_col_x[2:0]]};

                                if ((sp_pix != 3'd0) && (draw_x >= 10'sd0) && (draw_x < 10'sd256) && !sp_occ[draw_x[7:0]]) begin
                                    lb_we_a               <= 1'b1;
                                    lb_addr_a             <= {render_y[0], draw_x[7:0]};
                                    lb_din_a              <= {sp_b2[4:0], sp_pix};
                                    sp_occ[draw_x[7:0]]   <= 1'b1;
                                end

                                if (sp_dx == 5'd31) begin
                                    sp_state <= 4'd12;
                                end else if (sp_dx[2:0] == 3'd7) begin
                                    sp_dx        <= sp_dx + 5'd1;
                                    sp_fetch_cnt <= 4'd0;
                                end else begin
                                    sp_dx <= sp_dx + 5'd1;
                                end
                            end
                            default: begin
                                sp_fetch_cnt <= sp_fetch_cnt + 4'd1;
                            end
                        endcase
                    end
                    4'd12: begin
                        if (sp_idx == 5'd31) begin
                            sp_state <= 4'd0;
                        end else begin
                            sp_idx        <= sp_idx + 5'd1;
                            sp_ram_b_addr <= {(sp_idx + 5'd1), 2'd0};
                            sp_state      <= 4'd1;
                        end
                    end
                    default: sp_state <= 4'd0;
                endcase
            end
        end
    end

    logic [1:0] sub_pix;
    always_ff @(posedge clk_sys) begin
        if (cen_video) begin
            sub_pix <= 2'd0;
        end else if (sub_pix < 2'd3) begin
            sub_pix <= sub_pix + 2'd1;
        end
    end

    always_ff @(posedge clk_sys) begin
        if (sub_pix == 2'd0) begin
            lb_we_b   <= 1'b0;
            lb_addr_b <= {y_pos[0], x_pos};
        end else if (sub_pix == 2'd2) begin
            sp_out    <= lb_dout_b;
            lb_we_b   <= !hblank;
            lb_addr_b <= {y_pos[0], x_pos};
        end else begin
            lb_we_b   <= 1'b0;
        end
    end

endmodule

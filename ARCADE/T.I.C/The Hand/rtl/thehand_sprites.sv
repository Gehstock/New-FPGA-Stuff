module thehand_sprites (
    input  logic        clk_sys,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        clk,
    input  logic        reset_n,
    input  logic        cen_pix,
    input  logic [8:0]  h_cnt,
    input  logic [8:0]  v_cnt,
    input  logic [8:0]  x_pos,
    input  logic        flip_screen,
    output logic [9:0]  sp_vram_addr,
    input  logic [7:0]  sp_vram_data,
    output logic [5:0]  sp_pixel_idx,
    output logic        sp_pixel_valid
);

    logic [5:0] line_buf [0:1023];
    logic [5:0]  cur_sp_pix;
    logic [5:0]  cur_sp_pix_s2;
    logic [11:0] sprite_rom_addr;
    logic [7:0]  sprite_rom_data;

    logic [2:0]  sp_idx;
    logic [3:0]  sp_step;
    logic [7:0]  sp_y;
    logic [7:0]  sp_attr0;
    logic [7:0]  sp_x_low;
    logic [7:0]  sp_attr1;
    logic [3:0]  fine_x;

    logic [9:0]  sy_calc;
    logic [9:0]  sx_calc;
    logic [9:0]  draw_x_calc;
    logic [8:0]  sy;
    logic [8:0]  sx;
    logic [5:0]  code;
    logic [3:0]  color;
    logic [3:0]  diff_y;
    logic [3:0]  fine_y;
    logic [1:0]  rom_col_blk;
    logic [1:0]  sp_pix_bits;
    logic [8:0]  draw_x;
    logic [8:0]  next_v;

    logic        lb_we;
    logic [9:0]  lb_waddr;
    logic [5:0]  lb_wdata;

    dpram #(12, 8) sprite_rom_inst (
        .clk_a   (clk_sys),
        .clk_b   (clk),
        .enable_a(ioctl_downl && (ioctl_addr >= 25'h0A000) && (ioctl_addr < 25'h0B000)),
        .we_a    (ioctl_wr),
        .addr_a  (ioctl_addr[11:0]),
        .din_a   (ioctl_dout),
        .dout_a  (),
        .enable_b(1'b1),
        .we_b    (1'b0),
        .addr_b  (sprite_rom_addr),
        .din_b   (8'd0),
        .dout_b  (sprite_rom_data)
    );

    assign next_v = (v_cnt == 9'd261) ? 9'd0 : (v_cnt + 9'd1);

    always_comb begin
        sy_calc = flip_screen ? (10'd240 - {2'd0, sp_y}) : {2'd0, sp_y};
        sx_calc = 10'd256 - {2'd0, sp_x_low} + {1'b0, sp_attr0[0], 8'd0};

        sy    = sy_calc[8:0];
        sx    = sx_calc[8:0];
        code  = sp_attr0[7:2];
        color = sp_attr1[3:0];

        diff_y = next_v[3:0] - sy[3:0];
        fine_y = flip_screen ? diff_y : (4'd15 - diff_y);

        case (fine_x[3:2])
            2'd0: rom_col_blk = 2'd0;
            2'd1: rom_col_blk = 2'd3;
            2'd2: rom_col_blk = 2'd2;
            2'd3: rom_col_blk = 2'd1;
        endcase

        case (fine_x[1:0])
            2'd0: sp_pix_bits = {sprite_rom_data[7], sprite_rom_data[3]};
            2'd1: sp_pix_bits = {sprite_rom_data[6], sprite_rom_data[2]};
            2'd2: sp_pix_bits = {sprite_rom_data[5], sprite_rom_data[1]};
            2'd3: sp_pix_bits = {sprite_rom_data[4], sprite_rom_data[0]};
        endcase

        draw_x_calc = flip_screen ? ({1'b0, sx} + (10'd15 - {6'd0, fine_x})) : ({1'b0, sx} + {6'd0, fine_x});
        draw_x      = draw_x_calc[8:0];

        lb_we    = 1'b0;
        lb_waddr = {v_cnt[0], x_pos};
        lb_wdata = 6'd0;

        if (h_cnt < 9'd288) begin
            if (cen_pix) begin
                lb_we    = 1'b1;
                lb_waddr = {v_cnt[0], x_pos};
                lb_wdata = 6'd0;
            end
        end else if (sp_idx < 3'd7 && sp_step == 4'd12 && sp_pix_bits != 2'b00 && draw_x < 9'd288) begin
            lb_we    = 1'b1;
            lb_waddr = {~v_cnt[0], draw_x};
            lb_wdata = {color, sp_pix_bits};
        end
    end

    always_ff @(posedge clk) begin
        if (cen_pix) begin
            cur_sp_pix    <= line_buf[{v_cnt[0], x_pos}];
            cur_sp_pix_s2 <= cur_sp_pix;
        end
        if (lb_we) begin
            line_buf[lb_waddr] <= lb_wdata;
        end
    end

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            sp_idx  <= 3'd1;
            sp_step <= 4'd0;
        end else begin
            if (h_cnt < 9'd290) begin
                sp_idx  <= 3'd1;
                sp_step <= 4'd0;
            end else begin
                if (sp_idx < 3'd7) begin
                    case (sp_step)
                        4'd0: if (cen_pix) begin
                            sp_vram_addr <= {6'b111110, sp_idx, 1'b0};
                            sp_step      <= 4'd1;
                        end
                        4'd1: if (cen_pix) begin
                            sp_vram_addr <= {6'b111110, sp_idx, 1'b1};
                            sp_step      <= 4'd2;
                        end
                        4'd2: if (cen_pix) begin
                            sp_y         <= sp_vram_data;
                            sp_vram_addr <= {6'b111111, sp_idx, 1'b0};
                            sp_step      <= 4'd3;
                        end
                        4'd3: if (cen_pix) begin
                            sp_attr0     <= sp_vram_data;
                            sp_vram_addr <= {6'b111111, sp_idx, 1'b1};
                            sp_step      <= 4'd4;
                        end
                        4'd4: if (cen_pix) begin
                            sp_x_low <= sp_vram_data;
                            sp_step  <= 4'd5;
                        end
                        4'd5: if (cen_pix) begin
                            sp_attr1 <= sp_vram_data;
                            sp_step  <= 4'd9;
                        end
                        4'd9: begin
                            if (next_v >= sy && next_v < (sy + 9'd16)) begin
                                fine_x  <= 4'd0;
                                sp_step <= 4'd10;
                            end else begin
                                sp_idx  <= sp_idx + 3'd1;
                                sp_step <= 4'd0;
                            end
                        end
                        4'd10: begin
                            sprite_rom_addr <= {code, fine_y[3], rom_col_blk, fine_y[2:0]};
                            sp_step         <= 4'd11;
                        end
                        4'd11: begin
                            sp_step <= 4'd12;
                        end
                        4'd12: begin
                            if (fine_x == 4'd15) begin
                                sp_idx  <= sp_idx + 3'd1;
                                sp_step <= 4'd0;
                            end else begin
                                fine_x  <= fine_x + 4'd1;
                                sp_step <= 4'd10;
                            end
                        end
                        default: sp_step <= 4'd0;
                    endcase
                end
            end
        end
    end

    assign sp_pixel_idx   = cur_sp_pix_s2;
    assign sp_pixel_valid = (cur_sp_pix_s2[1:0] != 2'b00);

endmodule


module Circus_Video (
    input  logic        clk,
    input  logic        pix_en,
    input  logic        reset,
    input  logic [2:0]  core_mod,
    input  logic        overlay,
    input  logic        ioctl_download,
    input  logic [7:0]  ioctl_index,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic [9:0]  cpu_vram_addr,
    input  logic [7:0]  cpu_vram_data,
    input  logic        cpu_vram_we,
    output logic [7:0]  cpu_vram_q,
    input  logic [7:0]  clown_x,
    input  logic [7:0]  clown_y,
    input  logic [7:0]  clown_z,
    input  logic        video_invert,
    output logic        collision_irq,
    output logic [2:0]  video_r,
    output logic [2:0]  video_g,
    output logic [2:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb
);


    logic [8:0] h_count, v_count;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            h_count <= 9'd0;
            v_count <= 9'd0;
        end else if (pix_en) begin
            if (h_count == 9'd359) begin
                h_count <= 9'd0;
                if (v_count == 9'd311)
                    v_count <= 9'd0;
                else
                    v_count <= v_count + 9'd1;
            end else begin
                h_count <= h_count + 9'd1;
            end
        end
    end

    wire [9:0] scan_vram_addr = {v_count[7:3], h_count[7:3]};
    logic [7:0] scan_tile_code;

    dpram #(10, 8) u_vram (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (cpu_vram_we),
        .addr_a   (cpu_vram_addr),
        .din_a    (cpu_vram_data),
        .dout_a   (cpu_vram_q),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (scan_vram_addr),
        .din_b    (8'h00),
        .dout_b   (scan_tile_code)
    );

    wire char_rom_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr[15:11] == 5'b00010);
    wire [10:0] char_rom_addr = {scan_tile_code, v_count[2:0]};
    logic [7:0] char_rom_q;

    dpram #(11, 8) u_char_rom (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (char_rom_we),
        .addr_a   (ioctl_addr[10:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (char_rom_addr),
        .din_b    (8'h00),
        .dout_b   (char_rom_q)
    );

    logic [2:0] h_bit_d1, h_bit_d2;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            h_bit_d1 <= 3'd0;
            h_bit_d2 <= 3'd0;
        end else begin
            h_bit_d1 <= h_count[2:0];
            h_bit_d2 <= h_bit_d1;
        end
    end

    wire bg_pixel = (v_count < 9'd256) ? char_rom_q[3'd7 - h_bit_d2] : 1'b0;

    logic fg_pixel;
    wire [8:0] x = h_count;
    wire [8:0] y = v_count;

    function automatic logic in_box(input [8:0] px, input [8:0] py, input [8:0] bx, input [8:0] by);
        logic [8:0] ex, ey, dy_mid;
        begin
            ex = bx + 9'd24;
            ey = by + 9'd26;
            dy_mid = by + 9'd10;
            in_box = ((py == by || py == ey) && (px >= bx && px <= ex)) ||
                     ((px == bx || px == ex) && (py >= by && py <= ey)) ||
                     ((py == dy_mid) && (px >= bx + 9'd8 && px <= ex)) ||
                     (((px == bx + 9'd8) || (px == bx + 9'd16)) && (py >= by && py <= dy_mid));
        end
    endfunction

    always_comb begin
        fg_pixel = 1'b0;
        case (core_mod)
            3'd0: begin
                if ((y == 9'd16 && x <= 9'd255) ||
                    (y == 9'd248 && x <= 9'd255 && x[0]) ||
                    (x == 9'd0 && y >= 9'd16 && y <= 9'd255) ||
                    (x == 9'd247 && y >= 9'd16 && y <= 9'd255) ||
                    ((y == 9'd136 || y == 9'd192) && ((x <= 9'd17) || (x >= 9'd231 && x <= 9'd248))))
                    fg_pixel = 1'b1;
            end
            3'd2: begin
                if (((y == 9'd31 || y == 9'd63 || y == 9'd95) &&
                     ((x >= 9'd15 && x <= 9'd87) || (x >= 9'd167 && x <= 9'd239))) ||
                    in_box(x, y, 9'd15, 9'd31) || in_box(x, y, 9'd39, 9'd31) || in_box(x, y, 9'd63, 9'd31) ||
                    in_box(x, y, 9'd15, 9'd63) || in_box(x, y, 9'd39, 9'd63) || in_box(x, y, 9'd63, 9'd63) ||
                    in_box(x, y, 9'd15, 9'd95) || in_box(x, y, 9'd39, 9'd95) || in_box(x, y, 9'd63, 9'd95) ||
                    in_box(x, y, 9'd167, 9'd31) || in_box(x, y, 9'd191, 9'd31) || in_box(x, y, 9'd215, 9'd31) ||
                    in_box(x, y, 9'd167, 9'd63) || in_box(x, y, 9'd191, 9'd63) || in_box(x, y, 9'd215, 9'd63) ||
                    in_box(x, y, 9'd167, 9'd95) || in_box(x, y, 9'd191, 9'd95) || in_box(x, y, 9'd215, 9'd95) ||
                    in_box(x, y, 9'd39, 9'd127) || ((y == 9'd137) && (x >= 9'd39 && x <= 9'd47)) ||
                    in_box(x, y, 9'd191, 9'd127) || ((y == 9'd137) && (x >= 9'd191 && x <= 9'd199)) ||
                    ((x == 9'd103 || x == 9'd152) && (y >= 9'd17 && y <= 9'd205)) ||
                    ((x == 9'd111 || x == 9'd144) && (y >= 9'd17 && y <= 9'd203) && y[0]))
                    fg_pixel = 1'b1;
            end
            3'd4: begin
                if ((y == 9'd16 && x <= 9'd255) ||
                    ((x == 9'd0 || x == 9'd247) && y >= 9'd16 && y <= 9'd255))
                    fg_pixel = 1'b1;
            end
            default: fg_pixel = 1'b0;
        endcase
    end

    wire is_robotbwl = (core_mod == 3'd2);
    wire [7:0] spr_w = is_robotbwl ? 8'd8 : 8'd16;
    wire [7:0] spr_h = is_robotbwl ? 8'd8 : 8'd16;
    wire [7:0] cx = 8'd0 - clown_y - spr_w;
    wire [7:0] cy = 8'd0 - clown_x - spr_h - 8'd1;

    wire [7:0] sx = h_count[7:0] - cx;
    wire [7:0] sy = v_count[7:0] - cy;
    wire spr_in_range = (h_count < 9'd249) && (v_count < 9'd256) &&
                        (sx < spr_w) && (sy < spr_h);

    wire [8:0] spr_rom_addr = is_robotbwl ? {6'd0, sy[2:0]} :
                                            {clown_z[3:0], sx[3], sy[3:0]};
    logic [7:0] spr_rom_q;
    wire spr_rom_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr[15:9] == 7'b0001100);

    dpram #(9, 8) u_spr_rom (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (spr_rom_we),
        .addr_a   (ioctl_addr[8:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (spr_rom_addr),
        .din_b    (8'h00),
        .dout_b   (spr_rom_q)
    );

    logic spr_in_range_d;
    logic [2:0] sx_bit_d;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            spr_in_range_d <= 1'b0;
            sx_bit_d       <= 3'd0;
        end else begin
            spr_in_range_d <= spr_in_range;
            sx_bit_d       <= sx[2:0];
        end
    end

    wire spr_raw_bit = spr_rom_q[3'd7 - sx_bit_d];
    wire spr_pixel = spr_in_range_d && (is_robotbwl ? ~spr_raw_bit : spr_raw_bit);

    assign video_hb = (h_count >= 9'd249);
    assign video_vb = (v_count >= 9'd256);
    wire active_area = ~video_hb && ~video_vb;

    wire playfield_pixel = bg_pixel | fg_pixel;
    assign collision_irq = pix_en && active_area && spr_pixel && playfield_pixel;
    wire raw_pixel = (playfield_pixel | spr_pixel) ^ video_invert;
    logic [2:0] ovl_r, ovl_g, ovl_b;

    always_comb begin
        ovl_r = 3'b111;
        ovl_g = 3'b111;
        ovl_b = 3'b111;

        if (overlay) begin
            case (core_mod)
                3'd0,
                3'd1: begin
                    if (v_count >= 9'd17 && v_count < 9'd32) begin
                        ovl_r = 3'b010;
                        ovl_g = 3'b101;
                        ovl_b = 3'b111;
                    end else if (v_count >= 9'd32 && v_count < 9'd48) begin
                        ovl_r = 3'b010;
                        ovl_g = 3'b111;
                        ovl_b = 3'b010;
                    end else if (v_count >= 9'd48 && v_count < 9'd64) begin
                        ovl_r = 3'b111;
                        ovl_g = 3'b111;
                        ovl_b = 3'b010;
                    end
                end
//                3'd3: begin
//                    if (h_count >= 9'd80 && h_count < 9'd176 &&
//                        v_count >= 9'd88 && v_count < 9'd168) begin
//                        ovl_r = 3'b111;
//                        ovl_g = 3'b111;
//                        ovl_b = 3'b010;
//                    end else begin
//                        ovl_r = 3'b100;
//                        ovl_g = 3'b110;
//                        ovl_b = 3'b111;
//                    end
//                end
//                3'd4: begin
//                    if (v_count < 9'd216) begin
//                        ovl_r = 3'b011;
//                        ovl_g = 3'b110;
//                        ovl_b = 3'b111;
//                    end else begin
//                        ovl_r = 3'b010;
//                        ovl_g = 3'b111;
//                        ovl_b = 3'b011;
//                    end
//                end
                default: ;
            endcase
        end
    end

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            video_r  <= 3'b000;
            video_g  <= 3'b000;
            video_b  <= 3'b000;
            video_hs <= 1'b1;
            video_vs <= 1'b1;
        end else if (pix_en) begin
            video_hs <= (h_count >= 9'd288 && h_count < 9'd314) ? 1'b0 : 1'b1;
            video_vs <= (v_count >= 9'd280 && v_count < 9'd284) ? 1'b0 : 1'b1;
            if (!active_area) begin
                video_r <= 3'b000;
                video_g <= 3'b000;
                video_b <= 3'b000;
            end else begin
                video_r <= raw_pixel ? ovl_r : 3'b000;
                video_g <= raw_pixel ? ovl_g : 3'b000;
                video_b <= raw_pixel ? ovl_b : 3'b000;
            end
        end
    end

endmodule


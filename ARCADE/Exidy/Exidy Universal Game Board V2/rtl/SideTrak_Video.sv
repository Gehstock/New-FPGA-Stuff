module SideTrak_Video (
    input  logic        clk,
    input  logic        pix_en,
    input  logic        reset,
    input  logic [2:0]  core_mod,
    input  logic        is_2bpp,
    input  logic        ioctl_download,
    input  logic [7:0]  ioctl_index,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic [9:0]  cpu_vram_addr,
    input  logic [7:0]  cpu_vram_data,
    input  logic        cpu_vram_we,
    output logic [7:0]  cpu_vram_q,
    input  logic [11:0] cpu_cram_addr,
    input  logic [7:0]  cpu_cram_data,
    input  logic        cpu_cram_we,
    output logic [7:0]  cpu_cram_q,
    input  logic [7:0]  spr1_x,
    input  logic [7:0]  spr1_y,
    input  logic [7:0]  spr2_x,
    input  logic [7:0]  spr2_y,
    input  logic [7:0]  spr_no,
    input  logic [7:0]  spr_en,
    input  logic [7:0]  color_r,
    input  logic [7:0]  color_g,
    input  logic [7:0]  color_b,
    output logic [2:0]  col_detect,
    output logic [2:0]  video_r,
    output logic [2:0]  video_g,
    output logic [2:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb
);

    logic [8:0] h_count;
    logic [8:0] v_count;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            h_count <= 9'd0;
            v_count <= 9'd0;
        end else if (pix_en) begin
            if (h_count == 9'd335) begin
                h_count <= 9'd0;
                if (v_count == 9'd279)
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

    wire sidetrac_char_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr[24:11] == 14'h0011);
    wire cram_we_a = sidetrac_char_we ? 1'b1 : cpu_cram_we;
    wire [11:0] cram_addr_a = sidetrac_char_we ? {1'b0, ioctl_addr[10:0]} :
                              (is_2bpp ? cpu_cram_addr : {1'b0, cpu_cram_addr[10:0]});
    wire [7:0] cram_din_a = sidetrac_char_we ? ioctl_dout : cpu_cram_data;

    wire [11:0] cram_addr_b1 = {1'b0, scan_tile_code, v_count[2:0]};
    wire [11:0] cram_addr_b2 = {1'b1, scan_tile_code, v_count[2:0]};
    logic [7:0] cram_q_b1, cram_q_b2;

    dpram #(12, 8) u_cram_plane0 (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (cram_we_a),
        .addr_a   (cram_addr_a),
        .din_a    (cram_din_a),
        .dout_a   (cpu_cram_q),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (cram_addr_b1),
        .din_b    (8'h00),
        .dout_b   (cram_q_b1)
    );

    dpram #(12, 8) u_cram_plane1 (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (cram_we_a),
        .addr_a   (cram_addr_a),
        .din_a    (cram_din_a),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (cram_addr_b2),
        .din_b    (8'h00),
        .dout_b   (cram_q_b2)
    );

    logic [2:0] h_bit_d1, h_bit_d2;
    logic [1:0] tile_color_d1, tile_color_d2;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            h_bit_d1      <= 3'd0;
            h_bit_d2      <= 3'd0;
            tile_color_d1 <= 2'd0;
            tile_color_d2 <= 2'd0;
        end else begin
            h_bit_d1      <= h_count[2:0];
            h_bit_d2      <= h_bit_d1;
            tile_color_d1 <= scan_tile_code[7:6];
            tile_color_d2 <= tile_color_d1;
        end
    end

    wire [2:0] bit_idx = 3'd7 - h_bit_d2;
    wire bg_bit0 = cram_q_b1[bit_idx];
    wire bg_bit1 = cram_q_b2[bit_idx];
    wire bg_on = bg_bit0;

    wire [2:0] bg_pen = is_2bpp ? (3'd4 + {1'b0, tile_color_d2[1], bg_bit1}) :
                                  (3'd4 + {1'b0, tile_color_d2});

    wire spr_rom_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr[24:11] == 14'h0010);

    wire spr1_active_en = (~spr_en[7]) || spr_en[4] || (core_mod <= 3'd3);
    wire [7:0] s1_x0 = 8'd236 - spr1_x - 8'd4;
    wire [7:0] s1_y0 = 8'd244 - spr1_y - 8'd4;
    wire [7:0] s1_dx = h_count[7:0] - s1_x0;
    wire [7:0] s1_dy = v_count[7:0] - s1_y0;
    wire s1_in_range = spr1_active_en && (h_count < 9'd256) && (v_count < 9'd256) &&
                       (s1_dx < 8'd16) && (s1_dy < 8'd16);
    wire [10:0] s1_rom_addr = {1'b0, spr_en[5], spr_no[3:0], s1_dx[3], s1_dy[3:0]};

    wire [7:0] s2_x0 = 8'd236 - spr2_x - 8'd4;
    wire [7:0] s2_y0 = 8'd244 - spr2_y - 8'd4;
    wire [7:0] s2_dx = h_count[7:0] - s2_x0;
    wire [7:0] s2_dy = v_count[7:0] - s2_y0;
    wire s2_in_range = (h_count < 9'd256) && (v_count < 9'd256) &&
                       (s2_dx < 8'd16) && (s2_dy < 8'd16);
    wire [10:0] s2_rom_addr = {1'b1, spr_en[6], spr_no[7:4], s2_dx[3], s2_dy[3:0]};

    logic [7:0] s1_rom_q, s2_rom_q;

    dpram #(11, 8) u_spr_rom1 (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (spr_rom_we),
        .addr_a   (ioctl_addr[10:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (s1_rom_addr),
        .din_b    (8'h00),
        .dout_b   (s1_rom_q)
    );

    dpram #(11, 8) u_spr_rom2 (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (spr_rom_we),
        .addr_a   (ioctl_addr[10:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (s2_rom_addr),
        .din_b    (8'h00),
        .dout_b   (s2_rom_q)
    );

    logic s1_in_d, s2_in_d;
    logic [2:0] s1_bit_d, s2_bit_d;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            s1_in_d  <= 1'b0;
            s2_in_d  <= 1'b0;
            s1_bit_d <= 3'd0;
            s2_bit_d <= 3'd0;
        end else begin
            s1_in_d  <= s1_in_range;
            s2_in_d  <= s2_in_range;
            s1_bit_d <= s1_dx[2:0];
            s2_bit_d <= s2_dx[2:0];
        end
    end

    wire s1_on = s1_in_d && s1_rom_q[3'd7 - s1_bit_d];
    wire s2_on = s2_in_d && s2_rom_q[3'd7 - s2_bit_d];

    assign video_hb = (h_count >= 9'd256);
    assign video_vb = (v_count >= 9'd256);
    wire active_area = ~video_hb && ~video_vb;

    wire col_m1_char = s1_on && bg_on;
    wire col_m2_char = s2_on && bg_on;
    wire col_m1_m2   = s1_on && s2_on;
    assign col_detect = (pix_en && active_area) ? {col_m1_m2, col_m2_char, col_m1_char} : 3'b000;

    logic [2:0] final_pen;
    always_comb begin
        if (s1_on)
            final_pen = 3'd1;
        else if (s2_on)
            final_pen = 3'd3;
        else if (bg_on)
            final_pen = bg_pen;
        else
            final_pen = 3'd0;
    end

    logic [2:0] pen_bit;
    always_comb begin
        case (final_pen)
            3'd0: pen_bit = 3'd0;
            3'd1: pen_bit = 3'd7;
            3'd2: pen_bit = 3'd0;
            3'd3: pen_bit = 3'd6;
            3'd4: pen_bit = 3'd4;
            3'd5: pen_bit = 3'd3;
            3'd6: pen_bit = 3'd2;
            3'd7: pen_bit = 3'd1;
        endcase
    end

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            video_r  <= 3'b000;
            video_g  <= 3'b000;
            video_b  <= 3'b000;
            video_hs <= 1'b1;
            video_vs <= 1'b1;
        end else if (pix_en) begin
            video_hs <= (h_count >= 9'd288 && h_count < 9'd320) ? 1'b0 : 1'b1;
            video_vs <= (v_count >= 9'd256 && v_count < 9'd264) ? 1'b0 : 1'b1;

            if (!active_area) begin
                video_r <= 3'b000;
                video_g <= 3'b000;
                video_b <= 3'b000;
            end else begin
                video_r <= color_r[pen_bit] ? 3'b111 : 3'b000;
                video_g <= color_g[pen_bit] ? 3'b111 : 3'b000;
                video_b <= color_b[pen_bit] ? 3'b111 : 3'b000;
            end
        end
    end

endmodule

module ZeroHour_video (
    input  wire        clk_vid,
    input  wire        rst_n,
    input  wire        core_mod,
    input  wire        flip_screen,
    input  wire        gfxbank,
    input  wire [2:0]  stars_speed,
    input  wire        star_reset,
    input  wire [7:0]  rc_bg_reg,

    input  wire        ioctl_wr,
    input  wire [24:0] ioctl_addr,
    input  wire [7:0]  ioctl_dout,
    input  wire [7:0]  ioctl_index,

    output wire [9:0]  vram_addr,
    input  wire [7:0]  vram_data,
    output wire [9:0]  sram_addr,
    input  wire [7:0]  sram_data,

    output wire [16:1] tile_rom_addr,
    input  wire [15:0] tile_rom_data,
    output wire [16:2] sp_rom_addr,
    input  wire [31:0] sp_rom_data,

    output wire        vblank_o,
    output reg         ce_pix,
    output reg  [4:0]  video_r,
    output reg  [4:0]  video_g,
    output reg  [4:0]  video_b,
    output reg         video_hs,
    output reg         video_vs,
    output reg         video_hb,
    output reg         video_vb
);

    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n) ce_pix <= 1'b0;
        else        ce_pix <= ~ce_pix;
    end

    reg [8:0] h_cnt;
    reg [8:0] v_cnt;

    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n) begin
            h_cnt <= 9'd0;
            v_cnt <= 9'd0;
        end else if (ce_pix) begin
            if (h_cnt == 9'd311) begin
                h_cnt <= 9'd0;
                if (v_cnt == 9'd261) v_cnt <= 9'd0;
                else                 v_cnt <= v_cnt + 9'd1;
            end else begin
                h_cnt <= h_cnt + 9'd1;
            end
        end
    end

    wire hblank = (h_cnt < 9'd8) || (h_cnt >= 9'd248);
    wire vblank = (v_cnt < 9'd32) || (v_cnt >= 9'd224);
    assign vblank_o = vblank;

    always @(posedge clk_vid) begin
        if (ce_pix) begin
            video_hb <= hblank;
            video_vb <= vblank;
            video_hs <= (h_cnt >= 9'd264) && (h_cnt < 9'd288);
            video_vs <= (v_cnt >= 9'd236) && (v_cnt < 9'd240);
        end
    end

    reg stars_enable;
    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n)           stars_enable <= 1'b0;
        else if (star_reset)  stars_enable <= 1'b1;
    end

    reg [7:0] prom_zh_pal  [0:31];
    reg [7:0] prom_zh_clut [0:31];
    reg [7:0] prom_rc_pal  [0:31];
    reg [7:0] prom_rc_clut [0:31];

    always @(posedge ioctl_wr) begin
        if (ioctl_index == 8'd0) begin
            if ((ioctl_addr >= 25'h4800) && (ioctl_addr < 25'h4820))
                prom_zh_pal[ioctl_addr[4:0]] <= ioctl_dout;
            else if ((ioctl_addr >= 25'h4820) && (ioctl_addr < 25'h4840))
                prom_zh_clut[ioctl_addr[4:0]] <= ioctl_dout;
            else if ((ioctl_addr >= 25'h5800) && (ioctl_addr < 25'h5820))
                prom_rc_pal[ioctl_addr[4:0]] <= ioctl_dout;
            else if ((ioctl_addr >= 25'h5820) && (ioctl_addr < 25'h5840))
                prom_rc_clut[ioctl_addr[4:0]] <= ioctl_dout;
        end
    end

    reg [7:0] bullet_x_attr [0:31];
    reg [7:0] bullet_y_pos  [0:31];
    reg [6:0] bul_fetch_cnt;
    wire      bul_fetching = (h_cnt >= 9'd246) && (h_cnt <= 9'd310);

    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n) begin
            bul_fetch_cnt <= 7'd64;
        end else if (ce_pix) begin
            if (h_cnt == 9'd246) begin
                bul_fetch_cnt <= 7'd0;
            end else if (bul_fetch_cnt < 7'd64) begin
                if (bul_fetch_cnt[0:0] == 1'b0)
                    bullet_x_attr[bul_fetch_cnt[5:1]] <= vram_data;
                else
                    bullet_y_pos[bul_fetch_cnt[5:1]]  <= vram_data;
                bul_fetch_cnt <= bul_fetch_cnt + 7'd1;
            end
        end
    end


    wire [7:0] bul_cur_y = flip_screen ? ~v_cnt[7:0] : v_cnt[7:0];

    reg       bullet_hit;
    reg [4:0] bullet_pen;
    integer   b_i;
    reg [8:0] b_sx;
    reg [7:0] b_sy;
    reg [3:0] b_w;
    reg [7:0] b_dy;
    reg [8:0] b_dx;

    always @(*) begin
        bullet_hit = 1'b0;
        bullet_pen = 5'd0;
        for (b_i = 0; b_i < 32; b_i = b_i + 1) begin
            b_sx = {1'b0, b_i[4:0], 3'd0} + 9'd8;
            if (flip_screen) b_sx = 9'd264 - b_sx;
            b_sx = b_sx - {6'd0, bullet_x_attr[b_i][5:3]};
            b_sy = 8'hFF - bullet_y_pos[b_i];
            b_w  = 4'd8 - {1'b0, bullet_x_attr[b_i][7:6], 1'd0};

            b_dy = b_sy - bul_cur_y;
            b_dx = h_cnt - b_sx;

            if ((b_dy < 8'd2) && (b_dx < {5'd0, b_w})) begin
                bullet_hit = 1'b1;
                bullet_pen = {bullet_x_attr[b_i][7:7], 4'd5};
            end
        end
    end

    wire [9:0] tile_vram_addr;
    wire [1:0] tile_pix;
    wire [2:0] tile_color;

    assign vram_addr = bul_fetching ? {4'd0, bul_fetch_cnt[0:0], bul_fetch_cnt[5:1]} : tile_vram_addr;


    ZeroHour_tile u_tile (
        .clk_vid       (clk_vid),
        .ce_pix        (ce_pix),
        .rst_n         (rst_n),
        .flip_screen   (flip_screen),
        .h_cnt         (h_cnt),
        .v_cnt         (v_cnt),
        .vram_addr     (tile_vram_addr),
        .vram_data     (vram_data),
        .tile_rom_addr (tile_rom_addr),
        .tile_rom_data (tile_rom_data),
        .tile_pix      (tile_pix),
        .tile_color    (tile_color)
    );

    wire [5:0] sp_pix_out;

    ZeroHour_sprite u_sprite (
        .clk_vid     (clk_vid),
        .ce_pix      (ce_pix),
        .rst_n       (rst_n),
        .core_mod    (core_mod),
        .gfxbank     (gfxbank),
        .flip_screen (flip_screen),
        .ioctl_wr    (ioctl_wr),
        .ioctl_addr  (ioctl_addr),
        .ioctl_dout  (ioctl_dout),
        .ioctl_index (ioctl_index),
        .h_cnt       (h_cnt),
        .v_cnt       (v_cnt),
        .sram_addr   (sram_addr),
        .sram_data   (sram_data),
        .sp_rom_addr (sp_rom_addr),
        .sp_rom_data (sp_rom_data),
        .sp_pix_out  (sp_pix_out)
    );


    wire       star_en;
    wire [4:0] star_color;

    ZeroHour_stars u_stars (
        .clk_vid      (clk_vid),
        .ce_pix       (ce_pix),
        .rst_n        (rst_n),
        .core_mod     (core_mod),
        .h_cnt        (h_cnt),
        .v_cnt        (v_cnt),
        .hblank       (hblank),
        .vblank       (vblank),
        .flip_screen  (flip_screen),
        .stars_enable (stars_enable),
        .stars_speed  (stars_speed),
        .star_en_o    (star_en),
        .star_color_o (star_color)
    );

    wire [4:0] sp_clut_idx  = {sp_pix_out[4:2], sp_pix_out[1:0]};
    wire [7:0] sp_clut_byte = core_mod ? prom_rc_clut[sp_clut_idx] : prom_zh_clut[sp_clut_idx];
    wire [3:0] sp_nibble    = sp_pix_out[5:5] ? sp_clut_byte[7:4] : sp_clut_byte[3:0];
    wire [4:0] sp_pal_idx   = {1'b0, sp_nibble[0:0], sp_nibble[1:1], sp_nibble[2:2], sp_nibble[3:3]};

    wire [4:0] tile_pal_idx = {tile_pix[1:0], tile_color[2:0]};

    reg       use_star_col;
    reg       force_white;
    reg [4:0] final_pal_idx;

    always @(*) begin
        use_star_col  = 1'b0;
        force_white   = 1'b0;
        final_pal_idx = 5'd0;

        if (tile_pix != 2'd0) begin
            final_pal_idx = tile_pal_idx;
        end else if (sp_pix_out[1:0] != 2'd0) begin
            final_pal_idx = sp_pal_idx;
        end else if (bullet_hit) begin
            final_pal_idx = bullet_pen;
        end else if (core_mod && (rc_bg_reg[3:0] != 4'd0)) begin
            force_white = 1'b1;
        end else if (star_en) begin
            use_star_col = 1'b1;
        end
    end

    wire [7:0] prom_rgb = core_mod ? prom_rc_pal[final_pal_idx] : prom_zh_pal[final_pal_idx];

    function [4:0] res_to_5bit;
        input bit0;
        input bit1;
        reg [7:0] val8;
        begin
            val8 = (bit0 ? 8'h47 : 8'h00) + (bit1 ? 8'h97 : 8'h00);
            res_to_5bit = val8[7:3];
        end
    endfunction

    wire [4:0] prom_r = res_to_5bit(prom_rgb[5:5], prom_rgb[0:0]);
    wire [4:0] prom_g = res_to_5bit(prom_rgb[6:6], prom_rgb[2:2]);
    wire [4:0] prom_b = res_to_5bit(prom_rgb[7:7], prom_rgb[4:4]);

    wire [4:0] star_r = res_to_5bit(1'b0,            star_color[0:0]);
    wire [4:0] star_g = res_to_5bit(star_color[2:2], star_color[1:1]);
    wire [4:0] star_b = res_to_5bit(star_color[4:4], star_color[3:3]);

    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n) begin
            video_r <= 5'd0;
            video_g <= 5'd0;
            video_b <= 5'd0;
        end else if (ce_pix) begin
            if (hblank || vblank) begin
                video_r <= 5'd0;
                video_g <= 5'd0;
                video_b <= 5'd0;
            end else if (force_white) begin
                video_r <= 5'd31;
                video_g <= 5'd31;
                video_b <= 5'd31;
            end else if (use_star_col) begin
                video_r <= star_r;
                video_g <= star_g;
                video_b <= star_b;
            end else begin
                video_r <= prom_r;
                video_g <= prom_g;
                video_b <= prom_b;
            end
        end
    end

endmodule

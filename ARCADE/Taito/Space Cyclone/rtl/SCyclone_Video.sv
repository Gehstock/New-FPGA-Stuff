module SCyclone_Video (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  sprite_xpos,
    input  logic [7:0]  sprite_ypos,
    input  logic [7:0]  sprite_colour,
    input  logic [7:0]  sprite_tile,
    input  logic [7:0]  starscroll,
    input  logic [7:0]  vidctrl,
    input  logic        flip_screen,

    output logic [12:0] vid_vram_addr,
    input  logic [7:0]  vid_vram0_q,
    input  logic [7:0]  vid_vram1_q,
    input  logic [7:0]  vid_vram2_q,

    output logic        video_vb,
    output logic        video_hb,
    output logic        video_vs,
    output logic        video_hs,
    output logic [5:0]  video_r,
    output logic [5:0]  video_g,
    output logic [5:0]  video_b,
    output logic        has_collided
);

    logic       clk_pix;
    logic [8:0] h_cnt;
    logic [8:0] v_cnt;
    logic [5:0] frame_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) clk_pix <= 1'b0;
        else        clk_pix <= ~clk_pix;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            h_cnt     <= 9'd0;
            v_cnt     <= 9'd0;
            frame_cnt <= 6'd0;
        end else if (clk_pix) begin
            if (h_cnt == 9'd319) begin
                h_cnt <= 9'd0;
                if (v_cnt == 9'd261) begin
                    v_cnt     <= 9'd0;
                    frame_cnt <= frame_cnt + 6'd1;
                end else begin
                    v_cnt <= v_cnt + 9'd1;
                end
            end else begin
                h_cnt <= h_cnt + 9'd1;
            end
        end
    end

    logic [2:0] bmp_pal;
    logic [2:0] star_color;
    logic       star_visible;

    SCyclone_Tiles tiles_inst (
        .clk           (clk),
        .rst_n         (rst_n),
        .ioctl_clk     (ioctl_clk),
        .ioctl_wr      (ioctl_wr),
        .ioctl_addr    (ioctl_addr),
        .ioctl_dout    (ioctl_dout),
        .h_cnt         (h_cnt[7:0]),
        .v_cnt         (v_cnt[7:0]),
        .flip_screen   (flip_screen),
        .starscroll    (starscroll),
        .vid_vram_addr (vid_vram_addr),
        .vid_vram0_q   (vid_vram0_q),
        .vid_vram1_q   (vid_vram1_q),
        .vid_vram2_q   (vid_vram2_q),
        .frame_cnt     (frame_cnt),
        .bmp_pal       (bmp_pal),
        .star_color    (star_color),
        .star_visible  (star_visible)
    );

    logic [2:0] spr_rgb;
    logic       spr_visible;

    SCyclone_Sprites sprites_inst (
        .clk           (clk),
        .rst_n         (rst_n),
        .ioctl_clk     (ioctl_clk),
        .ioctl_wr      (ioctl_wr),
        .ioctl_addr    (ioctl_addr),
        .ioctl_dout    (ioctl_dout),
        .h_cnt         (h_cnt[7:0]),
        .v_cnt         (v_cnt[7:0]),
        .flip_screen   (flip_screen),
        .sprite_xpos   (sprite_xpos),
        .sprite_ypos   (sprite_ypos),
        .sprite_colour (sprite_colour),
        .sprite_tile   (sprite_tile),
        .spr_rgb       (spr_rgb),
        .spr_visible   (spr_visible)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            video_hs <= 1'b1;
            video_vs <= 1'b1;
            video_hb <= 1'b0;
            video_vb <= 1'b0;
        end else begin
            video_hs <= !(h_cnt >= 9'd270 && h_cnt < 9'd296);
            video_vs <= !(v_cnt >= 9'd236 && v_cnt < 9'd244);
            video_hb <= (h_cnt >= 9'd256);
            video_vb <= (v_cnt >= 9'd224);
        end
    end

    logic vb_d1;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            vb_d1        <= 1'b0;
            has_collided <= 1'b0;
        end else begin
            vb_d1 <= video_vb;
            if (video_vb && !vb_d1) begin
                has_collided <= 1'b0;
            end else if (clk_pix && !video_hb && !video_vb) begin
                if (spr_visible && (bmp_pal == 3'b111)) begin
                    has_collided <= 1'b1;
                end
            end
        end
    end

    always_comb begin
        if (video_hb || video_vb) begin
            video_r = 6'b000000;
            video_g = 6'b000000;
            video_b = 6'b000000;
        end else if (spr_visible) begin
            video_r = {6{spr_rgb[2]}};
            video_g = {6{spr_rgb[1]}};
            video_b = {6{spr_rgb[0]}};
        end else if (bmp_pal != 3'b000) begin
            video_r = {6{bmp_pal[0]}};
            video_g = {6{bmp_pal[1]}};
            video_b = {6{bmp_pal[2]}};
        end else if (star_visible) begin
            video_r = {6{star_color[0]}};
            video_g = {6{star_color[1]}};
            video_b = {6{star_color[2]}};
        end else begin
            video_r = 6'b000000;
            video_g = 6'b000000;
            video_b = 6'b000000;
        end
    end

endmodule

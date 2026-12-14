module thehand_video (
    input  logic        clk_sys,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        clk,
    input  logic        reset_n,
    input  logic        cen_pix,
    input  logic [8:0]  scroll_x,
    input  logic        flip_screen,
    output logic [10:0] vram0_addr,
    input  logic [7:0]  vram0_data,
    output logic [10:0] cram_addr,
    input  logic [7:0]  cram_data,
    output logic [9:0]  vram1_addr,
    input  logic [7:0]  vram1_data,
    output logic [3:0]  video_r,
    output logic [3:0]  video_g,
    output logic [3:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hblank,
    output logic        video_vblank,
    output logic        vblank_irq
);

    logic [8:0]  h_cnt;
    logic [8:0]  v_cnt;
    logic [8:0]  v_fetch;
    logic [8:0]  h_fetch;
    logic [8:0]  x_pos;
    logic [8:0]  x_fetch;
    logic [7:0]  y_pos;
    logic [7:0]  y_fetch;

    logic [10:0] bg_vram_addr;
    logic [9:0]  st_vram_addr;
    logic [9:0]  sp_vram_addr;

    logic [5:0]  bg_pixel_idx;
    logic [5:0]  st_pixel_idx;
    logic [5:0]  sp_pixel_idx;
    logic        sp_pixel_valid;

    logic        is_status_col;
    logic        is_status_col_s1;
    logic        is_status_col_s2;

    logic        hblank_s0, hblank_s1, hblank_s2;
    logic        vblank_s0, vblank_s1, vblank_s2;

    logic [7:0]  prom_color_mem [0:31];
    logic [4:0]  prom_color_addr;
    logic [7:0]  prom_color_data;

    logic [7:0]  prom_lut_mem   [0:255];
    logic [8:0]  prom_lut_waddr;
    logic [7:0]  prom_lut_addr;
    logic [7:0]  prom_lut_data;

    logic [5:0]  final_lut_idx;
    logic [7:0]  rgb_raw;

    assign vram0_addr     = bg_vram_addr;
    assign cram_addr      = bg_vram_addr;
    assign prom_lut_waddr = ioctl_addr[8:0] - 9'h020;

    always_ff @(posedge clk_sys) begin
        if (ioctl_downl && ioctl_wr) begin
            if (ioctl_addr >= 25'h0B000 && ioctl_addr < 25'h0B020) begin
                prom_color_mem[ioctl_addr[4:0]] <= ioctl_dout;
            end else if (ioctl_addr >= 25'h0B020 && ioctl_addr < 25'h0B120) begin
                prom_lut_mem[prom_lut_waddr[7:0]] <= ioctl_dout;
            end
        end
    end

    assign prom_color_data = prom_color_mem[prom_color_addr];
    assign prom_lut_data   = prom_lut_mem[prom_lut_addr];

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            h_cnt <= 9'd0;
            v_cnt <= 9'd0;
        end else if (cen_pix) begin
            if (h_cnt == 9'd405) begin
                h_cnt <= 9'd0;
                if (v_cnt == 9'd261) begin
                    v_cnt <= 9'd0;
                end else begin
                    v_cnt <= v_cnt + 9'd1;
                end
            end else begin
                h_cnt <= h_cnt + 9'd1;
            end
        end
    end

    assign hblank_s0    = (h_cnt >= 9'd288);
    assign vblank_s0    = (v_cnt < 9'd16 || v_cnt >= 9'd240);
    assign video_hs     = (h_cnt >= 9'd318 && h_cnt < 9'd348);
    assign video_vs     = (v_cnt >= 9'd246 && v_cnt < 9'd250);
    assign video_hblank = hblank_s2;
    assign video_vblank = vblank_s2;
    assign vblank_irq   = (v_cnt == 9'd240 && h_cnt == 9'd0);

    assign h_fetch = (h_cnt >= 9'd398) ? (h_cnt - 9'd398) : (h_cnt + 9'd8);
    assign v_fetch = (h_cnt >= 9'd398) ? ((v_cnt == 9'd261) ? 9'd0 : (v_cnt + 9'd1)) : v_cnt;
    assign x_pos   = flip_screen ? (9'd287 - h_cnt)      : h_cnt;
    assign x_fetch = flip_screen ? (9'd287 - h_fetch)    : h_fetch;
    assign y_pos   = flip_screen ? (8'd255 - v_cnt[7:0]) : v_cnt[7:0];
    assign y_fetch = flip_screen ? (8'd255 - v_fetch[7:0]) : v_fetch[7:0];

    assign is_status_col = (x_pos[8:3] == 6'd0)  || (x_pos[8:3] == 6'd1)  || (x_pos[8:3] == 6'd2) ||
                           (x_pos[8:3] == 6'd33) || (x_pos[8:3] == 6'd34) || (x_pos[8:3] == 6'd35);

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            is_status_col_s1 <= 1'b0;
            is_status_col_s2 <= 1'b0;
            hblank_s1        <= 1'b0;
            hblank_s2        <= 1'b0;
            vblank_s1        <= 1'b0;
            vblank_s2        <= 1'b0;
        end else if (cen_pix) begin
            is_status_col_s1 <= is_status_col;
            is_status_col_s2 <= is_status_col_s1;
            hblank_s1        <= hblank_s0;
            hblank_s2        <= hblank_s1;
            vblank_s1        <= vblank_s0;
            vblank_s2        <= vblank_s1;
        end
    end

    assign vram1_addr = (h_cnt >= 9'd290 && h_cnt < 9'd398) ? sp_vram_addr : st_vram_addr;

    thehand_tiles tiles_inst (
        .clk_sys      (clk_sys),
        .ioctl_downl  (ioctl_downl),
        .ioctl_wr     (ioctl_wr),
        .ioctl_addr   (ioctl_addr),
        .ioctl_dout   (ioctl_dout),
        .clk          (clk),
        .cen_pix      (cen_pix),
        .h_fetch      (h_fetch),
        .x_pos        (x_pos),
        .x_fetch      (x_fetch),
        .y_pos        (y_pos),
        .y_fetch      (y_fetch),
        .scroll_x     (scroll_x),
        .is_status_col(is_status_col),
        .bg_vram_addr (bg_vram_addr),
        .bg_vram_data (vram0_data),
        .bg_cram_data (cram_data),
        .st_vram_addr (st_vram_addr),
        .st_vram_data (vram1_data),
        .bg_pixel_idx (bg_pixel_idx),
        .st_pixel_idx (st_pixel_idx)
    );

    thehand_sprites sprites_inst (
        .clk_sys       (clk_sys),
        .ioctl_downl   (ioctl_downl),
        .ioctl_wr      (ioctl_wr),
        .ioctl_addr    (ioctl_addr),
        .ioctl_dout    (ioctl_dout),
        .clk           (clk),
        .reset_n       (reset_n),
        .cen_pix       (cen_pix),
        .h_cnt         (h_cnt),
        .v_cnt         (v_cnt),
        .x_pos         (x_pos),
        .flip_screen   (flip_screen),
        .sp_vram_addr  (sp_vram_addr),
        .sp_vram_data  (vram1_data),
        .sp_pixel_idx  (sp_pixel_idx),
        .sp_pixel_valid(sp_pixel_valid)
    );

    assign final_lut_idx   = is_status_col_s2 ? st_pixel_idx : (sp_pixel_valid ? sp_pixel_idx : bg_pixel_idx);
    assign prom_lut_addr   = {2'b00, final_lut_idx};
    assign prom_color_addr = {2'b00, prom_lut_data[2:0]};
    assign rgb_raw         = (video_hblank || video_vblank) ? 8'd0 : prom_color_data;
    assign video_r         = {rgb_raw[2:0], rgb_raw[2]};
    assign video_g         = {rgb_raw[5:3], rgb_raw[5]};
    assign video_b         = {rgb_raw[7:6], rgb_raw[7:6]};

endmodule

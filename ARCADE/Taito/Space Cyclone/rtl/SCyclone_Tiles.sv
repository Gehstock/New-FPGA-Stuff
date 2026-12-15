module SCyclone_Tiles (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  h_cnt,
    input  logic [7:0]  v_cnt,
    input  logic        flip_screen,
    input  logic [7:0]  starscroll,

    output logic [12:0] vid_vram_addr,
    input  logic [7:0]  vid_vram0_q,
    input  logic [7:0]  vid_vram1_q,
    input  logic [7:0]  vid_vram2_q,

    input  logic [5:0]  frame_cnt,
    output logic [2:0]  bmp_pal,
    output logic [2:0]  star_color,
    output logic        star_visible
);

    logic [7:0] eff_x;
    logic [7:0] eff_y;
    assign eff_x = flip_screen ? (8'd255 - h_cnt) : h_cnt;
    assign eff_y = flip_screen ? (8'd223 - v_cnt) : v_cnt;

    assign vid_vram_addr = {eff_y, eff_x[7:3]};

    logic [7:0] star_x_scrolled;
    logic [7:0] star_y_shifted;
    assign star_x_scrolled = eff_x + starscroll;
    assign star_y_shifted  = eff_y + 8'd25;

    logic [9:0]  star_rom_addr;
    logic [7:0]  star_rom_q;
    logic [24:0] star_dl_addr;
    assign star_rom_addr = {star_y_shifted[7:3], star_x_scrolled[7:3]};
    assign star_dl_addr  = ioctl_addr - 25'h05C00;

    dpram #(10, 8) star_rom_inst (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr >= 25'h05C00) && (ioctl_addr < 25'h06000)),
        .addr_a   (star_dl_addr[9:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (star_rom_addr),
        .din_b    (8'h00),
        .dout_b   (star_rom_q)
    );

    logic [2:0] eff_x_d1;
    logic [2:0] star_x_d1;
    logic [2:0] star_y_d1;
    logic       star_clip_d1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            eff_x_d1     <= 3'd0;
            star_x_d1    <= 3'd0;
            star_y_d1    <= 3'd0;
            star_clip_d1 <= 1'b0;
        end else begin
            eff_x_d1     <= eff_x[2:0];
            star_x_d1    <= star_x_scrolled[2:0];
            star_y_d1    <= star_y_shifted[2:0];
            star_clip_d1 <= flip_screen ? (h_cnt < 8'd192) : (h_cnt >= 8'd64);
        end
    end

    assign bmp_pal      = {vid_vram2_q[eff_x_d1], vid_vram1_q[eff_x_d1], vid_vram0_q[eff_x_d1]};
    assign star_visible = star_clip_d1 && (star_rom_q[3:0] != 4'd0) &&
                          (star_x_d1 == 3'd7) && (star_y_d1 == 3'd7);
    wire [5:0] star_col_sum = frame_cnt[5:0] + {star_rom_q[3:0], 2'b00};
    assign star_color = star_col_sum[5:3];

endmodule

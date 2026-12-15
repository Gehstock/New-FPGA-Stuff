module SCyclone_Sprites (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  h_cnt,
    input  logic [7:0]  v_cnt,
    input  logic        flip_screen,

    input  logic [7:0]  sprite_xpos,
    input  logic [7:0]  sprite_ypos,
    input  logic [7:0]  sprite_colour,
    input  logic [7:0]  sprite_tile,

    output logic [2:0]  spr_rgb,
    output logic        spr_visible
);

    logic [7:0] eff_x;
    logic [7:0] eff_y;
    assign eff_x = flip_screen ? (8'd255 - h_cnt) : h_cnt;
    assign eff_y = flip_screen ? (8'd223 - v_cnt) : v_cnt;

    logic [7:0] spr_minx;
    logic [7:0] spr_miny;
    assign spr_minx = 8'hE0 - sprite_xpos;
    assign spr_miny = 8'hE0 - sprite_ypos;

    logic [8:0] spr_dx;
    logic [8:0] spr_dy;
    assign spr_dx = {1'b0, eff_x} - {1'b0, spr_minx};
    assign spr_dy = {1'b0, eff_y} - {1'b0, spr_miny};

    logic spr_in_bounds;
    assign spr_in_bounds = (eff_x >= spr_minx) && (spr_dx < 9'd32) &&
                           (eff_y >= spr_miny) && (spr_dy < 9'd32);

    logic [10:0] spr_rom_addr;
    logic [7:0]  spr_rom_q;
    logic [24:0] spr_dl_addr;
    assign spr_rom_addr = {sprite_tile[2:0], spr_dx[4:2], spr_dy[4:0]};
    assign spr_dl_addr  = ioctl_addr - 25'h05000;

    dpram #(11, 8) sprite_rom_inst (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr >= 25'h05000) && (ioctl_addr < 25'h05800)),
        .addr_a   (spr_dl_addr[10:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (spr_rom_addr),
        .din_b    (8'h00),
        .dout_b   (spr_rom_q)
    );

    logic [1:0] spr_dx_d1;
    logic       spr_in_bounds_d1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            spr_dx_d1        <= 2'd0;
            spr_in_bounds_d1 <= 1'b0;
        end else begin
            spr_dx_d1        <= spr_dx[1:0];
            spr_in_bounds_d1 <= spr_in_bounds;
        end
    end

    logic [1:0] spr_pix_raw;
    always_comb begin
        unique case (spr_dx_d1)
            2'd0: spr_pix_raw = {spr_rom_q[7], spr_rom_q[3]};
            2'd1: spr_pix_raw = {spr_rom_q[6], spr_rom_q[2]};
            2'd2: spr_pix_raw = {spr_rom_q[5], spr_rom_q[1]};
            2'd3: spr_pix_raw = {spr_rom_q[4], spr_rom_q[0]};
        endcase
    end

    logic [7:0] spr_pal_rom [0:15];
    logic [24:0] spr_pal_dl_addr;
    assign spr_pal_dl_addr = ioctl_addr - 25'h05800;

    always_ff @(posedge ioctl_clk) begin
        if (ioctl_wr && (ioctl_addr >= 25'h05800) && (ioctl_addr < 25'h05810)) begin
            spr_pal_rom[spr_pal_dl_addr[3:0]] <= ioctl_dout;
        end
    end

    logic [3:0] spr_pal_idx;
    logic [7:0] spr_pal_q;
    assign spr_visible = spr_in_bounds_d1 && (spr_pix_raw != 2'b00);
    assign spr_pal_idx = {sprite_colour[1:0], spr_pix_raw};
    assign spr_pal_q   = spr_pal_rom[spr_pal_idx];
    assign spr_rgb     = spr_pal_q[2:0];

endmodule

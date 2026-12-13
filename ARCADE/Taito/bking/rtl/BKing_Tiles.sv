module BKing_Tiles (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic [8:0]  x_pos,
    input  logic [8:0]  y_pos,
    input  logic [7:0]  scroll_x,
    input  logic [7:0]  scroll_y,
    input  logic [1:0]  palette_bank,
    input  logic        flip_screen,
    output logic [10:0] playfield_addr,
    input  logic [7:0]  playfield_q,
    output logic [2:0]  pixel_color,
    output logic [1:0]  pixel_palette
);

    logic [8:0] eff_x, eff_y;
    
    always_comb begin
        if (flip_screen) begin
            eff_x = x_pos; 
            eff_y = 9'd255 - y_pos;
        end else begin
            eff_x = 9'd255 - x_pos; 
            eff_y = y_pos;
        end
    end

    logic [4:0] tile_row;
    logic [2:0] pixel_y;
    assign tile_row = eff_y[7:3];
    assign pixel_y  = eff_y[2:0];

    logic [7:0] next_x_8bit;
    assign next_x_8bit = (x_pos >= 9'd256) ? 8'd0 : (x_pos[7:0] + 8'd8);

    logic [7:0] next_eff_x;
    assign next_eff_x = flip_screen ? next_x_8bit : (8'd255 - next_x_8bit);

    logic [9:0] addr_code, addr_code_reg;
    assign addr_code = {tile_row, next_eff_x[7:3]};

    logic [1:0] fetch_cnt;
    logic [2:0] x_pos_d;
    logic       pix_tick;

    assign pix_tick = (x_pos[2:0] != x_pos_d);
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fetch_cnt     <= 2'b00;
            addr_code_reg <= 10'd0;
            x_pos_d       <= 3'd0;
        end else begin
            x_pos_d <= x_pos[2:0];
            if (pix_tick && (x_pos[2:0] == 3'd2)) begin
                fetch_cnt     <= 2'b01;
                addr_code_reg <= addr_code;
            end else if (fetch_cnt != 2'b00) begin
                fetch_cnt <= fetch_cnt + 2'b01;
            end
        end
    end

    always_comb begin
        if (fetch_cnt == 2'b01) playfield_addr = {addr_code_reg, 1'b0};
        else                    playfield_addr = {addr_code_reg, 1'b1};
    end

    logic [7:0] code0_hold, code0_reg, code1_reg;

    always_ff @(posedge clk) begin
        if (fetch_cnt == 2'b10) begin
            code0_hold <= playfield_q;
        end else if (fetch_cnt == 2'b11) begin
            code0_reg <= code0_hold;
            code1_reg <= playfield_q;
        end
    end

    logic [9:0] tile_code;
    logic       tile_flip_x, tile_flip_y;

    assign tile_code   = {code1_reg[1:0], code0_reg};
    assign tile_flip_x = code1_reg[2];
    assign tile_flip_y = code1_reg[3];

    logic [2:0] rom_pixel_y;
    assign rom_pixel_y = tile_flip_y ? (3'd7 - pixel_y) : pixel_y;

    logic [11:0] rom_addr;
    assign rom_addr = {tile_code[8:0], rom_pixel_y};

    logic [7:0] r1_data, r2_data, r3_data, r4_data, r5_data, r6_data;

    dpram #(.address_width(12), .data_width(8)) ic5A (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr[24:12] == 13'h00A)),
        .addr_a(ioctl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(rom_addr),
        .din_b(8'h00),
        .dout_b(r1_data)
    );

    dpram #(.address_width(12), .data_width(8)) ic7A (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr[24:12] == 13'h00B)),
        .addr_a(ioctl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(rom_addr),
        .din_b(8'h00),
        .dout_b(r2_data)
    );

    dpram #(.address_width(12), .data_width(8)) ic8A (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr[24:12] == 13'h00C)),
        .addr_a(ioctl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(rom_addr),
        .din_b(8'h00),
        .dout_b(r3_data)
    );

    dpram #(.address_width(12), .data_width(8)) ic10A (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr[24:12] == 13'h00D)),
        .addr_a(ioctl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(rom_addr),
        .din_b(8'h00),
        .dout_b(r4_data)
    );

    dpram #(.address_width(12), .data_width(8)) ic11A (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr[24:12] == 13'h00E)),
        .addr_a(ioctl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(rom_addr),
        .din_b(8'h00),
        .dout_b(r5_data)
    );

    dpram #(.address_width(12), .data_width(8)) ic13A (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ioctl_wr && (ioctl_addr[24:12] == 13'h00F)),
        .addr_a(ioctl_addr[11:0]),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(rom_addr),
        .din_b(8'h00),
        .dout_b(r6_data)
    );

    logic [7:0] blue_mux, green_mux, red_mux;
    assign blue_mux  = tile_code[9] ? r2_data : r1_data;
    assign green_mux = tile_code[9] ? r4_data : r3_data;
    assign red_mux   = tile_code[9] ? r6_data : r5_data;

    logic [7:0] blue_rev, green_rev, red_rev;
    always_comb begin
        for (int i = 0; i < 8; i++) begin
            blue_rev[i]  = blue_mux[7 - i];
            green_rev[i] = green_mux[7 - i];
            red_rev[i]   = red_mux[7 - i];
        end
    end

    logic       eff_flip_x;
    assign eff_flip_x = flip_screen ? !tile_flip_x : tile_flip_x;

    logic [7:0] sr_blue, sr_green, sr_red;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sr_blue  <= 8'h00;
            sr_green <= 8'h00;
            sr_red   <= 8'h00;
        end else if (pix_tick) begin
            if (x_pos[2:0] == 3'd0) begin
                sr_blue  <= eff_flip_x ? blue_rev  : blue_mux;
                sr_green <= eff_flip_x ? green_rev : green_mux;
                sr_red   <= eff_flip_x ? red_rev   : red_mux;
            end else begin
                sr_blue  <= {sr_blue[6:0],  1'b0};
                sr_green <= {sr_green[6:0], 1'b0};
                sr_red   <= {sr_red[6:0],   1'b0};
            end
        end
    end

    assign pixel_color[0] = sr_blue[7];
    assign pixel_color[1] = sr_green[7];
    assign pixel_color[2] = sr_red[7];
    assign pixel_palette  = palette_bank;

endmodule

module ZeroHour_tile (
    input  wire        clk_vid,
    input  wire        ce_pix,
    input  wire        rst_n,
    input  wire        flip_screen,
    input  wire [8:0]  h_cnt,
    input  wire [8:0]  v_cnt,
    output wire [9:0]  vram_addr,
    input  wire [7:0]  vram_data,
    output reg  [16:1] tile_rom_addr,
    input  wire [15:0] tile_rom_data,
    output wire [1:0]  tile_pix,
    output wire [2:0]  tile_color
);


    wire [8:0] next_h  = (h_cnt == 9'd311) ? 9'd0 : (h_cnt + 9'd1);
    wire [8:0] pref_h  = (next_h >= 9'd304) ? (next_h - 9'd304) : (next_h + 9'd8);
    wire [7:0] fetch_h8 = next_h[8] ? 8'd255 : next_h[7:0];
    wire [7:0] fetch_x  = flip_screen ? ~fetch_h8 : fetch_h8;
    wire [7:0] eff_x   = flip_screen ? ~h_cnt[7:0]  : h_cnt[7:0];
    wire [7:0] eff_y   = flip_screen ? ~v_cnt[7:0]  : v_cnt[7:0];
    wire [4:0] f_col = fetch_x[7:3];
    wire [4:0] row   = eff_y[7:3];

    assign vram_addr = {row, f_col};

    reg [7:0] tile_code;
    reg [2:0] color_latch;
    reg [2:0] color_next;
    reg [7:0] plane0_next, plane1_next, plane0_reg, plane1_reg;
    reg [2:0] color_reg;
    wire [4:0] score_row = row + 5'd12;
    wire [2:0] score_col = {1'b0, score_row[4:3]} ^ 3'd7;
    wire [2:0] calc_col  = (f_col > 5'd27) ? score_col : vram_data[6:4];

    wire [10:0] byte_addr0 = {tile_code[6:0], 1'b1, eff_y[2:0]};
    wire [10:0] byte_addr1 = {tile_code[6:0], 1'b0, eff_y[2:0]};

    wire [2:0] step = next_h[2:0];

    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n) begin
            tile_code     <= 8'd0;
            color_latch   <= 3'd0;
            color_next    <= 3'd0;
            plane0_next   <= 8'd0;
            plane1_next   <= 8'd0;
            plane0_reg    <= 8'd0;
            plane1_reg    <= 8'd0;
            color_reg     <= 3'd0;
            tile_rom_addr <= 16'h1800;
        end else if (ce_pix) begin
            case (step)
                3'd0: begin
                    plane0_reg    <= plane0_next;
                    plane1_reg    <= plane1_next;
                    color_reg     <= color_next;
                    tile_code     <= vram_data;
                    color_latch   <= calc_col;
                end
                3'd1: begin
                    tile_rom_addr <= 16'h1800 + {6'd0, byte_addr0[10:1]};
                end
                3'd4: begin
                    plane0_next   <= byte_addr0[0] ? tile_rom_data[15:8] : tile_rom_data[7:0];
                    color_next    <= color_latch;
                    tile_rom_addr <= 16'h1800 + {6'd0, byte_addr1[10:1]};
                end
                3'd7: begin
                    plane1_next   <= byte_addr1[0] ? tile_rom_data[15:8] : tile_rom_data[7:0];
                end
                default: ;
            endcase
        end
    end

    wire [2:0] bit_sel = eff_x[2:0];
    wire       p0      = plane0_reg[bit_sel];
    wire       p1      = plane1_reg[bit_sel];

    assign tile_pix   = {p0, p1};
    assign tile_color = color_reg;

endmodule

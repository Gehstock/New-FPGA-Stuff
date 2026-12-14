module thehand_tiles (
    input  logic        clk_sys,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        clk,
    input  logic        cen_pix,
    input  logic [8:0]  h_fetch,
    input  logic [8:0]  x_pos,
    input  logic [8:0]  x_fetch,
    input  logic [7:0]  y_pos,
    input  logic [7:0]  y_fetch,
    input  logic [8:0]  scroll_x,
    input  logic        is_status_col,
    output logic [10:0] bg_vram_addr,
    input  logic [7:0]  bg_vram_data,
    input  logic [7:0]  bg_cram_data,
    output logic [9:0]  st_vram_addr,
    input  logic [7:0]  st_vram_data,
    output logic [5:0]  bg_pixel_idx,
    output logic [5:0]  st_pixel_idx
);

    logic [8:0]  bg_x_s0;
    logic [5:0]  bg_col_s0;
    logic [4:0]  bg_row;
    logic [2:0]  bg_fine_x_s0, bg_fine_x_s1, bg_fine_x_s2, bg_fine_y;
    logic [3:0]  bg_color_s2;
    logic [4:0]  st_col_pre;
    logic [4:0]  st_row;
    logic [2:0]  st_fine_x_s0, st_fine_x_s1, st_fine_x_s2, st_fine_y;
    logic [7:0]  st_code_latch;
    logic [3:0]  st_color_latch;
    logic [7:0]  st_code_s1;
    logic [3:0]  st_color_s1, st_color_s2;
    logic        is_status_s1;
    logic [11:0] bg_char_addr, st_char_addr, char_rom_addr;
    logic [7:0]  char_rom_data;
    logic [1:0]  bg_pix_bits, st_pix_bits;

    dpram #(12, 8) char_rom_inst (
        .clk_a   (clk_sys),
        .clk_b   (clk),
        .enable_a(ioctl_downl && (ioctl_addr >= 25'h09000) && (ioctl_addr < 25'h0A000)),
        .we_a    (ioctl_wr),
        .addr_a  (ioctl_addr[11:0]),
        .din_a   (ioctl_dout),
        .dout_a  (),
        .enable_b(cen_pix),
        .we_b    (1'b0),
        .addr_b  (char_rom_addr),
        .din_b   (8'd0),
        .dout_b  (char_rom_data)
    );

    assign bg_x_s0      = x_pos - scroll_x - 9'd16;
    assign bg_col_s0    = 6'd63 - bg_x_s0[8:3];
    assign bg_row       = 5'd31 - y_pos[7:3];
    assign bg_fine_x_s0 = bg_x_s0[2:0];
    assign bg_fine_y    = 3'd7 - y_pos[2:0];

    assign bg_vram_addr = {bg_col_s0[5], bg_row, bg_col_s0[4:0]};

    always_ff @(posedge clk) begin
        if (cen_pix) begin
            is_status_s1 <= is_status_col;
            bg_fine_x_s1 <= bg_fine_x_s0;
            bg_fine_x_s2 <= bg_fine_x_s1;
            bg_color_s2  <= bg_cram_data[3:0];
        end
    end

    assign bg_char_addr = {bg_vram_data, bg_fine_x_s1[2], bg_fine_y};

    always_comb begin
        case (bg_fine_x_s2[1:0])
            2'd0: bg_pix_bits = {char_rom_data[7], char_rom_data[3]};
            2'd1: bg_pix_bits = {char_rom_data[6], char_rom_data[2]};
            2'd2: bg_pix_bits = {char_rom_data[5], char_rom_data[1]};
            2'd3: bg_pix_bits = {char_rom_data[4], char_rom_data[0]};
        endcase
    end

    always_comb begin
        case (x_fetch[8:3])
            6'd0:    st_col_pre = 5'd1;
            6'd1:    st_col_pre = 5'd0;
            6'd2:    st_col_pre = 5'd2;
            6'd33:   st_col_pre = 5'd13;
            6'd34:   st_col_pre = 5'd15;
            6'd35:   st_col_pre = 5'd14;
            default: st_col_pre = 5'd1;
        endcase
    end

    assign st_row       = 5'd31 - y_fetch[7:3];
    assign st_fine_x_s0 = x_pos[2:0];
    assign st_fine_y    = 3'd7 - y_pos[2:0];

    always_ff @(posedge clk) begin
        if (cen_pix) begin
            case (h_fetch[2:0])
                3'd0: begin
                    st_code_s1   <= st_code_latch;
                    st_color_s1  <= st_color_latch;
                    st_vram_addr <= {st_row, st_col_pre};
                end
                3'd2: begin
                    st_code_latch <= st_vram_data;
                    st_vram_addr  <= {st_row, st_col_pre} + 10'h010;
                end
                3'd4: st_color_latch <= st_vram_data[3:0];
                default: ;
            endcase
            st_fine_x_s1 <= st_fine_x_s0;
            st_fine_x_s2 <= st_fine_x_s1;
            st_color_s2  <= st_color_s1;
        end
    end

    assign st_char_addr  = {st_code_s1, st_fine_x_s1[2], st_fine_y};
    assign char_rom_addr = is_status_s1 ? st_char_addr : bg_char_addr;

    always_comb begin
        case (st_fine_x_s2[1:0])
            2'd0: st_pix_bits = {char_rom_data[7], char_rom_data[3]};
            2'd1: st_pix_bits = {char_rom_data[6], char_rom_data[2]};
            2'd2: st_pix_bits = {char_rom_data[5], char_rom_data[1]};
            2'd3: st_pix_bits = {char_rom_data[4], char_rom_data[0]};
        endcase
    end

    assign bg_pixel_idx = {bg_color_s2, bg_pix_bits};
    assign st_pixel_idx = {st_color_s2, st_pix_bits};

endmodule

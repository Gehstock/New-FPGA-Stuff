module SpaceTactics_Video (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic  [3:0] pixel_div_cnt,
    input  logic        pixel_tick,

    input  logic        rom_write_en,
    input  logic [24:0] rom_write_addr,
    input  logic  [7:0] rom_write_data,

    input  logic  [8:0] raster_h,
    input  logic  [8:0] raster_v,
    input  logic        crt_flip,
    input  logic  [3:0] h_offset,
    input  logic  [3:0] v_offset,

    input  logic  [1:0] palette_bank,
    input  logic        thruster_on,
    input  logic signed [8:0] aim_pos_x,
    input  logic signed [8:0] aim_pos_y,
    input  logic  [7:0] scroll_y_layer_d,
    input  logic  [7:0] scroll_y_layer_e,
    input  logic  [7:0] scroll_y_layer_f,

    input  logic [63:0] laser_beam_mask,

    output logic [11:0] vram_raddr_b,
    output logic [11:0] vram_raddr_d,
    output logic [11:0] vram_raddr_e,
    output logic [11:0] vram_raddr_f,
    input  logic  [7:0] vram_rdata_b,
    input  logic  [7:0] vram_rdata_d,
    input  logic  [7:0] vram_rdata_e,
    input  logic  [7:0] vram_rdata_f,

    output logic        pixel_ce,
    output logic  [1:0] video_r,
    output logic  [1:0] video_g,
    output logic  [1:0] video_b,
    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank
);

    wire        wr_palette_rom = rom_write_en && (rom_write_addr[15:11] == 5'b00111);
    logic [9:0] palette_addr   = 10'd0;
    wire  [7:0] palette_rom_q;

    dpram #( 11, 8 ) rom_color_palette (
        .clk_a    ( clk_sys              ),
        .enable_a ( 1'b1                 ),
        .we_a     ( wr_palette_rom       ),
        .addr_a   ( rom_write_addr[10:0] ),
        .din_a    ( rom_write_data       ),
        .dout_a   (                      ),
        .clk_b    ( clk_sys              ),
        .enable_b ( 1'b1                 ),
        .we_b     ( 1'b0                 ),
        .addr_b   ( {1'b0, palette_addr} ),
        .din_b    ( 8'd0                 ),
        .dout_b   ( palette_rom_q        )
    );

    logic [8:0] lookahead_h, lookahead_v;
    always_comb begin
        lookahead_h = raster_h + 9'd1;
        lookahead_v = raster_v;
        if (lookahead_h == 9'd328) begin
            lookahead_h = 9'd0;
            lookahead_v = (raster_v == 9'd261) ? 9'd0 : (raster_v + 9'd1);
        end
    end

    wire  [7:0] flipped_h        = crt_flip ? (lookahead_h[7:0] - 8'd2) : (8'd255 - lookahead_h[7:0]);
    wire  [8:0] flipped_v        = crt_flip ? (9'd231 - lookahead_v) : lookahead_v;
    wire signed [9:0] world_x_s  = $signed({2'b00, flipped_h}) + {aim_pos_x[8], aim_pos_x};
    wire signed [9:0] world_y_s  = $signed({1'b0, flipped_v})  - {aim_pos_y[8], aim_pos_y};
    wire        in_world_bounds  = (world_x_s >= 10'sd0) && (world_x_s < 10'sd256) && (world_y_s >= 10'sd0) && (world_y_s < 10'sd256);
    wire  [7:0] world_x          = world_x_s[7:0];
    wire  [7:0] world_y          = world_y_s[7:0];
    wire  [7:0] layer_d_y        = world_y - scroll_y_layer_d;
    wire  [7:0] layer_e_y        = world_y - scroll_y_layer_e;
    wire  [7:0] layer_f_y        = world_y - scroll_y_layer_f;

    logic [2:0] char_row_b, char_row_d, char_row_e, char_row_f, char_bit_sel;
    logic [3:0] char_color_idx;
    logic       world_valid_s1, world_valid_s2;

    always_ff @(posedge clk_sys) begin
        case (pixel_div_cnt)
            4'd0: begin
                vram_raddr_b   <= {2'b00, world_y[7:3],   world_x[7:3]};
                vram_raddr_d   <= {2'b00, layer_d_y[7:3], world_x[7:3]};
                vram_raddr_e   <= {2'b00, layer_e_y[7:3], world_x[7:3]};
                vram_raddr_f   <= {2'b00, layer_f_y[7:3], world_x[7:3]};
                char_row_b     <= world_y[2:0];
                char_row_d     <= layer_d_y[2:0];
                char_row_e     <= layer_e_y[2:0];
                char_row_f     <= layer_f_y[2:0];
                char_bit_sel   <= 3'd7 - world_x[2:0];
                world_valid_s1 <= in_world_bounds;
            end
            4'd3: begin
                char_color_idx <= vram_rdata_b[7:4];
                vram_raddr_b   <= {1'b1, vram_rdata_b, char_row_b};
                vram_raddr_d   <= {1'b1, vram_rdata_d, char_row_d};
                vram_raddr_e   <= {1'b1, vram_rdata_e, char_row_e};
                vram_raddr_f   <= {1'b1, vram_rdata_f, char_row_f};
                world_valid_s2 <= world_valid_s1;
            end
            4'd6: begin
                palette_addr <= world_valid_s2 ? {palette_bank, vram_rdata_d[char_bit_sel], vram_rdata_e[char_bit_sel], vram_rdata_f[char_bit_sel], vram_rdata_b[char_bit_sel], char_color_idx} : 10'd0;
            end
            default: ;
        endcase
    end

    function automatic [29:0] lookup_laser_segment(input [5:0] seg_id);
        case (seg_id)
            6'd5:  lookup_laser_segment = {7'd0,   7'd2,   8'd213, 8'd216};
            6'd6:  lookup_laser_segment = {7'd2,   7'd5,   8'd210, 8'd213};
            6'd7:  lookup_laser_segment = {7'd5,   7'd8,   8'd207, 8'd210};
            6'd8:  lookup_laser_segment = {7'd8,   7'd12,  8'd204, 8'd207};
            6'd9:  lookup_laser_segment = {7'd12,  7'd15,  8'd202, 8'd204};
            6'd10: lookup_laser_segment = {7'd15,  7'd18,  8'd199, 8'd202};
            6'd11: lookup_laser_segment = {7'd18,  7'd21,  8'd196, 8'd199};
            6'd12: lookup_laser_segment = {7'd21,  7'd24,  8'd193, 8'd196};
            6'd13: lookup_laser_segment = {7'd24,  7'd28,  8'd190, 8'd193};
            6'd14: lookup_laser_segment = {7'd28,  7'd31,  8'd187, 8'd190};
            6'd16: lookup_laser_segment = {7'd31,  7'd34,  8'd184, 8'd187};
            6'd17: lookup_laser_segment = {7'd34,  7'd37,  8'd181, 8'd184};
            6'd18: lookup_laser_segment = {7'd37,  7'd40,  8'd178, 8'd181};
            6'd19: lookup_laser_segment = {7'd40,  7'd44,  8'd175, 8'd178};
            6'd20: lookup_laser_segment = {7'd44,  7'd47,  8'd173, 8'd175};
            6'd21: lookup_laser_segment = {7'd47,  7'd49,  8'd171, 8'd173};
            6'd22: lookup_laser_segment = {7'd49,  7'd52,  8'd169, 8'd171};
            6'd23: lookup_laser_segment = {7'd52,  7'd54,  8'd167, 8'd169};
            6'd24: lookup_laser_segment = {7'd54,  7'd56,  8'd165, 8'd167};
            6'd25: lookup_laser_segment = {7'd56,  7'd59,  8'd163, 8'd165};
            6'd26: lookup_laser_segment = {7'd59,  7'd61,  8'd161, 8'd163};
            6'd27: lookup_laser_segment = {7'd61,  7'd64,  8'd159, 8'd161};
            6'd28: lookup_laser_segment = {7'd64,  7'd66,  8'd157, 8'd159};
            6'd29: lookup_laser_segment = {7'd66,  7'd68,  8'd155, 8'd157};
            6'd30: lookup_laser_segment = {7'd68,  7'd71,  8'd153, 8'd155};
            6'd32: lookup_laser_segment = {7'd71,  7'd73,  8'd151, 8'd153};
            6'd33: lookup_laser_segment = {7'd73,  7'd76,  8'd149, 8'd151};
            6'd34: lookup_laser_segment = {7'd76,  7'd78,  8'd147, 8'd149};
            6'd35: lookup_laser_segment = {7'd78,  7'd80,  8'd145, 8'd147};
            6'd36: lookup_laser_segment = {7'd80,  7'd83,  8'd144, 8'd145};
            6'd37: lookup_laser_segment = {7'd83,  7'd85,  8'd142, 8'd144};
            6'd38: lookup_laser_segment = {7'd85,  7'd88,  8'd140, 8'd142};
            6'd39: lookup_laser_segment = {7'd88,  7'd90,  8'd138, 8'd140};
            6'd40: lookup_laser_segment = {7'd90,  7'd92,  8'd136, 8'd138};
            6'd41: lookup_laser_segment = {7'd92,  7'd95,  8'd134, 8'd136};
            6'd42: lookup_laser_segment = {7'd95,  7'd96,  8'd133, 8'd134};
            6'd43: lookup_laser_segment = {7'd96,  7'd98,  8'd132, 8'd133};
            6'd44: lookup_laser_segment = {7'd98,  7'd100, 8'd131, 8'd132};
            6'd45: lookup_laser_segment = {7'd100, 7'd101, 8'd130, 8'd131};
            6'd46: lookup_laser_segment = {7'd101, 7'd103, 8'd129, 8'd130};
            6'd48: lookup_laser_segment = {7'd103, 7'd104, 8'd128, 8'd129};
            6'd49: lookup_laser_segment = {7'd104, 7'd106, 8'd127, 8'd128};
            6'd50: lookup_laser_segment = {7'd106, 7'd108, 8'd126, 8'd127};
            6'd51: lookup_laser_segment = {7'd108, 7'd109, 8'd125, 8'd126};
            6'd52: lookup_laser_segment = {7'd109, 7'd111, 8'd124, 8'd125};
            6'd53: lookup_laser_segment = {7'd111, 7'd112, 8'd123, 8'd124};
            6'd54: lookup_laser_segment = {7'd112, 7'd114, 8'd122, 8'd123};
            6'd55: lookup_laser_segment = {7'd114, 7'd116, 8'd121, 8'd122};
            6'd56: lookup_laser_segment = {7'd116, 7'd117, 8'd120, 8'd121};
            6'd57: lookup_laser_segment = {7'd117, 7'd119, 8'd119, 8'd120};
            6'd58: lookup_laser_segment = {7'd119, 7'd120, 8'd118, 8'd119};
            6'd59: lookup_laser_segment = {7'd120, 7'd122, 8'd117, 8'd118};
            6'd60: lookup_laser_segment = {7'd122, 7'd124, 8'd116, 8'd117};
            6'd61: lookup_laser_segment = {7'd124, 7'd125, 8'd116, 8'd117};
            6'd62: lookup_laser_segment = {7'd125, 7'd127, 8'd115, 8'd116};
            default: lookup_laser_segment = 30'd0;
        endcase
    endfunction

    wire  [8:0] next_raster_v  = (raster_v == 9'd261) ? 9'd0 : (raster_v + 9'd1);
    wire  [8:0] next_screen_y  = crt_flip ? (9'd231 - next_raster_v) : next_raster_v;
    wire  [8:0] screen_pos_x   = crt_flip ? (9'd255 - raster_h) : raster_h;
    wire  [8:0] screen_pos_y   = crt_flip ? (9'd231 - raster_v) : raster_v;

    logic [6:0] seg_scan_cnt   = 7'd64;
    wire [29:0] seg_bounds     = lookup_laser_segment(seg_scan_cnt[5:0]);
    wire  [6:0] seg_x_start    = seg_bounds[29:23];
    wire  [6:0] seg_x_end      = seg_bounds[22:16];
    wire  [7:0] seg_y_start    = seg_bounds[15:8];
    wire  [7:0] seg_y_end      = seg_bounds[7:0];

    logic [6:0] next_beam_x0 [0:1], next_beam_x1 [0:1];
    logic [6:0] line_beam_x0 [0:1], line_beam_x1 [0:1];
    logic [1:0] next_beam_en = 2'd0;
    logic [1:0] line_beam_en = 2'd0;

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            seg_scan_cnt <= 7'd64;
            next_beam_en <= 2'd0;
            line_beam_en <= 2'd0;
        end else begin
            if (pixel_tick && (raster_h == 9'd256)) begin
                seg_scan_cnt <= 7'd0;
                next_beam_en <= 2'd0;
            end else if (!seg_scan_cnt[6]) begin
                seg_scan_cnt <= seg_scan_cnt + 7'd1;
                if (laser_beam_mask[seg_scan_cnt[5:0]] && (seg_x_end != 7'd0) && (next_raster_v < 9'd232) &&
                    (next_screen_y >= {1'b0, seg_y_start}) && (next_screen_y < {1'b0, seg_y_end})) begin
                    if (!next_beam_en[0]) begin
                        next_beam_en[0] <= 1'b1;
                        next_beam_x0[0] <= seg_x_start;
                        next_beam_x1[0] <= seg_x_end;
                    end else begin
                        next_beam_en[1] <= 1'b1;
                        next_beam_x0[1] <= seg_x_start;
                        next_beam_x1[1] <= seg_x_end;
                    end
                end
            end
            if (pixel_tick && (raster_h == 9'd327)) begin
                line_beam_en <= next_beam_en;
                line_beam_x0 <= next_beam_x0;
                line_beam_x1 <= next_beam_x1;
            end
        end
    end

    wire [6:0] sym_half_x      = raster_h[7] ? ~raster_h[6:0] : raster_h[6:0];
    wire       laser_pixel_on  = (raster_h < 9'd256) && (raster_v < 9'd232) &&
                                 ((line_beam_en[0] && (sym_half_x >= line_beam_x0[0]) && (sym_half_x < line_beam_x1[0])) ||
                                  (line_beam_en[1] && (sym_half_x >= line_beam_x0[1]) && (sym_half_x < line_beam_x1[1])));
    wire       sight_pixel_on  = thruster_on && (raster_v < 9'd232) &&
                                 ((screen_pos_x == 9'd127) || (screen_pos_x == 9'd128)) &&
                                 ((screen_pos_y == 9'd113) || (screen_pos_y == 9'd114));

    wire       active_h        = (raster_h < 9'd256);
    wire       active_v        = (raster_v < 9'd232);
    wire [8:0] hsync_start_pos = 9'd272 + {{5{h_offset[3]}}, h_offset};
    wire [8:0] vsync_start_pos = 9'd240 + {{5{v_offset[3]}}, v_offset};
    wire [3:0] color_nibble    = palette_rom_q[3:0];

    always_ff @(posedge clk_sys) begin
        pixel_ce <= pixel_tick;
        if (pixel_tick) begin
            if (sight_pixel_on) begin
                video_r <= 2'b11;
                video_g <= 2'b00;
                video_b <= 2'b00;
            end else if (laser_pixel_on) begin
                video_r <= 2'b00;
                video_g <= 2'b11;
                video_b <= 2'b00;
            end else begin
                video_r <= {2{color_nibble[0]}};
                video_g <= color_nibble[1] ? (color_nibble[3] ? 2'b01 : 2'b11) : 2'b00;
                video_b <= {2{color_nibble[2]}};
            end
            hblank <= ~active_h;
            vblank <= ~active_v;
            hsync  <= (raster_h >= hsync_start_pos) && (raster_h < (hsync_start_pos + 9'd24));
            vsync  <= (raster_v >= vsync_start_pos) && (raster_v < (vsync_start_pos + 9'd3));
        end
    end

endmodule

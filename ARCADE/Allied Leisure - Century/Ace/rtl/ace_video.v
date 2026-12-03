module ace_video (
    input  wire         clk_18m,
    input  wire         video_en,
    input  wire         reset,   
    input  wire         overlay,
    input  wire [15:0]  cpu_addr,
    input  wire [7:0]   cpu_data_in,
    input  wire         cpu_wr_n,
    input  wire         cpu_en,
    output wire [7:0]   score_ram_cpu_out,
    output wire [7:0]   char_ram_cpu_out,
    output reg  [3:0]   r,
    output reg  [3:0]   g,
    output reg  [3:0]   b,
    output reg          hsync,
    output reg          vsync,
    output wire         hblank,
    output wire         vblank
);

    parameter H_ACTIVE = 256;
    parameter H_FRONT  = 16;
    parameter H_SYNC   = 48;
    parameter H_BACK   = 64;
    parameter H_TOTAL  = 384; 
    parameter V_ACTIVE = 256;
    parameter V_FRONT  = 4;
    parameter V_SYNC   = 3;
    parameter V_BACK   = 11;
    parameter V_TOTAL  = 274; 

    reg [8:0] h_count;
    reg [8:0] v_count;
    reg [7:0] sprite_regs [5:0];

    assign hblank = (h_count >= H_ACTIVE);
    assign vblank = (v_count >= V_ACTIVE);

    reg [1:0] clk_div;
    always @(posedge clk_18m or posedge reset) begin
        if (reset) clk_div <= 2'd0;
        else clk_div <= (clk_div == 2'd2) ? 2'd0 : clk_div + 1'b1;
    end
    wire pix_en = (clk_div == 2'd2);

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            h_count <= 9'd0;
            v_count <= 9'd0;
        end else if (pix_en) begin
            if (h_count == H_TOTAL - 1) begin
                h_count <= 9'd0;
                if (v_count == V_TOTAL - 1) begin
                    v_count <= 9'd0;
                end else begin
                    v_count <= v_count + 1'b1;
                end
            end else begin
                h_count <= h_count + 1'b1;
            end
        end
    end

    always @(posedge clk_18m) begin
        hsync <= ~((h_count >= (H_ACTIVE + H_FRONT)) && (h_count < (H_ACTIVE + H_FRONT + H_SYNC)));
        vsync <= ~((v_count >= (V_ACTIVE + V_FRONT)) && (v_count < (V_ACTIVE + V_FRONT + V_SYNC)));
    end

    wire cs_score_ram = (cpu_addr >= 16'h2000 && cpu_addr <= 16'h20FF);
    wire cs_char_ram  = (cpu_addr >= 16'h8000 && cpu_addr <= 16'h80FF);
    wire cs_sprite_wr = (cpu_addr >= 16'hc000 && cpu_addr <= 16'hc005);

    always @(posedge clk_18m) begin
        if (cpu_en && !cpu_wr_n && cs_sprite_wr) begin
            sprite_regs[cpu_addr[2:0]] <= cpu_data_in;
        end
    end

    wire [7:0] p2_x      = sprite_regs[0] - 8'd16; 
    wire [7:0] p2_y      = sprite_regs[1];
    wire [7:0] p1_x      = sprite_regs[2] - 8'd16; 
    wire [7:0] p1_y      = sprite_regs[3];
    wire [7:0] bullet_x  = sprite_regs[4] - 8'd16; 
    wire [7:0] bullet_y  = sprite_regs[5];

    wire [8:0] p2_x_diff = h_count - {1'b0, p2_x};
    wire [8:0] p2_y_diff = v_count - {1'b0, p2_y};
    wire [8:0] p1_x_diff = h_count - {1'b0, p1_x};
    wire [8:0] p1_y_diff = v_count - {1'b0, p1_y};
    wire [8:0] bl_x_diff = h_count - {1'b0, bullet_x};
    wire [8:0] bl_y_diff = v_count - {1'b0, bullet_y};

    wire p2_draw     = (p2_x_diff < 9'd16) && (p2_y_diff < 9'd16);
    wire p1_draw     = (p1_x_diff < 9'd16) && (p1_y_diff < 9'd16);
    wire bullet_draw = (bl_x_diff < 9'd16) && (bl_y_diff < 9'd16);

    wire [3:0] p2_x_fine = p2_x_diff[3:0];
    wire [3:0] p2_y_fine = p2_y_diff[3:0];
    wire [3:0] p1_x_fine = p1_x_diff[3:0];
    wire [3:0] p1_y_fine = p1_y_diff[3:0];
    wire [3:0] bl_x_fine = bl_x_diff[3:0];
    wire [3:0] bl_y_fine = bl_y_diff[3:0];

    wire [3:0] bg_tile_h = h_count[7:4];
    wire [3:0] bg_tile_v = v_count[7:4];
    wire is_border = (bg_tile_v == 4'd0) || ((bg_tile_v >= 4'd1 && bg_tile_v <= 4'd14) && (bg_tile_h == 4'd0 || bg_tile_h == 4'd15));
    wire [2:0] active_tile = 3'd0; 

    wire [3:0] bg_x_fine = h_count[3:0];
    wire [3:0] bg_y_fine = v_count[3:0];
    wire [8:0] gfx_rom_addr = {active_tile[2:0], bg_y_fine[3:0], bg_x_fine[3:2]};
    wire [3:0] gfx_rom_data; 

    ace_gfx_rom gfx_rom_inst (
        .clk(clk_18m),
        .addr(gfx_rom_addr), 
        .data(gfx_rom_data)
    );

    wire score_area = (v_count >= 9'd224) && (v_count < 9'd256);
    wire [8:0] score_y_diff = v_count - 9'd224;

    wire [3:0] score_char_y = score_y_diff[4:1];
    wire [2:0] score_char_x = h_count[7:5];
    wire       score_byte_sel = h_count[4];

    wire [7:0] vram_score_video_addr = {score_char_x, score_char_y, score_byte_sel};
    wire [7:0] score_ram_data;

    dpram #(8,8) internal_score_ram (
        .clk_a(clk_18m),
        .enable_a(1'b1),
        .we_a(cs_score_ram && !cpu_wr_n && cpu_en),
        .addr_a(cpu_addr[7:0]),
        .din_a(cpu_data_in),
        .dout_a(score_ram_cpu_out),
		  .clk_b(clk_18m),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(vram_score_video_addr), 
        .din_b(8'h00),
        .dout_b(score_ram_data)
    );

    wire [7:0] p2_char_ram_addr = {p2_y_fine[3:0], p2_x_fine[3:0]}; 
    wire [7:0] p1_char_ram_addr = {p1_y_fine[3:0], p1_x_fine[3:0]};
    wire [7:0] bl_char_ram_addr = {bl_y_fine[3:0], bl_x_fine[3:0]};

    wire [7:0] p2_char_ram_data;
    wire [7:0] p1_char_ram_data;
    wire [7:0] bl_char_ram_data;

    dpram #(8,8) internal_char_ram_p2 (
        .clk_a(clk_18m), 
		  .enable_a(1'b1), 
		  .we_a(cs_char_ram && !cpu_wr_n && cpu_en),
        .addr_a(cpu_addr[7:0]), 
		  .din_a({5'b00000, cpu_data_in[2:0]}), 
		  .dout_a(char_ram_cpu_out),
		  .clk_b(clk_18m),
        .enable_b(1'b1), 
		  .we_b(1'b0), 
		  .addr_b(p2_char_ram_addr), 
		  .din_b(8'h00), 
		  .dout_b(p2_char_ram_data)
    );

    dpram #(8,8) internal_char_ram_p1 (
        .clk_a(clk_18m), 
		  .enable_a(1'b1), 
		  .we_a(cs_char_ram && !cpu_wr_n && cpu_en),
        .addr_a(cpu_addr[7:0]), 
		  .din_a({5'b00000, cpu_data_in[2:0]}), 
		  .dout_a(),
		  .clk_b(clk_18m),
        .enable_b(1'b1), 
		  .we_b(1'b0), 
		  .addr_b(p1_char_ram_addr), 
		  .din_b(8'h00), 
		  .dout_b(p1_char_ram_data)
    );

    dpram #(8,8) internal_char_ram_bl (
        .clk_a(clk_18m), 
		  .enable_a(1'b1), 
		  .we_a(cs_char_ram && !cpu_wr_n && cpu_en),
        .addr_a(cpu_addr[7:0]), 
		  .din_a({5'b00000, cpu_data_in[2:0]}), 
		  .dout_a(),
		  .clk_b(clk_18m),
        .enable_b(1'b1), 
		  .we_b(1'b0), 
		  .addr_b(bl_char_ram_addr), 
		  .din_b(8'h00), 
		  .dout_b(bl_char_ram_data)
    );

    reg p1_draw_pipe1, p1_draw_pipe2;
    reg p2_draw_pipe1, p2_draw_pipe2;
    reg bl_draw_pipe1, bl_draw_pipe2;
    reg is_border_pipe1, is_border_pipe2;
    reg score_area_pipe1, score_area_pipe2;
    reg hblank_pipe1, hblank_pipe2;
    reg vblank_pipe1, vblank_pipe2;

    reg [3:0] score_x_fine_pipe1, score_x_fine_pipe2;
    reg [1:0] bg_x_fine_pipe1, bg_x_fine_pipe2;

    always @(posedge clk_18m) begin
        p1_draw_pipe1           <= p1_draw;
        p1_draw_pipe2           <= p1_draw_pipe1;
        p2_draw_pipe1           <= p2_draw;
        p2_draw_pipe2           <= p2_draw_pipe1;
        bl_draw_pipe1           <= bullet_draw;
        bl_draw_pipe2           <= bl_draw_pipe1;
        is_border_pipe1         <= is_border;
        is_border_pipe2         <= is_border_pipe1;
        score_area_pipe1        <= score_area;
        score_area_pipe2        <= score_area_pipe1;
        hblank_pipe1            <= hblank;
        hblank_pipe2            <= hblank_pipe1;
        vblank_pipe1            <= vblank;
        vblank_pipe2            <= vblank_pipe1;

        score_x_fine_pipe1      <= h_count[3:0];
        score_x_fine_pipe2      <= score_x_fine_pipe1;
        bg_x_fine_pipe1         <= bg_x_fine[1:0];
        bg_x_fine_pipe2         <= bg_x_fine_pipe1;
    end

    reg [7:0] p2_char_ram_data_out;
    reg [7:0] p1_char_ram_data_out;
    reg [7:0] bl_char_ram_data_out;
    reg [7:0] score_ram_data_out;

    always @(posedge clk_18m) begin
        p2_char_ram_data_out <= p2_char_ram_data;
        p1_char_ram_data_out <= p1_char_ram_data;
        bl_char_ram_data_out <= bl_char_ram_data;
        score_ram_data_out   <= score_ram_data;
    end

    wire [2:0] score_rom_pixel_x = score_x_fine_pipe2[3:1];
    wire score_pixel  = score_ram_data_out[3'd7 - score_rom_pixel_x];

    wire p2_pixel     = p2_char_ram_data_out[0]; 
    wire p1_pixel     = p1_char_ram_data_out[1];
    wire bullet_pixel = bl_char_ram_data_out[2];
    wire bg_pixel     = is_border_pipe2 && gfx_rom_data[2'd3 - bg_x_fine_pipe2];

    always @(posedge clk_18m or posedge reset) begin
        if (reset) begin
            r <= 4'h0;
            g <= 4'h0;
            b <= 4'h0;
        end else begin
            if (hblank_pipe2 || vblank_pipe2) begin
                r <= 4'h0; 
                g <= 4'h0; 
                b <= 4'h0; 
            end else if (overlay) begin
                r <= 4'h1; 
                g <= 4'h6; 
                b <= 4'hA; 
                if (bl_draw_pipe2 && bullet_pixel) begin
                    r <= 4'hF; g <= 4'hF; b <= 4'h0;
                end else if (p1_draw_pipe2 && p1_pixel) begin
                    r <= 4'h0; g <= 4'hF; b <= 4'h0; 
                end else if (p2_draw_pipe2 && p2_pixel) begin
                    r <= 4'hF; g <= 4'h0; b <= 4'h0; 
                end else if (score_area_pipe2 && score_pixel) begin
                    r <= 4'hF; g <= 4'hF; b <= 4'hF; 
                end else if (bg_pixel) begin
                    r <= 4'h8; g <= 4'h8; b <= 4'h8; 
                end
            end else begin
                r <= 4'h8; 
                g <= 4'h8; 
                b <= 4'h8; 
                if (bl_draw_pipe2 && bullet_pixel) begin
                    r <= 4'hF; g <= 4'hF; b <= 4'hF;
                end else if (p1_draw_pipe2 && p1_pixel) begin
                    r <= 4'h0; g <= 4'h0; b <= 4'h0; 
                end else if (p2_draw_pipe2 && p2_pixel) begin
                    r <= 4'hF; g <= 4'hF; b <= 4'hF; 
                end else if (score_area_pipe2 && score_pixel) begin
                    r <= 4'hF; g <= 4'hF; b <= 4'hF; 
                end else if (bg_pixel) begin
                    r <= 4'hF; g <= 4'hF; b <= 4'hF;
					end
				end
			end
		end
endmodule

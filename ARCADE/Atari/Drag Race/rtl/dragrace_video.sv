module dragrace_video (
    input  logic       clk_12m096,
    input  logic       rst_n,
    input  logic       color_overlay,
    input  logic       pf_we,
    input  logic [7:0] pf_addr,
    input  logic [7:0] pf_din,
    input  logic       pos_we,
    input  logic [7:0] pos_addr,
    input  logic [7:0] pos_din,
    output logic       ce_pixel,
    output logic [8:0] h_cnt,
    output logic [8:0] v_cnt,
    output logic       hsync,
    output logic       vsync,
    output logic       hblank,
    output logic       vblank,
    output logic       irq_req,
    output logic [3:0] video_r,
    output logic [3:0] video_g,
    output logic [3:0] video_b
);

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n)
            ce_pixel <= 1'b0;
        else
            ce_pixel <= ~ce_pixel;
    end

    wire h_end = (h_cnt == 9'd383);
    wire v_end = (v_cnt == 9'd261);

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            h_cnt <= 9'd0;
        end else if (ce_pixel) begin
            if (h_end)
                h_cnt <= 9'd0;
            else
                h_cnt <= h_cnt + 9'd1;
        end
    end

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            v_cnt <= 9'd0;
        end else if (ce_pixel && h_end) begin
            if (v_end)
                v_cnt <= 9'd0;
            else
                v_cnt <= v_cnt + 9'd1;
        end
    end

    logic [8:0] h_cnt_d1, h_cnt_d2, h_cnt_d3;
    logic [8:0] v_cnt_d1, v_cnt_d2, v_cnt_d3;

    always_ff @(posedge clk_12m096) begin
        h_cnt_d1 <= h_cnt;
        h_cnt_d2 <= h_cnt_d1;
        h_cnt_d3 <= h_cnt_d2;

        v_cnt_d1 <= v_cnt;
        v_cnt_d2 <= v_cnt_d1;
        v_cnt_d3 <= v_cnt_d2;
    end

    assign hblank  = (h_cnt_d3 >= 9'd256);
    assign hsync   = (h_cnt_d3 >= 9'd288) && (h_cnt_d3 <= 9'd319);
    assign vblank  = (v_cnt_d3 >= 9'd240);
    assign vsync   = (v_cnt_d3 >= 9'd246) && (v_cnt_d3 <= 9'd249);
    assign irq_req = ce_pixel && (h_cnt == 9'd0) &&
                     ((v_cnt == 9'd64) || (v_cnt == 9'd128) || (v_cnt == 9'd192) || (v_cnt == 9'd240));

    wire [7:0]  pos_base = {v_cnt[7:2], 2'b00};
    logic [7:0] pos_xl_q, pos_xh_q, pos_yl_q, pos_yh_q;

    dpram #(8,8) u_pos_ram_xl (
        .clk_a    (clk_12m096),
        .enable_a (1'b1),
        .we_a     (pos_we),
        .addr_a   (pos_addr),
        .din_a    (pos_din),
        .dout_a   (),
        .clk_b    (clk_12m096),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (pos_base + 8'd0),
        .din_b    (8'h00),
        .dout_b   (pos_xl_q)
    );

    dpram #(8,8) u_pos_ram_xh (
        .clk_a    (clk_12m096),
        .enable_a (1'b1),
        .we_a     (pos_we),
        .addr_a   (pos_addr),
        .din_a    (pos_din),
        .dout_a   (),
        .clk_b    (clk_12m096),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (pos_base + 8'd1),
        .din_b    (8'h00),
        .dout_b   (pos_xh_q)
    );

    dpram #(8,8) u_pos_ram_yl (
        .clk_a    (clk_12m096),
        .enable_a (1'b1),
        .we_a     (pos_we),
        .addr_a   (pos_addr),
        .din_a    (pos_din),
        .dout_a   (),
        .clk_b    (clk_12m096),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (pos_base + 8'd2),
        .din_b    (8'h00),
        .dout_b   (pos_yl_q)
    );

    dpram #(8,8) u_pos_ram_yh (
        .clk_a    (clk_12m096),
        .enable_a (1'b1),
        .we_a     (pos_we),
        .addr_a   (pos_addr),
        .din_a    (pos_din),
        .dout_a   (),
        .clk_b    (clk_12m096),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (pos_base + 8'd3),
        .din_b    (8'h00),
        .dout_b   (pos_yh_q)
    );

    wire [3:0] xl          = pos_xl_q[3:0];
    wire [3:0] xh          = pos_xh_q[3:0];
    wire [3:0] yl          = pos_yl_q[3:0];
    wire [3:0] yh          = pos_yh_q[3:0];
    wire [7:0] scroll_x_d1 = {xh, xl} - 8'd8;
    wire [7:0] scroll_y_d1 = {yh, yl};
    wire [7:0] eff_x_d1    = h_cnt_d1[7:0] + scroll_x_d1;
    wire [7:0] eff_y_d1    = v_cnt_d1[7:0] + scroll_y_d1;
    wire [7:0] tile_idx_d1 = {eff_y_d1[7:4], eff_x_d1[7:4]};

    logic [7:0] tile_code_d2;
    logic [3:0] eff_x_d2, eff_y_d2;

    always_ff @(posedge clk_12m096) begin
        eff_x_d2 <= eff_x_d1[3:0];
        eff_y_d2 <= eff_y_d1[3:0];
    end

    dpram #(8,8) u_playfield_ram (
        .clk_a    (clk_12m096),
        .enable_a (1'b1),
        .we_a     (pf_we),
        .addr_a   (pf_addr),
        .din_a    (pf_din),
        .dout_a   (),
        .clk_b    (clk_12m096),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (tile_idx_d1),
        .din_b    (8'h00),
        .dout_b   (tile_code_d2)
    );

    wire       is_4col_d2  = ((tile_code_d2 & 8'hA0) == 8'h80);
    wire [5:0] tile_num_d2 = {((tile_code_d2 & 8'hC0) == 8'h40), tile_code_d2[4:0]};

    logic [1:0] tile_col_d2;
    always_comb begin
        case (tile_code_d2 & 8'hA0)
            8'h00:   tile_col_d2 = 2'd0;
            8'h20:   tile_col_d2 = 2'd1;
            8'h80:   tile_col_d2 = tile_code_d2[6] ? 2'd1 : 2'd0;
            8'hA0:   tile_col_d2 = tile_code_d2[6] ? 2'd3 : 2'd2;
            default: tile_col_d2 = 2'd0;
        endcase
    end

    wire [8:0] gfx_addr_d2 = {tile_num_d2[3:0], eff_x_d2[3], eff_y_d2[3:0]};

    logic [7:0] q_j0, q_k0, q_r0;
    logic [7:0] q_e0, q_h0, q_l0, q_n0;

    dragrace_j0 u_j0 (
        .clk  (clk_12m096),
        .addr (gfx_addr_d2),
        .data (q_j0)
    );

    dragrace_k0 u_k0 (
        .clk  (clk_12m096),
        .addr (gfx_addr_d2),
        .data (q_k0)
    );

    dragrace_r0 u_r0 (
        .clk  (clk_12m096),
        .addr (gfx_addr_d2),
        .data (q_r0)
    );

    dragrace_e0 u_e0 (
        .clk  (clk_12m096),
        .addr (gfx_addr_d2),
        .data (q_e0)
    );

    dragrace_h0 u_h0 (
        .clk  (clk_12m096),
        .addr (gfx_addr_d2),
        .data (q_h0)
    );

    dragrace_l0 u_l0 (
        .clk  (clk_12m096),
        .addr (gfx_addr_d2),
        .data (q_l0)
    );

    dragrace_n0 u_n0 (
        .clk  (clk_12m096),
        .addr (gfx_addr_d2),
        .data (q_n0)
    );

    logic       is_4col_d3;
    logic [1:0] tile_col_d3;
    logic [1:0] tile_bank_d3;
    logic [2:0] eff_x_low_d3;

    always_ff @(posedge clk_12m096) begin
        is_4col_d3   <= is_4col_d2;
        tile_col_d3  <= tile_col_d2;
        tile_bank_d3 <= tile_num_d2[5:4];
        eff_x_low_d3 <= eff_x_d2[2:0];
    end

    logic [7:0] rom_2c_byte;
    always_comb begin
        case (tile_bank_d3)
            2'd0:    rom_2c_byte = q_j0;
            2'd1:    rom_2c_byte = q_k0;
            2'd2:    rom_2c_byte = q_r0;
            default: rom_2c_byte = 8'h00;
        endcase
    end

    wire [7:0] rom_4c_p0 = tile_bank_d3[0] ? q_h0 : q_e0;
    wire [7:0] rom_4c_p1 = tile_bank_d3[0] ? q_n0 : q_l0;

    wire [2:0] bit_sel = 3'd7 - eff_x_low_d3;
    wire       pix_2c  = rom_2c_byte[bit_sel];
    wire [1:0] pix_4c  = {rom_4c_p0[bit_sel], rom_4c_p1[bit_sel]};

    logic [3:0] luma_comb;
    always_comb begin
        if (hblank || vblank) begin
            luma_comb = 4'h0;
        end else if (!is_4col_d3) begin
            case ({tile_col_d3, pix_2c})
                3'b000: luma_comb = 4'hF;
                3'b001: luma_comb = 4'h0;
                3'b010: luma_comb = 4'h0;
                3'b011: luma_comb = 4'hF;
                3'b100: luma_comb = 4'h0;
                3'b101: luma_comb = 4'h0;
                3'b110: luma_comb = 4'hF;
                3'b111: luma_comb = 4'hF;
            endcase
        end else begin
            case ({tile_col_d3[0], pix_4c})
                3'b000: luma_comb = 4'hF;
                3'b001: luma_comb = 4'h9;
                3'b010: luma_comb = 4'h6;
                3'b011: luma_comb = 4'h0;
                3'b100: luma_comb = 4'hF;
                3'b101: luma_comb = 4'h6;
                3'b110: luma_comb = 4'h9;
                3'b111: luma_comb = 4'h0;
            endcase
        end
    end

    wire in_lamp_band = (v_cnt_d3 >= 9'd137) && (v_cnt_d3 < 9'd152) &&
                        (h_cnt_d3 >= 9'd16)  && (h_cnt_d3 < 9'd94);
    wire lamp_on      = (luma_comb != 4'h0);

    logic [3:0] r_comb, g_comb, b_comb;
    always_comb begin
        r_comb = luma_comb;
        g_comb = luma_comb;
        b_comb = luma_comb;

        if (hblank || vblank || !color_overlay) begin
            r_comb = luma_comb;
            g_comb = luma_comb;
            b_comb = luma_comb;
        end else if ((v_cnt_d3 >= 9'd48) && (v_cnt_d3 < 9'd128)) begin
            r_comb = luma_comb;
            g_comb = 4'h0;
            b_comb = 4'h0;
        end else if (in_lamp_band) begin
            if (h_cnt_d3 < 9'd32) begin
                r_comb = lamp_on ? luma_comb : 4'h4;
                g_comb = 4'h0;
                b_comb = 4'h0;
            end else if (h_cnt_d3 < 9'd48) begin
                r_comb = 4'h0;
                g_comb = lamp_on ? luma_comb : 4'h4;
                b_comb = 4'h0;
            end else begin
                r_comb = lamp_on ? luma_comb : 4'h4;
                g_comb = lamp_on ? luma_comb : 4'h4;
                b_comb = 4'h0;
            end
        end else if (v_cnt_d3 >= 9'd160) begin
            r_comb = luma_comb;
            g_comb = luma_comb;
            b_comb = 4'h0;
        end
    end

    always_ff @(posedge clk_12m096) begin
        video_r <= r_comb;
        video_g <= g_comb;
        video_b <= b_comb;
    end

endmodule

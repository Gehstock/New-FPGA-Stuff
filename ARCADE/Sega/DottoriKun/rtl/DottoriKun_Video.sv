module DottoriKun_Video (
    input  logic        clk,          // 24 MHz
    input  logic        reset,
    output logic        ce_pix,       // 6 MHz
    output logic [10:0] vram_addr,    // 2 KB RAM (genutzt: 0..1535)
    input  logic [7:0]  vram_dout,
    input  logic [7:0]  color_reg,    // Port 0x00 Write
    output logic        int_n,
    input  logic        int_ack,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB,
    output logic [5:0]  Video_R,
    output logic [5:0]  Video_G,
    output logic [5:0]  Video_B
);

    // 24 MHz / 4 = 6 MHz Pixel-Takt
    logic [1:0] pix_div;
    always_ff @(posedge clk) begin
        if (reset)
            pix_div <= 2'd0;
        else
            pix_div <= pix_div + 2'd1;
    end
    assign ce_pix = (pix_div == 2'd3);

    // Raster: 384 x 260 @ 6 MHz = 60.096 Hz
    logic [8:0] h_cnt;
    logic [8:0] v_cnt;

    always_ff @(posedge clk) begin
        if (reset) begin
            h_cnt <= 9'd0;
            v_cnt <= 9'd0;
        end else if (ce_pix) begin
            if (h_cnt == 9'd383) begin
                h_cnt <= 9'd0;
                if (v_cnt == 9'd259)
                    v_cnt <= 9'd0;
                else
                    v_cnt <= v_cnt + 9'd1;
            end else begin
                h_cnt <= h_cnt + 9'd1;
            end
        end
    end

    // Sichtbarer Bereich: 256 x 192 (zentriert in 256 x 224: y = 16..207)
    logic in_active;
    assign Video_HB  = (h_cnt >= 9'd256);
    assign Video_VB  = (v_cnt < 9'd16) || (v_cnt >= 9'd208);
    assign in_active = !Video_HB && !Video_VB;

    assign Video_HS  = (h_cnt >= 9'd288) && (h_cnt < 9'd320);
    assign Video_VS  = (v_cnt >= 9'd244) && (v_cnt < 9'd248);

    // 128x96 Pixel- und Zeilendopplung:
    // y_eff = (v_cnt - 16) >> 1 (0..95)
    // x_eff = next_x >> 1 (0..127)
    logic [7:0] next_x;
    logic [7:0] y_sub;
    assign next_x    = (h_cnt == 9'd383) ? 8'd0 : (h_cnt[7:0] + 8'd1);
    assign y_sub     = v_cnt[7:0] - 8'd16;
    assign vram_addr = {y_sub[7:1], next_x[7:4]}; // (y << 4) | (x >> 3)

    logic [7:0] shift_reg;
    always_ff @(posedge clk) begin
        if (ce_pix) begin
            if (h_cnt == 9'd383) begin
                shift_reg <= vram_dout;
            end else if (h_cnt < 9'd255) begin
                // Alle 16 Pixel (8 verdoppelte Pixel) nächstes Byte laden
                if (h_cnt[3:0] == 4'd15)
                    shift_reg <= vram_dout;
                // Alle 2 Pixel (Pixeldopplung) 1 Bit weiterschieben
                else if (h_cnt[0] == 1'b1)
                    shift_reg <= {shift_reg[6:0], 1'b0};
            end else begin
                shift_reg <= 8'd0;
            end
        end
    end

    // Farbauswahl: Vordergrund (Bits 2:0) vs. Hintergrund (Bits 5:3)
    logic       fg_sel;
    logic [2:0] rgb_3bit;
    assign fg_sel   = shift_reg[7];
    assign rgb_3bit = fg_sel ? color_reg[2:0] : color_reg[5:3];

    always_comb begin
        if (!in_active) begin
            Video_R = 6'd0;
            Video_G = 6'd0;
            Video_B = 6'd0;
        end else begin
            Video_R = rgb_3bit[0] ? 6'h3F : 6'h00;
            Video_G = rgb_3bit[1] ? 6'h3F : 6'h00;
            Video_B = rgb_3bit[2] ? 6'h3F : 6'h00;
        end
    end

    // VBlank Interrupt
    always_ff @(posedge clk) begin
        if (reset) begin
            int_n <= 1'b1;
        end else begin
            if (int_ack)
                int_n <= 1'b1;
            else if (ce_pix && (v_cnt == 9'd208) && (h_cnt == 9'd0))
                int_n <= 1'b0;
        end
    end

endmodule

module video (
    input  logic        clk,
    input  logic        reset,
    input  logic        pix_en,

    output logic [9:0]  vram_addr,
    input  logic [7:0]  vram_data,

    output logic [11:0] gfx_addr,
    input  logic [7:0]  gfx_b_data,
    input  logic [7:0]  gfx_g_data,
    input  logic [7:0]  gfx_r_data,

    output logic [2:0]  video_r,
    output logic [2:0]  video_g,
    output logic [2:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb
);

    logic [8:0] hcnt;
    logic [8:0] vcnt;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            hcnt <= 9'd0;
            vcnt <= 9'd0;
        end else if (pix_en) begin
            if (hcnt == 9'd511) begin
                hcnt <= 9'd0;
                if (vcnt == 9'd261)
                    vcnt <= 9'd0;
                else
                    vcnt <= vcnt + 9'd1;
            end else begin
                hcnt <= hcnt + 9'd1;
            end
        end
    end

    wire vis_h = (hcnt < 9'd384);
    wire vis_v = (vcnt < 9'd256);
    wire vis   = vis_h && vis_v;

    assign vram_addr = {hcnt[8:3], vcnt[7:4]};

    logic [7:0] tile_code;
    always_ff @(posedge clk) begin
        if (pix_en && (hcnt[2:0] == 3'd0))
            tile_code <= vram_data;
    end

    logic [2:0] sub_x;
    logic [3:0] sub_y;
    logic       vis_d;

    always_ff @(posedge clk) begin
        if (pix_en) begin
            sub_x <= hcnt[2:0];
            sub_y <= vcnt[3:0];
            vis_d <= vis;
        end
    end

    assign gfx_addr = {tile_code, sub_y};

    wire [2:0] bit_idx = 3'd7 - sub_x;
    wire       px_r    = gfx_r_data[bit_idx];
    wire       px_g    = gfx_g_data[bit_idx];
    wire       px_b    = gfx_b_data[bit_idx];

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            video_r  <= 3'd0;
            video_g  <= 3'd0;
            video_b  <= 3'd0;
            video_hs <= 1'b1;
            video_vs <= 1'b1;
            video_hb <= 1'b1;
            video_vb <= 1'b1;
        end else if (pix_en) begin
            video_hb <= ~vis_h;
            video_vb <= ~vis_v;
            video_hs <= (hcnt >= 9'd416 && hcnt < 9'd456) ? 1'b0 : 1'b1;
            if (hcnt == 9'd416)
                video_vs <= (vcnt >= 9'd257 && vcnt < 9'd260) ? 1'b0 : 1'b1;

            if (vis_d) begin
                video_r <= {3{px_r}};
                video_g <= {3{px_g}};
                video_b <= {3{px_b}};
            end else begin
                video_r <= 3'd0;
                video_g <= 3'd0;
                video_b <= 3'd0;
            end
        end
    end

endmodule

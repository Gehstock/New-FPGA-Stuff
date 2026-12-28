module StarFire_Video (
    input  logic        clk,
    input  logic        reset,
    input  logic        pix_en,

    input  logic [11:0] ve_a,
    input  logic [7:0]  ve_d,
    input  logic        ve_w,
    output logic [7:0]  ve_q,

    input  logic [11:0] vo_a,
    input  logic [7:0]  vo_d,
    input  logic        vo_w,
    output logic [7:0]  vo_q,

    input  logic [11:0] ce_a,
    input  logic [7:0]  ce_d,
    input  logic        ce_w,
    output logic [7:0]  ce_q,

    input  logic [11:0] co_a,
    input  logic [7:0]  co_d,
    input  logic        co_w,
    output logic [7:0]  co_q,

    input  logic [5:0]  pal_i,
    input  logic [8:0]  pal_wd,
    input  logic        pal_we,

    output logic        vbl_tick,
    output logic [2:0]  video_r,
    output logic [2:0]  video_g,
    output logic [2:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb
);

    localparam [8:0] H_TOTAL = 9'd320;
    localparam [8:0] V_TOTAL = 9'd262;
    localparam [8:0] V_START = 9'd32;

    logic [8:0] hcnt, vcnt;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            hcnt <= 9'd0;
            vcnt <= 9'd0;
        end else if (pix_en) begin
            if (hcnt == H_TOTAL - 9'd1) begin
                hcnt <= 9'd0;
                vcnt <= (vcnt == V_TOTAL - 9'd1) ? 9'd0 : vcnt + 9'd1;
            end else begin
                hcnt <= hcnt + 9'd1;
            end
        end
    end

    assign vbl_tick = pix_en && (hcnt == 9'd0) && (vcnt == 9'd256);
    wire vis = (hcnt < 9'd256) && (vcnt >= V_START) && (vcnt < 9'd256);

    logic [11:0] scan_a;
    logic [7:0]  ve_s, vo_s, ce_s, co_s;

    dpram #(12, 8) u_vram_even (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (ve_w),
        .addr_a   (ve_a),
        .din_a    (ve_d),
        .dout_a   (ve_q),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (scan_a),
        .din_b    (8'h00),
        .dout_b   (ve_s)
    );

    dpram #(12, 8) u_vram_odd (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (vo_w),
        .addr_a   (vo_a),
        .din_a    (vo_d),
        .dout_a   (vo_q),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (scan_a),
        .din_b    (8'h00),
        .dout_b   (vo_s)
    );

    dpram #(12, 8) u_cram_even (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (ce_w),
        .addr_a   (ce_a),
        .din_a    (ce_d),
        .dout_a   (ce_q),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (scan_a),
        .din_b    (8'h00),
        .dout_b   (ce_s)
    );

    dpram #(12, 8) u_cram_odd (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (co_w),
        .addr_a   (co_a),
        .din_a    (co_d),
        .dout_a   (co_q),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (scan_a),
        .din_b    (8'h00),
        .dout_b   (co_s)
    );

    logic [5:0] pix_pen;
    logic [8:0] pal_rq;

    dpram #(6, 9) u_palette (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (1'b0),
        .addr_a   (pix_pen),
        .din_a    (9'd0),
        .dout_a   (pal_rq),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (pal_we),
        .addr_b   (pal_i),
        .din_b    (pal_wd),
        .dout_b   ()
    );

    wire [4:0] next_col  = (hcnt == H_TOTAL - 9'd3) ? 5'd0 : hcnt[7:3] + 5'd1;
    wire [7:0] next_line = (hcnt == H_TOTAL - 9'd3) ? ((vcnt == V_TOTAL - 9'd1) ? 8'd0 : vcnt[7:0] + 8'd1) : vcnt[7:0];
    logic [4:0] fcol;
    logic [7:0] fline;
    logic [7:0] sr, pend_v;
    logic [4:0] cur_c, pend_c;
    logic       fetch_d, fetch_d2;

    assign scan_a = {fcol[4:1], fline};

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            fcol     <= 5'd0;
            fline    <= 8'd0;
            sr       <= 8'd0;
            pend_v   <= 8'd0;
            cur_c    <= 5'd0;
            pend_c   <= 5'd0;
            fetch_d  <= 1'b0;
            fetch_d2 <= 1'b0;
        end else begin
            fetch_d  <= 1'b0;
            fetch_d2 <= fetch_d;
            if (pix_en && hcnt[2:0] == 3'd5) begin
                fcol    <= next_col;
                fline   <= next_line;
                fetch_d <= 1'b1;
            end
            if (fetch_d2) begin
                pend_v <= fcol[0] ? vo_s : ve_s;
                pend_c <= fcol[0] ? co_s[4:0] : ce_s[4:0];
            end
            if (pix_en) begin
                if (hcnt[2:0] == 3'd7) begin
                    sr    <= pend_v;
                    cur_c <= pend_c;
                end else begin
                    sr <= {sr[6:0], 1'b0};
                end
            end
        end
    end

    logic vis_d, hb_d;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            pix_pen  <= 6'd0;
            vis_d    <= 1'b0;
            hb_d     <= 1'b0;
            video_r  <= 3'd0;
            video_g  <= 3'd0;
            video_b  <= 3'd0;
            video_hs <= 1'b1;
            video_vs <= 1'b1;
            video_hb <= 1'b0;
            video_vb <= 1'b0;
        end else if (pix_en) begin
            pix_pen  <= vis ? {sr[7], cur_c} : 6'd0;
            vis_d    <= vis;
            hb_d     <= (hcnt >= 9'd256);
            video_hb <= hb_d; // 2 Takte Verzögerung, passend zu vis_d!
            video_vb <= (vcnt >= 9'd256) || (vcnt < V_START);

            video_hs <= (hcnt >= 9'd270 && hcnt < 9'd294) ? 1'b0 : 1'b1;
            // VSync exakt an HSync-Start (hcnt == 270) koppeln:
            if (hcnt == 9'd270) begin
                video_vs <= (vcnt >= 9'd257 && vcnt < 9'd261) ? 1'b0 : 1'b1;
            end

            if (vis_d) begin
                video_r <= pal_rq[8:6];
                video_g <= pal_rq[5:3];
                video_b <= pal_rq[2:0];
            end else begin
                video_r <= 3'd0;
                video_g <= 3'd0;
                video_b <= 3'd0;
            end
        end
    end


endmodule

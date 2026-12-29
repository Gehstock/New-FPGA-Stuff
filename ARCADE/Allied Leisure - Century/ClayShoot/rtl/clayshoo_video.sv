module clayshoo_video (
    input  wire        clk,
    input  wire        pix_en,
    input  wire        reset,
    input  wire [12:0] vram_addr,
    input  wire [7:0]  vram_din,
    input  wire        vram_we,
    output wire [7:0]  vram_dout,
    output reg  [3:0]  r,
    output reg  [3:0]  g,
    output reg  [3:0]  b,
    output reg         hsync,
    output reg         vsync,
    output wire        hblank,
    output wire        vblank
);

    parameter H_ACTIVE = 256;
    parameter H_FRONT  = 16;
    parameter H_SYNC   = 32;
    parameter H_BACK   = 48;
    parameter H_TOTAL  = 352;

    parameter V_ACTIVE = 256;
    parameter V_FRONT  = 8;
    parameter V_SYNC   = 4;
    parameter V_BACK   = 12;
    parameter V_TOTAL  = 280;

    reg [8:0] h_count;
    reg [8:0] v_count;

    assign hblank = (h_count >= H_ACTIVE);
    assign vblank = (v_count >= V_ACTIVE) || (v_count < 9'd64);

    always @(posedge clk or posedge reset) begin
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

    always @(posedge clk) begin
        hsync <= ~((h_count >= (H_ACTIVE + H_FRONT)) && (h_count < (H_ACTIVE + H_FRONT + H_SYNC)));
        vsync <= ~((v_count >= (V_ACTIVE + V_FRONT)) && (v_count < (V_ACTIVE + V_FRONT + V_SYNC)));
    end

    wire [7:0]  vid_y    = ~v_count[7:0];
    wire [4:0]  vid_x    = h_count[7:3];
    wire [12:0] vid_addr = {vid_y, vid_x};
    wire [7:0]  vid_byte;

    dpram #(13,8) vram_inst (
        .clk_a   (clk),
        .enable_a(1'b1),
        .we_a    (vram_we),
        .addr_a  (vram_addr),
        .din_a   (vram_din),
        .dout_a  (vram_dout),
        .clk_b   (clk),
        .enable_b(1'b1),
        .we_b    (1'b0),
        .addr_b  (vid_addr),
        .din_b   (8'd0),
        .dout_b  (vid_byte)
    );

    reg [2:0] bit_sel;
    reg       hblank_d;
    reg       vblank_d;

    always @(posedge clk) begin
        bit_sel  <= ~h_count[2:0];
        hblank_d <= hblank;
        vblank_d <= vblank;
    end

    wire pix_bit = vid_byte[bit_sel];

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            r <= 4'h0;
            g <= 4'h0;
            b <= 4'h0;
        end else if (hblank_d || vblank_d) begin
            r <= 4'h0;
            g <= 4'h0;
            b <= 4'h0;
        end else begin
            r <= pix_bit ? 4'hF : 4'h0;
            g <= pix_bit ? 4'hF : 4'h0;
            b <= pix_bit ? 4'hF : 4'h0;
        end
    end

endmodule

//`define DISABLE_FG
//`define DISABLE_BG
//`define DISABLE_SP

module Jedi_Video (
    input  logic        clk_sys,
    input  logic        cen_video,
    input  logic        reset,
    input  logic        ioctl_download,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [11:0] cpu_addr,
    input  logic [7:0]  cpu_din,
    input  logic        bgram_we,
    output logic [7:0]  bgram_dout,
    input  logic        palram_we,
    output logic [7:0]  palram_dout,
    input  logic        fgram_we,
    output logic [7:0]  fgram_dout,
    input  logic        sprram_we,
    output logic [7:0]  sprram_dout,

    input  logic [8:0]  vscroll,
    input  logic [8:0]  hscroll,
    input  logic        foreground_bank,
    input  logic        video_off,
    input  logic [1:0]  smoothing_sel,

    output logic        bg_req,
    input  logic        bg_ack,
    output logic [18:2] bg_addr,
    input  logic [31:0] bg_q,
    output logic        sp_req,
    input  logic        sp_ack,
    output logic [18:2] sp_addr,
    input  logic [31:0] sp_q,

    output logic [8:0]  v_cnt_out,
    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [5:0]  video_r,
    output logic [5:0]  video_g,
    output logic [5:0]  video_b
);

    logic [8:0] h_cnt, v_cnt;
    assign v_cnt_out = v_cnt;

    always_ff @(posedge clk_sys) begin
        if (reset) begin
            h_cnt  <= 9'd0;
            v_cnt  <= 9'd0;
            hsync  <= 1'b1;
            vsync  <= 1'b1;
            hblank <= 1'b0;
            vblank <= 1'b0;
        end else if (cen_video) begin
            if (h_cnt == 9'd383) begin
                h_cnt <= 9'd0;
                if (v_cnt == 9'd261)
                    v_cnt <= 9'd0;
                else
                    v_cnt <= v_cnt + 9'd1;
            end else begin
                h_cnt <= h_cnt + 9'd1;
            end

            hblank <= (h_cnt < 9'd24 || h_cnt >= 9'd320);
            vblank <= (v_cnt >= 9'd240);
            hsync  <= !(h_cnt >= 9'd338 && h_cnt < 9'd370);
            vsync  <= !(v_cnt >= 9'd246 && v_cnt < 9'd250);
        end
    end

    logic [3:0] bg_pen_idx;
    logic [1:0] tx_pen_idx;
    logic [3:0] sp_pen_idx;

    Jedi_Tiles tiles_inst (
        .clk_sys         ( clk_sys         ),
        .cen_video       ( cen_video       ),
        .reset           ( reset           ),
        .ioctl_download  ( ioctl_download  ),
        .ioctl_wr        ( ioctl_wr        ),
        .ioctl_addr      ( ioctl_addr      ),
        .ioctl_dout      ( ioctl_dout      ),
        .h_cnt           ( h_cnt           ),
        .v_cnt           ( v_cnt           ),
        .hblank          ( hblank          ),
        .vblank          ( vblank          ),
        .vscroll         ( vscroll         ),
        .hscroll         ( hscroll         ),
        .foreground_bank ( foreground_bank ),
        .smoothing_sel   ( smoothing_sel   ),
        .cpu_addr        ( cpu_addr[10:0]  ),
        .cpu_din         ( cpu_din         ),
        .bgram_we        ( bgram_we        ),
        .bgram_dout      ( bgram_dout      ),
        .fgram_we        ( fgram_we        ),
        .fgram_dout      ( fgram_dout      ),
        .bg_req          ( bg_req          ),
        .bg_ack          ( bg_ack          ),
        .bg_addr         ( bg_addr         ),
        .bg_q            ( bg_q            ),
        .bg_pen_out      ( bg_pen_idx      ),
        .tx_pen_out      ( tx_pen_idx      )
    );

    Jedi_Sprites sprites_inst (
        .clk_sys    ( clk_sys    ),
        .cen_video  ( cen_video  ),
        .reset      ( reset      ),
        .h_cnt      ( h_cnt      ),
        .v_cnt      ( v_cnt      ),
        .cpu_addr   ( cpu_addr   ),
        .cpu_din    ( cpu_din    ),
        .sprram_we  ( sprram_we  ),
        .sprram_dout( sprram_dout),
        .sp_req     ( sp_req     ),
        .sp_ack     ( sp_ack     ),
        .sp_addr    ( sp_addr    ),
        .sp_q       ( sp_q       ),
        .sp_pen_out ( sp_pen_idx )
    );
    logic [1:0] tx_pen_masked;
    logic [3:0] sp_pen_masked;
    logic [3:0] bg_pen_masked;

`ifdef DISABLE_FG
    assign tx_pen_masked = 2'd0;
`else
    assign tx_pen_masked = tx_pen_idx;
`endif

`ifdef DISABLE_SP
    assign sp_pen_masked = 4'd0;
`else
    assign sp_pen_masked = sp_pen_idx;
`endif

`ifdef DISABLE_BG
    assign bg_pen_masked = 4'd0;
`else
    assign bg_pen_masked = bg_pen_idx;
`endif

    logic [9:0] final_pen_addr;
    assign final_pen_addr = {tx_pen_masked, sp_pen_masked, bg_pen_masked};

    logic       pal_lo_we, pal_hi_we;
    logic [7:0] pal_lo_cpu_q, pal_hi_cpu_q;
    logic [7:0] pal_lo_vid_q, pal_hi_vid_q;

    assign pal_lo_we   = palram_we && !cpu_addr[10];
    assign pal_hi_we   = palram_we &&  cpu_addr[10];
    assign palram_dout = cpu_addr[10] ? pal_hi_cpu_q : pal_lo_cpu_q;

    dpram #(10, 8) pal_ram_lo (
        .clk_a    ( clk_sys        ),
        .enable_a ( 1'b1           ),
        .we_a     ( pal_lo_we      ),
        .addr_a   ( cpu_addr[9:0]  ),
        .din_a    ( cpu_din        ),
        .dout_a   ( pal_lo_cpu_q   ),
        .clk_b    ( clk_sys        ),
        .enable_b ( 1'b1           ),
        .we_b     ( 1'b0           ),
        .addr_b   ( final_pen_addr ),
        .din_b    ( 8'h00          ),
        .dout_b   ( pal_lo_vid_q   )
    );

    dpram #(10, 8) pal_ram_hi (
        .clk_a    ( clk_sys        ),
        .enable_a ( 1'b1           ),
        .we_a     ( pal_hi_we      ),
        .addr_a   ( cpu_addr[9:0]  ),
        .din_a    ( cpu_din        ),
        .dout_a   ( pal_hi_cpu_q   ),
        .clk_b    ( clk_sys        ),
        .enable_b ( 1'b1           ),
        .we_b     ( 1'b0           ),
        .addr_b   ( final_pen_addr ),
        .din_b    ( 8'h00          ),
        .dout_b   ( pal_hi_vid_q   )
    );

    logic [11:0] irgb;
    assign irgb = {pal_hi_vid_q[3:0], pal_lo_vid_q};

    logic [2:0] intensity, r_bits, g_bits, b_bits;
    assign intensity = irgb[11:9];
    assign r_bits    = irgb[8:6];
    assign g_bits    = irgb[5:3];
    assign b_bits    = irgb[2:0];

    logic [5:0] r_mult, g_mult, b_mult;
    assign r_mult = r_bits * intensity;
    assign g_mult = g_bits * intensity;
    assign b_mult = b_bits * intensity;

    logic blank_active;
    assign blank_active = hblank || vblank || video_off;

    assign video_r = blank_active ? 6'd0 : (r_mult + (r_mult >> 2));
    assign video_g = blank_active ? 6'd0 : (g_mult + (g_mult >> 2));
    assign video_b = blank_active ? 6'd0 : (b_mult + (b_mult >> 2));

endmodule

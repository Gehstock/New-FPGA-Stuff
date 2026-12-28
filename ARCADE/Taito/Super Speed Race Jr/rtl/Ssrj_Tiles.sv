module Ssrj_Tiles (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        cpu_vram_we,
    input  logic [12:0] cpu_vram_addr,
    input  logic [7:0]  cpu_vram_din,
    output logic [7:0]  cpu_vram_dout,

    input  logic        cpu_scrl_we,
    input  logic [10:0] cpu_scrl_addr,
    input  logic [7:0]  cpu_scrl_din,

    input  logic        line_start,
    input  logic [7:0]  render_y,
    input  logic        start_bg,
    input  logic        start_fg,
    input  logic        start_ovl,
    output logic        tiles_done,

    output logic        bg_req,
    output logic [12:0] bg_addr,
    input  logic [31:0] bg_q,
    input  logic        bg_rdy,

    output logic        lb_we,
    output logic [8:0]  lb_wa,
    output logic [6:0]  lb_wd
);

    logic [12:0] vram_rd_addr;
    logic [7:0]  vram_rd_dout;

    dpram #(13,8) tile_vram (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (cpu_vram_we),
        .addr_a   (cpu_vram_addr),
        .din_a    (cpu_vram_din),
        .dout_a   (cpu_vram_dout),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (vram_rd_addr),
        .din_b    (8'h00),
        .dout_b   (vram_rd_dout)
    );

    logic [7:0] live_scroll_y = 8'd0;
    logic [7:0] live_scroll_x = 8'd0;
    logic [7:0] live_ovl_ctrl = 8'd0;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            live_scroll_y <= 8'd0;
            live_scroll_x <= 8'd0;
            live_ovl_ctrl <= 8'd0;
        end else if (cpu_scrl_we) begin
            if (cpu_scrl_addr == 11'h000) live_scroll_y <= cpu_scrl_din;
            if (cpu_scrl_addr == 11'h002) live_scroll_x <= cpu_scrl_din;
            if (cpu_scrl_addr == 11'h101) live_ovl_ctrl <= cpu_scrl_din;
        end
    end

    typedef enum logic [3:0] {
        T_IDLE,
        T_READ_LO,
        T_READ_HI,
        T_WAIT_VRAM,
        T_REQ_GFX,
        T_WAIT_GFX_0,
        T_WAIT_GFX_1,
        T_DRAW_PIX,
        T_DONE
    } tile_state_t;

    tile_state_t state;
    logic [1:0]  cur_layer;
    logic [4:0]  tile_col;
    logic [7:0]  scroll_y;
    logic [7:0]  tile_code_lo, tile_code_hi;
    logic [31:0] gfx_word;
    logic [2:0]  pix_x;

    wire [15:0] tile_entry  = {tile_code_hi, tile_code_lo};
    wire [1:0]  tile_pal_lo = tile_entry[13:12];
    wire        tile_flip_x = tile_entry[14];

    wire [2:0]  bit_idx     = tile_flip_x ? pix_x : (3'd7 - pix_x);
    wire [7:0]  bp0         = gfx_word[7:0];
    wire [7:0]  bp1         = gfx_word[15:8];
    wire [7:0]  bp2         = gfx_word[23:16];
    wire [2:0]  cur_pen     = {bp2[bit_idx], bp1[bit_idx], bp0[bit_idx]};


    wire [7:0]  bg_scroll_x = 8'hFF - live_scroll_x;
    wire [7:0]  tile_x      = (cur_layer == 2'd0) ? ({tile_col, 3'b000} - bg_scroll_x) : {tile_col, 3'b000};
    wire [7:0]  dst_x       = tile_x + {5'd0, pix_x};
    wire [3:0]  pal_bank    = {cur_layer, tile_pal_lo};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= T_IDLE;
            bg_req     <= 1'b0;
            lb_we      <= 1'b0;
            tiles_done <= 1'b0;
        end else if (line_start) begin
            state      <= T_IDLE;
            bg_req     <= 1'b0;
            lb_we      <= 1'b0;
            tiles_done <= 1'b0;
        end else begin
            lb_we <= 1'b0;
            case (state)
                T_IDLE: begin
                    if (start_bg || start_fg || start_ovl) begin
                        cur_layer  <= start_bg ? 2'd0 : start_fg ? 2'd1 : 2'd3;
                        scroll_y   <= start_bg ? (render_y + live_scroll_y) : render_y;
                        tile_col   <= 5'd0;
                        tiles_done <= 1'b0;
                        if (start_ovl && (live_ovl_ctrl != 8'h0B))
                            state <= T_DONE;
                        else
                            state <= T_READ_LO;
                    end
                end
                T_READ_LO: begin
                    vram_rd_addr <= {cur_layer, tile_col, scroll_y[7:3], 1'b0};
                    state        <= T_READ_HI;
                end
                T_READ_HI: begin
                    vram_rd_addr <= {cur_layer, tile_col, scroll_y[7:3], 1'b1};
                    state        <= T_WAIT_VRAM;
                end
                T_WAIT_VRAM: begin
                    tile_code_lo <= vram_rd_dout;
                    state        <= T_REQ_GFX;
                end
                T_REQ_GFX: begin
                    tile_code_hi <= vram_rd_dout;
                    if (({vram_rd_dout[1:0], tile_code_lo} == 10'd0) && (cur_layer != 2'd0)) begin
                        if (tile_col == 5'd31) begin
                            state <= T_DONE;
                        end else begin
                            tile_col <= tile_col + 5'd1;
                            state    <= T_READ_LO;
                        end
                    end else begin
                        bg_addr <= {vram_rd_dout[1:0], tile_code_lo, (vram_rd_dout[7] ? ~scroll_y[2:0] : scroll_y[2:0])};
                        bg_req  <= 1'b1;
                        state   <= T_WAIT_GFX_0;
                    end
                end
                T_WAIT_GFX_0: begin
                    state <= T_WAIT_GFX_1;
                end
                T_WAIT_GFX_1: begin
                    if (bg_rdy) begin
                        bg_req   <= 1'b0;
                        gfx_word <= bg_q;
                        pix_x    <= 3'd0;
                        state    <= T_DRAW_PIX;
                    end
                end
                T_DRAW_PIX: begin
                    if (cur_pen != 3'd0 || cur_layer == 2'd0) begin
                        lb_wa <= {render_y[0], dst_x};
                        lb_wd <= {pal_bank, cur_pen};
                        lb_we <= 1'b1;
                    end
                    if (pix_x == 3'd7) begin
                        if (tile_col == 5'd31) begin
                            state <= T_DONE;
                        end else begin
                            tile_col <= tile_col + 5'd1;
                            state    <= T_READ_LO;
                        end
                    end else begin
                        pix_x <= pix_x + 3'd1;
                    end
                end
             T_DONE: begin
                 tiles_done <= 1'b1;
                 state      <= T_IDLE;
             end
                default: state <= T_IDLE;
            endcase
        end
    end

endmodule

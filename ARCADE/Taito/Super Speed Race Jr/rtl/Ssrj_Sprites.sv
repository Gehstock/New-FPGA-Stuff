module Ssrj_Sprites (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        cpu_obj_vram_we,
    input  logic [10:0] cpu_obj_vram_addr,
    input  logic [7:0]  cpu_obj_vram_din,
    output logic [7:0]  cpu_obj_vram_dout,

    input  logic        cpu_scrl_we,
    input  logic [10:0] cpu_scrl_addr,
    input  logic [7:0]  cpu_scrl_din,

    input  logic        vblank_rise,
    input  logic        line_start,
    input  logic [7:0]  render_y,
    input  logic        start_spr,
    output logic        spr_done,

    output logic        sp_req,
    output logic [12:0] sp_addr,
    input  logic [31:0] sp_q,
    input  logic        sp_rdy,

    output logic        lb_we,
    output logic [8:0]  lb_wa,
    output logic [6:0]  lb_wd
);

    logic [10:0] obj_vram_rd_addr;
    logic [7:0]  obj_vram_rd_dout;

    dpram #(.address_width(11), .data_width(8)) obj_vram (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (cpu_obj_vram_we),
        .addr_a   (cpu_obj_vram_addr),
        .din_a    (cpu_obj_vram_din),
        .dout_a   (cpu_obj_vram_dout),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (obj_vram_rd_addr),
        .din_b    (8'h00),
        .dout_b   (obj_vram_rd_dout)
    );

    logic [7:0] spr_live [0:127];
    logic [7:0] spr_buf  [0:127];

    wire sel_scrl_obj = (cpu_scrl_addr[10:7] == 4'h1);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int m = 0; m < 128; m++) begin
                spr_live[m] <= 8'hFF;
                spr_buf[m]  <= 8'hFF;
            end
        end else begin
            if (cpu_scrl_we && sel_scrl_obj)
                spr_live[cpu_scrl_addr[6:0]] <= cpu_scrl_din;
            if (vblank_rise) begin
                for (int m = 0; m < 128; m++)
                    spr_buf[m] <= (cpu_scrl_we && sel_scrl_obj && (cpu_scrl_addr[6:0] == m[6:0])) ? cpu_scrl_din : spr_live[m];
            end
        end
    end

    typedef enum logic [3:0] {
        S_IDLE,
        S_OBJ_CHECK,
        S_READ_LO,
        S_READ_HI,
        S_WAIT_VRAM,
        S_REQ_GFX,
        S_WAIT_GFX_0,
        S_WAIT_GFX_1,
        S_DRAW_PIX,
        S_DONE
    } spr_state_t;

    spr_state_t  state;
    logic [2:0]  obj_idx;
    logic [2:0]  obj_col;
    logic [7:0]  obj_y_raw, obj_x_raw;
    logic [7:0]  tile_code_lo, tile_code_hi;
    logic [23:0] gfx_word;
    logic [2:0]  pix_x;

    wire [6:0]  obj_base_addr = 7'd20 * {4'd0, obj_idx};
    wire [7:0]  obj_top_dy    = (8'd254 - obj_y_raw) - render_y;
    wire [4:0]  obj_vram_col  = ({2'd0, obj_idx} * 5'd5) + {2'd0, obj_col};
    wire [4:0]  obj_vram_row  = 5'd31 - obj_top_dy[7:3];

    wire [15:0] tile_entry    = {tile_code_hi, tile_code_lo};
    wire [1:0]  tile_pal_lo   = tile_entry[13:12];
    wire        tile_flip_x   = tile_entry[14];

    wire [2:0]  sub_y         = ~obj_top_dy[2:0];
    wire [2:0]  row_sel       = obj_vram_rd_dout[7] ? ~sub_y : sub_y;
//    wire [2:0]  bit_idx       = tile_flip_x ? (3'd7 - pix_x) : pix_x;
	 wire [2:0] bit_idx = tile_flip_x ? pix_x : (3'd7 - pix_x);
    wire [7:0]  bp0         = gfx_word[7:0];
    wire [7:0]  bp1         = gfx_word[15:8];
    wire [7:0]  bp2         = gfx_word[23:16];
    wire [2:0]  cur_pen     = {bp2[bit_idx], bp1[bit_idx], bp0[bit_idx]};


    wire [7:0]  cell_x        = obj_x_raw + {2'd0, obj_col, 3'b000};
    wire [7:0]  dst_x         = cell_x + {5'd0, pix_x};
    wire [3:0]  pal_bank      = 4'd8 + {2'd0, tile_pal_lo};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            sp_req   <= 1'b0;
            lb_we    <= 1'b0;
            spr_done <= 1'b0;
        end else if (line_start) begin
            state    <= S_IDLE;
            sp_req   <= 1'b0;
            lb_we    <= 1'b0;
            spr_done <= 1'b0;
        end else begin
            lb_we <= 1'b0;
            case (state)
                S_IDLE: begin
                    if (start_spr) begin
                        obj_idx  <= 3'd0;
                        obj_col  <= 3'd0;
                        spr_done <= 1'b0;
                        state    <= S_OBJ_CHECK;
                    end
                end
                S_OBJ_CHECK: begin
                    obj_y_raw <= spr_buf[obj_base_addr];
                    obj_x_raw <= spr_buf[obj_base_addr + 7'd2];
                    if (spr_buf[obj_base_addr + 7'd3] == 8'd0) begin
                        state <= S_READ_LO;
                    end else if (obj_idx == 3'd5) begin
                        state <= S_DONE;
                    end else begin
                        obj_idx <= obj_idx + 3'd1;
                        obj_col <= 3'd0;
                    end
                end
                S_READ_LO: begin
                    obj_vram_rd_addr <= {obj_vram_col, obj_vram_row, 1'b0};
                    state            <= S_READ_HI;
                end
                S_READ_HI: begin
                    obj_vram_rd_addr <= {obj_vram_col, obj_vram_row, 1'b1};
                    state            <= S_WAIT_VRAM;
                end
                S_WAIT_VRAM: begin
                    tile_code_lo <= obj_vram_rd_dout;
                    state        <= S_REQ_GFX;
                end
                S_REQ_GFX: begin
                    tile_code_hi <= obj_vram_rd_dout;
                    if ({obj_vram_rd_dout[1:0], tile_code_lo} == 10'd0) begin
                        if (obj_col == 3'd4) begin
                            if (obj_idx == 3'd5) begin
                                state <= S_DONE;
                            end else begin
                                obj_idx <= obj_idx + 3'd1;
                                obj_col <= 3'd0;
                                state   <= S_OBJ_CHECK;
                            end
                        end else begin
                            obj_col <= obj_col + 3'd1;
                            state   <= S_READ_LO;
                        end
                    end else begin
                        sp_addr <= {obj_vram_rd_dout[1:0], tile_code_lo, row_sel};
                        sp_req  <= 1'b1;
                        state   <= S_WAIT_GFX_0;
                    end
                end
                S_WAIT_GFX_0: begin
                    state <= S_WAIT_GFX_1;
                end
                S_WAIT_GFX_1: begin
                    if (sp_rdy) begin
                        sp_req   <= 1'b0;
                        gfx_word <= sp_q[23:0];
                        pix_x    <= 3'd0;
                        state    <= S_DRAW_PIX;
                    end
                end
                S_DRAW_PIX: begin
                    if (cur_pen != 3'd0) begin
                        lb_wa <= {render_y[0], dst_x};
                        lb_wd <= {pal_bank, cur_pen};
                        lb_we <= 1'b1;
                    end
                    if (pix_x == 3'd7) begin
                        if (obj_col == 3'd4) begin
                            if (obj_idx == 3'd5) begin
                                state <= S_DONE;
                            end else begin
                                obj_idx <= obj_idx + 3'd1;
                                obj_col <= 3'd0;
                                state   <= S_OBJ_CHECK;
                            end
                        end else begin
                            obj_col <= obj_col + 3'd1;
                            state   <= S_READ_LO;
                        end
                    end else begin
                        pix_x <= pix_x + 3'd1;
                    end
                end
           S_DONE: begin
               spr_done <= 1'b1;
               state    <= S_IDLE;
           end
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

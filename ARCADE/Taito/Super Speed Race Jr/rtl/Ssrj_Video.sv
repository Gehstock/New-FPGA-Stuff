`define ENABLE_BG_TILES
`define ENABLE_SPRITES
`define ENABLE_FG_TILES
`define ENABLE_OVL_TILES

module Ssrj_Video (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        cpu_vram_we,
    input  logic [12:0] cpu_vram_addr,
    input  logic [7:0]  cpu_vram_din,
    output logic [7:0]  cpu_vram_dout,

    input  logic        cpu_scrl_we,
    input  logic [10:0] cpu_scrl_addr,
    input  logic [7:0]  cpu_scrl_din,
    output logic [7:0]  cpu_scrl_dout,

    output logic        vblank_irq,

    output logic        bg_req,
    output logic [12:0] bg_addr,
    input  logic [31:0] bg_q,
    input  logic        bg_rdy,

    output logic        sp_req,
    output logic [12:0] sp_addr,
    input  logic [31:0] sp_q,
    input  logic        sp_rdy,

    output logic [2:0]  Video_R,
    output logic [2:0]  Video_G,
    output logic [2:0]  Video_B,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB
);

    logic [2:0] pix_div = 3'd0;
    always_ff @(posedge clk) pix_div <= pix_div + 3'd1;
    wire ce_pix = (pix_div == 3'd7);

    logic [8:0] hcnt = 9'd0;
    logic [8:0] vcnt = 9'd0;

    always_ff @(posedge clk) begin
        if (ce_pix) begin
            if (hcnt == 9'd383) begin
                hcnt <= 9'd0;
                vcnt <= (vcnt == 9'd261) ? 9'd0 : vcnt + 9'd1;
            end else begin
                hcnt <= hcnt + 9'd1;
            end
        end
    end

    wire hb_now      = (hcnt >= 9'd272);
    wire vb_now      = (vcnt < 9'd8) || (vcnt > 9'd247);
    wire hs_now      = (hcnt >= 9'd304) && (hcnt < 9'd336);
    wire vs_now      = (vcnt >= 9'd252) && (vcnt < 9'd256);
    wire line_start  = ce_pix && (hcnt == 9'd383);
    wire vblank_rise = line_start && (vcnt == 9'd247);
    assign vblank_irq = vblank_rise;

    logic [8:0] render_v;
    wire  [8:0] render_v_next = (vcnt >= 9'd260) ? (vcnt - 9'd260) : (vcnt + 9'd2);
    always_ff @(posedge clk) if (line_start) render_v <= render_v_next;
    wire        render_v_vis  = (render_v_next >= 9'd8) && (render_v_next <= 9'd247);

    logic [7:0] scrl_ram_q;
    spram #(.address_width(11), .data_width(8)) scrl_shadow_ram (
        .clk    (clk),
        .enable (1'b1),
        .addr   (cpu_scrl_addr),
        .din    (cpu_scrl_din),
        .dout   (scrl_ram_q),
        .we     (cpu_scrl_we)
    );
    assign cpu_scrl_dout = scrl_ram_q;

    wire [7:0] obj_vram_dout;
    logic      t_lb_we, s_lb_we;
    logic [8:0] t_lb_wa, s_lb_wa;
    logic [6:0] t_lb_wd, s_lb_wd;
    logic      start_bg, start_fg, start_ovl, tiles_done;
    logic      start_spr, spr_done;

    Ssrj_Tiles tiles_inst (
        .clk           (clk),
        .rst_n         (rst_n),
        .cpu_vram_we   (cpu_vram_we),
        .cpu_vram_addr (cpu_vram_addr),
        .cpu_vram_din  (cpu_vram_din),
        .cpu_vram_dout (cpu_vram_dout),
        .cpu_scrl_we   (cpu_scrl_we),
        .cpu_scrl_addr (cpu_scrl_addr),
        .cpu_scrl_din  (cpu_scrl_din),
        .line_start    (line_start),
        .render_y      (render_v[7:0]),
        .start_bg      (start_bg),
        .start_fg      (start_fg),
        .start_ovl     (start_ovl),
        .tiles_done    (tiles_done),
        .bg_req        (bg_req),
        .bg_addr       (bg_addr),
        .bg_q          (bg_q),
        .bg_rdy        (bg_rdy),
        .lb_we         (t_lb_we),
        .lb_wa         (t_lb_wa),
        .lb_wd         (t_lb_wd)
    );

    Ssrj_Sprites sprites_inst (
        .clk               (clk),
        .rst_n             (rst_n),
        .cpu_obj_vram_we   (cpu_vram_we && (cpu_vram_addr[12:11] == 2'd2)),
        .cpu_obj_vram_addr (cpu_vram_addr[10:0]),
        .cpu_obj_vram_din  (cpu_vram_din),
        .cpu_obj_vram_dout (obj_vram_dout),
        .cpu_scrl_we       (cpu_scrl_we),
        .cpu_scrl_addr     (cpu_scrl_addr),
        .cpu_scrl_din      (cpu_scrl_din),
        .vblank_rise       (vblank_rise),
        .line_start        (line_start),
        .render_y          (render_v[7:0]),
        .start_spr         (start_spr),
        .spr_done          (spr_done),
        .sp_req            (sp_req),
        .sp_addr           (sp_addr),
        .sp_q              (sp_q),
        .sp_rdy            (sp_rdy),
        .lb_we             (s_lb_we),
        .lb_wa             (s_lb_wa),
        .lb_wd             (s_lb_wd)
    );

    typedef enum logic [2:0] {
        R_IDLE,
        R_CLEAR,
        R_BG,
        R_SPR,
        R_FG,
        R_OVL,
        R_DONE
    } render_state_t;

    render_state_t state;
    logic [7:0]    clr_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= R_IDLE;
            start_bg  <= 1'b0;
            start_spr <= 1'b0;
            start_fg  <= 1'b0;
            start_ovl <= 1'b0;
        end else if (line_start) begin
            start_bg  <= 1'b0;
            start_spr <= 1'b0;
            start_fg  <= 1'b0;
            start_ovl <= 1'b0;
            clr_cnt   <= 8'd0;
            state     <= render_v_vis ? R_CLEAR : R_IDLE;
        end else begin
            start_bg  <= 1'b0;
            start_spr <= 1'b0;
            start_fg  <= 1'b0;
            start_ovl <= 1'b0;
            case (state)
                R_IDLE: ;
                R_CLEAR: begin
                    if (clr_cnt == 8'd255) begin
`ifdef ENABLE_BG_TILES
                        start_bg <= 1'b1;
                        state    <= R_BG;
`elsif ENABLE_SPRITES
                        start_spr <= 1'b1;
                        state     <= R_SPR;
`elsif ENABLE_FG_TILES
                        start_fg <= 1'b1;
                        state    <= R_FG;
`elsif ENABLE_OVL_TILES
                        start_ovl <= 1'b1;
                        state     <= R_OVL;
`else
                        state     <= R_DONE;
`endif
                    end else begin
                        clr_cnt <= clr_cnt + 8'd1;
                    end
                end
                R_BG: begin
                    if (tiles_done) begin
`ifdef ENABLE_SPRITES
                        start_spr <= 1'b1;
                        state     <= R_SPR;
`elsif ENABLE_FG_TILES
                        start_fg <= 1'b1;
                        state    <= R_FG;
`elsif ENABLE_OVL_TILES
                        start_ovl <= 1'b1;
                        state     <= R_OVL;
`else
                        state     <= R_DONE;
`endif
                    end
                end
                R_SPR: begin
                    if (spr_done) begin
`ifdef ENABLE_FG_TILES
                        start_fg <= 1'b1;
                        state    <= R_FG;
`elsif ENABLE_OVL_TILES
                        start_ovl <= 1'b1;
                        state     <= R_OVL;
`else
                        state     <= R_DONE;
`endif
                    end
                end
                R_FG: begin
                    if (tiles_done) begin
`ifdef ENABLE_OVL_TILES
                        start_ovl <= 1'b1;
                        state     <= R_OVL;
`else
                        state     <= R_DONE;
`endif
                    end
                end
                R_OVL: begin
                    if (tiles_done) state <= R_DONE;
                end
                R_DONE: ;
                default: state <= R_IDLE;
            endcase
        end
    end

    wire       lb_we = (state == R_CLEAR) ? 1'b1 : (t_lb_we || s_lb_we);
    wire [8:0] lb_wa = (state == R_CLEAR) ? {render_v[0], clr_cnt} : (s_lb_we ? s_lb_wa : t_lb_wa);
    wire [6:0] lb_wd = (state == R_CLEAR) ? 7'd0 : (s_lb_we ? s_lb_wd : t_lb_wd);
    wire [8:0] lb_ra = {vcnt[0], hcnt[7:0]};
    wire [6:0] lb_q;

    dpram #(.address_width(9), .data_width(7)) linebuf (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (1'b0),
        .addr_a   (lb_ra),
        .din_a    (7'd0),
        .dout_a   (lb_q),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (lb_we),
        .addr_b   (lb_wa),
        .din_b    (lb_wd),
        .dout_b   ()
    );

logic [7:0] pal_byte;

    col_prom u_col_prom (
        .clk  (clk),
        .addr (lb_q),
        .data (pal_byte)
    );
	 
    always_ff @(posedge clk) begin
        if (ce_pix) begin
            Video_HB <= hb_now;
            Video_VB <= vb_now;
            Video_HS <= hs_now;
            Video_VS <= vs_now;
            if (hb_now || vb_now || hcnt[8]) begin
                Video_R <= 3'd0;
                Video_G <= 3'd0;
                Video_B <= 3'd0;
            end else begin
                Video_R <= pal_byte[7:5];
                Video_G <= pal_byte[4:2];
                Video_B <= {pal_byte[1:0], 1'b0};
            end
        end
    end

endmodule

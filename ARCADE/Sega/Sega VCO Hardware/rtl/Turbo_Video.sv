module Turbo_Video (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic [1:0]  core_mod,
    input  logic [2:0]  div,
    input  logic [8:0]  h,
    input  logic [8:0]  v,
    input  logic        pix_ce,

    input  logic [7:0]  opa,
    input  logic [7:0]  opb,
    input  logic [7:0]  opc,
    input  logic [7:0]  ipa,
    input  logic [7:0]  ipb,
    input  logic [7:0]  ipc,
    input  logic [3:0]  fbpla,
    input  logic [2:0]  fbcol,
    output logic [3:0]  col_or,

    output logic [15:0] road_a,
    input  logic [7:0]  road_q,
    output logic [9:0]  vram_a,
    input  logic [7:0]  vram_q,
    output logic [15:0] fgt_a,
    input  logic [7:0]  fgt_q,
    output logic [8:0]  pos_a,
    input  logic [7:0]  pos_q,

    output logic [7:0]  sp_ra,
    output logic [7:0]  sp_wd,
    output logic        sp_we,
    input  logic [7:0]  sp_q,

    output logic        spr_req,
    output logic [24:0] spr_addr,
    input  logic [63:0] spr_q,
    input  logic        spr_rdy,

    input  logic        sub_we,
    input  logic [15:0] sub_addr,
    input  logic [7:0]  sub_din,

    output logic [3:0]  led_a,
    input  logic [7:0]  disp_q,

    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [7:0]  video_r,
    output logic [7:0]  video_g,
    output logic [7:0]  video_b
);

    assign led_a = 4'd0;

    wire       line_on = (v < 9'd224);
    wire [7:0] y8      = v[7:0];
    wire [7:0] va      = (y8 + opa) ^ {8{~opc[7]}};
    wire [7:0] xx      = h[7:0];
    wire       carry_a = ({1'b0, xx} + {1'b0, opb}) >= 9'd256;

    logic [7:0] rr0_ipa, rr1_ipa, rr2_ipa, rr3_ipa;
    logic [7:0] rr0_ipb, rr1_ipb, rr2_ipb, rr3_ipb;
    logic [7:0] rr4;

    always_comb begin
        if (h >= 9'd256) begin
            case (h[5:3])
                3'd0:    road_a = 16'h6000 | {4'h0, ipa[3:0], va};
                3'd1:    road_a = 16'h7000 | {4'h0, ipa[3:0], va};
                3'd2:    road_a = 16'h8000 | {4'h0, ipa[7:4], va};
                3'd3:    road_a = 16'h9000 | {4'h0, ipa[7:4], va};
                3'd4:    road_a = 16'h6000 | {4'h0, ipb[3:0], va};
                3'd5:    road_a = 16'h7000 | {4'h0, ipb[3:0], va};
                3'd6:    road_a = 16'h8000 | {4'h0, ipb[7:4], va};
                default: road_a = 16'h9000 | {4'h0, ipb[7:4], va};
            endcase
        end else begin
            road_a = 16'hA000 | {5'h0, opc[5:0], xx[7:3]};
        end
    end

    always_ff @(posedge clk_sys) begin
        if (pix_ce && (h[2:0] == 3'd7)) begin
            if (h >= 9'd256) begin
                case (h[5:3])
                    3'd0: rr0_ipa <= road_q;
                    3'd1: rr1_ipa <= road_q;
                    3'd2: rr2_ipa <= road_q;
                    3'd3: rr3_ipa <= road_q;
                    3'd4: rr0_ipb <= road_q;
                    3'd5: rr1_ipb <= road_q;
                    3'd6: rr2_ipb <= road_q;
                    3'd7: rr3_ipb <= road_q;
                endcase
            end else begin
                rr4 <= road_q;
            end
        end
    end

    wire [7:0] rr0 = carry_a ? rr0_ipb : rr0_ipa;
    wire [7:0] rr1 = carry_a ? rr1_ipb : rr1_ipa;
    wire [7:0] rr2 = carry_a ? rr2_ipb : rr2_ipa;
    wire [7:0] rr3 = carry_a ? rr3_ipb : rr3_ipa;

    wire [7:0] pr1454_q;
    wire       pr1454_wr = ioctl_wr && (
        ((core_mod == 2'd1) && (ioctl_addr >= 25'h010920) && (ioctl_addr < 25'h010940)) ||
        ((core_mod == 2'd2) && (ioctl_addr >= 25'h010000) && (ioctl_addr < 25'h010020)));

    wire [8:0] yf       = (h >= 9'd312) ? ((v == 9'd263) ? 9'd0 : (v + 9'd1)) : v;
    wire [4:0] fgi_sub  = (h >= 9'd312) ? 5'd0 : (h[7:3] + 5'd1);
    wire [4:0] fgi_buck = (h >= 9'd312) ? 5'd31 : h[7:3];
    wire [4:0] col_prom_a = (core_mod == 2'd2) ? fgi_buck : fgi_sub;

    dpram #( 5, 8 ) pr1454_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1454_wr       ),
        .addr_a   ( ioctl_addr[4:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( col_prom_a      ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1454_q        )
    );

    logic [7:0] fg_code_n, fg_p0_n, fg_p1_n, fg_code, fg_p0, fg_p1;
    logic [4:0] fg_col;

    always_ff @(posedge clk_sys) begin
        if (core_mod == 2'd0) begin
            if (h[2:0] == 3'd0 && div == 3'd0)
                vram_a <= {y8[7:3], xx[7:3]};
            if (h[2:0] == 3'd0 && div == 3'd2) begin
                fg_code_n <= vram_q;
                fgt_a     <= {4'hC, 1'b0, vram_q, y8[2:0]};
            end
            if (h[2:0] == 3'd3 && div == 3'd7) begin
                fg_p0_n <= fgt_q;
                fgt_a   <= {4'hC, 1'b1, fg_code_n, y8[2:0]};
            end
            if (h[2:0] == 3'd7 && div == 3'd6)
                fg_p1_n <= fgt_q;
        end else begin
            if (h[2:0] == 3'd0) begin
                case (div)
                    3'd2: fg_col <= (core_mod == 2'd2) ? pr1454_q[4:0] : (opb[4] ? pr1454_q[4:0] : fgi_sub);
                    3'd3: vram_a <= {yf[7:3], fg_col};
                    3'd6: begin
                        fg_code_n <= vram_q;
                        fgt_a     <= {4'hC, 1'b0, vram_q, yf[2:0]};
                    end
                    default: ;
                endcase
            end
            if (h[2:0] == 3'd1) begin
                case (div)
                    3'd0: begin
                        fg_p0_n <= fgt_q;
                        fgt_a   <= {4'hC, 1'b1, fg_code_n, yf[2:0]};
                    end
                    3'd2: fg_p1_n <= fgt_q;
                    default: ;
                endcase
            end
        end
        if (pix_ce && (h[2:0] == 3'd7)) begin
            fg_code <= fg_code_n;
            fg_p0   <= fg_p0_n;
            fg_p1   <= fg_p1_n;
        end
    end

    wire [2:0] fb        = 3'd7 - xx[2:0];
    wire [7:0] foreraw_a = ((core_mod == 2'd0) && (xx < 8'd8)) ? 8'd0 : {fg_code[7:2], fg_p1[fb], fg_p0[fb]};

    logic [4:0] a_area;
    logic [3:0] a_coch;
    logic [7:0] a_fore, a_xx;
    logic       a_on;

    always_ff @(posedge clk_sys) if (pix_ce) begin
        a_area <= (core_mod == 2'd0) ? {rr4[3'd7 - xx[2:0]],
                   ({1'b0, rr3} + {1'b0, xx}) >= 9'd256,
                   ({1'b0, rr2} + {1'b0, xx}) >= 9'd256,
                   ({1'b0, rr1} + {1'b0, xx}) >= 9'd256,
                   ({1'b0, rr0} + {1'b0, xx}) >= 9'd256} : 5'd0;
        a_coch <= carry_a ? ipc[7:4] : ipc[3:0];
        a_fore <= foreraw_a;
        a_xx   <= xx;
        a_on   <= line_on && (h < 9'd256);
    end

    always_comb begin
        if (core_mod == 2'd0)
            pos_a = (div == 3'd0) ? {1'b0, a_xx} : {1'b1, a_xx};
        else
            pos_a = (div == 3'd0) ? {a_xx, 1'b0} : {a_xx, 1'b1};
    end

    wire [14:0] buck_rgb;
    wire        buck_prio;

    Buck_BG buck_bg_inst (
        .clk_sys    ( clk_sys    ),
        .reset      ( reset      ),
        .h          ( h          ),
        .v          ( v          ),
        .pix_ce     ( pix_ce     ),
        .mov        ( opb[5:0]   ),
        .fchg       ( opc[2:0]   ),
        .obch       ( fbcol      ),
        .sub_we     ( sub_we     ),
        .sub_addr   ( sub_addr   ),
        .sub_din    ( sub_din    ),
        .ioctl_wr   ( ioctl_wr   ),
        .ioctl_addr ( ioctl_addr ),
        .ioctl_dout ( ioctl_dout ),
        .bg_rgb     ( buck_rgb   ),
        .bg_prio    ( buck_prio  )
    );

    logic  [7:0] he_lo, b_babit, b_fore, b_forebits, b_he_lo, b_he_hi;
    logic [14:0] b_bacol;
    logic        b_on, road_line;

    wire [4:0] pr1114_a = {fbcol[0], a_coch};
    wire [8:0] pr1118_a = (core_mod == 2'd2) ? {opc[1:0], a_fore[7:3], a_fore[1:0]} :
                          (core_mod == 2'd0) ? {1'b1, a_fore} :
                                               {1'b0, a_fore};

    wire [7:0] pr1114_q, pr1115_q, pr1116_q, pr1117_q, pr1118_q, pr1121_q, pr1122_q, pr1123_q;

    always_ff @(posedge clk_sys) if (div == 3'd1) he_lo <= pos_q;
    always_ff @(posedge clk_sys) if (pix_ce) begin
        b_babit    <= (core_mod == 2'd0) ? pr1115_q : (core_mod == 2'd2) ? {2'b00, buck_prio, 5'd0} : 8'd0;
        b_bacol    <= (core_mod == 2'd0) ? {pr1117_q[6:0], pr1114_q} : (core_mod == 2'd2) ? buck_rgb : 15'd0;
        b_forebits <= pr1118_q;
        b_fore     <= a_fore;
        b_he_lo    <= he_lo;
        b_he_hi    <= pos_q;
        b_on       <= a_on;
        if (h == 9'd319)
            road_line <= 1'b0;
        else if (b_on && pr1115_q[5])
            road_line <= 1'b1;
    end
    wire [31:0] sprbits;
    wire  [7:0] sprplb;
    wire [24:0] yscale_base = (core_mod == 2'd1) ? 25'h010300 : (core_mod == 2'd2) ? 25'h010100 : 25'h010200;
    wire        pr1119_wr   = ioctl_wr && (ioctl_addr >= yscale_base) && (ioctl_addr < (yscale_base + 25'h000200));

    Turbo_3D engine_3d (
        .clk_sys      ( clk_sys         ),
        .reset        ( reset           ),
        .core_mod     ( core_mod        ),
        .div          ( div             ),
        .h            ( h               ),
        .v            ( v               ),
        .pix_ce       ( pix_ce          ),
        .he_lo        ( b_he_lo         ),
        .he_hi        ( b_he_hi         ),
        .road_line    ( road_line       ),
        .sp_ra        ( sp_ra           ),
        .sp_wd        ( sp_wd           ),
        .sp_we        ( sp_we           ),
        .sp_q         ( sp_q            ),
        .spr_req      ( spr_req         ),
        .spr_addr     ( spr_addr        ),
        .spr_q        ( spr_q           ),
        .spr_rdy      ( spr_rdy         ),
        .pr1119_wr    ( pr1119_wr       ),
        .pr1119_waddr ( ioctl_addr[8:0] ),
        .pr1119_wdata ( ioctl_dout      ),
        .sprbits      ( sprbits         ),
        .sprplb       ( sprplb          )
    );

    logic  [7:0] c_babit, c_fore, c_forebits;
    logic [14:0] c_bacol;
    logic        c_on, c_mplb;

    always_ff @(posedge clk_sys) if (pix_ce) begin
        c_babit    <= b_babit;
        c_fore     <= b_fore;
        c_forebits <= b_forebits;
        c_bacol    <= b_bacol;
        c_on       <= b_on;
        c_mplb     <= b_fore[7] || (b_forebits[3:0] == 4'd0);
    end

    logic  [7:0] t_babit, t_fore, t_forebits;
    logic [14:0] t_bacol;
    logic        t_on, t_mplb;
    wire         sub_tick = (div == 3'd3) || (div == 3'd7);
    wire         slot_c   = (h >= 9'd2) && (h < 9'd258) && line_on;

    always_ff @(posedge clk_sys) begin
        if (sub_tick && slot_c) begin
            t_babit    <= c_babit;
            t_fore     <= c_fore;
            t_forebits <= c_forebits;
            t_bacol    <= c_bacol;
            t_on       <= c_on;
            t_mplb     <= c_mplb;
        end else if (sub_tick && !slot_c) begin
            t_on <= 1'b0;
        end
    end

    wire [4:0] pr1116_a;
    wire [8:0] pr1121_a;
    wire [9:0] pr1122_a, pr1123_a;

    wire pr1114_wr = ioctl_wr && (ioctl_addr >= 25'h010000) && (ioctl_addr < 25'h010020);
    wire pr1115_wr = ioctl_wr && (ioctl_addr >= 25'h010020) && (ioctl_addr < 25'h010040);
    wire pr1116_wr = ioctl_wr && (ioctl_addr >= 25'h010040) && (ioctl_addr < 25'h010060);
    wire pr1117_wr = ioctl_wr && (ioctl_addr >= 25'h010060) && (ioctl_addr < 25'h010080);

    wire pr1118_wr = ioctl_wr && (
        ((core_mod == 2'd0) && (ioctl_addr >= 25'h010100) && (ioctl_addr < 25'h010200)) ||
        ((core_mod == 2'd1) && (ioctl_addr >= 25'h010200) && (ioctl_addr < 25'h010300)) ||
        ((core_mod == 2'd2) && (ioctl_addr >= 25'h010500) && (ioctl_addr < 25'h010700)));

    wire pr1121_wr = ioctl_wr && (
        ((core_mod == 2'd0) && (ioctl_addr >= 25'h010600) && (ioctl_addr < 25'h010800)) ||
        ((core_mod == 2'd1) && (ioctl_addr >= 25'h010000) && (ioctl_addr < 25'h010200)));

    wire pr1122_wr = ioctl_wr && (
        ((core_mod == 2'd0) && (ioctl_addr >= 25'h010800) && (ioctl_addr < 25'h010C00)) ||
        ((core_mod == 2'd1) && (ioctl_addr >= 25'h010500) && (ioctl_addr < 25'h010700)) ||
        ((core_mod == 2'd2) && (ioctl_addr >= 25'h010700) && (ioctl_addr < 25'h010B00)));

    wire pr1123_wr = ioctl_wr && (ioctl_addr >= 25'h010C00) && (ioctl_addr < 25'h011000);

    dpram #( 5, 8 ) pr1114_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1114_wr       ),
        .addr_a   ( ioctl_addr[4:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1114_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1114_q        )
    );

    dpram #( 5, 8 ) pr1115_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1115_wr       ),
        .addr_a   ( ioctl_addr[4:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( a_area          ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1115_q        )
    );

    dpram #( 5, 8 ) pr1116_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1116_wr       ),
        .addr_a   ( ioctl_addr[4:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1116_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1116_q        )
    );

    dpram #( 5, 8 ) pr1117_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1117_wr       ),
        .addr_a   ( ioctl_addr[4:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1114_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1117_q        )
    );

    dpram #( 9, 8 ) pr1118_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1118_wr       ),
        .addr_a   ( ioctl_addr[8:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1118_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1118_q        )
    );

    dpram #( 9, 8 ) pr1121_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1121_wr       ),
        .addr_a   ( ioctl_addr[8:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1121_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1121_q        )
    );

    dpram #( 10, 8 ) pr1122_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1122_wr       ),
        .addr_a   ( ioctl_addr[9:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1122_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1122_q        )
    );

    dpram #( 10, 8 ) pr1123_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1123_wr       ),
        .addr_a   ( ioctl_addr[9:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1123_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1123_q        )
    );

    logic [31:0] p1_spr, p2_spr;
    logic  [7:0] p1_babit, p1_fore, p1_forebits, p2_babit, p2_fore, p2_forebits, pr1122_reg;
    logic [14:0] p1_bacol, p2_bacol;
    logic        p1_on, p2_on, p3_on, p1_mplb;
    logic  [3:0] p1_buck_mux;
    logic  [8:0] pr1121_reg;
    logic  [9:0] p2_buck_pal;
    wire [7:0] p1_spr_b0 = p1_spr[7:0];
    wire [7:0] p1_spr_b1 = p1_spr[15:8];
    wire [7:0] p1_spr_b2 = p1_spr[23:16];
    wire [7:0] p1_spr_b3 = p1_spr[31:24];
	 
    assign pr1121_a = pr1121_reg;
    wire [4:0] b_idx0 = {2'd0, p1_buck_mux[2:0]};
    wire [4:0] b_idx1 = {2'd1, p1_buck_mux[2:0]};
    wire [4:0] b_idx2 = {2'd2, p1_buck_mux[2:0]};
    wire [4:0] b_idx3 = {2'd3, p1_buck_mux[2:0]};

    assign pr1122_a = (core_mod == 2'd1) ? {1'b0, fbpla[1], ~sprplb} :
                      (core_mod == 2'd2) ? {fbcol, p1_buck_mux[2:0], p1_spr[b_idx3], p1_spr[b_idx2], p1_spr[b_idx1], p1_spr[b_idx0]} :
                                           {fbpla[2:0], p1_spr[31:25]};

    assign pr1123_a = {fbpla[3], p2_babit[2:0], p2_forebits[3], p2_fore[7], p2_spr[24], pr1122_reg[2:0]};
    assign pr1116_a = {p1_babit[5:4], p1_spr[26:24]};

    always_ff @(posedge clk_sys) begin
        if (div[1:0] == 2'd0) begin : p1_blk
            logic [3:0] bmx;
            bmx = 4'hF;
            for (int l = 7; l >= 0; l--) if (sprplb[l]) bmx = 4'(l);
            p1_buck_mux <= bmx;
            p1_spr      <= sprbits;
            p1_babit    <= t_babit;
            p1_fore     <= t_fore;
            p1_forebits <= t_forebits;
            p1_bacol    <= t_bacol;
            p1_on       <= t_on;
            p1_mplb     <= t_mplb;
        end
        if (div[1:0] == 2'd2) begin : p2_blk
            logic [9:0] fgc, spc, bgc;
            p2_spr      <= p1_spr;
            p2_babit    <= p1_babit;
            p2_fore     <= p1_fore;
            p2_forebits <= p1_forebits;
            p2_bacol    <= p1_bacol;
            p2_on       <= p1_on;
            pr1122_reg  <= pr1122_q;
            col_or      <= (p1_on && (core_mod == 2'd0)) ? pr1116_q[3:0] : 4'd0;

            fgc = {2'b00, p1_forebits[5:2], 4'b0000} | {6'd0, p1_forebits[2:1], 2'b00} | {9'd0, p1_forebits[0]};
            spc = {2'b00, pr1122_q};
            bgc = {p1_bacol[5:4], p1_bacol[7:6], p1_bacol[3:0], 2'b00};
            if (!p1_forebits[7])       p2_buck_pal <= fgc;
            else if (!p1_buck_mux[3])  p2_buck_pal <= spc;
            else if (!p1_forebits[6])  p2_buck_pal <= fgc;
            else if (p1_babit[5])      p2_buck_pal <= 10'h0FF;
            else                       p2_buck_pal <= bgc;
        end else begin
            col_or      <= 4'd0;
        end
        if (div[1:0] == 2'd0) begin : p3
            logic [15:0] red, grn, blu;
            logic  [3:0] mx, sub_mx, sub_cd;
            mx     = pr1123_q[3:0];
            red    = {2'b01, p2_bacol[4:0],   p2_forebits[0], p2_spr[7:0]};
            grn    = {2'b01, p2_bacol[9:5],   p2_forebits[1], p2_spr[15:8]};
            blu    = {2'b01, p2_bacol[14:10], p2_forebits[2], p2_spr[23:16]};
            sub_mx = !p1_mplb ? 4'd0 : (fbpla[0] ? pr1122_q[7:4] : pr1122_q[3:0]);
             sub_cd = {p1_spr_b3[sub_mx[2:0]], p1_spr_b2[sub_mx[2:0]], p1_spr_b1[sub_mx[2:0]], p1_spr_b0[sub_mx[2:0]]};
            if (core_mod == 2'd1) begin
                pr1121_reg <= {fbcol, sub_mx[3], sub_mx[3] ? sub_cd : p1_forebits[3:0]};
                p3_on      <= p1_on;
            end else begin
                pr1121_reg <= {fbcol[2:1], ~blu[mx], ~grn[mx], ~red[mx], mx};
                p3_on      <= p2_on;
            end
        end
    end

    function automatic [7:0] lv3(input [2:0] x);
        case (x)
            3'd0: lv3 = 8'd0;   3'd1: lv3 = 8'd33;  3'd2: lv3 = 8'd71;  3'd3: lv3 = 8'd104;
            3'd4: lv3 = 8'd151; 3'd5: lv3 = 8'd184; 3'd6: lv3 = 8'd222; default: lv3 = 8'd255;
        endcase
    endfunction

    function automatic [7:0] lv2(input [1:0] x);
        case (x)
            2'd0: lv2 = 8'd0; 2'd1: lv2 = 8'd79; 2'd2: lv2 = 8'd168; default: lv2 = 8'd247;
        endcase
    endfunction

    function automatic [7:0] lv_rg(input [2:0] x);
        case (x)
            3'd0: lv_rg = 8'd0;   3'd1: lv_rg = 8'd36;  3'd2: lv_rg = 8'd72;  3'd3: lv_rg = 8'd108;
            3'd4: lv_rg = 8'd145; 3'd5: lv_rg = 8'd181; 3'd6: lv_rg = 8'd217; default: lv_rg = 8'd253;
        endcase
    endfunction

    function automatic [7:0] lv_b(input [3:0] x);
        case (x)
            4'd0:  lv_b = 8'd0;   4'd1:  lv_b = 8'd16;  4'd2:  lv_b = 8'd34;  4'd3:  lv_b = 8'd50;
            4'd4:  lv_b = 8'd68;  4'd5:  lv_b = 8'd84;  4'd6:  lv_b = 8'd103; 4'd7:  lv_b = 8'd118;
            4'd8:  lv_b = 8'd137; 4'd9:  lv_b = 8'd152; 4'd10: lv_b = 8'd171; 4'd11: lv_b = 8'd187;
            4'd12: lv_b = 8'd205; 4'd13: lv_b = 8'd221; 4'd14: lv_b = 8'd239; default: lv_b = 8'd255;
        endcase
    endfunction

    wire  [9:0] hsub  = {h, div[2]};
    wire        vis_x = (hsub >= 10'd6) && (hsub < 10'd518);
    wire  [8:0] wr_x  = hsub[8:0] - 9'd6;
    wire  [8:0] rd_x  = (core_mod == 2'd1) ? (9'd511 - wr_x) : wr_x;

    logic  [7:0] pal_q, vid_r_raw, vid_g_raw, vid_b_raw;
    logic        pal_on;
    wire  [23:0] hflip_q;

    always_comb begin
        if (core_mod == 2'd2) begin
            vid_r_raw = p2_on ? lv_rg(p2_buck_pal[2:0]) : 8'd0;
            vid_g_raw = p2_on ? lv_rg(p2_buck_pal[5:3]) : 8'd0;
            vid_b_raw = p2_on ? lv_b({p2_buck_pal[7:6], p2_buck_pal[9:8]}) : 8'd0;
        end else begin
            vid_r_raw = pal_on ? lv3(pal_q[2:0]) : 8'd0;
            vid_g_raw = pal_on ? lv3(pal_q[5:3]) : 8'd0;
            vid_b_raw = pal_on ? lv2(pal_q[7:6]) : 8'd0;
        end
    end

    dpram #( 10, 24 ) hflip_ram (
        .clk_a    ( clk_sys                           ),
        .enable_a ( 1'b1                              ),
        .we_a     ( (div[1:0] == 2'd3) && vis_x       ),
        .addr_a   ( {v[0], wr_x}                      ),
        .din_a    ( {vid_r_raw, vid_g_raw, vid_b_raw} ),
        .dout_a   (                                   ),
        .clk_b    ( clk_sys                           ),
        .enable_b ( 1'b1                              ),
        .we_b     ( 1'b0                              ),
        .addr_b   ( {~v[0], rd_x}                     ),
        .din_b    ( 24'd0                             ),
        .dout_b   ( hflip_q                           )
    );

    always_ff @(posedge clk_sys) begin
        if (div[1:0] == 2'd2) begin
            pal_q  <= pr1121_q;
            pal_on <= p3_on;
        end
        if (div[1:0] == 2'd3) begin
            {video_r, video_g, video_b} <= vis_x ? hflip_q : 24'd0;
            hblank                      <= !vis_x;
            vblank                      <= !((v >= 9'd1) && (v < 9'd225));
            hsync                       <= (hsub >= 10'd560) && (hsub < 10'd608);
            vsync                       <= (v >= 9'd232) && (v < 9'd235);
        end
    end

endmodule


module StarFire_Top (
    input  logic        clk,
    input  logic        reset,
    input  logic        fireone,

    input  logic [7:0]  dsw,
    input  logic [7:0]  sys_in,
    input  logic [7:0]  p1_in,
    input  logic [7:0]  p2_in,
    input  logic [7:0]  stick_x,
    input  logic [7:0]  stick_y,
    input  logic [7:0]  throttle,
    input  logic [5:0]  pad1,
    input  logic [5:0]  pad2,

    output logic [14:0] cpu_rom_addr,
    input  logic [7:0]  cpu_rom_data,

    input  logic [3:0]  vol_music,
    input  logic [3:0]  vol_sfx,
    output logic        tie_on_n, 
    output logic        laser_on_n,

    output logic [2:0]  video_r,
    output logic [2:0]  video_g,
    output logic [2:0]  video_b,
    output logic        video_hs,
    output logic        video_vs,
    output logic        video_hb,
    output logic        video_vb,
    output logic [15:0] audio_l,
    output logic [15:0] audio_r
);

//    logic [14:0] acc;
//    wire  [15:0] acc_n = {1'b0, acc} + 16'd5000;
//    logic        cpu_ph;
//    logic        pix_en;
//    logic        cen_p;
//    logic        cen_n;
//
//    always_ff @(posedge clk or posedge reset) begin
//        if (reset) begin
//            acc    <= 15'd0;
//            cpu_ph <= 1'b0;
//            pix_en <= 1'b0;
//            cen  <= 1'b0;
//        end else begin
//            pix_en <= 1'b0;
//            cen  <= 1'b0;
//            if (acc_n >= 16'd22578) begin
//                acc    <= acc_n[14:0] - 15'd22578;
//                pix_en <= 1'b1;
//                cpu_ph <= ~cpu_ph;
//                cen  <=  cpu_ph;
//            end else begin
//                acc <= acc_n[14:0];
//            end
//        end
//    end
//
//    logic [15:0] z_a;
//    logic [7:0]  z_di;
//    logic [7:0]  z_do;
//    logic        z_mreq_n;
//    logic        z_rd_n;
//    logic        z_wr_n;
//    logic        z_nmi_n;
//
//    assign cpu_rom_addr = z_a[14:0];
//
//    T80se u_cpu (
//        .RESET_n (~reset),
//        .CLK_n   (clk),
//        .CLKEN   (cen),
//        .WAIT_n  (1'b1),
//        .INT_n   (1'b1),
//        .NMI_n   (z_nmi_n),
//        .BUSRQ_n (1'b1),
//        .M1_n    (),
//        .MREQ_n  (z_mreq_n),
//        .IORQ_n  (),
//        .RD_n    (z_rd_n),
//        .WR_n    (z_wr_n),
//        .RFSH_n  (),
//        .HALT_n  (),
//        .BUSAK_n (),
//        .A       (z_a),
//        .DI      (z_di),
//        .DO      (z_do)
//    );

    logic [2:0] clk_div;
    logic       pix_en;
    logic       cen_p;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            clk_div <= 3'd0;
            pix_en  <= 1'b0;
            cen_p   <= 1'b0;
        end else begin
            clk_div <= clk_div + 3'd1;
            pix_en  <= (clk_div[1:0] == 2'b11); // 20 MHz / 4 = 5.000 MHz (0 Jitter!)
            cen_p   <= (clk_div[2:0] == 3'b111); // 20 MHz / 8 = 2.500 MHz (Original CPU-Takt!)
        end
    end

    logic [15:0] z_a;
    logic [7:0]  z_di;
    logic [7:0]  z_do;
    logic        z_mreq_n;
    logic        z_rd_n;
    logic        z_wr_n;
    logic        z_nmi_n;
    assign cpu_rom_addr = z_a[14:0];
	 
    T80se u_cpu (
        .RESET_n (~reset),
        .CLK_n   (clk),
        .CLKEN   (cen_p),
        .WAIT_n  (1'b1),
        .INT_n   (1'b1),
        .NMI_n   (z_nmi_n),
        .BUSRQ_n (1'b1),
        .M1_n    (),
        .MREQ_n  (z_mreq_n),
        .IORQ_n  (),
        .RD_n    (z_rd_n),
        .WR_n    (z_wr_n),
        .A       (z_a),
        .DI      (z_di),
        .DO      (z_do)
    );

    logic vbl_tick;
    logic [5:0] nmi_cnt;
    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            nmi_cnt <= 6'd0;
        else if (vbl_tick)
            nmi_cnt <= 6'd63;
        else if (cen_p && nmi_cnt != 6'd0)
            nmi_cnt <= nmi_cnt - 6'd1;
    end
    assign z_nmi_n = (nmi_cnt == 6'd0);

    logic [7:0] vidctrl, vidctrl1;
    logic [4:0] color;
    wire        cdrm  = vidctrl1[7];
    wire        trans = vidctrl1[6];
    wire        vwe   = vidctrl1[5];
    wire        rsel  = vidctrl1[4];
    wire  [3:0] aluop = ~vidctrl1[3:0];

    wire mreq_rd = ~z_mreq_n & ~z_rd_n;
    wire mreq_wr = ~z_mreq_n & ~z_wr_n;
    logic wr_d, rd_d;
    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            wr_d <= 1'b0;
            rd_d <= 1'b0;
        end else begin
            wr_d <= mreq_wr;
            rd_d <= mreq_rd;
        end
    end
    wire wr_go = mreq_wr & ~wr_d;
    wire rd_go = mreq_rd & ~rd_d;

    wire r_rom     = ~z_a[15];
    wire r_scratch = (z_a[15:13] == 3'b100);
    wire r_color   = (z_a[15:13] == 3'b101);
    wire r_vram    = (z_a[15:14] == 2'b11);
    wire r_input   = r_scratch & z_a[11];

    wire [4:0] a_col  = r_scratch ? {z_a[7:5], z_a[9:8]} : z_a[12:8];
    wire [7:0] a_y    = r_scratch ? {3'b000, z_a[4:0]}   : z_a[7:0];
    wire       a_low  = (a_y[7:5] == 3'b000);
    wire [4:0] a_col2 = a_col + 5'd1;

    logic [11:0] ve_a, vo_a, ce_a, co_a;
    logic [7:0]  ve_d, vo_d, ce_d, co_d;
    logic        ve_w, vo_w, ce_w, co_w;
    logic [7:0]  ve_q, vo_q, ce_q, co_q;

    logic [1:0] st;

    wire        sel2 = z_a[13];
    wire  [2:0] sh   = sel2 ? vidctrl[3:1] : vidctrl[7:5];
    wire        lr   = sel2 ? vidctrl[0]   : vidctrl[4];
    wire  [7:0] dm   = lr ? {z_do[0], z_do[1], z_do[2], z_do[3], z_do[4], z_do[5], z_do[6], z_do[7]} : z_do;
    wire [15:0] ds_f = {dm, 8'd0} >> sh;
    wire [15:0] mk_f = 16'hFF00 >> sh;
    wire [15:0] mask = (a_col == 5'd31) ? (mk_f & (rsel ? 16'h00FF : 16'hFF00)) : mk_f;

    wire  [7:0] d1  = a_col[0] ? vo_q : ve_q;
    wire  [7:0] d2  = a_col[0] ? ve_q : vo_q;
    wire [15:0] d0f = {d1, d2};
    wire [15:0] dsm = ds_f & mask;
    wire [15:0] d0m = d0f & mask;
    logic [15:0] fn;
    always_comb begin
        case (aluop)
            4'd0:    fn = dsm ^ mask;
            4'd1:    fn = (dsm | d0m) ^ mask;
            4'd2:    fn = (dsm ^ mask) & d0m;
            4'd3:    fn = 16'd0;
            4'd4:    fn = (dsm & d0m) ^ mask;
            4'd5:    fn = d0m ^ mask;
            4'd6:    fn = dsm ^ d0m;
            4'd7:    fn = dsm & (d0m ^ mask);
            4'd8:    fn = (dsm ^ mask) | d0m;
            4'd9:    fn = (dsm ^ d0m) ^ mask;
            4'd10:   fn = d0m;
            4'd11:   fn = dsm & d0m;
            4'd12:   fn = mask;
            4'd13:   fn = dsm | (d0m ^ mask);
            4'd14:   fn = dsm | d0m;
            default: fn = dsm;
        endcase
    end
    wire [15:0] dalu = (d0f & ~mask) | (fn & mask);

    wire  [7:0] rd_m   = (d1 & mask[15:8]) | (d2 & mask[7:0]);
    wire [15:0] rd_r2  = {rd_m, rd_m} << sh;
    wire  [7:0] rd_rot = rd_r2[15:8];

    wire [4:0] cl_w   = cdrm ? color : z_do[4:0];
    wire [4:0] cr_w   = {cdrm ? color[4] : z_do[4], z_a[8], z_do[7:5]};
    wire [5:0] pal_i  = {z_a[9], a_y[4:0]};
    wire       pal_we = !reset && ((st == 2'd0 && wr_go && !r_scratch && r_color && a_low && trans) || st == 2'd2);
    wire [8:0] pal_wd = (st == 2'd2) ? {ce_q[1:0], co_q[3:0], ce_q[4:2]} : {cl_w[1:0], cr_w[3:0], cl_w[4:2]};

    wire [3:0] colh  = a_col[4:1];
    wire [3:0] colh2 = a_col2[4:1];
    wire       cpair = r_color & a_low;
    always_comb begin
        ve_a = {(a_col[0] && !r_scratch) ? colh2 : colh, a_y};
        vo_a = {colh, a_y};
        ce_a = {(a_col[0] && !cpair && r_vram) ? colh2 : colh, a_y};
        co_a = {colh, a_y};
    end

    logic       snd_wr;
    logic       snd_a0;
    logic       music_wr;
    logic [1:0] music_a;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            st       <= 2'd0;
            vidctrl  <= 8'd0;
            vidctrl1 <= 8'd0;
            color    <= 5'd0;
            ve_w     <= 1'b0;
            vo_w     <= 1'b0;
            ce_w     <= 1'b0;
            co_w     <= 1'b0;
            snd_wr   <= 1'b0;
            snd_a0   <= 1'b0;
            music_wr <= 1'b0;
            music_a  <= 2'd0;
        end else begin
            ve_w     <= 1'b0;
            vo_w     <= 1'b0;
            ce_w     <= 1'b0;
            co_w     <= 1'b0;
            snd_wr   <= 1'b0;
            music_wr <= 1'b0;

            case (st)
                2'd0: if (wr_go) begin
                    if (r_scratch) begin
                        if (a_col[0]) begin vo_d <= z_do; vo_w <= 1'b1; end
                        else          begin ve_d <= z_do; ve_w <= 1'b1; end
                        if (z_a[12] && !z_a[3]) begin
                            case (z_a[2:0])
                                3'd0: vidctrl  <= z_do;
                                3'd1: vidctrl1 <= z_do;
                                3'd2, 3'd3: begin snd_wr <= 1'b1; snd_a0 <= z_a[0]; end
                                3'd7: begin music_wr <= 1'b1; music_a <= z_a[11:10]; end
                                default: ;
                            endcase
                        end
                    end else if (r_color) begin
                        if (a_low) begin
                            ce_d <= {3'b000, cl_w}; ce_w <= 1'b1;
                            co_d <= {3'b000, cr_w}; co_w <= 1'b1;
                            color <= cl_w;
                        end else begin
                            if (a_col[0]) begin co_d <= {3'b000, cl_w}; co_w <= 1'b1; end
                            else          begin ce_d <= {3'b000, cl_w}; ce_w <= 1'b1; end
                            color <= cl_w;
                        end
                    end else if (r_vram && !(a_low && !vwe)) begin
                        st <= 2'd1;
                    end
                end else if (rd_go && cpair && trans) begin
                    st <= 2'd2;
                end

                2'd1: begin
                    if (a_col[0]) begin vo_d <= dalu[15:8]; ve_d <= dalu[7:0]; end
                    else          begin ve_d <= dalu[15:8]; vo_d <= dalu[7:0]; end
                    ve_w <= 1'b1;
                    vo_w <= 1'b1;
                    if (!sel2 && !cdrm) begin
                        if (a_col[0]) begin
                            co_d <= {3'b000, color}; co_w <= |mask[15:8];
                            ce_d <= {3'b000, color}; ce_w <= |mask[7:0];
                        end else begin
                            ce_d <= {3'b000, color}; ce_w <= |mask[15:8];
                            co_d <= {3'b000, color}; co_w <= |mask[7:0];
                        end
                    end
                    st <= 2'd3;
                end

                2'd2: begin
                    st <= 2'd3;
                end

                default: if (!mreq_wr && !mreq_rd) st <= 2'd0;
            endcase
        end
    end

    logic player_sel;
    logic [7:0] in_q;
    always_comb begin
        in_q = 8'hFF;
        case (z_a[3:0])
            4'd0: in_q = dsw;
            4'd1: in_q = fireone ? sys_in : {sys_in[7:5], laser_on_n, tie_on_n, sys_in[2:0]};
            4'd2: if (fireone) begin
                      in_q      = player_sel ? {p2_in[7:6], pad2} : {p1_in[7:6], pad1};
                      in_q[5:0] = in_q[5:0] ^ {1'b0, in_q[5:1]};
                  end
            4'd5: if (!fireone) in_q = throttle;
            4'd6: if (!fireone) in_q = stick_x;
            4'd7: if (!fireone) in_q = stick_y;
            default: ;
        endcase
    end

    always_comb begin
        z_di = 8'hFF;
        if      (r_rom)     z_di = cpu_rom_data;
        else if (r_input)   z_di = in_q;
        else if (r_scratch) z_di = a_col[0] ? vo_q : ve_q;
        else if (r_color)   z_di = cpair ? {co_q[2:0], ce_q[4:0]} : (a_col[0] ? co_q : ce_q);
        else if (r_vram)    z_di = rd_rot;
    end

    StarFire_Video u_video (
        .clk      (clk),
        .reset    (reset),
        .pix_en   (pix_en),
        .ve_a     (ve_a),
        .ve_d     (ve_d),
        .ve_w     (ve_w),
        .ve_q     (ve_q),
        .vo_a     (vo_a),
        .vo_d     (vo_d),
        .vo_w     (vo_w),
        .vo_q     (vo_q),
        .ce_a     (ce_a),
        .ce_d     (ce_d),
        .ce_w     (ce_w),
        .ce_q     (ce_q),
        .co_a     (co_a),
        .co_d     (co_d),
        .co_w     (co_w),
        .co_q     (co_q),
        .pal_i    (pal_i),
        .pal_wd   (pal_wd),
        .pal_we   (pal_we),
        .vbl_tick (vbl_tick),
        .video_r  (video_r),
        .video_g  (video_g),
        .video_b  (video_b),
        .video_hs (video_hs),
        .video_vs (video_vs),
        .video_hb (video_hb),
        .video_vb (video_vb)
    );

    StarFire_Audio u_audio (
        .clk        (clk),
        .reset      (reset),
        .fireone    (fireone),
        .cpu_ce     (cen_p),
        .snd_wr     (snd_wr),
        .snd_a0     (snd_a0),
        .music_wr   (music_wr),
        .music_a    (music_a),
        .din        (z_do),
        .tie_on_n   (tie_on_n),
        .laser_on_n (laser_on_n),
        .player_sel (player_sel),
        .vol_music  (vol_music),
        .vol_sfx    (vol_sfx),
        .audio_l    (audio_l),
        .audio_r    (audio_r)
    );

endmodule

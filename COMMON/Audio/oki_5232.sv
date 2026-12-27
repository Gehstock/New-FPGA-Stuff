module oki_msm5232 (
    input  logic               clk,
    input  logic               cen,
    input  logic               rst_n,
    input  logic               cs_n,
    input  logic               wr_n,
    input  logic [3:0]         addr,
    input  logic [7:0]         din,
    output logic signed [13:0] g1_2,
    output logic signed [13:0] g1_4,
    output logic signed [13:0] g1_8,
    output logic signed [13:0] g1_16,
    output logic signed [13:0] g2_2,
    output logic signed [13:0] g2_4,
    output logic signed [13:0] g2_8,
    output logic signed [13:0] g2_16,
    output logic signed [13:0] solo8,
    output logic signed [13:0] solo16,
    output logic               noise_out,
    output logic               gate_out,
    output logic               sample_valid
);

    localparam int SR    = 125000;
    localparam int US    = 4096;
    localparam int NSTEP = 8192;
    localparam int NB    = 9;
    localparam int KW    = 40;
    localparam int FSH   = 29;
    localparam int CW    = 17;
    localparam int XW    = NB + CW;

    localparam logic [39:0] K_R51 = 40'h879B59FA4C;
    localparam logic [39:0] K_R52 = 40'h6C7C47FB7;
    localparam logic [39:0] K_R53 = 40'h12B08817A;

    logic [6:0]  v_pit   [0:7];
    logic        v_mod   [0:7];
    logic [1:0]  v_sec   [0:7];
    logic        v_gf    [0:7];
    logic [7:0]  v_tgc   [0:7];
    logic [19:0] v_tgt   [0:7];
    logic [15:0] v_eg    [0:7];
    logic [16:0] v_cnt   [0:7];

    logic [2:0]  ar_idx  [0:1];
    logic [3:0]  dr_idx  [0:1];
    logic [7:0]  ctl     [0:1];
    logic        arm     [0:1];

    logic [15:0] noise_cnt;
    logic [16:0] noise_rng;
    logic [3:0]  noise_clk;

    logic        wr_strobe, wr_strobe_d;
    logic [3:0]  tick_cnt;
    logic        sample_tick;
    logic        tick_pending;

    assign wr_strobe   = !cs_n && !wr_n;
    assign sample_tick = cen && (tick_cnt == 4'd15);
    assign gate_out    = ctl[1][5] & v_gf[7];

    typedef enum logic [3:0] {
        ST_IDLE,
        ST_VOICE_PREP,
        ST_VOICE_DIV,
        ST_VOICE_EG,
        ST_VOICE_TG0,
        ST_VOICE_TGL,
        ST_VOICE_MIX,
        ST_FINISH
    } state_t;

    state_t      state;
    logic [2:0]  v_idx;
    logic [1:0]  mix_ch;

    logic [6:0]  w_pit;
    logic        w_mod;
    logic [1:0]  w_sec;
    logic        w_gf;
    logic [7:0]  w_tgc;
    logic signed [21:0] w_tgt;
    logic [15:0] w_eg;
    logic [16:0] w_cnt;
    logic        w_act;

    logic [15:0] m_d;
    logic [44:0] m_k;
    logic [60:0] m_p;
    logic [XW-1:0] dv_rem;
    logic [XW-1:0] dv_sh;
    logic [NB-1:0] dv_q;
    logic [4:0]  dv_i;
    logic        dv_on;

    logic [15:0] eg_n;
    logic [16:0] cnt_n;
    logic [1:0]  sec_n;

    logic [8:0]  rom_pc;
    logic [2:0]  rom_n;
    logic [19:0] tg_p;
    logic [2:0]  n16, n8, n4, n2;
    logic signed [21:0] acc16, acc8, acc4, acc2;

    logic signed [13:0] s16 [0:1];
    logic signed [13:0] s8  [0:1];
    logic signed [13:0] s4  [0:1];
    logic signed [13:0] s2  [0:1];
    logic signed [13:0] so8, so16;

    always_comb begin
        rom_pc = 9'd0;
        rom_n  = 3'd0;
        case (w_pit)
            7'h00: begin rom_pc = 9'd506; rom_n = 3'd7; end
            7'h01: begin rom_pc = 9'd478; rom_n = 3'd7; end
            7'h02: begin rom_pc = 9'd451; rom_n = 3'd7; end
            7'h03: begin rom_pc = 9'd426; rom_n = 3'd7; end
            7'h04: begin rom_pc = 9'd402; rom_n = 3'd7; end
            7'h05: begin rom_pc = 9'd379; rom_n = 3'd7; end
            7'h06: begin rom_pc = 9'd358; rom_n = 3'd7; end
            7'h07: begin rom_pc = 9'd338; rom_n = 3'd7; end
            7'h08: begin rom_pc = 9'd319; rom_n = 3'd7; end
            7'h09: begin rom_pc = 9'd301; rom_n = 3'd7; end
            7'h0A: begin rom_pc = 9'd284; rom_n = 3'd7; end
            7'h0B: begin rom_pc = 9'd268; rom_n = 3'd7; end
            7'h0C: begin rom_pc = 9'd253; rom_n = 3'd7; end
            7'h0D: begin rom_pc = 9'd478; rom_n = 3'd6; end
            7'h0E: begin rom_pc = 9'd451; rom_n = 3'd6; end
            7'h0F: begin rom_pc = 9'd426; rom_n = 3'd6; end
            7'h10: begin rom_pc = 9'd402; rom_n = 3'd6; end
            7'h11: begin rom_pc = 9'd379; rom_n = 3'd6; end
            7'h12: begin rom_pc = 9'd358; rom_n = 3'd6; end
            7'h13: begin rom_pc = 9'd338; rom_n = 3'd6; end
            7'h14: begin rom_pc = 9'd319; rom_n = 3'd6; end
            7'h15: begin rom_pc = 9'd301; rom_n = 3'd6; end
            7'h16: begin rom_pc = 9'd284; rom_n = 3'd6; end
            7'h17: begin rom_pc = 9'd268; rom_n = 3'd6; end
            7'h18: begin rom_pc = 9'd253; rom_n = 3'd6; end
            7'h19: begin rom_pc = 9'd478; rom_n = 3'd5; end
            7'h1A: begin rom_pc = 9'd451; rom_n = 3'd5; end
            7'h1B: begin rom_pc = 9'd426; rom_n = 3'd5; end
            7'h1C: begin rom_pc = 9'd402; rom_n = 3'd5; end
            7'h1D: begin rom_pc = 9'd379; rom_n = 3'd5; end
            7'h1E: begin rom_pc = 9'd358; rom_n = 3'd5; end
            7'h1F: begin rom_pc = 9'd338; rom_n = 3'd5; end
            7'h20: begin rom_pc = 9'd319; rom_n = 3'd5; end
            7'h21: begin rom_pc = 9'd301; rom_n = 3'd5; end
            7'h22: begin rom_pc = 9'd284; rom_n = 3'd5; end
            7'h23: begin rom_pc = 9'd268; rom_n = 3'd5; end
            7'h24: begin rom_pc = 9'd253; rom_n = 3'd5; end
            7'h25: begin rom_pc = 9'd478; rom_n = 3'd4; end
            7'h26: begin rom_pc = 9'd451; rom_n = 3'd4; end
            7'h27: begin rom_pc = 9'd426; rom_n = 3'd4; end
            7'h28: begin rom_pc = 9'd402; rom_n = 3'd4; end
            7'h29: begin rom_pc = 9'd379; rom_n = 3'd4; end
            7'h2A: begin rom_pc = 9'd358; rom_n = 3'd4; end
            7'h2B: begin rom_pc = 9'd338; rom_n = 3'd4; end
            7'h2C: begin rom_pc = 9'd319; rom_n = 3'd4; end
            7'h2D: begin rom_pc = 9'd301; rom_n = 3'd4; end
            7'h2E: begin rom_pc = 9'd284; rom_n = 3'd4; end
            7'h2F: begin rom_pc = 9'd268; rom_n = 3'd4; end
            7'h30: begin rom_pc = 9'd253; rom_n = 3'd4; end
            7'h31: begin rom_pc = 9'd478; rom_n = 3'd3; end
            7'h32: begin rom_pc = 9'd451; rom_n = 3'd3; end
            7'h33: begin rom_pc = 9'd426; rom_n = 3'd3; end
            7'h34: begin rom_pc = 9'd402; rom_n = 3'd3; end
            7'h35: begin rom_pc = 9'd379; rom_n = 3'd3; end
            7'h36: begin rom_pc = 9'd358; rom_n = 3'd3; end
            7'h37: begin rom_pc = 9'd338; rom_n = 3'd3; end
            7'h38: begin rom_pc = 9'd319; rom_n = 3'd3; end
            7'h39: begin rom_pc = 9'd301; rom_n = 3'd3; end
            7'h3A: begin rom_pc = 9'd284; rom_n = 3'd3; end
            7'h3B: begin rom_pc = 9'd268; rom_n = 3'd3; end
            7'h3C: begin rom_pc = 9'd253; rom_n = 3'd3; end
            7'h3D: begin rom_pc = 9'd478; rom_n = 3'd2; end
            7'h3E: begin rom_pc = 9'd451; rom_n = 3'd2; end
            7'h3F: begin rom_pc = 9'd426; rom_n = 3'd2; end
            7'h40: begin rom_pc = 9'd402; rom_n = 3'd2; end
            7'h41: begin rom_pc = 9'd379; rom_n = 3'd2; end
            7'h42: begin rom_pc = 9'd358; rom_n = 3'd2; end
            7'h43: begin rom_pc = 9'd338; rom_n = 3'd2; end
            7'h44: begin rom_pc = 9'd319; rom_n = 3'd2; end
            7'h45: begin rom_pc = 9'd301; rom_n = 3'd2; end
            7'h46: begin rom_pc = 9'd284; rom_n = 3'd2; end
            7'h47: begin rom_pc = 9'd268; rom_n = 3'd2; end
            7'h48: begin rom_pc = 9'd253; rom_n = 3'd2; end
            7'h49: begin rom_pc = 9'd478; rom_n = 3'd1; end
            7'h4A: begin rom_pc = 9'd451; rom_n = 3'd1; end
            7'h4B: begin rom_pc = 9'd426; rom_n = 3'd1; end
            7'h4C: begin rom_pc = 9'd402; rom_n = 3'd1; end
            7'h4D: begin rom_pc = 9'd379; rom_n = 3'd1; end
            7'h4E: begin rom_pc = 9'd358; rom_n = 3'd1; end
            7'h4F: begin rom_pc = 9'd338; rom_n = 3'd1; end
            7'h50: begin rom_pc = 9'd319; rom_n = 3'd1; end
            7'h51: begin rom_pc = 9'd301; rom_n = 3'd1; end
            7'h52: begin rom_pc = 9'd284; rom_n = 3'd1; end
            7'h53: begin rom_pc = 9'd268; rom_n = 3'd1; end
            7'h54: begin rom_pc = 9'd253; rom_n = 3'd1; end
            7'h55: begin rom_pc = 9'd253; rom_n = 3'd1; end
            7'h56: begin rom_pc = 9'd253; rom_n = 3'd1; end
            7'h57: begin rom_pc = 9'd13;  rom_n = 3'd7; end
            default: begin rom_pc = 9'd0; rom_n = 3'd0; end
        endcase
    end

    logic [1:0]  k_res;
    logic [2:0]  k_sh;
    logic [39:0] k_base;

    always_comb begin
        k_res = 2'd0;
        k_sh  = 3'd0;
        case (w_sec)
            2'd0: begin
                k_res = 2'd0;
                k_sh  = ar_idx[v_idx[2]][2] ? {ar_idx[v_idx[2]][2], 1'b0, ar_idx[v_idx[2]][0]} : ar_idx[v_idx[2]];
            end
            2'd1: begin
                k_res = dr_idx[v_idx[2]][3] ? 2'd2 : 2'd1;
                k_sh  = dr_idx[v_idx[2]][2] ? {dr_idx[v_idx[2]][2], 1'b0, dr_idx[v_idx[2]][0]} : dr_idx[v_idx[2]][2:0];
            end
            default: begin
                k_res = 2'd1;
                k_sh  = 3'd0;
            end
        endcase
        case (k_res)
            2'd0:    k_base = K_R51;
            2'd1:    k_base = K_R52;
            default: k_base = K_R53;
        endcase
    end

    wire [XW-1:0] q_val       = m_p[FSH+5 +: XW];
    wire [XW:0]   q_minus_cnt = {1'b0, q_val} - {10'd0, w_cnt};
    wire [XW:0]   dv_sub      = {1'b0, dv_rem} - {1'b0, dv_sh};
    wire [16:0]   eg_up       = {1'b0, w_eg} + {8'd0, dv_q} + 17'd1;
    wire [16:0]   eg_dn       = {1'b0, w_eg} - {8'd0, dv_q} - 17'd1;
    wire [16:0]   eg_att      = dv_on ? ((eg_up > 17'd32768) ? 17'd32768 : eg_up) : {1'b0, w_eg};

    always_comb begin
        tg_p = {rom_pc, 11'd0};
        n16  = rom_n;
        n8   = (n16 != 3'd0) ? n16 - 3'd1 : 3'd0;
        n4   = (n8  != 3'd0) ? n8  - 3'd1 : 3'd0;
        n2   = (n4  != 3'd0) ? n4  - 3'd1 : 3'd0;
    end

    wire signed [21:0] tl_t      = w_tgt + $signed({2'b00, tg_p});
    wire [7:0]         tgc1      = w_tgc + 8'd1;
    wire [17:0]        noise_sum = {2'b00, noise_cnt} + 18'd8192;
    wire [16:0]        rng_n     = (noise_rng >> 1) ^ (noise_rng[0] ? 17'h12000 : 17'h00000);

    logic signed [21:0] mix_acc;
    always_comb begin
        case (mix_ch)
            2'd0:    mix_acc = acc2;
            2'd1:    mix_acc = acc4;
            2'd2:    mix_acc = acc8;
            default: mix_acc = acc16;
        endcase
    end

    wire signed [21:0] mix_diff = mix_acc - 22'sd32768;
    wire signed [30:0] mix_prod = mix_diff[17:0] * $signed({1'b0, eg_n[15:4]});
    wire signed [30:0] mix_sh   = mix_prod >>> 16;
    wire signed [21:0] sh16     = (acc16 - 22'sd32768) >>> 5;
    wire signed [21:0] sh8      = (acc8  - 22'sd32768) >>> 5;

    integer i;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= ST_IDLE;
            v_idx        <= 3'd0;
            mix_ch       <= 2'd0;
            wr_strobe_d  <= 1'b0;
            tick_cnt     <= 4'd0;
            tick_pending <= 1'b0;
            sample_valid <= 1'b0;
            ar_idx[0]    <= 3'd0;
            ar_idx[1]    <= 3'd0;
            dr_idx[0]    <= 4'd0;
            dr_idx[1]    <= 4'd0;
            ctl[0]       <= 8'd0;
            ctl[1]       <= 8'd0;
            arm[0]       <= 1'b0;
            arm[1]       <= 1'b0;
            noise_cnt    <= 16'd0;
            noise_rng    <= 17'd1;
            noise_clk    <= 4'd0;
            g1_2 <= '0; g1_4 <= '0; g1_8 <= '0; g1_16 <= '0;
            g2_2 <= '0; g2_4 <= '0; g2_8 <= '0; g2_16 <= '0;
            solo8 <= '0; solo16 <= '0; noise_out <= 1'b0;
            for (i = 0; i < 8; i = i + 1) begin
                v_pit[i] <= 7'd0;
                v_mod[i] <= 1'b0;
                v_sec[i] <= 2'd2;
                v_gf[i]  <= 1'b0;
                v_tgc[i] <= 8'd0;
                v_tgt[i] <= 20'd0;
                v_eg[i]  <= 16'd0;
                v_cnt[i] <= 17'd0;
            end
        end else begin
            wr_strobe_d  <= wr_strobe;
            sample_valid <= 1'b0;

            if (cen) tick_cnt <= tick_cnt + 4'd1;
            if (sample_tick) tick_pending <= 1'b1;

            if (!wr_strobe_d && wr_strobe) begin
                if (addr[3] == 1'b0) begin
                    v_gf[addr[2:0]] <= din[7];
                    if (din[7]) begin
                        v_sec[addr[2:0]] <= 2'd0;
                        if (din >= 8'hD8) begin
                            v_mod[addr[2:0]] <= 1'b1;
                        end else begin
                            v_mod[addr[2:0]] <= 1'b0;
                            v_pit[addr[2:0]] <= din[6:0];
                        end
                    end else begin
                        v_sec[addr[2:0]] <= arm[addr[2]] ? 2'd1 : 2'd2;
                    end
                end else begin
                    case (addr[2:0])
                        3'd0: ar_idx[0] <= din[2:0];
                        3'd1: ar_idx[1] <= din[2:0];
                        3'd2: dr_idx[0] <= din[3:0];
                        3'd3: dr_idx[1] <= din[3:0];
                        3'd4: begin
                            ctl[0] <= din;
                            arm[0] <= din[4];
                            if (din[4]) begin
                                if (v_sec[0] == 2'd1) v_sec[0] <= 2'd0;
                                if (v_sec[1] == 2'd1) v_sec[1] <= 2'd0;
                                if (v_sec[2] == 2'd1) v_sec[2] <= 2'd0;
                                if (v_sec[3] == 2'd1) v_sec[3] <= 2'd0;
                            end
                        end
                        3'd5: begin
                            ctl[1] <= din;
                            arm[1] <= din[4];
                            if (din[4]) begin
                                if (v_sec[4] == 2'd1) v_sec[4] <= 2'd0;
                                if (v_sec[5] == 2'd1) v_sec[5] <= 2'd0;
                                if (v_sec[6] == 2'd1) v_sec[6] <= 2'd0;
                                if (v_sec[7] == 2'd1) v_sec[7] <= 2'd0;
                            end
                        end
                        default: ;
                    endcase
                end
            end

            case (state)
                ST_IDLE: begin
                    if (tick_pending) begin
                        tick_pending <= 1'b0;
                        v_idx        <= 3'd0;
                        s16[0] <= '0; s8[0] <= '0; s4[0] <= '0; s2[0] <= '0;
                        s16[1] <= '0; s8[1] <= '0; s4[1] <= '0; s2[1] <= '0;
                        so8    <= '0; so16 <= '0;
                        state  <= ST_VOICE_PREP;
                    end
                end

                ST_VOICE_PREP: begin
                    w_pit <= v_pit[v_idx];
                    w_mod <= v_mod[v_idx];
                    w_sec <= v_sec[v_idx];
                    w_gf  <= v_gf[v_idx];
                    w_tgc <= v_tgc[v_idx];
                    w_tgt <= $signed({2'b00, v_tgt[v_idx]});
                    w_eg  <= v_eg[v_idx];
                    w_cnt <= v_cnt[v_idx];
                    w_act <= (v_sec[v_idx] == 2'd0) ? (v_eg[v_idx] != 16'd32768) : (v_sec[v_idx] != 2'd3) && (v_eg[v_idx] != 16'd0);
                    m_d   <= (v_sec[v_idx] == 2'd0) ? (16'd32768 - v_eg[v_idx]) : v_eg[v_idx];
                    m_k   <= {k_base, 5'd0} >> k_sh;
                    dv_on <= 1'b0;
                    dv_i  <= 5'd31;
                    state <= ST_VOICE_DIV;
                end

                ST_VOICE_DIV: begin
                    if (dv_i == 5'd31) begin
                        m_p <= m_d * m_k;
                        dv_i <= 5'd30;
                    end else if (dv_i == 5'd30) begin
                        if (w_act && !q_minus_cnt[XW]) begin
                            dv_on  <= 1'b1;
                            dv_rem <= q_minus_cnt[XW-1:0];
                            dv_sh  <= 26'd32000000;
                            dv_q   <= '0;
                            dv_i   <= 5'd8;
                        end else begin
                            if (w_act) w_cnt <= w_cnt - q_val[16:0];
                            state <= ST_VOICE_EG;
                        end
                    end else begin
                        if (!dv_sub[XW]) dv_rem <= dv_sub[XW-1:0];
                        dv_q  <= {dv_q[NB-2:0], !dv_sub[XW]};
                        dv_sh <= dv_sh >> 1;
                        if (dv_i == 5'd0) state <= ST_VOICE_EG;
                        else dv_i <= dv_i - 5'd1;
                    end
                end

                ST_VOICE_EG: begin
                    eg_n  <= w_eg;
                    cnt_n <= w_cnt;
                    sec_n <= w_sec;
                    if (dv_on) cnt_n <= 17'd125000 - dv_rem[16:0];
                    case (w_sec)
                        2'd0: begin
                            eg_n <= eg_att[15:0];
                            if (!arm[v_idx[2]] && eg_att >= 17'd26214) sec_n <= 2'd1;
                        end
                        2'd1, 2'd2: begin
                            if (!w_act) sec_n <= 2'd3;
                            else if (dv_on) eg_n <= eg_dn[16] ? 16'd0 : eg_dn[15:0];
                        end
                        default: ;
                    endcase
                    state <= ST_VOICE_TG0;
                end

                ST_VOICE_TG0: begin
                    if (w_mod) begin
                        acc16 <= noise_clk[3] ? 22'sd65536 : 22'sd0;
                        acc8  <= noise_clk[2] ? 22'sd65536 : 22'sd0;
                        acc4  <= noise_clk[1] ? 22'sd65536 : 22'sd0;
                        acc2  <= noise_clk[0] ? 22'sd65536 : 22'sd0;
                        mix_ch <= 2'd0;
                        state  <= ST_VOICE_MIX;
                    end else begin
                        acc16 <= w_tgc[n16] ? w_tgt : 22'sd0;
                        acc8  <= w_tgc[n8]  ? w_tgt : 22'sd0;
                        acc4  <= w_tgc[n4]  ? w_tgt : 22'sd0;
                        acc2  <= w_tgc[n2]  ? w_tgt : 22'sd0;
                        w_tgt <= w_tgt - 22'sd65536;
                        state <= ST_VOICE_TGL;
                    end
                end

                ST_VOICE_TGL: begin
                    if (w_tgt <= 22'sd0) begin
                        w_tgt <= tl_t;
                        w_tgc <= w_tgc + 8'd1;
                        if (tgc1[n16]) acc16 <= acc16 + $signed({2'b00, tg_p});
                        if (tgc1[n8])  acc8  <= acc8  + $signed({2'b00, tg_p});
                        if (tgc1[n4])  acc4  <= acc4  + $signed({2'b00, tg_p});
                        if (tgc1[n2])  acc2  <= acc2  + $signed({2'b00, tg_p});
                    end else begin
                        if (w_tgc[n16]) acc16 <= acc16 - w_tgt;
                        if (w_tgc[n8])  acc8  <= acc8  - w_tgt;
                        if (w_tgc[n4])  acc4  <= acc4  - w_tgt;
                        if (w_tgc[n2])  acc2  <= acc2  - w_tgt;
                        mix_ch <= 2'd0;
                        state  <= ST_VOICE_MIX;
                    end
                end

                ST_VOICE_MIX: begin
                    case (mix_ch)
                        2'd0: s2[v_idx[2]]  <= s2[v_idx[2]]  + mix_sh[13:0];
                        2'd1: s4[v_idx[2]]  <= s4[v_idx[2]]  + mix_sh[13:0];
                        2'd2: s8[v_idx[2]]  <= s8[v_idx[2]]  + mix_sh[13:0];
                        default: s16[v_idx[2]] <= s16[v_idx[2]] + mix_sh[13:0];
                    endcase

                    if (mix_ch == 2'd3) begin
                        v_sec[v_idx] <= sec_n;
                        v_tgc[v_idx] <= w_tgc;
                        v_tgt[v_idx] <= w_tgt[19:0];
                        v_eg[v_idx]  <= eg_n;
                        v_cnt[v_idx] <= cnt_n;

                        if (v_idx == 3'd7) begin
                            so16  <= sh16[13:0];
                            so8   <= sh8[13:0];
                            state <= ST_FINISH;
                        end else begin
                            v_idx <= v_idx + 3'd1;
                            state <= ST_VOICE_PREP;
                        end
                    end else begin
                        mix_ch <= mix_ch + 2'd1;
                    end
                end

                ST_FINISH: begin
                    g1_2  <= ctl[0][3] ? s2[0]  : 14'sd0;
                    g1_4  <= ctl[0][2] ? s4[0]  : 14'sd0;
                    g1_8  <= ctl[0][1] ? s8[0]  : 14'sd0;
                    g1_16 <= ctl[0][0] ? s16[0] : 14'sd0;
                    g2_2  <= ctl[1][3] ? s2[1]  : 14'sd0;
                    g2_4  <= ctl[1][2] ? s4[1]  : 14'sd0;
                    g2_8  <= ctl[1][1] ? s8[1]  : 14'sd0;
                    g2_16 <= ctl[1][0] ? s16[1] : 14'sd0;
                    solo8  <= so8;
                    solo16 <= so16;
                    noise_cnt <= noise_sum[15:0];
                    if (noise_sum[17:16] != 2'd0) begin
                        noise_rng <= rng_n;
                        if (rng_n[16] != noise_rng[16]) noise_clk <= noise_clk + 4'd1;
                        noise_out <= rng_n[16];
                    end else begin
                        noise_out <= noise_rng[16];
                    end
                    sample_valid <= 1'b1;
                    state <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule

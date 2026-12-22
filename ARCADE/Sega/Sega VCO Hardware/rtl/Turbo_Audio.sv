module Turbo_Audio (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic [1:0]  core_mod,

    input  logic [7:0]  ppi2_a,
    input  logic [7:0]  ppi2_b,
    input  logic [7:0]  ppi2_c,
    input  logic [7:0]  outlatch,
    input  logic        cockpit,

    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    output logic [15:0] audio_l,
    output logic [15:0] audio_r
);

    wire [2:0] osel     = {ppi2_c[1:0], ppi2_a[5]};
    wire [4:0] pr1279_a = {1'b0, cockpit, osel};
    wire [7:0] pr1279_q;
    wire pr1279_wr = ioctl_wr && (ioctl_addr >= 25'h011000) && (ioctl_addr < 25'h011020);

    dpram #( 5,8 ) pr1279_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( pr1279_wr       ),
        .addr_a   ( ioctl_addr[4:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (                 ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( pr1279_a        ),
        .din_b    ( 8'd0            ),
        .dout_b   ( pr1279_q        )
    );

    logic [7:0]  pa_d, pb_d, pc_d;
    logic [23:0] crash_tmr, skid_tmr, alarm_tmr;
    logic [1:0]  alarm_sel;
    logic [3:0]  buck_spd;
    logic [2:0]  sub_mdir, sub_tdir, sub_fdir, sub_hdir;
    logic [3:0]  sub_mdis, sub_tdis, sub_fdis, sub_hdis;
    logic [2:0]  sub_active;

    wire [5:0] t_accel = ppi2_b[5:0];
    wire [1:0] t_bsel  = ppi2_c[3:2];
    wire       t_ambu  = ~ppi2_b[6];

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            pa_d <= 8'hFF; pb_d <= 8'hFF; pc_d <= 8'hFF;
            crash_tmr <= 24'd0; skid_tmr <= 24'd0; alarm_tmr <= 24'd0;
            alarm_sel <= 2'd0; buck_spd <= 4'd0;
            sub_mdir <= 3'd7; sub_tdir <= 3'd7; sub_fdir <= 3'd7; sub_hdir <= 3'd7;
            sub_mdis <= 4'd15; sub_tdis <= 4'd15; sub_fdis <= 4'd15; sub_hdis <= 4'd15;
            sub_active <= 3'd0;
        end else begin
            pa_d <= ppi2_a;
            pb_d <= ppi2_b;
            pc_d <= ppi2_c;

            if (crash_tmr != 24'd0) crash_tmr <= crash_tmr - 24'd1;
            if (skid_tmr  != 24'd0) skid_tmr  <= skid_tmr  - 24'd1;
            if (alarm_tmr != 24'd0) alarm_tmr <= alarm_tmr - 24'd1;

            case (core_mod)
                2'd1: begin
                    if (!pb_d[0] && ppi2_b[0]) begin sub_mdis <= ppi2_a[3:0]; sub_mdir <= ppi2_a[6:4]; sub_active[0] <= (ppi2_a[6:4] != 3'd7); end
                    if (!pb_d[1] && ppi2_b[1]) begin sub_tdis <= ppi2_a[3:0]; sub_tdir <= ppi2_a[6:4]; sub_active[1] <= (ppi2_a[6:4] != 3'd7); end
                    if (!pb_d[2] && ppi2_b[2]) begin sub_fdis <= ppi2_a[3:0]; sub_fdir <= ppi2_a[6:4]; sub_active[2] <= (ppi2_a[6:4] != 3'd7); end
                    if (!pb_d[3] && ppi2_b[3]) begin sub_hdis <= ppi2_a[3:0]; sub_hdir <= ppi2_a[6:4]; end
                    if (!pc_d[0] && ppi2_c[0]) begin skid_tmr  <= ppi2_c[1] ? 24'd9000000 : 24'd6000000; end
                    if (!pc_d[2] && ppi2_c[2]) begin crash_tmr <= 24'd16000000; end
                    if (!pc_d[3] && ppi2_c[3]) begin crash_tmr <= ppi2_a[7] ? 24'd12000000 : 24'd10000000; end
                    if (!pc_d[4] && ppi2_c[4]) begin alarm_tmr <= 24'd8000000; alarm_sel <= {1'b0, ppi2_c[5]}; end
                end
                2'd2: begin
                    if (!pa_d[5] && ppi2_a[5]) buck_spd <= ppi2_a[3:0];
                    if (pa_d[6] && !ppi2_a[6]) begin alarm_tmr <= 24'd7000000; alarm_sel <= 2'd0; end
                    if (pa_d[7] && !ppi2_a[7]) begin alarm_tmr <= 24'd7000000; alarm_sel <= 2'd1; end
                    if (pb_d[0] && !ppi2_b[0]) begin alarm_tmr <= 24'd7000000; alarm_sel <= 2'd2; end
                    if (pb_d[1] && !ppi2_b[1]) begin alarm_tmr <= 24'd7000000; alarm_sel <= 2'd3; end
                    if (pb_d[2] && !ppi2_b[2]) begin skid_tmr  <= 24'd5000000; end
                    if (pb_d[3] && !ppi2_b[3]) begin crash_tmr <= 24'd14000000; end
                    if (pb_d[4] && !ppi2_b[4]) begin crash_tmr <= 24'd8000000; end
                    if (pb_d[5] && !ppi2_b[5]) begin alarm_tmr <= 24'd4000000; alarm_sel <= 2'd2; end
                end
                default: begin
                    if (pa_d[0] && !ppi2_a[0]) crash_tmr <= 24'd8000000;
                    if (pa_d[7] && !ppi2_a[7]) crash_tmr <= 24'd16000000;
                    if (pa_d[6] && !ppi2_a[6]) skid_tmr  <= 24'd8000000;
                    if (pb_d[7] && !ppi2_b[7]) skid_tmr  <= 24'd10000000;
                    if (pa_d[1] && !ppi2_a[1]) begin alarm_tmr <= 24'd6000000; alarm_sel <= 2'd0; end
                    if (pa_d[2] && !ppi2_a[2]) begin alarm_tmr <= 24'd8000000; alarm_sel <= 2'd1; end
                    if (pa_d[3] && !ppi2_a[3]) begin alarm_tmr <= 24'd10000000; alarm_sel <= 2'd2; end
                    if (pa_d[4] && !ppi2_a[4]) begin alarm_tmr <= 24'd8000000; alarm_sel <= 2'd3; end
                end
            endcase
        end
    end

    logic [19:0] eng_cnt, screech_cnt, beep_cnt, ambu_cnt;
    logic [11:0] noise_div;
    logic [15:0] lfsr;
    logic        eng_wave, screech_wave, beep_wave, ambu_wave;

    wire [3:0] sub_dis_sel = crash_on      ? sub_hdis :
                             sub_active[0] ? sub_mdis :
                             sub_active[1] ? sub_tdis : sub_fdis;

    wire [19:0] eng_period = (core_mod == 2'd0) ? (20'd280000 - ({14'd0, t_accel} * 20'd3400)) :
                             (core_mod == 2'd1) ? (20'd160000 + ({16'd0, sub_dis_sel} * 20'd6000)) :
                                                  (20'd220000 - ({16'd0, buck_spd} * 20'd8000));

    wire [19:0] beep_period = (alarm_sel == 2'd0) ? 20'd22000 :
                              (alarm_sel == 2'd1) ? 20'd30000 :
                              (alarm_sel == 2'd2) ? 20'd42000 : 20'd56000;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            eng_cnt <= 20'd0; screech_cnt <= 20'd0; beep_cnt <= 20'd0; ambu_cnt <= 20'd0;
            noise_div <= 12'd0; lfsr <= 16'hACE1;
            eng_wave <= 1'b0; screech_wave <= 1'b0; beep_wave <= 1'b0; ambu_wave <= 1'b0;
        end else begin
            if (noise_div == 12'd1800) begin
                noise_div <= 12'd0;
                lfsr      <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
            end else begin
                noise_div <= noise_div + 12'd1;
            end

            if (eng_cnt >= eng_period) begin eng_cnt <= 20'd0; eng_wave <= ~eng_wave; end
            else eng_cnt <= eng_cnt + 20'd1;

            if (screech_cnt >= (20'd14000 + {12'd0, lfsr[7:0], 4'd0})) begin screech_cnt <= 20'd0; screech_wave <= ~screech_wave; end
            else screech_cnt <= screech_cnt + 20'd1;

            if (beep_cnt >= beep_period) begin beep_cnt <= 20'd0; beep_wave <= ~beep_wave; end
            else beep_cnt <= beep_cnt + 20'd1;

            if (ambu_cnt >= (lfsr[15] ? 20'd24000 : 20'd32000)) begin ambu_cnt <= 20'd0; ambu_wave <= ~ambu_wave; end
            else ambu_cnt <= ambu_cnt + 20'd1;
        end
    end

    wire eng_on   = (core_mod == 2'd0) ? (t_bsel != 2'd3) :
                    (core_mod == 2'd1) ? (sub_active != 3'd0) : ppi2_b[6];
    wire skid_on  = (skid_tmr  != 24'd0);
    wire crash_on = (crash_tmr != 24'd0);
    wire alarm_on = (alarm_tmr != 24'd0);
    wire ambu_on  = (core_mod == 2'd0) ? t_ambu : ((core_mod == 2'd1) && !ppi2_c[6]);

    wire [15:0] ch_eng     = (eng_on   && eng_wave)     ? ((core_mod == 2'd0 && t_bsel == 2'd1) ? 16'h1E00 : 16'h1600) : 16'd0;
    wire [15:0] ch_screech = (skid_on  && screech_wave) ? 16'h1400 : 16'd0;
    wire [15:0] ch_crash   = (crash_on && lfsr[0])      ? 16'h2200 : 16'd0;
    wire [15:0] ch_alarm   = (alarm_on && beep_wave)    ? 16'h1800 : 16'd0;
    wire [15:0] ch_ambu    = (ambu_on  && ambu_wave)    ? 16'h1400 : 16'd0;

    wire [15:0] mono_mix   = ch_eng + ch_screech + ch_crash + ch_alarm + ch_ambu;
    wire        sys_mute   = (core_mod == 2'd1) ? ppi2_c[7] : (core_mod == 2'd2) ? ~ppi2_b[7] : 1'b0;

    wire [2:0] sub_dir_sel = crash_on      ? sub_hdir :
                             sub_active[0] ? sub_mdir :
                             sub_active[1] ? sub_tdir : sub_fdir;

    wire [15:0] out_mono   = sys_mute ? 16'd0 : mono_mix;
    wire [15:0] sub_l      = (sub_dir_sel == 3'd7) ? 16'd0 : (sub_dir_sel >= 3'd5) ? {1'b0, out_mono[15:1]} : out_mono;
    wire [15:0] sub_r      = (sub_dir_sel == 3'd7) ? 16'd0 : (sub_dir_sel <= 3'd1) ? {1'b0, out_mono[15:1]} : out_mono;

    wire [15:0] pan_l      = (core_mod == 2'd1) ? sub_l :
                             (core_mod == 2'd0 && !cockpit && pr1279_q[0]) ? {1'b0, out_mono[15:1]} : out_mono;
    wire [15:0] pan_r      = (core_mod == 2'd1) ? sub_r :
                             (core_mod == 2'd0 && !cockpit && pr1279_q[1]) ? {1'b0, out_mono[15:1]} : out_mono;

    assign audio_l = pan_l;
    assign audio_r = pan_r;

endmodule

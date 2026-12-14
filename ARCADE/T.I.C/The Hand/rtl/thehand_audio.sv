module thehand_audio (
    input  logic        clk,
    input  logic        reset_n,
    input  logic        cen_cpu,
    input  logic        sound_disable,
    input  logic [7:0]  sound_latch,
    input  logic        sound_trig,
    output logic [21:0] smp_rom_addr,
    input  logic [15:0] smp_rom_data,
    output logic [15:0] audio_out
);

    logic [9:0]         rate_cnt;
    logic               tick_22k;
    logic [1:0]         active, req;
    logic [21:0]        ch_start [0:1], ch_end [0:1], ch_addr [0:1];
    logic signed [15:0] pcm [0:1];
    logic [3:0]         arb_cnt;
    logic               arb_ch, arb_abort;
    logic [21:0]        trig_start, trig_end;
    logic signed [16:0] mixed;

    localparam logic [21:0] BOUNDS [0:26] = '{
        22'd0,       22'd0,       22'd1224112, 22'd1229660, 22'd0,       22'd1236812, 22'd1248264, 22'd1317068,
        22'd1403736, 22'd0,       22'd2640112, 22'd2818324, 22'd0,       22'd0,       22'd0,       22'd0,
        22'd3014324, 22'd3081948, 22'd3133720, 22'd3183040, 22'd3199228, 22'd3224992, 22'd3249744, 22'd3300200,
        22'd3354724, 22'd3403712, 22'd3435712
    };
    localparam logic [21:0] ENDS [0:26] = '{
        22'd0,       22'd1224112, 22'd1229658, 22'd1236812, 22'd0,       22'd1248262, 22'd1317066, 22'd1403736,
        22'd2640110, 22'd0,       22'd2818324, 22'd3014324, 22'd0,       22'd0,       22'd0,       22'd0,
        22'd3081946, 22'd3133720, 22'd3183038, 22'd3199226, 22'd3224992, 22'd3249744, 22'd3300198, 22'd3354724,
        22'd3403712, 22'd3435710, 22'd3474654
    };

    assign trig_start = (sound_latch[4:0] <= 5'd26) ? BOUNDS[sound_latch[4:0]] : 22'd0;
    assign trig_end   = (sound_latch[4:0] <= 5'd26) ? ENDS[sound_latch[4:0]]   : 22'd0;

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            rate_cnt <= 10'd0;
            tick_22k <= 1'b0;
        end else begin
            tick_22k <= (rate_cnt >= 10'd835);
            rate_cnt <= (rate_cnt >= 10'd835) ? 10'd0 : (rate_cnt + 10'd1);
        end
    end

    always_ff @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            smp_rom_addr <= 22'd0; arb_cnt <= 4'd0; arb_ch <= 1'b0; arb_abort <= 1'b0;
            active <= 2'b00; req <= 2'b00; pcm[0] <= 16'sd0; pcm[1] <= 16'sd0;
            for (int i = 0; i < 2; i++) begin ch_start[i] <= 22'd0; ch_end[i] <= 22'd0; ch_addr[i] <= 22'd0; end
        end else begin
            if (tick_22k) req <= req | active;

            if (sound_trig && trig_end > trig_start) begin
                if (sound_latch == 8'h08) begin
                    if (!active[0]) begin
                        active[0] <= 1'b1; req[0] <= 1'b0;
                        ch_start[0] <= trig_start; ch_end[0] <= trig_end; ch_addr[0] <= trig_start;
                        if (arb_cnt != 4'd0 && !arb_ch) arb_abort <= 1'b1;
                    end
                end else if (sound_latch >= 8'h01 && sound_latch <= 8'h1A) begin
                    if (sound_latch == 8'h01 || sound_latch == 8'h12) begin
                        active[0] <= 1'b0; req[0] <= 1'b0; pcm[0] <= 16'sd0;
                        if (arb_cnt != 4'd0 && !arb_ch) arb_abort <= 1'b1;
                    end
                    active[1] <= 1'b1; req[1] <= 1'b0;
                    ch_start[1] <= trig_start; ch_end[1] <= trig_end; ch_addr[1] <= trig_start;
                    if (arb_cnt != 4'd0 && arb_ch) arb_abort <= 1'b1;
                end
            end

            if (arb_cnt != 4'd0) begin
                if (arb_cnt == 4'd1) begin
                    arb_cnt <= 4'd0; arb_abort <= 1'b0;
                    if (!arb_abort) begin
                        req[arb_ch]     <= 1'b0;
                        pcm[arb_ch]     <= $signed(smp_rom_data);
                        ch_addr[arb_ch] <= ch_addr[arb_ch] + 22'd2;
                        if (ch_addr[arb_ch] + 22'd2 >= ch_end[arb_ch]) begin
                            if (!arb_ch) ch_addr[0] <= ch_start[0];
                            else begin active[1] <= 1'b0; pcm[1] <= 16'sd0; end
                        end
                    end
                end else arb_cnt <= arb_cnt - 4'd1;
            end else begin
                if (active[1] && req[1]) begin
                    smp_rom_addr <= ch_addr[1]; arb_ch <= 1'b1; arb_cnt <= 4'd12;
                end else if (active[0] && req[0]) begin
                    smp_rom_addr <= ch_addr[0]; arb_ch <= 1'b0; arb_cnt <= 4'd12;
                end
            end
        end
    end

    assign mixed     = ($signed(pcm[0]) >>> 1) + $signed(pcm[1]);
    assign audio_out = sound_disable ? 16'sd0 :
                       (mixed > 17'sd32767)  ? 16'sh7FFF :
                       (mixed < -17'sd32768) ? 16'sh8000 : mixed[15:0];

endmodule

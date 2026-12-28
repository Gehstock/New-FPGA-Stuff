module SideTrak_Audio (
    input  logic        clk,
    input  logic        reset,
    input  logic [2:0]  core_mod,
    input  logic        ioctl_download,
    input  logic [7:0]  ioctl_index,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        port1_wr,
    input  logic [7:0]  port1_data,
    input  logic        port2_wr,
    input  logic [7:0]  port2_data,
    output logic [9:0]  audio
);

    logic [7:0] targ_prom [0:31];
    wire targ_prom_we = ioctl_download && (ioctl_index == 8'd0) && ioctl_wr && (ioctl_addr[24:5] == 20'h00480);

    always_ff @(posedge clk) begin
        if (targ_prom_we)
            targ_prom[ioctl_addr[4:0]] <= ioctl_dout;
    end

    logic [7:0] port1_last;
    logic [7:0] port2_last;
    logic [3:0] tone_ptr;
    logic [7:0] tone_freq;
    logic       music_bit;
    logic       tone_active;
    logic       sspec_active;
    logic       sspec_slow;
    logic [1:0] fx_trig;

    wire is_targ = (core_mod == 3'd1);

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            port1_last   <= 8'd0;
            port2_last   <= 8'd0;
            tone_ptr     <= 4'd0;
            tone_freq    <= 8'd0;
            music_bit    <= 1'b0;
            tone_active  <= 1'b0;
            sspec_active <= 1'b0;
            sspec_slow   <= 1'b0;
            fx_trig      <= 2'd0;
        end else begin
            fx_trig <= 2'd0;
            if (port1_wr) begin
                music_bit <= port1_data[0];

                if ((port1_data[1] ^ port1_last[1]))
                    fx_trig <= 2'd1;

                if (port1_data[5] && !port1_last[5])
                    fx_trig <= port1_data[6] ? 2'd2 : 2'd3;

                if (port1_data[4]) begin
                    sspec_active <= 1'b0;
                end else begin
                    sspec_active <= 1'b1;
                    sspec_slow   <= port1_data[3];
                end

                if (!port1_data[7] && port1_last[7]) begin
                    tone_active <= 1'b0;
                    if (is_targ)
                        tone_ptr <= 4'd0;
                end else if (port1_data[7] && !port1_last[7]) begin
                    tone_active <= 1'b1;
                end

                port1_last <= port1_data;
            end

            if (port2_wr) begin
                if (is_targ) begin
                    if (port2_data[0] && !port2_last[0]) begin
                        tone_ptr  <= tone_ptr + 4'd1;
                        tone_freq <= targ_prom[{port2_data[1], tone_ptr + 4'd1}];
                    end
                end else begin
                    tone_freq <= port2_data;
                end
                port2_last <= port2_data;
            end
        end
    end

    logic [15:0] lfsr;
    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            lfsr <= 16'hACE1;
        else
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
    end

    logic [21:0] fx_timer;
    logic [1:0]  active_fx;
    logic [15:0] fx_cnt;
    logic [15:0] fx_period;
    logic        fx_out;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            fx_timer  <= 22'd0;
            active_fx <= 2'd0;
            fx_cnt    <= 16'd0;
            fx_period <= 16'd8000;
            fx_out    <= 1'b0;
        end else begin
            if (fx_trig != 2'd0) begin
                active_fx <= fx_trig;
                case (fx_trig)
                    2'd1: begin
                        fx_timer  <= 22'd900000;
                        fx_period <= 16'd3500;
                    end
                    2'd2: begin
                        fx_timer  <= 22'd3800000;
                        fx_period <= 16'd14000;
                    end
                    default: begin
                        fx_timer  <= 22'd1800000;
                        fx_period <= 16'd10000;
                    end
                endcase
            end else if (fx_timer != 22'd0) begin
                fx_timer <= fx_timer - 22'd1;
                if (fx_timer[11:0] == 12'd0)
                    fx_period <= fx_period + 16'd20;
            end else begin
                active_fx <= 2'd0;
            end

            if (fx_cnt >= fx_period) begin
                fx_cnt <= 16'd0;
                fx_out <= ~fx_out;
            end else begin
                fx_cnt <= fx_cnt + 16'd1;
            end
        end
    end

    wire fx_bit = (active_fx != 2'd0) ? (lfsr[0] & fx_out) : 1'b0;

    logic [15:0] sspec_cnt;
    logic        sspec_out;
    wire [15:0] sspec_period = sspec_slow ? 16'd28000 : 16'd14000;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            sspec_cnt <= 16'd0;
            sspec_out <= 1'b0;
        end else if (sspec_cnt >= sspec_period) begin
            sspec_cnt <= 16'd0;
            sspec_out <= ~sspec_out;
        end else begin
            sspec_cnt <= sspec_cnt + 16'd1;
        end
    end

    wire sspec_bit = sspec_active & sspec_out;

    logic [16:0] tone_cnt;
    logic        tone_out;
    wire [7:0]  inv_freq = 8'd255 - tone_freq;
    wire [16:0] tone_base = is_targ ? {1'b0, inv_freq, 8'd0} : {3'd0, inv_freq, 6'd0};
    wire        tone_en = tone_active && (tone_freq != 8'h00) && (tone_freq != 8'hFF);

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            tone_cnt <= 17'd0;
            tone_out <= 1'b0;
        end else if (!tone_en) begin
            tone_cnt <= 17'd0;
            tone_out <= 1'b0;
        end else if (tone_cnt >= tone_base) begin
            tone_cnt <= 17'd0;
            tone_out <= ~tone_out;
        end else begin
            tone_cnt <= tone_cnt + 17'd1;
        end
    end

    logic [15:0] lpf_acc;
    wire [9:0] target_level = (music_bit ? 10'd250 : 10'd0) +
                              (fx_bit    ? 10'd260 : 10'd0) +
                              (sspec_bit ? 10'd180 : 10'd0) +
                              (tone_out  ? 10'd220 : 10'd0);

    always_ff @(posedge clk or posedge reset) begin
        if (reset)
            lpf_acc <= 16'd0;
        else if (fx_cnt[4:0] == 5'd0)
            lpf_acc <= lpf_acc - (lpf_acc >> 4) + {6'd0, target_level};
    end

    assign audio = lpf_acc[15:6];

endmodule

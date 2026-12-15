module SCyclone_Audio (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        cpu_en,

    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  sound_latch_in,
    input  logic        sound_latch_wr,
    output logic        sound_latch_clear,

    output logic signed [15:0] audio_out
);

    logic [9:0] cvsd_cnt;
    logic       cvsd_clk;
    logic       cvsd_tick_en;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cvsd_cnt     <= 10'd0;
            cvsd_clk     <= 1'b0;
            cvsd_tick_en <= 1'b0;
        end else begin
            cvsd_tick_en <= 1'b0;
            // 10 MHz / (2 * 555) = ~9.009 Hz CVSD-Takt
            if (cvsd_cnt == 10'd554) begin
                cvsd_cnt <= 10'd0;
                cvsd_clk <= ~cvsd_clk;
                if (!cvsd_clk) cvsd_tick_en <= 1'b1;
            end else begin
                cvsd_cnt <= cvsd_cnt + 10'd1;
            end
        end
    end


    logic [15:0] s_addr;
    logic [7:0]  s_dout;
    logic [7:0]  s_din;
    logic        s_m1_n;
    logic        s_mreq_n;
    logic        s_iorq_n;
    logic        s_rd_n;
    logic        s_wr_n;
    logic        s_int_n;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_int_n <= 1'b1;
        end else begin
            if (!s_m1_n && !s_iorq_n) begin
                s_int_n <= 1'b1;
            end else if (cvsd_tick_en) begin
                s_int_n <= 1'b0;
            end
        end
    end

    T80se sub_cpu (
        .RESET_n (rst_n),
        .CLK_n   (clk),
        .CLKEN   (cpu_en),
        .WAIT_n  (1'b1),
        .INT_n   (s_int_n),
        .NMI_n   (1'b1),
        .BUSRQ_n (1'b1),
        .M1_n    (s_m1_n),
        .MREQ_n  (s_mreq_n),
        .IORQ_n  (s_iorq_n),
        .RD_n    (s_rd_n),
        .WR_n    (s_wr_n),
        .RFSH_n  (),
        .HALT_n  (),
        .BUSAK_n (),
        .A       (s_addr),
        .DI      (s_din),
        .DO      (s_dout)
    );

    logic [7:0]  s_rom_q;
    logic [7:0]  s_ram_q;
    logic [24:0] sub_dl_addr;
    assign sub_dl_addr = ioctl_addr - 25'h03000;

    dpram #(13, 8) sub_rom_inst (
        .clk_a    (ioctl_clk),
        .enable_a (1'b1),
        .we_a     (ioctl_wr && (ioctl_addr >= 25'h03000) && (ioctl_addr < 25'h05000)),
        .addr_a   (sub_dl_addr[12:0]),
        .din_a    (ioctl_dout),
        .dout_a   (),
        .clk_b    (clk),
        .enable_b (1'b1),
        .we_b     (1'b0),
        .addr_b   (s_addr[12:0]),
        .din_b    (8'h00),
        .dout_b   (s_rom_q)
    );

    dpram #(10, 8) sub_ram_inst (
        .clk_a    (clk),
        .enable_a (1'b1),
        .we_a     (!s_mreq_n && !s_wr_n && (s_addr[15:10] == 6'b001000)),
        .addr_a   (s_addr[9:0]),
        .din_a    (s_dout),
        .dout_a   (s_ram_q),
        .clk_b    (clk),
        .enable_b (1'b0),
        .we_b     (1'b0),
        .addr_b   (10'd0),
        .din_b    (8'h00),
        .dout_b   ()
    );

    logic [7:0] soundlatch_reg;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            soundlatch_reg <= 8'h00;
        end else if (sound_latch_wr) begin
            soundlatch_reg <= sound_latch_in;
        end else if (soundlatch_clear) begin
            soundlatch_reg <= 8'h00;
        end
    end

    logic [7:0] dac_reg;
    logic [7:0] speech_shift;
    logic [3:0] speech_bits_left;
    logic       cvsd_fzq, soundlatch_clear;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dac_reg          <= 8'h00;
            speech_shift     <= 8'h00;
            speech_bits_left <= 4'd0;
            cvsd_fzq         <= 1'b1;
            soundlatch_clear <= 1'b0;
        end else begin
            soundlatch_clear <= 1'b0;

            if (cvsd_tick_en && (speech_bits_left != 4'd0)) begin
                speech_shift     <= {speech_shift[6:0], 1'b0};
                speech_bits_left <= speech_bits_left - 4'd1;
            end

            if (!s_mreq_n && !s_wr_n && cpu_en) begin
                unique case (s_addr)
                    16'h3000: dac_reg          <= s_dout;
                    16'h3001: soundlatch_clear <= 1'b1;
                    16'h3002: begin
                        speech_shift     <= s_dout;
                        speech_bits_left <= 4'd8;
                    end
                    16'h3003: cvsd_fzq         <= ~s_dout[1];
                    default: ;
                endcase
            end
        end
    end

    always_comb begin
        s_din = 8'hFF;
        if (!s_m1_n && !s_iorq_n) begin
            s_din = 8'hFF;
        end else if (!s_mreq_n && !s_rd_n) begin
            if (s_addr <= 16'h1FFF)              s_din = s_rom_q;
            else if (s_addr[15:10] == 6'b001000) s_din = s_ram_q;
            else if (s_addr == 16'h3000)         s_din = soundlatch_reg;
        end
    end

    logic signed [11:0] cvsd_sample;
    logic signed [11:0] cvsd_lp;
    logic [2:0]         cvsd_sreg;
    logic [9:0]         cvsd_step;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cvsd_sample <= 12'sd0;
            cvsd_lp     <= 12'sd0;
            cvsd_sreg   <= 3'b000;
            cvsd_step   <= 10'd16;
        end else if (cvsd_fzq) begin
            cvsd_sample <= 12'sd0;
            cvsd_lp     <= 12'sd0;
            cvsd_sreg   <= 3'b000;
            cvsd_step   <= 10'd16;
        end else if (cvsd_tick_en) begin
            if (speech_bits_left != 4'd0) begin
                logic bit_in;
                logic [2:0] next_sreg;
                bit_in    = speech_shift[7];
                next_sreg = {cvsd_sreg[1:0], bit_in};
                cvsd_sreg <= next_sreg;

                if (next_sreg == 3'b111 || next_sreg == 3'b000) begin
                    if (cvsd_step < 10'd256) cvsd_step <= cvsd_step + 10'd16;
                end else begin
                    if (cvsd_step > 10'd16)  cvsd_step <= cvsd_step - (cvsd_step >> 3);
                end

                if (bit_in) cvsd_sample <= cvsd_sample + $signed({2'b00, cvsd_step}) - (cvsd_sample >>> 3);
                else        cvsd_sample <= cvsd_sample - $signed({2'b00, cvsd_step}) - (cvsd_sample >>> 3);
            end else begin
                cvsd_sample <= cvsd_sample - (cvsd_sample >>> 2);
            end
            cvsd_lp <= cvsd_lp + ((cvsd_sample - cvsd_lp) >>> 1);
        end
    end

    logic signed [15:0] dac_signed;
    logic signed [15:0] cvsd_signed;
    assign dac_signed  = {~dac_reg[7], dac_reg[6:0], 8'h00};
    assign cvsd_signed = {{2{cvsd_lp[11]}}, cvsd_lp, 2'b00};
    assign audio_out   = (dac_signed >>> 1) + (cvsd_signed >>> 1);

endmodule

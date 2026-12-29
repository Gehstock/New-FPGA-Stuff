module tms5220 (
    input  logic        clk,
    input  logic        ce,
    input  logic        rst_n,
    input  logic        rs_n,
    input  logic        ws_n,
    input  logic [7:0]  din,
    output logic [7:0]  dout,
    output logic        rdy_n,
    output logic        int_n,
    output logic [11:0] audio_o
);

`include "tms5220_tables.vh"

    localparam [7:0] NOCOMMAND = 8'hFF;

    logic [6:0] ce_div;
    logic       ce_sample;
    logic       ws_n_d;
    logic       rs_n_d;
    logic       wr_strobe;
    logic       rd_strobe;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            ce_div    <= 7'd0;
            ce_sample <= 1'b0;
            ws_n_d    <= 1'b1;
            rs_n_d    <= 1'b1;
        end else begin
            ws_n_d    <= ws_n;
            rs_n_d    <= rs_n;
            ce_sample <= 1'b0;
            if (ce) begin
                if (ce_div == 7'd79) begin
                    ce_div    <= 7'd0;
                    ce_sample <= 1'b1;
                end else begin
                    ce_div <= ce_div + 7'd1;
                end
            end
        end
    end

    assign wr_strobe = ws_n_d && !ws_n;
    assign rd_strobe = rs_n_d && !rs_n;

    reg  [7:0] fifo [0:15];
    reg  [3:0] fifo_head, fifo_tail;
    reg  [7:0] fifo_count;
    reg  [2:0] fifo_bits_taken;
    reg        SPEN, DDIS, TALK, TALKD, prev_talk, buffer_low, buffer_empty, irq_pin;
    reg  [7:0] command_register;
    reg        RDB_flag;
    reg  [7:0] read_byte_register;
    reg        OLDE, OLDP;
    reg  [3:0] new_e_idx;
    reg  [5:0] new_p_idx;
    reg  [4:0] new_k_idx [0:9];
    reg signed [15:0] cur_e, cur_p;
    reg signed [15:0] cur_k [0:9];
    reg [15:0] prev_e;
    reg  [1:0] subcycle;
    reg  [3:0] PC;
    reg  [2:0] IP;
    reg        inhibit, uv_zpar, zpar, pitch_zero;
    reg  [8:0] pitch_count;
    reg [15:0] RNG;
    reg signed [15:0] exc;
    reg signed [23:0] u [0:10];
    reg signed [23:0] x [0:9];
    reg        io_ready, data_latched;

    assign int_n = ~irq_pin;
    assign rdy_n = ~(((fifo_count < 8'd16) | ~DDIS) & io_ready);

    task automatic update_fifo;
        begin
            if (fifo_count <= 8'd8) begin
                if (!buffer_low) begin buffer_low = 1'b1; irq_pin = 1'b1; end
            end else
                buffer_low = 1'b0;
            if (fifo_count == 8'd0) begin
                if (!buffer_empty) begin buffer_empty = 1'b1; irq_pin = 1'b1; end
                if (DDIS) begin TALK = 1'b0; SPEN = 1'b0; end
            end else
                buffer_empty = 1'b0;
            if (prev_talk && !(SPEN | TALKD)) begin
                irq_pin = 1'b1;
                DDIS = 1'b0;
                prev_talk = 1'b0;
            end
            prev_talk = SPEN | TALKD;
        end
    endtask

    reg rb_bit;
    task automatic read_bit;
        begin
            if (DDIS) begin
                rb_bit = fifo[fifo_head][fifo_bits_taken];
                if (fifo_bits_taken == 3'd7) begin
                    fifo_count = fifo_count - 8'd1;
                    fifo[fifo_head] = 8'd0;
                    fifo_head = fifo_head + 4'd1;
                    fifo_bits_taken = 3'd0;
                    update_fifo;
                end else
                    fifo_bits_taken = fifo_bits_taken + 3'd1;
            end else
                rb_bit = 1'b1;
        end
    endtask

    task automatic init_new_frame;
        integer i;
        begin
            new_e_idx = 4'd0;
            new_p_idx = 6'd0;
            for (i = 0; i < 4; i = i + 1)  new_k_idx[i] = 5'h00;
            for (i = 4; i < 7; i = i + 1)  new_k_idx[i] = 5'h0F;
            for (i = 7; i < 10; i = i + 1) new_k_idx[i] = 5'h07;
        end
    endtask

    task automatic chip_reset;
        integer i;
        begin
            for (i = 0; i < 16; i = i + 1) fifo[i] = 8'd0;
            fifo_head = 4'd0; fifo_tail = 4'd0; fifo_count = 8'd0; fifo_bits_taken = 3'd0;
            SPEN = 1'b0; DDIS = 1'b0; TALK = 1'b0; TALKD = 1'b0; prev_talk = 1'b0; irq_pin = 1'b0;
            buffer_empty = 1'b1; buffer_low = 1'b1;
            command_register = NOCOMMAND; data_latched = 1'b0; RDB_flag = 1'b0;
            new_e_idx = 4'd0; cur_e = 16'sd0; prev_e = 16'd0; new_p_idx = 6'd0; cur_p = 16'sd0;
            zpar = 1'b0; uv_zpar = 1'b0;
            for (i = 0; i < 10; i = i + 1) begin new_k_idx[i] = 5'd0; cur_k[i] = 16'sd0; end
            inhibit = 1'b1; subcycle = 2'd0; pitch_count = 9'd0; PC = 4'd0;
            OLDE = 1'b1; OLDP = 1'b1; IP = 3'd0; RNG = 16'h1FFF;
            for (i = 0; i < 11; i = i + 1) u[i] = 24'sd0;
            for (i = 0; i < 10; i = i + 1) x[i] = 24'sd0;
        end
    endtask

    task automatic data_write(input [7:0] d);
        reg old_bl;
        begin
            old_bl = buffer_low;
            if (DDIS) begin
                if (fifo_count < 8'd16) begin
                    fifo[fifo_tail] = d;
                    fifo_tail = fifo_tail + 4'd1;
                    fifo_count = fifo_count + 8'd1;
                    update_fifo;
                    if (!SPEN && old_bl && !buffer_low) begin
                        zpar = 1'b1; uv_zpar = 1'b1; OLDE = 1'b1; OLDP = 1'b1;
                        SPEN = 1'b1;
                        TALK = 1'b1;
                        init_new_frame;
                    end
                end
                data_latched = 1'b0;
            end else begin
                command_register = d;
                case (d[6:4])
                    3'h1: begin
                        if (!(SPEN | TALKD)) begin
                            read_byte_register = 8'hFF;
                            RDB_flag = 1'b1;
                            command_register = NOCOMMAND;
                        end
                    end
                    3'h0, 3'h2: command_register = NOCOMMAND;
                    3'h3: if (!(SPEN | TALKD)) begin RDB_flag = 1'b0; command_register = NOCOMMAND; end
                    3'h4: if (!(SPEN | TALKD)) command_register = NOCOMMAND;
                    3'h5: begin
                        SPEN = 1'b1; TALK = 1'b1; DDIS = 1'b0;
                        zpar = 1'b1; uv_zpar = 1'b1; OLDE = 1'b1; OLDP = 1'b1;
                        init_new_frame;
                        command_register = NOCOMMAND;
                    end
                    3'h6: begin
                        begin : clr integer i; for (i = 0; i < 16; i = i + 1) fifo[i] = 8'd0; end
                        fifo_head = 4'd0; fifo_tail = 4'd0; fifo_count = 8'd0; fifo_bits_taken = 3'd0;
                        DDIS = 1'b1;
                        zpar = 1'b1; uv_zpar = 1'b1; OLDE = 1'b1; OLDP = 1'b1;
                        init_new_frame;
                        RDB_flag = 1'b0;
                        command_register = NOCOMMAND;
                    end
                    3'h7: begin chip_reset; command_register = NOCOMMAND; end
                endcase
                update_fifo;
            end
            if (!data_latched) io_ready = 1'b1;
        end
    endtask

    localparam [3:0] S_IDLE = 4'd0, S_PARSE = 4'd1, S_EXC = 4'd2, S_MUL = 4'd3, S_OUT = 4'd4;
    reg  [3:0] state;
    reg  [3:0] pf;
    reg  [2:0] pbit;
    reg  [5:0] pval;
    reg        rep_flag;
    reg  [4:0] mstep;
    reg        wr_pend, rd_pend, smp_pend;
    reg  [7:0] wr_data;

    function automatic [2:0] field_bits(input [3:0] f);
        case (f)
            4'd0: field_bits = 3'd4;
            4'd1: field_bits = 3'd1;
            4'd2: field_bits = 3'd6;
            4'd3, 4'd4: field_bits = 3'd5;
            4'd5, 4'd6, 4'd7, 4'd8, 4'd9: field_bits = 3'd4;
            default: field_bits = 3'd3;
        endcase
    endfunction

    reg  signed [9:0]  mm_a;
    reg  signed [14:0] mm_b;
    wire signed [24:0] mm_p = mm_a * mm_b;
    wire signed [23:0] mm_r = {{8{mm_p[24]}}, mm_p[24:9]};

    function automatic [15:0] rng_step20(input [15:0] r);
        integer i;
        reg [15:0] t;
        begin
            t = r;
            for (i = 0; i < 20; i = i + 1)
                t = {t[14:0], t[12] ^ t[3] ^ t[2] ^ t[0]};
            rng_step20 = t;
        end
    endfunction

    function automatic signed [15:0] interp(input signed [15:0] cur, input signed [15:0] tgt, input inh, input [2:0] sh, input zero);
        reg signed [16:0] d;
        begin
            d = inh ? 17'sd0 : ({tgt[15], tgt} - {cur[15], cur});
            interp = zero ? 16'sd0 : 16'(signed'(cur + (d >>> sh)));
        end
    endfunction

    reg signed [9:0]  ktgt;
    reg signed [15:0] ktgt16;
    reg signed [7:0]  chv;
    reg signed [15:0] wrapped;
    reg signed [15:0] clipped;
    reg signed [15:0] audio_s16;

    assign audio_o = audio_s16[15:4];

    always @(posedge clk) begin
        if (!rst_n) begin
            chip_reset;
            io_ready = 1'b1;
            read_byte_register = 8'd0;
            state <= S_IDLE; wr_pend <= 1'b0; rd_pend <= 1'b0; smp_pend <= 1'b0;
            audio_s16 <= 16'sd0; dout <= 8'h60;
        end else begin
            if (wr_strobe) begin wr_pend <= 1'b1; wr_data <= din; end
            if (rd_strobe) rd_pend <= 1'b1;
            if (ce_sample) smp_pend <= 1'b1;

            case (state)
            S_IDLE: begin
                if (rd_pend) begin
                    rd_pend <= 1'b0;
                    if (RDB_flag) RDB_flag = 1'b0; else irq_pin = 1'b0;
                end else if (wr_pend) begin
                    wr_pend <= 1'b0;
                    data_write(wr_data);
                end else if (smp_pend) begin
                    smp_pend <= 1'b0;
                    if (TALKD) begin
                        if (IP == 3'd0 && PC == 4'd12 && subcycle == 2'd1) begin
                            IP = 3'd0;
                            uv_zpar = 1'b0; zpar = 1'b0;
                            update_fifo;
                            if (DDIS && buffer_empty) state <= S_EXC + 4'd8;
                            else begin pf <= 4'd0; pbit <= 3'd4; pval <= 6'd0; state <= S_PARSE; end
                        end else begin
                            if (subcycle == 2'd2) begin
                                case (PC)
                                    4'd0: begin
                                        if (IP == 3'd0) pitch_zero = 1'b0;
                                        cur_e = interp(cur_e, {6'd0, t5220_energy(new_e_idx)}, inhibit && IP != 3'd0, t5220_interp(IP), zpar);
                                    end
                                    4'd1: cur_p = interp(cur_p, {6'd0, t5220_pitch(new_p_idx)}, inhibit && IP != 3'd0, t5220_interp(IP), zpar);
                                    4'd2, 4'd3, 4'd4, 4'd5, 4'd6, 4'd7, 4'd8, 4'd9, 4'd10, 4'd11: begin
                                        ktgt = t5220_k(PC - 4'd2, new_k_idx[PC-2]);
                                        ktgt16 = ktgt;
                                        cur_k[PC-2] = interp(cur_k[PC-2], ktgt16, inhibit && IP != 3'd0, t5220_interp(IP), (PC < 4'd6) ? zpar : uv_zpar);
                                    end
                                    default: ;
                                endcase
                            end
                            state <= S_EXC;
                        end
                    end else begin
                        subcycle = subcycle + 2'd1;
                        if (subcycle == 2'd2 && PC == 4'd12) begin
                            if (IP == 3'd7) begin
                                TALKD = TALK;
                                update_fifo;
                                if (!TALK && SPEN) TALK = 1'b1;
                            end
                            subcycle = 2'd1; PC = 4'd0; IP = IP + 3'd1;
                        end else if (subcycle == 2'd3) begin
                            subcycle = 2'd1; PC = PC + 4'd1;
                        end
                        audio_s16 <= 16'sd0;
                    end
                end
            end

            S_PARSE: begin
                read_bit;
                begin : pstep
                    reg [5:0] v;
                    v = {pval[4:0], rb_bit};
                    if (pbit != 3'd1) begin
                        pval <= v; pbit <= pbit - 3'd1;
                    end else begin
                        case (pf)
                            4'd0: begin
                                new_e_idx = v[3:0];
                                update_fifo;
                                if (DDIS && buffer_empty) state <= S_EXC + 4'd8;
                                else if (v[3:0] == 4'd0 || v[3:0] == 4'd15) state <= S_EXC + 4'd8;
                                else begin pf <= 4'd1; pbit <= 3'd1; pval <= 6'd0; end
                            end
                            4'd1: begin rep_flag <= v[0]; pf <= 4'd2; pbit <= 3'd6; pval <= 6'd0; end
                            4'd2: begin
                                new_p_idx = v;
                                uv_zpar = (v == 6'd0);
                                update_fifo;
                                if (DDIS && buffer_empty) state <= S_EXC + 4'd8;
                                else if (rep_flag) state <= S_EXC + 4'd8;
                                else begin pf <= 4'd3; pbit <= 3'd5; pval <= 6'd0; end
                            end
                            default: begin
                                new_k_idx[pf-4'd3] = v[4:0];
                                update_fifo;
                                if (DDIS && buffer_empty) state <= S_EXC + 4'd8;
                                else if (pf == 4'd6 && new_p_idx == 6'd0) state <= S_EXC + 4'd8;
                                else if (pf == 4'd12) state <= S_EXC + 4'd8;
                                else begin pf <= pf + 4'd1; pbit <= field_bits(pf + 4'd1); pval <= 6'd0; end
                            end
                        endcase
                    end
                end
            end

            S_EXC + 4'd8: begin
                if (new_e_idx == 4'd15) begin TALK = 1'b0; SPEN = 1'b0; update_fifo; end
                inhibit = (!OLDP && (new_p_idx == 6'd0)) || (OLDP && (new_p_idx != 6'd0))
                       || (OLDE && (new_e_idx != 4'd0)) || (OLDP && (new_e_idx == 4'd0));
                state <= S_EXC;
            end

            S_EXC: begin
                if (OLDP) exc = RNG[0] ? -16'sd64 : 16'sd64;
                else begin
                    chv = t5220_chirp((pitch_count >= 9'd51) ? 6'd51 : pitch_count[5:0]);
                    exc = chv;
                end
                RNG = rng_step20(RNG);
                mm_a <= prev_e[9:0];
                mm_b <= {exc[8:0], 6'd0};
                mstep <= 5'd0;
                state <= S_MUL;
            end

            S_MUL: begin
                if (mstep == 5'd0)
                    u[10] = mm_r;
                else if (mstep <= 5'd10)
                    u[10-mstep] = u[11-mstep] - mm_r;
                else
                    x[20-mstep] = x[19-mstep] + mm_r;
                if (mstep < 5'd10) begin
                    mm_a <= cur_k[9-mstep][9:0];
                    mm_b <= x[9-mstep][14:0];
                end else if (mstep < 5'd19) begin
                    mm_a <= cur_k[18-mstep][9:0];
                    mm_b <= u[18-mstep][14:0];
                end
                if (mstep == 5'd19) begin
                    x[0] = u[0];
                    prev_e = cur_e;
                    state <= S_OUT;
                end
                mstep <= mstep + 5'd1;
            end

            S_OUT: begin
                wrapped = {{2{u[0][13]}}, u[0][13:0]};
                if (wrapped > 16'sd2047)       clipped = 16'sd2047;
                else if (wrapped < -16'sd2048) clipped = -16'sd2048;
                else                           clipped = wrapped;
                clipped = clipped & ~16'sh000F;
                audio_s16 <= (clipped <<< 4) | ((clipped & 16'sh07F0) >>> 3) | ((clipped & 16'sh0400) >>> 10);
                subcycle = subcycle + 2'd1;
                if (subcycle == 2'd2 && PC == 4'd12) begin
                    if (IP == 3'd7 && inhibit) pitch_zero = 1'b1;
                    if (IP == 3'd7) begin
                        OLDE = (new_e_idx == 4'd0);
                        OLDP = (new_p_idx == 6'd0);
                        TALKD = TALK;
                        update_fifo;
                        if (!TALK && SPEN) TALK = 1'b1;
                    end
                    subcycle = 2'd1; PC = 4'd0; IP = IP + 3'd1;
                end else if (subcycle == 2'd3) begin
                    subcycle = 2'd1; PC = PC + 4'd1;
                end
                pitch_count = pitch_count + 9'd1;
                if (($signed({7'd0, pitch_count}) >= cur_p) || pitch_zero) pitch_count = 9'd0;
                state <= S_IDLE;
            end

            default: state <= S_IDLE;
            endcase

            dout <= RDB_flag ? read_byte_register : {SPEN | TALKD, buffer_low, buffer_empty, 5'd0};
        end
    end

endmodule


module mc68705 (
    input  logic        clk,
    input  logic        cen,
    input  logic        rst_n,
    input  logic        irq_n,
    input  logic        timer_in,
    input  logic [7:0]  pa_in,
    output logic [7:0]  pa_out,
    output logic [7:0]  pa_ddr,
    input  logic [7:0]  pb_in,
    output logic [7:0]  pb_out,
    output logic [7:0]  pb_ddr,
    input  logic [3:0]  pc_in,
    output logic [3:0]  pc_out,
    output logic [3:0]  pc_ddr,
    output logic [10:0] rom_addr,
    input  logic [7:0]  rom_data
);

    logic [10:0] pc;
    logic [7:0]  a;
    logic [7:0]  x;
    logic [4:0]  sp;
    logic [4:0]  cc;

    logic [7:0]  ram [0:111];

    logic [7:0]  pa_latch, pb_latch;
    logic [3:0]  pc_latch;
    logic [7:0]  tdr, tcr;
    logic [7:0]  mor;
    logic [6:0]  prescaler;
    logic        timer_in_d;
    logic        timer_irq_pending;
    logic        ext_irq_pending;
    logic        irq_n_d;

    assign pa_out = pa_latch | ~pa_ddr;
    assign pb_out = pb_latch;
    assign pc_out = pc_latch;

    typedef enum logic [4:0] {
        ST_READ_MOR, ST_READ_MOR_WAIT,
        ST_RESET0, ST_RESET1, ST_RESET2,
        ST_FETCH_WAIT,
        ST_FETCH,
        ST_OP1, ST_OP2,
        ST_READ_MEM, ST_READ_MEM2,
        ST_EXEC,
        ST_WRITE_MEM,
        ST_INT0, ST_INT1, ST_INT2, ST_INT3, ST_INT4, ST_INT5
    } state_t;

    state_t      state;
    logic [7:0]  opcode;
    logic [7:0]  op1, op2;
    logic [10:0] ea;
    logic [7:0]  mem_rd_val;
    logic [2:0]  sub_step;

    logic [10:0] bus_addr;
    logic [7:0]  bus_rdata;
    logic [7:0]  bus_wdata;
    logic        bus_we;

    logic [12:0] alu_res;
    logic [7:0]  rmw_in;
    logic [7:0]  mod_val;
    logic        bit_val;

    assign rom_addr = bus_addr;

    logic [2:0] eff_ps;
    logic [1:0] eff_src;
    assign eff_ps  = mor[6] ? mor[2:0] : tcr[2:0];
    assign eff_src = mor[6] ? mor[5:4] : tcr[5:4];

    always_comb begin
        bus_rdata = 8'hFF;
        if (bus_addr < 11'h010) begin
            case (bus_addr[3:0])
                4'h0: bus_rdata = (pa_latch & pa_ddr) | (pa_in & ~pa_ddr);
                4'h1: bus_rdata = (pb_latch & pb_ddr) | (pb_in & ~pb_ddr);
                4'h2: bus_rdata = {4'hF, (pc_latch & pc_ddr) | (pc_in & ~pc_ddr)};
                4'h8: bus_rdata = tdr;
                4'h9: begin
                    if (mor[6])
                        bus_rdata = {timer_irq_pending, tcr[6], 6'b111111};
                    else
                        bus_rdata = {timer_irq_pending, tcr[6:4], 1'b0, tcr[2:0]};
                end
                default: bus_rdata = 8'hFF;
            endcase
        end else if (bus_addr < 11'h080) begin
            bus_rdata = ram[bus_addr[6:0] - 7'h10];
        end else begin
            bus_rdata = rom_data;
        end
    end

    logic timer_tick;
    assign timer_tick = (eff_src == 2'b00) ? 1'b1 :
                        (eff_src == 2'b01) ? timer_in :
                        (eff_src == 2'b11) ? (timer_in_d && !timer_in) : 1'b0;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pa_latch          <= 8'hFF;
            pb_latch          <= 8'hFF;
            pc_latch          <= 4'hF;
            pa_ddr            <= 8'h00;
            pb_ddr            <= 8'h00;
            pc_ddr            <= 4'h0;
            tdr               <= 8'hFF;
            tcr               <= 8'h7F;
            prescaler         <= 7'd0;
            timer_in_d        <= 1'b1;
            timer_irq_pending <= 1'b0;
        end else if (cen) begin
            timer_in_d <= timer_in;

            if (state != ST_READ_MOR && state != ST_READ_MOR_WAIT && state != ST_RESET0) begin
                if (timer_tick) begin
                    if (prescaler >= ((7'd1 << eff_ps) - 7'd1)) begin
                        prescaler <= 7'd0;
                        tdr       <= tdr - 8'd1;
                        if (tdr == 8'h01) begin
                            timer_irq_pending <= 1'b1;
                        end
                    end else begin
                        prescaler <= prescaler + 7'd1;
                    end
                end
            end

            if (bus_we) begin
                if (bus_addr < 11'h010) begin
                    case (bus_addr[3:0])
                        4'h0: pa_latch <= bus_wdata;
                        4'h1: pb_latch <= bus_wdata;
                        4'h2: pc_latch <= bus_wdata[3:0];
                        4'h4: pa_ddr   <= bus_wdata;
                        4'h5: pb_ddr   <= bus_wdata;
                        4'h6: pc_ddr   <= bus_wdata[3:0];
                        4'h8: tdr      <= bus_wdata;
                        4'h9: begin
                            tcr <= bus_wdata;
                            if (!mor[6] && bus_wdata[3]) prescaler <= 7'd0;
                            if (!bus_wdata[7]) timer_irq_pending <= 1'b0;
                        end
                        default: ;
                    endcase
                end else if (bus_addr < 11'h080) begin
                    ram[bus_addr[6:0] - 7'h10] <= bus_wdata;
                end
            end
        end
    end

    function automatic [12:0] alu_op(
        input [3:0] op,
        input [7:0] lhs,
        input [7:0] rhs,
        input [4:0] flags
    );
        logic [8:0] res9;
        logic       h, n, z, c;
        h = flags[4];
        n = flags[2];
        z = flags[1];
        c = flags[0];
        res9 = 9'd0;

        case (op)
            4'h0: begin res9 = {1'b0, lhs} - {1'b0, rhs}; c = res9[8]; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h1: begin res9 = {1'b0, lhs} - {1'b0, rhs} - {8'd0, flags[0]}; c = res9[8]; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h2: begin res9 = {1'b0, lhs} + {1'b0, rhs}; h = ((lhs[3:0] + rhs[3:0]) > 5'h0F); c = res9[8]; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h3: begin res9 = {1'b0, lhs} + {1'b0, rhs} + {8'd0, flags[0]}; h = ((lhs[3:0] + rhs[3:0] + {3'd0, flags[0]}) > 5'h0F); c = res9[8]; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h4: begin res9[7:0] = lhs & rhs; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h5: begin res9[7:0] = lhs | rhs; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h6: begin res9[7:0] = lhs ^ rhs; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h7: begin res9[7:0] = rhs; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h8: begin res9 = 9'd0 - {1'b0, rhs}; c = (rhs != 8'h00); n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'h9: begin res9[7:0] = ~rhs; c = 1'b1; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'hA: begin c = rhs[0]; res9[7:0] = {1'b0, rhs[7:1]}; n = 1'b0; z = (res9[7:0] == 8'h00); end
            4'hB: begin c = rhs[0]; res9[7:0] = {flags[0], rhs[7:1]}; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'hC: begin c = rhs[0]; res9[7:0] = {rhs[7], rhs[7:1]}; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'hD: begin c = rhs[7]; res9[7:0] = {rhs[6:0], 1'b0}; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'hE: begin c = rhs[7]; res9[7:0] = {rhs[6:0], flags[0]}; n = res9[7]; z = (res9[7:0] == 8'h00); end
            4'hF: begin res9[7:0] = lhs[0] ? (rhs + 8'd1) : (rhs - 8'd1); n = res9[7]; z = (res9[7:0] == 8'h00); end
        endcase
        alu_op = {h, flags[3], n, z, c, res9[7:0]};
    endfunction

    logic branch_taken;
    always_comb begin
        case (opcode[3:0])
            4'h0: branch_taken = 1'b1;
            4'h1: branch_taken = 1'b0;
            4'h2: branch_taken = !(cc[0] || cc[1]);
            4'h3: branch_taken = (cc[0] || cc[1]);
            4'h4: branch_taken = !cc[0];
            4'h5: branch_taken = cc[0];
            4'h6: branch_taken = !cc[1];
            4'h7: branch_taken = cc[1];
            4'h8: branch_taken = !cc[4];
            4'h9: branch_taken = cc[4];
            4'hA: branch_taken = !cc[2];
            4'hB: branch_taken = cc[2];
            4'hC: branch_taken = !cc[3];
            4'hD: branch_taken = cc[3];
            4'hE: branch_taken = !irq_n;
            4'hF: branch_taken = irq_n;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= ST_READ_MOR;
            pc              <= 11'h7FE;
            a               <= 8'h00;
            x               <= 8'h00;
            sp              <= 5'h1F;
            cc              <= 5'b01000;
            mor             <= 8'h00;
            bus_addr        <= 11'h784;
            bus_we          <= 1'b0;
            bus_wdata       <= 8'h00;
            ext_irq_pending <= 1'b0;
            irq_n_d         <= 1'b1;
            sub_step        <= 3'd0;
        end else begin
            irq_n_d <= irq_n;
            if (irq_n_d && !irq_n) ext_irq_pending <= 1'b1;

            if (cen) begin
                bus_we <= 1'b0;

                case (state)
                    ST_READ_MOR: begin
                        bus_addr <= 11'h784;
                        state    <= ST_READ_MOR_WAIT;
                    end
                    ST_READ_MOR_WAIT: begin
                        mor      <= bus_rdata;
                        bus_addr <= 11'h7FE;
                        state    <= ST_RESET0;
                    end

                    ST_RESET0: begin
                        bus_addr <= 11'h7FE;
                        state    <= ST_RESET1;
                    end
                    ST_RESET1: begin
                        pc[10:8] <= bus_rdata[2:0];
                        bus_addr <= bus_addr + 11'd1;
                        state    <= ST_RESET2;
                    end
                    ST_RESET2: begin
                        pc[7:0]  <= bus_rdata;
                        bus_addr <= {pc[10:8], bus_rdata};
                        state    <= ST_FETCH_WAIT;
                    end

                    ST_FETCH_WAIT: begin
                        state <= ST_FETCH;
                    end

                    ST_FETCH: begin
                        if (!cc[3] && (ext_irq_pending || (timer_irq_pending && !tcr[6]))) begin
                            sub_step <= 3'd0;
                            state    <= ST_INT0;
                        end else begin
                            opcode   <= bus_rdata;
                            pc       <= pc + 11'd1;
                            bus_addr <= pc + 11'd1;
                            state    <= ST_OP1;
                        end
                    end

                    ST_OP1: begin
                        op1 <= bus_rdata;

                        if (opcode[7:4] == 4'h0) begin
                            ea       <= {3'd0, bus_rdata};
                            pc       <= pc + 11'd1;
                            bus_addr <= pc + 11'd1;
                            state    <= ST_OP2;
                        end else if (opcode[7:4] == 4'h1) begin
                            ea       <= {3'd0, bus_rdata};
                            pc       <= pc + 11'd1;
                            bus_addr <= {3'd0, bus_rdata};
                            state    <= ST_READ_MEM;
                        end else if (opcode[7:4] == 4'h2) begin
                            if (branch_taken) begin
                                pc       <= pc + 11'd1 + {{3{bus_rdata[7]}}, bus_rdata};
                                bus_addr <= pc + 11'd1 + {{3{bus_rdata[7]}}, bus_rdata};
                                state    <= ST_FETCH_WAIT;
                            end else begin
                                pc       <= pc + 11'd1;
                                bus_addr <= pc + 11'd1;
                                state    <= ST_FETCH_WAIT;
                            end
                        end else if (opcode[7:4] == 4'h3) begin
                            ea       <= {3'd0, bus_rdata};
                            pc       <= pc + 11'd1;
                            bus_addr <= {3'd0, bus_rdata};
                            state    <= ST_READ_MEM;
                        end else if (opcode[7:4] == 4'h4 || opcode[7:4] == 4'h5) begin
                            rmw_in = (opcode[7:4] == 4'h4) ? a : x;
                            case (opcode[3:0])
                                4'h0: alu_res = alu_op(4'h8, 8'd0, rmw_in, cc);
                                4'h3: alu_res = alu_op(4'h9, 8'd0, rmw_in, cc);
                                4'h4: alu_res = alu_op(4'hA, 8'd0, rmw_in, cc);
                                4'h6: alu_res = alu_op(4'hB, 8'd0, rmw_in, cc);
                                4'h7: alu_res = alu_op(4'hC, 8'd0, rmw_in, cc);
                                4'h8: alu_res = alu_op(4'hD, 8'd0, rmw_in, cc);
                                4'h9: alu_res = alu_op(4'hE, 8'd0, rmw_in, cc);
                                4'hA: alu_res = alu_op(4'hF, 8'd0, rmw_in, cc);
                                4'hC: alu_res = alu_op(4'hF, 8'd1, rmw_in, cc);
                                4'hD: alu_res = alu_op(4'h7, 8'd0, rmw_in, cc);
                                4'hF: alu_res = {cc[4:3], 1'b0, 1'b1, cc[0], 8'h00};
                                default: alu_res = {cc, rmw_in};
                            endcase
                            cc <= alu_res[12:8];
                            if (opcode[7:4] == 4'h4) a <= alu_res[7:0];
                            else                     x <= alu_res[7:0];
                            bus_addr <= pc;
                            state    <= ST_FETCH;
                        end else if (opcode[7:4] == 4'h6) begin
                            ea       <= {3'd0, bus_rdata + x};
                            pc       <= pc + 11'd1;
                            bus_addr <= {3'd0, bus_rdata + x};
                            state    <= ST_READ_MEM;
                        end else if (opcode[7:4] == 4'h7) begin
                            ea       <= {3'd0, x};
                            bus_addr <= {3'd0, x};
                            state    <= ST_READ_MEM;
                        end else if (opcode[7:4] == 4'h8) begin
                            case (opcode[3:0])
                                4'h0: begin
                                    sub_step <= 3'd0;
                                    sp       <= sp + 5'd1;
                                    bus_addr <= {6'b000011, sp + 5'd1};
                                    state    <= ST_READ_MEM2;
                                end
                                4'h1: begin
                                    sub_step <= 3'd5;
                                    sp       <= sp + 5'd1;
                                    bus_addr <= {6'b000011, sp + 5'd1};
                                    state    <= ST_READ_MEM2;
                                end
                                4'h3: begin
                                    sub_step <= 3'd1;
                                    state    <= ST_INT0;
                                end
                                default: begin
                                    bus_addr <= pc;
                                    state    <= ST_FETCH;
                                end
                            endcase
                        end else if (opcode[7:4] == 4'h9) begin
                            case (opcode[3:0])
                                4'h7: x     <= a;
                                4'h8: cc[0] <= 1'b0;
                                4'h9: cc[0] <= 1'b1;
                                4'hA: cc[3] <= 1'b0;
                                4'hB: cc[3] <= 1'b1;
                                4'hC: sp    <= 5'h1F;
                                4'hD: ;
                                4'hF: a     <= x;
                                default: ;
                            endcase
                            bus_addr <= pc;
                            state    <= ST_FETCH;
                        end else begin
                            case (opcode[7:4])
                                4'hA: begin
                                    pc <= pc + 11'd1;
                                    if (opcode == 8'hAD) begin
                                        ea       <= pc + 11'd1 + {{3{bus_rdata[7]}}, bus_rdata};
                                        sub_step <= 3'd6;
                                        state    <= ST_INT0;
                                    end else begin
                                        mem_rd_val <= bus_rdata;
                                        state      <= ST_EXEC;
                                    end
                                end
                                4'hB: begin
                                    ea       <= {3'd0, bus_rdata};
                                    pc       <= pc + 11'd1;
                                    bus_addr <= {3'd0, bus_rdata};
                                    state    <= ST_READ_MEM;
                                end
                                4'hC, 4'hD: begin
                                    pc       <= pc + 11'd1;
                                    bus_addr <= pc + 11'd1;
                                    state    <= ST_OP2;
                                end
                                4'hE: begin
                                    ea       <= {3'd0, bus_rdata + x};
                                    pc       <= pc + 11'd1;
                                    bus_addr <= {3'd0, bus_rdata + x};
                                    state    <= ST_READ_MEM;
                                end
                                4'hF: begin
                                    ea       <= {3'd0, x};
                                    bus_addr <= {3'd0, x};
                                    state    <= ST_READ_MEM;
                                end
                                default: state <= ST_FETCH;
                            endcase
                        end
                    end

                    ST_OP2: begin
                        op2 <= bus_rdata;
                        pc  <= pc + 11'd1;
                        if (opcode[7:4] == 4'h0) begin
                            bus_addr <= ea;
                            state    <= ST_READ_MEM;
                        end else if (opcode[7:4] == 4'hC) begin
                            ea       <= {op1[2:0], bus_rdata};
                            bus_addr <= {op1[2:0], bus_rdata};
                            state    <= ST_READ_MEM;
                        end else begin
                            ea       <= {op1[2:0], bus_rdata} + {3'd0, x};
                            bus_addr <= {op1[2:0], bus_rdata} + {3'd0, x};
                            state    <= ST_READ_MEM;
                        end
                    end

                    ST_READ_MEM: begin
                        mem_rd_val <= bus_rdata;
                        if (opcode[7:4] == 4'h0) begin
                            bit_val = bus_rdata[opcode[3:1]];
                            cc[0]  <= bit_val;
                            if (bit_val == !opcode[0]) begin
                                pc       <= pc + {{3{op2[7]}}, op2};
                                bus_addr <= pc + {{3{op2[7]}}, op2};
                            end else begin
                                bus_addr <= pc;
                            end
                            state <= ST_FETCH_WAIT;
                        end else if (opcode[7:4] == 4'h1) begin
                            mod_val = (ea == 11'h000) ? pa_latch :
                                      (ea == 11'h001) ? pb_latch :
                                      (ea == 11'h002) ? {4'hF, pc_latch} :
                                      (ea == 11'h009) ? {timer_irq_pending, tcr[6:0]} : bus_rdata;
                            mod_val[opcode[3:1]] = !opcode[0];
                            bus_addr  <= ea;
                            bus_wdata <= mod_val;
                            bus_we    <= 1'b1;
                            state     <= ST_WRITE_MEM;
                        end else if (opcode[7:4] == 4'h3 || opcode[7:4] == 4'h6 || opcode[7:4] == 4'h7) begin
                            case (opcode[3:0])
                                4'h0: alu_res = alu_op(4'h8, 8'd0, bus_rdata, cc);
                                4'h3: alu_res = alu_op(4'h9, 8'd0, bus_rdata, cc);
                                4'h4: alu_res = alu_op(4'hA, 8'd0, bus_rdata, cc);
                                4'h6: alu_res = alu_op(4'hB, 8'd0, bus_rdata, cc);
                                4'h7: alu_res = alu_op(4'hC, 8'd0, bus_rdata, cc);
                                4'h8: alu_res = alu_op(4'hD, 8'd0, bus_rdata, cc);
                                4'h9: alu_res = alu_op(4'hE, 8'd0, bus_rdata, cc);
                                4'hA: alu_res = alu_op(4'hF, 8'd0, bus_rdata, cc);
                                4'hC: alu_res = alu_op(4'hF, 8'd1, bus_rdata, cc);
                                4'hD: alu_res = alu_op(4'h7, 8'd0, bus_rdata, cc);
                                4'hF: alu_res = {cc[4:3], 1'b0, 1'b1, cc[0], 8'h00};
                                default: alu_res = {cc, bus_rdata};
                            endcase
                            cc <= alu_res[12:8];
                            if (opcode[3:0] == 4'hD) begin
                                bus_addr <= pc;
                                state    <= ST_FETCH_WAIT;
                            end else begin
                                bus_addr  <= ea;
                                bus_wdata <= alu_res[7:0];
                                bus_we    <= 1'b1;
                                state     <= ST_WRITE_MEM;
                            end
                        end else begin
                            state <= ST_EXEC;
                        end
                    end

                    ST_EXEC: begin
                        bus_addr <= pc;
                        state    <= ST_FETCH_WAIT;

                        case (opcode[3:0])
                            4'h0: begin alu_res = alu_op(4'h0, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'h1: begin alu_res = alu_op(4'h0, a, mem_rd_val, cc); cc <= alu_res[12:8]; end
                            4'h2: begin alu_res = alu_op(4'h1, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'h3: begin alu_res = alu_op(4'h0, x, mem_rd_val, cc); cc <= alu_res[12:8]; end
                            4'h4: begin alu_res = alu_op(4'h4, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'h5: begin alu_res = alu_op(4'h4, a, mem_rd_val, cc); cc <= alu_res[12:8]; end
                            4'h6: begin alu_res = alu_op(4'h7, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'h7: begin
                                alu_res   = alu_op(4'h7, a, a, cc);
                                cc        <= alu_res[12:8];
                                bus_addr  <= ea;
                                bus_wdata <= a;
                                bus_we    <= 1'b1;
                                state     <= ST_WRITE_MEM;
                            end
                            4'h8: begin alu_res = alu_op(4'h6, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'h9: begin alu_res = alu_op(4'h3, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'hA: begin alu_res = alu_op(4'h5, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'hB: begin alu_res = alu_op(4'h2, a, mem_rd_val, cc); cc <= alu_res[12:8]; a <= alu_res[7:0]; end
                            4'hC: begin
                                pc       <= ea;
                                bus_addr <= ea;
                                state    <= ST_FETCH_WAIT;
                            end
                            4'hD: begin
                                sub_step <= 3'd6;
                                state    <= ST_INT0;
                            end
                            4'hE: begin alu_res = alu_op(4'h7, x, mem_rd_val, cc); cc <= alu_res[12:8]; x <= alu_res[7:0]; end
                            4'hF: begin
                                alu_res   = alu_op(4'h7, x, x, cc);
                                cc        <= alu_res[12:8];
                                bus_addr  <= ea;
                                bus_wdata <= x;
                                bus_we    <= 1'b1;
                                state     <= ST_WRITE_MEM;
                            end
                        endcase
                    end

                    ST_WRITE_MEM: begin
                        bus_addr <= pc;
                        state    <= ST_FETCH_WAIT;
                    end

                    ST_INT0: begin
                        bus_addr  <= {6'b000011, sp};
                        bus_wdata <= pc[7:0];
                        bus_we    <= 1'b1;
                        sp        <= sp - 5'd1;
                        state     <= ST_INT1;
                    end
                    ST_INT1: begin
                        bus_addr  <= {6'b000011, sp};
                        bus_wdata <= {5'd0, pc[10:8]};
                        bus_we    <= 1'b1;
                        sp        <= sp - 5'd1;
                        if (sub_step == 3'd6) begin
                            pc    <= ea;
                            state <= ST_WRITE_MEM;
                        end else begin
                            state <= ST_INT2;
                        end
                    end
                    ST_INT2: begin
                        bus_addr  <= {6'b000011, sp};
                        bus_wdata <= x;
                        bus_we    <= 1'b1;
                        sp        <= sp - 5'd1;
                        state     <= ST_INT3;
                    end
                    ST_INT3: begin
                        bus_addr  <= {6'b000011, sp};
                        bus_wdata <= a;
                        bus_we    <= 1'b1;
                        sp        <= sp - 5'd1;
                        state     <= ST_INT4;
                    end
                    ST_INT4: begin
                        bus_addr  <= {6'b000011, sp};
                        bus_wdata <= {3'b111, cc};
                        bus_we    <= 1'b1;
                        sp        <= sp - 5'd1;
                        cc[3]     <= 1'b1;
                        state     <= ST_INT5;
                    end
                    ST_INT5: begin
                        if (sub_step == 3'd1) begin
                            bus_addr <= 11'h7FC;
                        end else if (ext_irq_pending) begin
                            ext_irq_pending <= 1'b0;
                            bus_addr <= 11'h7FA;
                        end else begin
                            bus_addr <= 11'h7F8;
                        end
                        state <= ST_RESET1;
                    end

                    ST_READ_MEM2: begin
                        case (sub_step)
                            3'd0: begin
                                cc       <= bus_rdata[4:0];
                                sp       <= sp + 5'd1;
                                bus_addr <= {6'b000011, sp + 5'd1};
                                sub_step <= 3'd1;
                            end
                            3'd1: begin
                                a        <= bus_rdata;
                                sp       <= sp + 5'd1;
                                bus_addr <= {6'b000011, sp + 5'd1};
                                sub_step <= 3'd2;
                            end
                            3'd2: begin
                                x        <= bus_rdata;
                                sp       <= sp + 5'd1;
                                bus_addr <= {6'b000011, sp + 5'd1};
                                sub_step <= 3'd5;
                            end
                            3'd5: begin
                                pc[10:8] <= bus_rdata[2:0];
                                sp       <= sp + 5'd1;
                                bus_addr <= {6'b000011, sp + 5'd1};
                                sub_step <= 3'd6;
                            end
                            3'd6: begin
                                pc[7:0]  <= bus_rdata;
                                bus_addr <= {pc[10:8], bus_rdata};
                                state    <= ST_FETCH_WAIT;
                            end
                            default: state <= ST_FETCH;
                        endcase
                    end

                    default: state <= ST_FETCH;
                endcase
            end
        end
    end

endmodule

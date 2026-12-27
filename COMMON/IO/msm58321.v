module msm58321 #(
    parameter int BUSY_CYCLES = 4096
)(
    input  logic       clk,
    input  logic       reset,
    input  logic       tick_1hz,
    input  logic       cs1,
    input  logic       cs2,
    input  logic       read_en,
    input  logic       write_en,
    input  logic       address_write,
    input  logic       stop,
    input  logic       test,
    input  logic [3:0] data_in,
    output logic [3:0] data_out,
    output logic       busy
);

    localparam [3:0] REG_S1    = 4'h0;
    localparam [3:0] REG_S10   = 4'h1;
    localparam [3:0] REG_MI1   = 4'h2;
    localparam [3:0] REG_MI10  = 4'h3;
    localparam [3:0] REG_H1    = 4'h4;
    localparam [3:0] REG_H10   = 4'h5;
    localparam [3:0] REG_W     = 4'h6;
    localparam [3:0] REG_D1    = 4'h7;
    localparam [3:0] REG_D10   = 4'h8;
    localparam [3:0] REG_MO1   = 4'h9;
    localparam [3:0] REG_MO10  = 4'hA;
    localparam [3:0] REG_Y1    = 4'hB;
    localparam [3:0] REG_Y10   = 4'hC;
    localparam [3:0] REG_RESET = 4'hD;
    localparam [3:0] REG_REF0  = 4'hE;
    localparam [3:0] REG_REF1  = 4'hF;

    logic [3:0]  m_reg [0:15];
    logic [3:0]  m_address;

    logic        tick_1hz_d;
    logic        write_en_d;
    logic        addr_wr_d;
    logic [15:0] busy_timer;
    logic [15:0] ref_cnt;

    wire interface_active = cs1 && cs2;
    wire tick_pulse       = tick_1hz && !tick_1hz_d;
    wire write_pulse      = write_en && !write_en_d;
    wire addr_wr_pulse    = address_write && !addr_wr_d;

    wire is_leap_year = (m_reg[REG_Y1][1:0] == {m_reg[REG_Y10][0], 1'b0});

    logic [5:0] max_days;
    always_comb begin
        case ({m_reg[REG_MO10][0], m_reg[REG_MO1]})
            5'h04, 5'h06, 5'h09, 5'h11: max_days = 6'd30;
            5'h02:                      max_days = is_leap_year ? 6'd29 : 6'd28;
            default:                    max_days = 6'd31;
        endcase
    end

    wire [5:0] current_day = (m_reg[REG_D10][1:0] == 2'd0) ? {2'd0, m_reg[REG_D1]} :
                             (m_reg[REG_D10][1:0] == 2'd1) ? (6'd10 + {2'd0, m_reg[REG_D1]}) :
                             (m_reg[REG_D10][1:0] == 2'd2) ? (6'd20 + {2'd0, m_reg[REG_D1]}) :
                                                             (6'd30 + {2'd0, m_reg[REG_D1]});

    wire h10_is_24h = m_reg[REG_H10][3];
    wire h10_is_pm  = m_reg[REG_H10][2];

    always_comb begin
        if (interface_active && read_en) begin
            case (m_address)
                REG_RESET: data_out = 4'h0;
                REG_W:     data_out = m_reg[REG_W] - 4'd1;
                REG_REF0:  data_out = {3'b000, ref_cnt[15]};
                REG_REF1:  data_out = {3'b000, ref_cnt[9]};
                default:   data_out = m_reg[m_address];
            endcase
        end else begin
            data_out = 4'hF;
        end
    end

    task automatic advance_day;
        begin
            if (m_reg[REG_W] < 4'd7)
                m_reg[REG_W] <= m_reg[REG_W] + 4'd1;
            else
                m_reg[REG_W] <= 4'd1;

            if (current_day < max_days) begin
                if (m_reg[REG_D1] < 4'd9) begin
                    m_reg[REG_D1] <= m_reg[REG_D1] + 4'd1;
                end else begin
                    m_reg[REG_D1]  <= 4'd0;
                    m_reg[REG_D10] <= m_reg[REG_D10] + 4'd1;
                end
            end else begin
                m_reg[REG_D1]  <= 4'd1;
                m_reg[REG_D10] <= 4'd0;

                if ((m_reg[REG_MO10] == 4'd1) && (m_reg[REG_MO1] == 4'd2)) begin
                    m_reg[REG_MO10] <= 4'd0;
                    m_reg[REG_MO1]  <= 4'd1;

                    if (m_reg[REG_Y1] < 4'd9) begin
                        m_reg[REG_Y1] <= m_reg[REG_Y1] + 4'd1;
                    end else begin
                        m_reg[REG_Y1] <= 4'd0;
                        if (m_reg[REG_Y10] < 4'd9)
                            m_reg[REG_Y10] <= m_reg[REG_Y10] + 4'd1;
                        else
                            m_reg[REG_Y10] <= 4'd0;
                    end
                end else if (m_reg[REG_MO1] == 4'd9) begin
                    m_reg[REG_MO1]  <= 4'd0;
                    m_reg[REG_MO10] <= 4'd1;
                end else begin
                    m_reg[REG_MO1]  <= m_reg[REG_MO1] + 4'd1;
                end
            end
        end
    endtask

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            m_address  <= 4'hF;
            busy       <= 1'b0;
            busy_timer <= 16'd0;
            ref_cnt    <= 16'd0;
            tick_1hz_d <= 1'b0;
            write_en_d <= 1'b0;
            addr_wr_d  <= 1'b0;
            m_reg[0]   <= 4'h0;
            m_reg[1]   <= 4'h0;
            m_reg[2]   <= 4'h0;
            m_reg[3]   <= 4'h0;
            m_reg[4]   <= 4'h0;
            m_reg[5]   <= 4'h8;
            m_reg[6]   <= 4'h1;
            m_reg[7]   <= 4'h1;
            m_reg[8]   <= 4'h0;
            m_reg[9]   <= 4'h1;
            m_reg[10]  <= 4'h0;
            m_reg[11]  <= 4'h0;
            m_reg[12]  <= 4'h0;
            m_reg[13]  <= 4'h0;
            m_reg[14]  <= 4'h0;
            m_reg[15]  <= 4'h0;
        end else begin
            tick_1hz_d <= tick_1hz;
            write_en_d <= write_en;
            addr_wr_d  <= address_write;

            if (!stop)
                ref_cnt <= ref_cnt + 16'd1;

            if (busy_timer > 16'd0) begin
                busy_timer <= busy_timer - 16'd1;
                busy       <= 1'b1;
            end else begin
                busy       <= 1'b0;
            end

            if ((tick_pulse || test) && !stop) begin
                busy_timer <= BUSY_CYCLES[15:0];
                busy       <= 1'b1;

                if (m_reg[REG_S1] < 4'd9) begin
                    m_reg[REG_S1] <= m_reg[REG_S1] + 4'd1;
                end else begin
                    m_reg[REG_S1] <= 4'd0;
                    if (m_reg[REG_S10] < 4'd5) begin
                        m_reg[REG_S10] <= m_reg[REG_S10] + 4'd1;
                    end else begin
                        m_reg[REG_S10] <= 4'd0;
                        if (m_reg[REG_MI1] < 4'd9) begin
                            m_reg[REG_MI1] <= m_reg[REG_MI1] + 4'd1;
                        end else begin
                            m_reg[REG_MI1] <= 4'd0;
                            if (m_reg[REG_MI10] < 4'd5) begin
                                m_reg[REG_MI10] <= m_reg[REG_MI10] + 4'd1;
                            end else begin
                                m_reg[REG_MI10] <= 4'd0;
                                if (h10_is_24h) begin
                                    if ((m_reg[REG_H10][1:0] == 2'd2) && (m_reg[REG_H1] == 4'd3)) begin
                                        m_reg[REG_H10] <= 4'h8;
                                        m_reg[REG_H1]  <= 4'd0;
                                        advance_day();
                                    end else if (m_reg[REG_H1] == 4'd9) begin
                                        m_reg[REG_H1]  <= 4'd0;
                                        m_reg[REG_H10] <= m_reg[REG_H10] + 4'd1;
                                    end else begin
                                        m_reg[REG_H1]  <= m_reg[REG_H1] + 4'd1;
                                    end
                                end else begin
                                    if ((m_reg[REG_H10][0] == 1'b1) && (m_reg[REG_H1] == 4'd1)) begin
                                        m_reg[REG_H1]  <= 4'd2;
                                        m_reg[REG_H10] <= m_reg[REG_H10] ^ 4'h4;
                                        if (h10_is_pm)
                                            advance_day();
                                    end else if ((m_reg[REG_H10][0] == 1'b1) && (m_reg[REG_H1] == 4'd2)) begin
                                        m_reg[REG_H1]     <= 4'd1;
                                        m_reg[REG_H10][0] <= 1'b0;
                                    end else if (m_reg[REG_H1] == 4'd9) begin
                                        m_reg[REG_H1]     <= 4'd0;
                                        m_reg[REG_H10][0] <= 1'b1;
                                    end else begin
                                        m_reg[REG_H1]     <= m_reg[REG_H1] + 4'd1;
                                    end
                                end
                            end
                        end
                    end
                end
            end

            if (interface_active) begin
                if (addr_wr_pulse) begin
                    m_address <= data_in;
                end

                if (write_pulse && !address_write) begin
                    case (m_address)
                        REG_RESET: begin
                            m_reg[REG_S1]  <= 4'd0;
                            m_reg[REG_S10] <= 4'd0;
                            ref_cnt        <= 16'd0;
                        end
                        REG_S10, REG_MI10: begin
                            m_reg[m_address] <= {1'b0, data_in[2:0]};
                        end
                        REG_W: begin
                            m_reg[m_address] <= {1'b0, data_in[2:0]} + 4'd1;
                        end
                        REG_H10: begin
                            if (data_in[3])
                                m_reg[m_address] <= data_in & 4'hB;
                            else
                                m_reg[m_address] <= data_in;
                        end
                        REG_D10: begin
                            m_reg[m_address] <= {2'b00, data_in[1:0]};
                        end
                        REG_MO10: begin
                            m_reg[m_address] <= {3'b000, data_in[0]};
                        end
                        REG_REF0, REG_REF1: ;
                        default: begin
                            m_reg[m_address] <= data_in;
                        end
                    endcase
                end
            end
        end
    end

endmodule

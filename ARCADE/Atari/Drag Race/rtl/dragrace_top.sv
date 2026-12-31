module dragrace_top (
    input  logic        clk_12m096,
    input  logic        rst_n,
    input  logic        color_overlay,
    input  logic [7:0]  in0,
    input  logic [7:0]  in1,
    input  logic [7:0]  in2,
    input  logic [3:0]  steer,
    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [3:0]  video_r,
    output logic [3:0]  video_g,
    output logic [3:0]  video_b,
    output logic        led_start1,
    output logic        led_start2,
    output logic [15:0] audio_l,
    output logic [15:0] audio_r
);

    logic [3:0] cpu_div;
    logic       cen_cpu;

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n)
            cpu_div <= 4'd0;
        else if (cpu_div == 4'd11)
            cpu_div <= 4'd0;
        else
            cpu_div <= cpu_div + 4'd1;
    end

    assign cen_cpu = (cpu_div == 4'd0);
    logic [15:0] cpu_addr;
    logic [7:0]  cpu_dout, cpu_din;
    logic        cpu_rw, cpu_vma, cpu_irq, ce_pixel, irq_req;
    logic [8:0] h_cnt, v_cnt;
    logic [1:0] irq_lines;

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            cpu_irq   <= 1'b0;
            irq_lines <= 2'd0;
        end else begin
            if (irq_req) begin
                cpu_irq   <= 1'b1;
                irq_lines <= 2'd3;
            end else if (ce_pixel && (h_cnt == 9'd383) && (irq_lines != 2'd0)) begin
                irq_lines <= irq_lines - 2'd1;
                if (irq_lines == 2'd1)
                    cpu_irq <= 1'b0;
            end
        end
    end

    cpu68 u_cpu (
        .clk      (clk_12m096),
        .rst      (~rst_n),
        .rw       (cpu_rw),
        .vma      (cpu_vma),
        .address  (cpu_addr),
        .data_in  (cpu_din),
        .data_out (cpu_dout),
        .hold     (~cen_cpu),
        .halt     (1'b0),
        .irq      (cpu_irq),
        .nmi      (1'b0)
    );

    logic [7:0] latch_f5, latch_a5, latch_h5, latch_e5, zp_q;
    wire cs_ram    = cpu_vma && (cpu_addr[15:7] == 9'b0000_0000_1);
    wire cs_in     = cpu_vma && (cpu_addr[15:6] == 10'b0000_1000_00);
    wire cs_latch  = cpu_vma && (cpu_addr[15:6] == 10'b0000_1001_00);
    wire cs_pf     = cpu_vma && (cpu_addr[15:8] == 8'h0A);
    wire cs_pos    = cpu_vma && (cpu_addr[15:8] == 8'h0B);
    wire cs_steer  = cpu_vma && (cpu_addr[15:8] == 8'h0C);
    wire cs_scan   = cpu_vma && (cpu_addr[15:8] == 8'h0D);
    wire cs_rom_lo = cpu_vma && (cpu_addr[15:11] == 5'b00010);
    wire cs_rom_hi = cpu_vma && ((cpu_addr[15:11] == 5'b00011) || (cpu_addr[15:11] == 5'b11111));

    spram #(7,8) u_zp_ram (
        .clk    (clk_12m096),
        .enable (1'b1),
        .addr   (cpu_addr[6:0]),
        .din    (cpu_dout),
        .dout   (zp_q),
        .we     (cen_cpu && cs_ram && !cpu_rw)
    );

    always_ff @(posedge clk_12m096 or negedge rst_n) begin
        if (!rst_n) begin
            latch_f5 <= 8'h00;
            latch_a5 <= 8'h00;
            latch_h5 <= 8'h00;
            latch_e5 <= 8'h00;
        end else if (cen_cpu && cs_latch && !cpu_rw) begin
            if (!cpu_addr[5]) begin
                case (cpu_addr[4:3])
                    2'd0: latch_f5[cpu_addr[2:0]] <= cpu_dout[0];
                    2'd1: latch_a5[cpu_addr[2:0]] <= cpu_dout[0];
                    2'd2: latch_h5[cpu_addr[2:0]] <= cpu_dout[0];
                    2'd3: latch_e5[cpu_addr[2:0]] <= cpu_dout[0];
                endcase
            end else begin
                case (cpu_addr[4:3])
                    2'd0: latch_f5 <= 8'h00;
                    2'd1: latch_a5 <= 8'h00;
                    2'd2: latch_h5 <= 8'h00;
                    2'd3: latch_e5 <= 8'h00;
                endcase
            end
        end
    end

    assign led_start1 = latch_a5[7];
    assign led_start2 = latch_e5[7];
    wire [2:0] bit_a_idx  = cpu_addr[2:0];
    wire [2:0] bit_b_idx  = cpu_addr[5:3];
    wire [7:0] mux_val    = {in2[7:2], in1[bit_a_idx], in0[bit_a_idx]};
    wire [7:0] in_read    = mux_val[bit_b_idx] ? 8'hFF : 8'h7F;
    wire [7:0] steer_read = {4'h0, steer};
    wire [7:0] scan_read  = (v_cnt[7:0] ^ 8'hF0) | 8'h0F;

    logic [7:0] rom_c1_q, rom_a1_q;

    dragrace_c1 u_rom_c1 (
        .clk  (clk_12m096),
        .addr (cpu_addr[10:0]),
        .data (rom_c1_q)
    );

    dragrace_a1 u_rom_a1 (
        .clk  (clk_12m096),
        .addr (cpu_addr[10:0]),
        .data (rom_a1_q)
    );

    always_comb begin
        cpu_din = 8'hFF;
        if (cs_ram)         cpu_din = zp_q;
        else if (cs_in)     cpu_din = in_read;
        else if (cs_steer)  cpu_din = steer_read;
        else if (cs_scan)   cpu_din = scan_read;
        else if (cs_rom_lo) cpu_din = rom_c1_q;
        else if (cs_rom_hi) cpu_din = rom_a1_q;
    end

    dragrace_video u_video (
        .clk_12m096    (clk_12m096),
        .rst_n         (rst_n),
        .color_overlay (color_overlay),
        .pf_we         (cen_cpu && cs_pf && !cpu_rw),
        .pf_addr       (cpu_addr[7:0]),
        .pf_din        (cpu_dout),
        .pos_we        (cen_cpu && cs_pos && !cpu_rw),
        .pos_addr      (cpu_addr[7:0]),
        .pos_din       (cpu_dout),
        .ce_pixel      (ce_pixel),
        .h_cnt         (h_cnt),
        .v_cnt         (v_cnt),
        .hsync         (hsync),
        .vsync         (vsync),
        .hblank        (hblank),
        .vblank        (vblank),
        .irq_req       (irq_req),
        .video_r       (video_r),
        .video_g       (video_g),
        .video_b       (video_b)
    );

    dragrace_audio u_audio (
        .clk_12m096  (clk_12m096),
        .rst_n       (rst_n),
        .ce_pixel    (ce_pixel),
        .hsync       (hsync),
        .vsync       (vsync),
        .motor1_data (~latch_f5[4:0]),
        .motor2_data (~latch_h5[4:0]),
        .motor1_en   (latch_a5[3]),
        .motor2_en   (latch_e5[3]),
        .screech1_en (latch_f5[6]),
        .screech2_en (latch_h5[6]),
        .explode1_en (latch_f5[5]),
        .explode2_en (latch_h5[5]),
        .klexpl1_en  (latch_a5[1]),
        .klexpl2_en  (latch_e5[1]),
        .lotone_en   (latch_a5[5]),
        .hitone_en   (latch_e5[5]),
        .attract_en  (latch_a5[4]),
        .audio_l     (audio_l),
        .audio_r     (audio_r)
    );

endmodule

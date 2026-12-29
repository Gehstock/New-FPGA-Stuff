module killcom_top (
    input  wire        clk_36m,
    input  wire        hw_reset,
    input  wire [6:0]  core_mod,
    output wire [14:0] cpu_rom_addr,
    input  wire [7:0]  cpu_rom_do,
    output wire [11:0] snd_rom_addr,
    input  wire [7:0]  snd_rom_do,
    input  wire [7:0]  in0,
    input  wire [7:0]  in1,
    input  wire [7:0]  in2,
    input  wire [7:0]  in3,
    input  wire [7:0]  dsw0,
    input  wire [7:0]  dsw1,
    input  wire [7:0]  dsw2,
    input  wire [7:0]  dsw3,
    output wire [3:0]  r,
    output wire [3:0]  g,
    output wire [3:0]  b,
    output wire        hsync,
    output wire        vsync,
    output wire        hblank,
    output wire        vblank,
    output wire [9:0]  audio
);

    reg [2:0] pix_div;
    reg       pix_en;
    always @(posedge clk_36m or posedge hw_reset) begin
        if (hw_reset) begin
            pix_div <= 3'd0;
            pix_en  <= 1'b0;
        end else if (pix_div == 3'd5) begin
            pix_div <= 3'd0;
            pix_en  <= 1'b1;
        end else begin
            pix_div <= pix_div + 3'd1;
            pix_en  <= 1'b0;
        end
    end

    reg [5:0] cpu_div;
    reg       cpu_en;
    wire [5:0] cpu_div_max = (core_mod == 7'd1) || (core_mod == 7'd2) || (core_mod == 7'd3) ? 6'd35 : 6'd39;
    always @(posedge clk_36m or posedge hw_reset) begin
        if (hw_reset) begin
            cpu_div <= 6'd0;
            cpu_en  <= 1'b0;
        end else if (cpu_div >= cpu_div_max) begin
            cpu_div <= 6'd0;
            cpu_en  <= 1'b1;
        end else begin
            cpu_div <= cpu_div + 6'd1;
            cpu_en  <= 1'b0;
        end
    end

    reg [4:0] ay_div;
    reg       ay_en;
    wire [4:0] ay_div_max = (core_mod == 7'd1) || (core_mod == 7'd2) || (core_mod == 7'd3) ? 5'd17 : 5'd19;
    always @(posedge clk_36m or posedge hw_reset) begin
        if (hw_reset) begin
            ay_div <= 5'd0;
            ay_en  <= 1'b0;
        end else if (ay_div >= ay_div_max) begin
            ay_div <= 5'd0;
            ay_en  <= 1'b1;
        end else begin
            ay_div <= ay_div + 5'd1;
            ay_en  <= 1'b0;
        end
    end

    wire [23:0] cpu_addr_full;
    wire [15:0] cpu_addr = cpu_addr_full[15:0];
    wire [7:0]  cpu_do;
    reg  [7:0]  cpu_di;
    wire        cpu_rw_n;

    wire cs_ram  = (cpu_addr[15:11] == 5'b00000);
    wire cs_via1 = (cpu_addr[15:11] == 5'b00100);
    wire cs_via2 = (cpu_addr[15:11] == 5'b00101);
    wire cs_via3 = (cpu_addr[15:11] == 5'b00110);
    wire cs_rom  = cpu_addr[15];

    wire [7:0] ram_do, via1_do, via2_do, via3_do;

    wire via1_irq_n, via2_irq_n, via3_irq_n;
    wire main_irq_n = via1_irq_n & via2_irq_n & via3_irq_n;

    always @(*) begin
        cpu_di = 8'hFF;
        if (cs_ram)       cpu_di = ram_do;
        else if (cs_via1) cpu_di = via1_do;
        else if (cs_via2) cpu_di = via2_do;
        else if (cs_via3) cpu_di = via3_do;
        else if (cs_rom)  cpu_di = cpu_rom_do;
    end

    T65 main_cpu (
        .Mode   (2'b00),
        .BCD_en (1'b1),
        .Res_n  (~hw_reset),
        .Enable (cpu_en),
        .Clk    (clk_36m),
        .Rdy    (1'b1),
        .Abort_n(1'b1),
        .IRQ_n  (main_irq_n),
        .NMI_n  (1'b1),
        .SO_n   (1'b1),
        .R_W_n  (cpu_rw_n),
        .A      (cpu_addr_full),
        .DI     (cpu_di),
        .DO     (cpu_do)
    );

    spram #(10,8) main_ram (
        .clk   (clk_36m),
        .enable(1'b1),
        .addr  (cpu_addr[9:0]),
        .din   (cpu_do),
        .we    (cs_ram && !cpu_rw_n && cpu_en),
        .dout  (ram_do)
    );

    assign cpu_rom_addr = cpu_addr[14:0];

    wire [7:0] via1_pa_out;
    wire [7:0] via1_pb_out;
    wire       via1_ca2_out;
    wire [2:0] video_prev;
    wire       video_busy;

    wire [7:0] via1_pb_in = {1'b1, hblank, 3'b111, (core_mod == 7'd1) || (core_mod == 7'd2) || (core_mod == 7'd3) ? video_prev : 3'b111};
    wire [2:0] video_cmd  = (core_mod == 7'd1) || (core_mod == 7'd2) || (core_mod == 7'd3) ? via1_pb_out[5:3] : via1_pb_out[2:0];

    mos6522_via via1 (
        .clk     (clk_36m),
        .clk_en  (cpu_en),
        .reset   (hw_reset),
        .cs      (cs_via1),
        .rw_n    (cpu_rw_n),
        .rs      (cpu_addr[3:0]),
        .data_in (cpu_do),
        .data_out(via1_do),
        .irq_n   (via1_irq_n),
        .pa_i    (8'hFF),
        .pa_o    (via1_pa_out),
        .pa_oe   (),
        .pb_i    (via1_pb_in),
        .pb_o    (via1_pb_out),
        .pb_oe   (),
        .ca1_i   (vblank),
        .ca2_i   (1'b1),
        .ca2_o   (via1_ca2_out),
        .ca2_oe  (),
        .cb1_i   (1'b1),
        .cb1_o   (),
        .cb1_oe  (),
        .cb2_i   (1'b1),
        .cb2_o   (),
        .cb2_oe  ()
    );

    wire [7:0] via2_pb_out;
    wire [7:0] io_mux = (via2_pb_out[0] ? in0 : 8'hFF) &
                        (via2_pb_out[1] ? in1 : 8'hFF) &
                        (via2_pb_out[2] ? in2 : 8'hFF) &
                        (via2_pb_out[3] ? in3 : 8'hFF) &
                        (via2_pb_out[7] ? dsw0 : 8'hFF) &
                        (via2_pb_out[6] ? dsw1 : 8'hFF);

    mos6522_via via2 (
        .clk     (clk_36m),
        .clk_en  (cpu_en),
        .reset   (hw_reset),
        .cs      (cs_via2),
        .rw_n    (cpu_rw_n),
        .rs      (cpu_addr[3:0]),
        .data_in (cpu_do),
        .data_out(via2_do),
        .irq_n   (via2_irq_n),
        .pa_i    (io_mux),
        .pa_o    (),
        .pa_oe   (),
        .pb_i    (8'hFF),
        .pb_o    (via2_pb_out),
        .pb_oe   (),
        .ca1_i   (1'b1),
        .ca2_i   (1'b1),
        .ca2_o   (),
        .ca2_oe  (),
        .cb1_i   (1'b1),
        .cb1_o   (),
        .cb1_oe  (),
        .cb2_i   (1'b1),
        .cb2_o   (),
        .cb2_oe  ()
    );

    wire [7:0] via3_pa_out;
    wire       via3_ca2_out;
    wire       via3_cb2_out;
    wire [7:0] audio_status;

    mos6522_via via3 (
        .clk     (clk_36m),
        .clk_en  (cpu_en),
        .reset   (hw_reset),
        .cs      (cs_via3),
        .rw_n    (cpu_rw_n),
        .rs      (cpu_addr[3:0]),
        .data_in (cpu_do),
        .data_out(via3_do),
        .irq_n   (via3_irq_n),
        .pa_i    (8'hFF),
        .pa_o    (via3_pa_out),
        .pa_oe   (),
        .pb_i    (audio_status),
        .pb_o    (),
        .pb_oe   (),
        .ca1_i   (1'b1),
        .ca2_i   (1'b1),
        .ca2_o   (via3_ca2_out),
        .ca2_oe  (),
        .cb1_i   (1'b1),
        .cb1_o   (),
        .cb1_oe  (),
        .cb2_i   (1'b1),
        .cb2_o   (via3_cb2_out),
        .cb2_oe  ()
    );

    killcom_video video_inst (
        .clk       (clk_36m),
        .pix_en    (pix_en),
        .reset     (hw_reset),
        .flip_screen((core_mod == 7'd1) || (core_mod == 7'd2) || (core_mod == 7'd3) ? dsw1[6] : ~dsw1[6]),
        .video_data(via1_pa_out),
        .video_cmd (video_cmd),
        .video_trig(via1_ca2_out),
        .video_prev(video_prev),
        .video_busy(video_busy),
        .r         (r),
        .g         (g),
        .b         (b),
        .hsync     (hsync),
        .vsync     (vsync),
        .hblank    (hblank),
        .vblank    (vblank)
    );

    killcom_audio audio_inst (
        .clk         (clk_36m),
        .cpu_en      (cpu_en),
        .ay_en       (ay_en),
        .reset       (hw_reset | ~via3_cb2_out),
        .snd_rom_addr(snd_rom_addr),
        .snd_rom_do  (snd_rom_do),
        .audio_cmd   (via3_pa_out[6:0]),
        .audio_trig  (via3_ca2_out),
        .audio_status(audio_status),
        .dsw_a       (dsw2),
        .dsw_b       (dsw3),
        .audio_out   (audio)
    );

endmodule

//`define DISABLE_SPEECH

module Jedi_Audio (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic        v_cnt_32,

    input  logic [7:0]  sound_latch,
    input  logic        sound_latch_full,
    output logic        sound_latch_clr,

    output logic [7:0]  sack_latch,
    output logic        sack_latch_wr,
    input  logic        sack_latch_full,

    output logic [16:1] snd_rom_addr,
    input  logic [15:0] snd_rom_q,

    output logic [15:0] audio_l,
    output logic [15:0] audio_r
);

    logic [4:0] clk_div;
    logic [6:0] tms_div;
    logic       cen_cpu;
    logic       cen_tms;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            clk_div <= 5'd0;
            tms_div <= 7'd0;
            cen_cpu <= 1'b0;
            cen_tms <= 1'b0;
        end else begin
            cen_cpu <= (clk_div == 5'd31);
            clk_div <= clk_div + 5'd1;

            if (tms_div == 7'd70) begin
                tms_div <= 7'd0;
                cen_tms <= 1'b1;
            end else begin
                tms_div <= tms_div + 7'd1;
                cen_tms <= 1'b0;
            end
        end
    end

    logic [23:0] cpu_a_full;
    logic [15:0] cpu_addr;
    logic [7:0]  cpu_din, cpu_dout;
    logic        cpu_rwn;
    logic        cpu_irq_n;

    assign cpu_addr = cpu_a_full[15:0];

    T65 snd_cpu (
        .Mode    ( 2'b00      ),
        .BCD_en  ( 1'b1       ),
        .Res_n   ( ~reset     ),
        .Enable  ( cen_cpu    ),
        .Clk     ( clk_sys    ),
        .Rdy     ( 1'b1       ),
        .Abort_n ( 1'b1       ),
        .IRQ_n   ( cpu_irq_n  ),
        .NMI_n   ( 1'b1       ),
        .SO_n    ( 1'b1       ),
        .R_W_n   ( cpu_rwn    ),
        .A       ( cpu_a_full ),
        .DI      ( cpu_din    ),
        .DO      ( cpu_dout   ),
        .Regs    (            ),
        .DEBUG   (            )
    );

    logic v_cnt_32_d;
    logic irq_ack;
    assign irq_ack = !cpu_rwn && (cpu_addr[15:8] == 8'h10);

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            cpu_irq_n  <= 1'b1;
            v_cnt_32_d <= 1'b0;
        end else begin
            v_cnt_32_d <= v_cnt_32;
            if (irq_ack) begin
                cpu_irq_n <= 1'b1;
            end else if (v_cnt_32 != v_cnt_32_d) begin
                if (!v_cnt_32)
                    cpu_irq_n <= 1'b0;
                else
                    cpu_irq_n <= 1'b1;
            end
        end
    end

    logic [16:0] rom_byte_addr;
    assign rom_byte_addr = 17'h14000 + {2'b00, cpu_addr[14:0]};
    assign snd_rom_addr  = rom_byte_addr[16:1];

    logic [7:0] rom_byte;
    assign rom_byte = rom_byte_addr[0] ? snd_rom_q[15:8] : snd_rom_q[7:0];

    logic       wram_we;
    logic [7:0] wram_q;
    assign wram_we = cen_cpu && !cpu_rwn && (cpu_addr[15:11] == 5'b00000);

    spram #(11, 8) snd_wram (
        .clk    ( clk_sys        ),
        .enable ( 1'b1           ),
        .addr   ( cpu_addr[10:0] ),
        .din    ( cpu_dout       ),
        .we     ( wram_we        ),
        .dout   ( wram_q         )
    );

    logic       pokey_cs;
    logic [7:0] pokey1_q, pokey2_q, pokey3_q, pokey4_q;
    logic [7:0] pokey1_aud, pokey2_aud, pokey3_aud, pokey4_aud;

    assign pokey_cs = (cpu_addr[15:11] == 5'b00001);

    POKEY pokey1 (
        .ADDR     ( cpu_addr[3:0] ),
        .DIN      ( cpu_dout      ),
        .DOUT     ( pokey1_q      ),
        .DOUT_OE_L(               ),
        .RW_L     ( cpu_rwn       ),
        .CS       ( pokey_cs && (cpu_addr[5:4] == 2'd0) ),
        .CS_L     ( 1'b0          ),
        .AUDIO_OUT( pokey1_aud    ),
        .PIN      ( 8'hFF         ),
        .ENA      ( cen_cpu       ),
        .CLK      ( clk_sys       )
    );

    POKEY pokey2 (
        .ADDR     ( cpu_addr[3:0] ),
        .DIN      ( cpu_dout      ),
        .DOUT     ( pokey2_q      ),
        .DOUT_OE_L(               ),
        .RW_L     ( cpu_rwn       ),
        .CS       ( pokey_cs && (cpu_addr[5:4] == 2'd1) ),
        .CS_L     ( 1'b0          ),
        .AUDIO_OUT( pokey2_aud    ),
        .PIN      ( 8'hFF         ),
        .ENA      ( cen_cpu       ),
        .CLK      ( clk_sys       )
    );

    POKEY pokey3 (
        .ADDR     ( cpu_addr[3:0] ),
        .DIN      ( cpu_dout      ),
        .DOUT     ( pokey3_q      ),
        .DOUT_OE_L(               ),
        .RW_L     ( cpu_rwn       ),
        .CS       ( pokey_cs && (cpu_addr[5:4] == 2'd2) ),
        .CS_L     ( 1'b0          ),
        .AUDIO_OUT( pokey3_aud    ),
        .PIN      ( 8'hFF         ),
        .ENA      ( cen_cpu       ),
        .CLK      ( clk_sys       )
    );

    POKEY pokey4 (
        .ADDR     ( cpu_addr[3:0] ),
        .DIN      ( cpu_dout      ),
        .DOUT     ( pokey4_q      ),
        .DOUT_OE_L(               ),
        .RW_L     ( cpu_rwn       ),
        .CS       ( pokey_cs && (cpu_addr[5:4] == 2'd3) ),
        .CS_L     ( 1'b0          ),
        .AUDIO_OUT( pokey4_aud    ),
        .PIN      ( 8'hFF         ),
        .ENA      ( cen_cpu       ),
        .CLK      ( clk_sys       )
    );

    logic [7:0]  tms_data;
    logic        tms_wsq;
    logic        tms_en;
    logic        tms_rdy_n;
    logic [11:0] tms_aud;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            tms_data <= 8'd0;
            tms_wsq  <= 1'b1;
            tms_en   <= 1'b0;
        end else if (cen_cpu && !cpu_rwn) begin
            if (cpu_addr[15:8] == 8'h11)
                tms_data <= cpu_dout;
            if (cpu_addr[15:9] == 7'b0001001)
                tms_wsq <= cpu_addr[8];
            if (cpu_addr[15:8] == 8'h15)
                tms_en <= cpu_dout[0];
        end
    end

    tms5220 speech_inst (
        .clk     ( clk_sys   ),
        .ce      ( cen_tms   ),
        .rst_n   ( ~reset    ),
        .rs_n    ( 1'b1      ),
        .ws_n    ( tms_wsq   ),
        .din     ( tms_data  ),
        .dout    (           ),
        .rdy_n   ( tms_rdy_n ),
        .int_n   (           ),
        .audio_o ( tms_aud   )
    );

    assign sound_latch_clr = cen_cpu && cpu_rwn && (cpu_addr[15:10] == 6'b000110);
    assign sack_latch      = cpu_dout;
    assign sack_latch_wr   = cen_cpu && !cpu_rwn && (cpu_addr[15:8] == 8'h14);

    logic [7:0] pokey_mux;
    always_comb begin
        case (cpu_addr[5:4])
            2'd0: pokey_mux = pokey1_q;
            2'd1: pokey_mux = pokey2_q;
            2'd2: pokey_mux = pokey3_q;
            2'd3: pokey_mux = pokey4_q;
        endcase
    end

    always_comb begin
        if (!cpu_rwn) begin
            cpu_din = cpu_dout;
        end else if (cpu_addr[15]) begin
            cpu_din = rom_byte;
        end else if (cpu_addr[15:11] == 5'b00000) begin
            cpu_din = wram_q;
        end else if (pokey_cs) begin
            cpu_din = pokey_mux;
        end else if (cpu_addr[15:10] == 6'b000110) begin
            cpu_din = sound_latch;
        end else if (cpu_addr[15:10] == 6'b000111) begin
            if (!cpu_addr[0])
                cpu_din = {tms_rdy_n, 7'b1111111};
            else
                cpu_din = {sound_latch_full, sack_latch_full, 6'b111111};
        end else begin
            cpu_din = 8'hFF;
        end
    end

    logic [15:0] pokey_mix_l, pokey_mix_r;
    logic [15:0] speech_mix;

    assign pokey_mix_l = {3'b000, pokey1_aud, 5'd0} + {3'b000, pokey2_aud, 5'd0} + {3'b000, pokey3_aud, 5'd0};
    assign pokey_mix_r = {3'b000, pokey1_aud, 5'd0} + {3'b000, pokey2_aud, 5'd0} + {3'b000, pokey4_aud, 5'd0};

`ifdef DISABLE_SPEECH
    assign speech_mix = 16'd0;
`else
    assign speech_mix = tms_en ? {1'b0, tms_aud[11] ^ 1'b1, tms_aud[10:0], 3'd0} : 16'h4000;
`endif

    assign audio_l = pokey_mix_l + speech_mix;
    assign audio_r = pokey_mix_r + speech_mix;

endmodule

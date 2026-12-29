module Jedi_Top (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic        ioctl_download,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  SW_0C00,
    input  logic        TILT_IN,
    input  logic [7:0]  STICK_X,
    input  logic [7:0]  STICK_Y,

    output logic [16:1] main_rom_addr,
    input  logic [15:0] main_rom_q,
    output logic [16:1] snd_rom_addr,
    input  logic [15:0] snd_rom_q,

    output logic        bg_req,
    input  logic        bg_ack,
    output logic [18:2] bg_addr,
    input  logic [31:0] bg_q,
    output logic        sp_req,
    input  logic        sp_ack,
    output logic [18:2] sp_addr,
    input  logic [31:0] sp_q,

    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [5:0]  video_r,
    output logic [5:0]  video_g,
    output logic [5:0]  video_b,
    output logic [15:0] audio_l,
    output logic [15:0] audio_r
);

    logic [2:0] vid_div;
    logic [4:0] cpu_div;
    logic       cen_6m;
    logic       cen_main;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            vid_div  <= 3'd0;
            cpu_div  <= 5'd0;
            cen_6m   <= 1'b0;
            cen_main <= 1'b0;
        end else begin
            vid_div  <= vid_div + 3'd1;
            cen_6m   <= (vid_div == 3'd7);
            cen_main <= (cpu_div == 5'd18);
            if (cpu_div == 5'd18)
                cpu_div <= 5'd0;
            else
                cpu_div <= cpu_div + 5'd1;
        end
    end


    logic        cpu_reset;
    logic [23:0] cpu_a_full;
    logic [15:0] cpu_addr;
    logic [7:0]  cpu_din, cpu_dout;
    logic        cpu_rwn;
    logic        cpu_irq_n;

    assign cpu_reset = reset | ioctl_download;
    assign cpu_addr  = cpu_a_full[15:0];

    T65 main_cpu (
        .Mode    ( 2'b00      ),
        .BCD_en  ( 1'b1       ),
        .Res_n   ( ~cpu_reset ),
        .Enable  ( cen_main   ),
        .Clk     ( clk_sys    ),
        .Rdy     ( 1'b1       ),
        .Abort_n ( 1'b1       ),
        .IRQ_n   ( cpu_irq_n  ),
        .NMI_n   ( 1'b1       ),
        .SO_n    ( 1'b1       ),
        .R_W_n   ( cpu_rwn    ),
        .A       ( cpu_a_full ),
        .DI      ( cpu_din    ),
        .DO      ( cpu_dout   )
    );

    logic [8:0] v_cnt;
    logic       v_cnt_32_d;
    logic       irq_ack;

    assign irq_ack = !cpu_rwn && (cpu_addr[15:7] == 9'b000111100);

    always_ff @(posedge clk_sys or posedge cpu_reset) begin
        if (cpu_reset) begin
            cpu_irq_n  <= 1'b1;
            v_cnt_32_d <= 1'b0;
        end else begin
            v_cnt_32_d <= v_cnt[5];
            if (irq_ack) begin
                cpu_irq_n <= 1'b1;
            end else if (v_cnt[5] != v_cnt_32_d) begin
                if (!v_cnt[5])
                    cpu_irq_n <= 1'b0;
                else
                    cpu_irq_n <= 1'b1;
            end
        end
    end

    logic [1:0] rom_bank;
    logic [7:0] out_latch;
    logic [7:0] sound_latch;
    logic       sound_latch_full;
    logic [7:0] sack_latch;
    logic       sack_latch_full;
    logic [7:0] adc_val;

    always_ff @(posedge clk_sys or posedge cpu_reset) begin
        if (cpu_reset) begin
            rom_bank    <= 2'd0;
            out_latch   <= 8'd0;
            sound_latch <= 8'd0;
            adc_val     <= 8'h80;
        end else if (cen_main && !cpu_rwn) begin
            if (cpu_addr[15:7] == 9'b000111111) begin
                if (cpu_dout[0]) rom_bank <= 2'd0;
                if (cpu_dout[1]) rom_bank <= 2'd1;
                if (cpu_dout[2]) rom_bank <= 2'd2;
            end
            if (cpu_addr[15:7] == 9'b000111101) begin
                out_latch[cpu_addr[2:0]] <= cpu_dout[7];
            end
            if (cpu_addr[15:7] == 9'b000111110) begin
                sound_latch <= cpu_dout;
            end
            if (cpu_addr[15:7] == 9'b000111001) begin
                case (cpu_addr[2:0])
                    3'd0: adc_val <= STICK_Y;
                    3'd2: adc_val <= STICK_X;
                    default: adc_val <= 8'd0;
                endcase
            end
        end
    end

    logic sound_latch_clr;
    always_ff @(posedge clk_sys or posedge cpu_reset) begin
        if (cpu_reset)
            sound_latch_full <= 1'b0;
        else if (sound_latch_clr)
            sound_latch_full <= 1'b0;
        else if (cen_main && !cpu_rwn && (cpu_addr[15:7] == 9'b000111110))
            sound_latch_full <= 1'b1;
    end

    logic       sack_latch_wr;
    logic [7:0] sack_latch_din;
    always_ff @(posedge clk_sys or posedge cpu_reset) begin
        if (cpu_reset) begin
            sack_latch      <= 8'd0;
            sack_latch_full <= 1'b0;
        end else begin
            if (sack_latch_wr) begin
                sack_latch      <= sack_latch_din;
                sack_latch_full <= 1'b1;
            end else if (cen_main && cpu_rwn && (cpu_addr[15:10] == 6'b000101)) begin
                sack_latch_full <= 1'b0;
            end
        end
    end
    logic [16:0] rom_byte_addr;
    always_comb begin
        if (cpu_addr[15])
            rom_byte_addr = {2'b00, cpu_addr[14:0]};
        else
            rom_byte_addr = {1'b1, rom_bank, cpu_addr[13:0]} - 17'h08000;
    end

    assign main_rom_addr = rom_byte_addr[16:1];
    logic [7:0] rom_byte;
    assign rom_byte = rom_byte_addr[0] ? main_rom_q[15:8] : main_rom_q[7:0];

    logic       wram_we;
    logic [7:0] wram_q;
    assign wram_we = cen_main && !cpu_rwn && (cpu_addr[15:11] == 5'b00000);

    spram #(11, 8) wram_inst (
        .clk    ( clk_sys        ),
        .enable ( 1'b1           ),
        .addr   ( cpu_addr[10:0] ),
        .din    ( cpu_dout       ),
        .we     ( wram_we        ),
        .dout   ( wram_q         )
    );

    logic       nvram_we;
    logic [7:0] nvram_q;
    assign nvram_we = cen_main && !cpu_rwn && (cpu_addr[15:10] == 6'b000010);

    spram #(8, 8) nvram_inst (
        .clk    ( clk_sys       ),
        .enable ( 1'b1          ),
        .addr   ( cpu_addr[7:0] ),
        .din    ( cpu_dout      ),
        .we     ( nvram_we      ),
        .dout   ( nvram_q       )
    );

    logic       bgram_we, palram_we, fgram_we, sprram_we, smooth_we;
    logic [7:0] bgram_q, palram_q, fgram_q, sprram_q;
    logic [1:0] smoothing_reg;

    assign bgram_we  = cen_main && !cpu_rwn && (cpu_addr[15:11] == 5'b00100);
    assign palram_we = cen_main && !cpu_rwn && (cpu_addr[15:11] == 5'b00101);
    assign fgram_we  = cen_main && !cpu_rwn && (cpu_addr[15:11] == 5'b00110) && (cpu_addr[10:0] < 11'h7C0);
    assign sprram_we = cen_main && !cpu_rwn && ((cpu_addr[15:11] == 5'b00110 && cpu_addr[10:0] >= 11'h7C0) || (cpu_addr[15:10] == 6'b001110));
    assign smooth_we = cen_main && !cpu_rwn && (cpu_addr[15:9]  == 7'b0011111);

    always_ff @(posedge clk_sys or posedge cpu_reset) begin
        if (cpu_reset)
            smoothing_reg <= 2'd0;
        else if (smooth_we)
            smoothing_reg <= cpu_dout[1:0];
    end
	 
    logic [8:0] vscroll, hscroll;
    always_ff @(posedge clk_sys or posedge cpu_reset) begin
        if (cpu_reset) begin
            vscroll <= 9'd0;
            hscroll <= 9'd0;
        end else if (cen_main && !cpu_rwn) begin
            if (cpu_addr[15:8] == 8'h3C)
                vscroll <= {cpu_addr[0], cpu_dout};
            if (cpu_addr[15:8] == 8'h3D)
                hscroll <= {cpu_addr[0], cpu_dout};
        end
    end

    logic [7:0] sw_0c01;
    assign sw_0c01 = {vblank, sound_latch_full, sack_latch_full, 2'b11, TILT_IN, 2'b11};

    always_comb begin
        if (!cpu_rwn) begin
            cpu_din = cpu_dout;
        end else if (cpu_addr[15:14] != 2'b00) begin
            cpu_din = rom_byte;
        end else if (cpu_addr[15:11] == 5'b00000) begin
            cpu_din = wram_q;
        end else if (cpu_addr[15:10] == 6'b000010) begin
            cpu_din = nvram_q;
        end else if (cpu_addr[15:10] == 6'b000011) begin
            cpu_din = cpu_addr[0] ? sw_0c01 : SW_0C00;
        end else if (cpu_addr[15:10] == 6'b000101) begin
            cpu_din = sack_latch;
        end else if (cpu_addr[15:10] == 6'b000110) begin
            cpu_din = adc_val;
        end else if (cpu_addr[15:11] == 5'b00100) begin
            cpu_din = bgram_q;
        end else if (cpu_addr[15:11] == 5'b00101) begin
            cpu_din = palram_q;
        end else if (cpu_addr[15:11] == 5'b00110 && cpu_addr[10:0] < 11'h7C0) begin
            cpu_din = fgram_q;
        end else if ((cpu_addr[15:11] == 5'b00110 && cpu_addr[10:0] >= 11'h7C0) || (cpu_addr[15:10] == 6'b001110)) begin
            cpu_din = sprram_q;
        end else begin
            cpu_din = 8'hFF;
        end
    end

    Jedi_Video video_system (
        .clk_sys         ( clk_sys         ),
        .cen_video       ( cen_6m          ),
        .reset           ( cpu_reset       ),
        .ioctl_download  ( ioctl_download  ),
        .ioctl_wr        ( ioctl_wr        ),
        .ioctl_addr      ( ioctl_addr      ),
        .ioctl_dout      ( ioctl_dout      ),

        .cpu_addr        ( cpu_addr[11:0]  ),
        .cpu_din         ( cpu_dout        ),
        .bgram_we        ( bgram_we        ),
        .bgram_dout      ( bgram_q         ),
        .palram_we       ( palram_we       ),
        .palram_dout     ( palram_q        ),
        .fgram_we        ( fgram_we        ),
        .fgram_dout      ( fgram_q         ),
        .sprram_we       ( sprram_we       ),
        .sprram_dout     ( sprram_q        ),

        .vscroll         ( vscroll         ),
        .hscroll         ( hscroll         ),
        .foreground_bank ( out_latch[4]    ),
        .video_off       ( out_latch[7]    ),
        .smoothing_sel   ( smoothing_reg   ),

        .bg_req          ( bg_req          ),
        .bg_ack          ( bg_ack          ),
        .bg_addr         ( bg_addr         ),
        .bg_q            ( bg_q            ),
        .sp_req          ( sp_req          ),
        .sp_ack          ( sp_ack          ),
        .sp_addr         ( sp_addr         ),
        .sp_q            ( sp_q            ),

        .v_cnt_out       ( v_cnt           ),
        .hsync           ( hsync           ),
        .vsync           ( vsync           ),
        .hblank          ( hblank          ),
        .vblank          ( vblank          ),
        .video_r         ( video_r         ),
        .video_g         ( video_g         ),
        .video_b         ( video_b         )
    );

    Jedi_Audio audio_system (
        .clk_sys          ( clk_sys          ),
        .reset            ( ~out_latch[6]    ),
        .v_cnt_32         ( v_cnt[5]         ),
        .sound_latch      ( sound_latch      ),
        .sound_latch_full ( sound_latch_full ),
        .sound_latch_clr  ( sound_latch_clr  ),
        .sack_latch       ( sack_latch_din   ),
        .sack_latch_wr    ( sack_latch_wr    ),
        .sack_latch_full  ( sack_latch_full  ),
        .snd_rom_addr     ( snd_rom_addr     ),
        .snd_rom_q        ( snd_rom_q        ),
        .audio_l          ( audio_l          ),
        .audio_r          ( audio_r          )
    );

endmodule

module Turbo_Top (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic [1:0]  core_mod,

    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  dsw3,
    input  logic [7:0]  dsw2,
    input  logic [7:0]  dsw1,
    input  logic [7:0]  in0,
    input  logic [7:0]  in1,
    input  logic [15:0] dial,
    input  logic        encrypted,

    output logic [15:0] main_rom_addr,
    input  logic [7:0]  main_rom_data,
    output logic [15:0] road_rom_addr,
    input  logic [7:0]  road_rom_data,
    output logic [11:0] fgt_rom_addr,
    input  logic [7:0]  fgt_rom_data,

    output logic [17:0] spr_byte_addr,
    input  logic [31:0] spr_data,

    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [7:0]  video_r,
    output logic [7:0]  video_g,
    output logic [7:0]  video_b,
    output logic [15:0] audio_l,
    output logic [15:0] audio_r
);

    logic [2:0] div;
    logic [8:0] h, v;
    logic [4:0] kdiv;
    wire        pix_ce = (div == 3'd7);

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            div  <= 3'd0;
            h    <= 9'd0;
            v    <= 9'd0;
            kdiv <= 5'd0;
        end else begin
            div  <= div + 3'd1;
            kdiv <= kdiv + 5'd1;
            if (pix_ce) begin
                if (h == 9'd319) begin
                    h <= 9'd0;
                    v <= (v == 9'd263) ? 9'd0 : (v + 9'd1);
                end else begin
                    h <= h + 9'd1;
                end
            end
        end
    end

    wire [15:0] ca;
    wire  [7:0] cdo;
    wire        z80_m1_n, z80_mreq_n, z80_iorq_n, z80_rd_n, z80_wr_n;
    logic [7:0] cpu_di;
    logic       irq;

    wire mreq   = ~z80_mreq_n;
    wire rd     = ~z80_rd_n;
    wire wr     = ~z80_wr_n;
    wire intak  = ~z80_m1_n & ~z80_iorq_n;
    wire cpu_wr = mreq & wr;
    wire cpu_rd = mreq & rd;

    logic wr_d, rd_d;
    wire  wr_go = cpu_wr & ~wr_d;
    wire  rd_go = cpu_rd & ~rd_d;

    assign main_rom_addr = ca;

    T80se main_cpu (
        .RESET_n ( ~reset     ),
        .CLK_n   ( clk_sys    ),
        .CLKEN   ( pix_ce     ),
        .WAIT_n  ( 1'b1       ),
        .INT_n   ( ~irq       ),
        .NMI_n   ( 1'b1       ),
        .BUSRQ_n ( 1'b1       ),
        .M1_n    ( z80_m1_n   ),
        .MREQ_n  ( z80_mreq_n ),
        .IORQ_n  ( z80_iorq_n ),
        .RD_n    ( z80_rd_n   ),
        .WR_n    ( z80_wr_n   ),
        .RFSH_n  (            ),
        .HALT_n  (            ),
        .BUSAK_n (            ),
        .A       ( ca         ),
        .DI      ( cpu_di     ),
        .DO      ( cdo        )
    );

    logic sel_rom, sel_spr, sel_lat, sel_pos, sel_anr, sel_vram, sel_clr, sel_wram, sel_ppi, sel_kbd, sel_in0, sel_col;
    logic [1:0] ppi_idx;

    always_comb begin
        sel_rom  = 1'b0;
        sel_spr  = 1'b0;
        sel_lat  = 1'b0;
        sel_pos  = 1'b0;
        sel_anr  = 1'b0;
        sel_vram = 1'b0;
        sel_clr  = 1'b0;
        sel_wram = 1'b0;
        sel_ppi  = 1'b0;
        sel_kbd  = 1'b0;
        sel_in0  = 1'b0;
        sel_col  = 1'b0;
        ppi_idx  = 2'd0;

        case (core_mod)
            2'd1: begin
                sel_rom  = (ca[15:13] <= 3'd4);
                sel_pos  = (ca[15:10] == 6'b101000);
                sel_spr  = (ca[15:10] == 6'b101001);
                sel_in0  = (ca[15:11] == 5'b10101);
                sel_wram = (ca[15:11] == 5'b10110);
                sel_vram = (ca[15:11] == 5'b11100);
                sel_ppi  = (ca[15:11] == 5'b11101) || (ca[15:11] == 5'b11110);
                ppi_idx  = ca[12] ? 2'd1 : 2'd0;
                sel_kbd  = (ca[15:11] == 5'b11111);
            end
            2'd2: begin
                sel_rom  = !ca[15];
                sel_vram = (ca[15:11] == 5'b11000);
                sel_ppi  = (ca[15:11] == 5'b11001) || (ca[15:11] == 5'b11010);
                ppi_idx  = ca[12] ? 2'd1 : 2'd0;
                sel_kbd  = (ca[15:11] == 5'b11011);
                sel_pos  = (ca[15:10] == 6'b111000);
                sel_spr  = (ca[15:10] == 6'b111001);
                sel_in0  = (ca[15:11] == 5'b11101);
                sel_wram = (ca[15:11] == 5'b11111);
            end
            default: begin
                sel_rom  = (ca[15:13] <= 3'd2);
                sel_spr  = (ca[15:11] == 5'b10100);
                sel_lat  = (ca[15:11] == 5'b10101);
                sel_pos  = (ca[15:11] == 5'b10110);
                sel_anr  = (ca[15:11] == 5'b10111);
                sel_vram = (ca[15:11] == 5'b11100);
                sel_clr  = (ca[15:11] == 5'b11101);
                sel_wram = (ca[15:11] == 5'b11110);
                sel_ppi  = (ca[15:10] == 6'b111110);
                ppi_idx  = ca[9:8];
                sel_kbd  = (ca[15:8]  == 8'hFC);
                sel_in0  = (ca[15:8]  == 8'hFD);
                sel_col  = (ca[15:8]  == 8'hFE);
            end
        endcase
    end

    wire [7:0] pedal   = dial[15:8];
    wire [1:0] pedal_g = {pedal[7], pedal[7] ^ pedal[6]} ^ 2'b11;

    logic [7:0] outlatch, last_analog, collision;
    logic       gear, gear_d;
    logic [3:0] col_or;

    wire [7:0] ppi_a  [0:3];
    wire [7:0] ppi_b  [0:3];
    wire [7:0] ppi_c  [0:3];
    wire [7:0] ppi_do [0:3];

    wire [7:0] ppi3_pa_in = dial[7:0] - last_analog;
    wire       sub_ack_n;

    genvar gp;
    generate
        for (gp = 0; gp < 4; gp++) begin : ppi_gen
            i8255 #(
                .TRI_PA ( 8'h00 ),
                .TRI_PB ( 8'h00 ),
                .TRI_PC ( 8'h00 )
            ) ppi_inst (
                .clk     ( clk_sys                         ),
                .reset   ( reset                           ),
                .cs      ( sel_ppi && (ppi_idx == gp[1:0]) ),
                .rd      ( cpu_rd                          ),
                .wr      ( wr_go                           ),
                .a       ( ca[1:0]                         ),
                .din     ( cdo                             ),
                .dout    ( ppi_do[gp]                      ),
                .pa_in   ( (gp == 3) ? ppi3_pa_in : 8'h00  ),
                .pb_in   ( (gp == 3) ? dsw2       : 8'h00  ),
                .pc_in   ( 8'h00                           ),
                .stb_a_n ( 1'b1                            ),
                .ack_a_n ( (gp == 0) ? sub_ack_n  : 1'b1   ),
                .pc2_n   ( 1'b1                            ),
                .pa_out  ( ppi_a[gp]                       ),
                .pb_out  ( ppi_b[gp]                       ),
                .pc_out  ( ppi_c[gp]                       )
            );
        end
    endgenerate

    wire [7:0] ppi_q = ppi_do[ppi_idx];

    wire [15:0] sub_a;
    wire  [7:0] sub_do;
    wire        sub_m1_n, sub_mreq_n, sub_iorq_n, sub_rd_n, sub_wr_n;
    wire        sub_iorq_rd = ~sub_iorq_n & ~sub_rd_n & sub_m1_n;
    wire        sub_we      = ~sub_mreq_n & ~sub_wr_n;
    assign      sub_ack_n   = ~sub_iorq_rd;

    logic buck_obf_n;
    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset)
            buck_obf_n <= 1'b1;
        else if (wr_go && sel_ppi && (ppi_idx == 2'd0) && (ca[1:0] == 2'd0))
            buck_obf_n <= 1'b0;
        else if (sub_iorq_rd)
            buck_obf_n <= 1'b1;
    end

    wire [7:0] sub_rom_q;
    wire       sub_rom_wr = ioctl_wr && (ioctl_addr >= 25'h008000) && (ioctl_addr < 25'h009000);

    dpram #(12, 8) sub_rom_inst (
        .clk_a    ( clk_sys          ),
        .enable_a ( 1'b1             ),
        .we_a     ( sub_rom_wr       ),
        .addr_a   ( ioctl_addr[11:0] ),
        .din_a    ( ioctl_dout       ),
        .dout_a   (                  ),
        .clk_b    ( clk_sys          ),
        .enable_b ( 1'b1             ),
        .we_b     ( 1'b0             ),
        .addr_b   ( sub_a[11:0]      ),
        .din_b    ( 8'h00            ),
        .dout_b   ( sub_rom_q        )
    );

    wire [7:0] sub_wram_q;
    spram #(11, 8) sub_wram_inst (
        .clk    ( clk_sys                            ),
        .enable ( 1'b1                               ),
        .addr   ( sub_a[10:0]                        ),
        .din    ( sub_do                             ),
        .we     ( sub_we && (sub_a[15:13] == 3'b111) ),
        .dout   ( sub_wram_q                         )
    );

    wire [7:0] sub_di = sub_iorq_rd ? ppi_a[0] : (sub_a[15:13] == 3'b111) ? sub_wram_q : sub_rom_q;

    T80se sub_cpu (
        .RESET_n ( ~(reset || (core_mod != 2'd2))              ),
        .CLK_n   ( clk_sys                                     ),
        .CLKEN   ( pix_ce                                      ),
        .WAIT_n  ( 1'b1                                        ),
        .INT_n   ( (core_mod == 2'd2) ? buck_obf_n : ppi_c[0][7] ),
        .NMI_n   ( 1'b1                                        ),
        .BUSRQ_n ( 1'b1                                        ),
        .M1_n    ( sub_m1_n                                    ),
        .MREQ_n  ( sub_mreq_n                                  ),
        .IORQ_n  ( sub_iorq_n                                  ),
        .RD_n    ( sub_rd_n                                    ),
        .WR_n    ( sub_wr_n                                    ),
        .RFSH_n  (                                             ),
        .HALT_n  (                                             ),
        .BUSAK_n (                                             ),
        .A       ( sub_a                                       ),
        .DI      ( sub_di                                      ),
        .DO      ( sub_do                                      )
    );

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            wr_d        <= 1'b0;
            rd_d        <= 1'b0;
            outlatch    <= 8'd0;
            last_analog <= 8'd0;
            collision   <= 8'd0;
            irq         <= 1'b0;
            gear        <= 1'b0;
            gear_d      <= 1'b0;
        end else begin
            wr_d <= cpu_wr;
            rd_d <= cpu_rd;

            if (wr_go && sel_lat) outlatch[ca[2:0]] <= cdo[0];
            if (wr_go && sel_anr) last_analog       <= dial[7:0];
            if (wr_go && sel_clr) collision         <= 8'd0;
            else                  collision         <= collision | {4'd0, col_or};

            if (pix_ce && (h == 9'd319) && (v == 9'd223)) irq <= 1'b1;
            if (intak)                                    irq <= 1'b0;

            gear_d <= ~in0[2];
            if (~in0[2] && !gear_d) gear <= ~gear;
        end
    end
    function automatic [7:0] turbo_xor(input [2:0] t, input [4:0] j);
        case (t)
            3'd0: case (j[2:0])
                3'd0, 3'd4: turbo_xor = (j[4:3] == 2'd0) ? 8'h00 : (j[4:3] == 2'd1) ? 8'hA0 : (j[4:3] == 2'd2) ? 8'h60 : 8'hC0;
                3'd1, 3'd5: turbo_xor = (j[4:3] == 2'd0) ? 8'h44 : (j[4:3] == 2'd1) ? 8'hE4 : (j[4:3] == 2'd2) ? 8'h24 : 8'h84;
                3'd2, 3'd6: turbo_xor = (j[4:3] == 2'd0) ? 8'h0C : (j[4:3] == 2'd1) ? 8'hAC : (j[4:3] == 2'd2) ? 8'h6C : 8'hCC;
                default:    turbo_xor = (j[4:3] == 2'd0) ? 8'h48 : (j[4:3] == 2'd1) ? 8'hE8 : (j[4:3] == 2'd2) ? 8'h28 : 8'h88;
            endcase
            3'd1: case (j)
                5'd0:  turbo_xor = 8'h00; 5'd1:  turbo_xor = 8'h44; 5'd2:  turbo_xor = 8'h18; 5'd3:  turbo_xor = 8'h5C;
                5'd4:  turbo_xor = 8'h14; 5'd5:  turbo_xor = 8'h50; 5'd6:  turbo_xor = 8'h0C; 5'd7:  turbo_xor = 8'h48;
                5'd8:  turbo_xor = 8'h28; 5'd9:  turbo_xor = 8'h6C; 5'd10: turbo_xor = 8'h30; 5'd11: turbo_xor = 8'h74;
                5'd12: turbo_xor = 8'h3C; 5'd13: turbo_xor = 8'h78; 5'd14: turbo_xor = 8'h24; 5'd15: turbo_xor = 8'h60;
                5'd16: turbo_xor = 8'h60; 5'd17: turbo_xor = 8'h24; 5'd18: turbo_xor = 8'h78; 5'd19: turbo_xor = 8'h3C;
                5'd20: turbo_xor = 8'h74; 5'd21: turbo_xor = 8'h30; 5'd22: turbo_xor = 8'h6C; 5'd23: turbo_xor = 8'h28;
                5'd24: turbo_xor = 8'h48; 5'd25: turbo_xor = 8'h0C; 5'd26: turbo_xor = 8'h50; 5'd27: turbo_xor = 8'h14;
                5'd28: turbo_xor = 8'h5C; 5'd29: turbo_xor = 8'h18; 5'd30: turbo_xor = 8'h44; default: turbo_xor = 8'h00;
            endcase
            3'd2: case ({j[3], j[2:1]})
                3'd0, 3'd5: turbo_xor = 8'h00; 3'd1, 3'd4: turbo_xor = 8'h28;
                3'd2, 3'd7: turbo_xor = 8'h90; default:    turbo_xor = 8'hB8;
            endcase
            default: case (j)
                5'd0:  turbo_xor = 8'h00; 5'd1:  turbo_xor = 8'h14; 5'd2:  turbo_xor = 8'h88; 5'd3:  turbo_xor = 8'h9C;
                5'd4:  turbo_xor = 8'h30; 5'd5:  turbo_xor = 8'h24; 5'd6:  turbo_xor = 8'hB8; 5'd7:  turbo_xor = 8'hAC;
                5'd8:  turbo_xor = 8'h24; 5'd9:  turbo_xor = 8'h30; 5'd10: turbo_xor = 8'hAC; 5'd11: turbo_xor = 8'hB8;
                5'd12: turbo_xor = 8'h14; 5'd13: turbo_xor = 8'h00; 5'd14: turbo_xor = 8'h9C; 5'd15: turbo_xor = 8'h88;
                5'd16: turbo_xor = 8'h48; 5'd17: turbo_xor = 8'h5C; 5'd18: turbo_xor = 8'hC0; 5'd19: turbo_xor = 8'hD4;
                5'd20: turbo_xor = 8'h78; 5'd21: turbo_xor = 8'h6C; 5'd22: turbo_xor = 8'hF0; 5'd23: turbo_xor = 8'hE4;
                5'd24: turbo_xor = 8'h6C; 5'd25: turbo_xor = 8'h78; 5'd26: turbo_xor = 8'hE4; 5'd27: turbo_xor = 8'hF0;
                5'd28: turbo_xor = 8'h5C; 5'd29: turbo_xor = 8'h48; 5'd30: turbo_xor = 8'hD4; default: turbo_xor = 8'hC0;
            endcase
        endcase
    endfunction

    function automatic [7:0] sega_315_5014(input [15:0] a, input [7:0] d);
        logic [2:0] sel;
        logic [7:0] x;
        sel = {a[12] ^ a[8], a[4] ^ a[0], d[7] ^ d[5]};
        case (sel)
            3'd0: x = 8'h28;
            3'd1: x = 8'h80;
            3'd2: x = 8'hA8;
            3'd3: x = 8'h00;
            3'd4: x = 8'hA0;
            3'd5: x = 8'h08;
            3'd6: x = 8'h20;
            3'd7: x = 8'h88;
        endcase
        sega_315_5014 = d ^ x;
    endfunction

    wire [2:0] enc_t   = ca[10] ? 3'd1 : ((ca[13:12] == 2'd1) || (ca[14:12] == 3'd5)) ? 3'd2 : (ca[13] && !ca[14]) ? 3'd3 : 3'd0;
    wire [4:0] enc_j   = main_rom_data[6:2] ^ {5{main_rom_data[7]}};
    wire [7:0] rom_dec = !encrypted             ? main_rom_data :
                         (core_mod == 2'd2)     ? (~z80_m1_n ? sega_315_5014(ca, main_rom_data) : main_rom_data) :
                         (core_mod == 2'd0)     ? (main_rom_data ^ turbo_xor(enc_t, enc_j)) :
                                                  main_rom_data;

    logic [7:0] kbd_dout, kbd_disp_q;
    logic [3:0] led_a, kbd_addr;
    logic [7:0] kbd_ram [0:15];
    logic       kbd_auto_inc, kbd_read_disp;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            kbd_addr      <= 4'd0;
            kbd_auto_inc  <= 1'b0;
            kbd_read_disp <= 1'b0;
            for (int k = 0; k < 16; k++) kbd_ram[k] <= 8'd0;
        end else begin
            if (wr_go && sel_kbd) begin
                if (ca[0]) begin
                    if (cdo[7:5] == 3'b010) begin
                        kbd_addr      <= cdo[3:0];
                        kbd_auto_inc  <= cdo[4];
                        kbd_read_disp <= 1'b1;
                    end else if (cdo[7:5] == 3'b100) begin
                        kbd_addr      <= cdo[3:0];
                        kbd_auto_inc  <= cdo[4];
                        kbd_read_disp <= 1'b0;
                    end else if (cdo[7:5] == 3'b110) begin
                        if (cdo[4]) begin
                            for (int k = 0; k < 16; k++) kbd_ram[k] <= 8'd0;
                        end
                    end
                end else begin
                    if (!kbd_read_disp) begin
                        kbd_ram[kbd_addr] <= cdo;
                        if (kbd_auto_inc) kbd_addr <= kbd_addr + 4'd1;
                    end
                end
            end
            if (rd_go && sel_kbd && !ca[0] && kbd_read_disp && kbd_auto_inc) begin
                kbd_addr <= kbd_addr + 4'd1;
            end
        end
    end

    assign kbd_dout   = ca[0] ? 8'h00 : (kbd_read_disp ? kbd_ram[kbd_addr] : dsw1);
    assign kbd_disp_q = kbd_ram[led_a];

    wire [7:0] wram_q;
    spram #( 11,8 ) wram_inst (
        .clk    ( clk_sys           ),
        .enable ( 1'b1              ),
        .addr   ( ca[10:0]          ),
        .din    ( cdo               ),
        .we     ( cpu_wr & sel_wram ),
        .dout   ( wram_q            )
    );

    wire [9:0] vram_a;
    wire [7:0] vram_cpu_q, vram_vid_q;
    dpram #( 11,8 ) vram_inst (
        .clk_a    ( clk_sys           ),
        .enable_a ( 1'b1              ),
        .we_a     ( cpu_wr & sel_vram ),
        .addr_a   ( ca[10:0]          ),
        .din_a    ( cdo               ),
        .dout_a   ( vram_cpu_q        ),
        .clk_b    ( clk_sys           ),
        .enable_b ( 1'b1              ),
        .we_b     ( 1'b0              ),
        .addr_b   ( {1'b0, vram_a}    ),
        .din_b    ( 8'h00             ),
        .dout_b   ( vram_vid_q        )
    );

    wire [8:0] pos_a;
    wire [7:0] pos_cpu_q, pos_vid_q;
    dpram #( 10,8 ) pos_ram_inst (
        .clk_a    ( clk_sys          ),
        .enable_a ( 1'b1             ),
        .we_a     ( cpu_wr & sel_pos ),
        .addr_a   ( ca[9:0]          ),
        .din_a    ( cdo              ),
        .dout_a   ( pos_cpu_q        ),
        .clk_b    ( clk_sys          ),
        .enable_b ( 1'b1             ),
        .we_b     ( 1'b0             ),
        .addr_b   ( pos_a            ),
        .din_b    ( 8'h00            ),
        .dout_b   ( pos_vid_q        )
    );

    wire [7:0] sp_ra, sp_wd, spr_cpu_q, spr_vid_q;
    wire       sp_we;
    wire [7:0] spr_cpu_addr = (core_mod == 2'd0) ? {1'b0, ca[7:4], ca[2:0]} : ca[7:0];
    dpram #( 8,8 ) spr_ram_inst (
        .clk_a    ( clk_sys          ),
        .enable_a ( 1'b1             ),
        .we_a     ( cpu_wr & sel_spr ),
        .addr_a   ( spr_cpu_addr     ),
        .din_a    ( cdo              ),
        .dout_a   ( spr_cpu_q        ),
        .clk_b    ( clk_sys          ),
        .enable_b ( 1'b1             ),
        .we_b     ( sp_we            ),
        .addr_b   ( sp_ra            ),
        .din_b    ( sp_wd            ),
        .dout_b   ( spr_vid_q        )
    );

    logic [7:0] in_mux;
    always_comb begin
        case (core_mod)
            2'd1, 2'd2: begin
                case (ca[1:0])
                    2'd0:    in_mux = in0;
                    2'd1:    in_mux = in1;
                    2'd2:    in_mux = dsw1;
                    default: in_mux = dsw2;
                endcase
            end
            default: in_mux = {in0[7:3], gear, pedal_g};
        endcase
    end

    always_comb begin
        if (intak)         cpu_di = 8'hFF;
        else if (sel_rom)  cpu_di = rom_dec;
        else if (sel_spr)  cpu_di = spr_cpu_q;
        else if (sel_pos)  cpu_di = pos_cpu_q;
        else if (sel_vram) cpu_di = vram_cpu_q;
        else if (sel_wram) cpu_di = wram_q;
        else if (sel_ppi)  cpu_di = ppi_q;
        else if (sel_kbd)  cpu_di = kbd_dout;
        else if (sel_in0)  cpu_di = in_mux;
        else if (sel_col)  cpu_di = {dsw3[7:4], collision[3:0]};
        else               cpu_di = 8'hFF;
    end

    wire [15:0] road_a, fgt_a;
    wire        spr_req;
    wire [24:0] spr_addr;
    logic       spr_rdy;
    logic [63:0] spr_q_lat;
    logic [4:0]  spr_cnt;
    logic [1:0]  spr_st;

    assign road_rom_addr = road_a;
    assign fgt_rom_addr  = fgt_a[11:0];

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            spr_st        <= 2'd0;
            spr_cnt       <= 5'd0;
            spr_rdy       <= 1'b0;
            spr_byte_addr <= 18'd0;
            spr_q_lat     <= 64'd0;
        end else begin
            spr_rdy <= 1'b0;
            case (spr_st)
                2'd0: if (spr_req) begin
                    spr_byte_addr <= spr_addr[17:0];
                    spr_cnt       <= 5'd0;
                    spr_st        <= 2'd1;
                end
                2'd1: if (spr_cnt == 5'd7) begin
                    spr_q_lat[31:0] <= spr_data;
                    spr_byte_addr   <= spr_addr[17:0] + 18'd4;
                    spr_cnt         <= 5'd0;
                    spr_st          <= 2'd2;
                end else begin
                    spr_cnt <= spr_cnt + 5'd1;
                end
                2'd2: if (spr_cnt == 5'd7) begin
                    spr_q_lat[63:32] <= spr_data;
                    spr_rdy          <= 1'b1;
                    spr_st           <= 2'd0;
                end else begin
                    spr_cnt <= spr_cnt + 5'd1;
                end
                default: spr_st <= 2'd0;
            endcase
        end
    end

    wire [3:0] vid_fbpla = (core_mod == 2'd1) ? ppi_a[0][3:0] : (core_mod == 2'd2) ? {1'b0, ppi_c[0][2:0]} : ppi_c[3][3:0];
    wire [3:0] vid_fbcol = (core_mod == 2'd1) ? ppi_c[0][3:0] : (core_mod == 2'd2) ? {1'b0, ppi_c[1][2:0]} : {1'b0, ppi_c[3][6:4]};
    wire [7:0] snd_ppi_a = (core_mod == 2'd0) ? ppi_a[2] : ppi_a[1];
    wire [7:0] snd_ppi_b = (core_mod == 2'd0) ? ppi_b[2] : ppi_b[1];
    wire [7:0] snd_ppi_c = (core_mod == 2'd0) ? ppi_c[2] : ppi_c[1];

    Turbo_Video video_system (
        .clk_sys    ( clk_sys       ),
        .reset      ( reset         ),
        .core_mod   ( core_mod      ),
        .div        ( div           ),
        .h          ( h             ),
        .v          ( v             ),
        .pix_ce     ( pix_ce        ),
        .opa        ( ppi_a[0]      ),
        .opb        ( ppi_b[0]      ),
        .opc        ( ppi_c[0]      ),
        .ipa        ( ppi_a[1]      ),
        .ipb        ( ppi_b[1]      ),
        .ipc        ( ppi_c[1]      ),
        .fbpla      ( vid_fbpla     ),
        .fbcol      ( vid_fbcol     ),
        .col_or     ( col_or        ),
        .road_a     ( road_a        ),
        .road_q     ( road_rom_data ),
        .vram_a     ( vram_a        ),
        .vram_q     ( vram_vid_q    ),
        .fgt_a      ( fgt_a         ),
        .fgt_q      ( fgt_rom_data  ),
        .pos_a      ( pos_a         ),
        .pos_q      ( pos_vid_q     ),
        .sp_ra      ( sp_ra         ),
        .sp_wd      ( sp_wd         ),
        .sp_we      ( sp_we         ),
        .sp_q       ( spr_vid_q     ),
        .spr_req    ( spr_req       ),
        .spr_addr   ( spr_addr      ),
        .spr_q      ( spr_q_lat     ),
        .spr_rdy    ( spr_rdy       ),
        .sub_we     ( sub_we        ),
        .sub_addr   ( sub_a         ),
        .sub_din    ( sub_do        ),
        .led_a      ( led_a         ),
        .disp_q     ( kbd_disp_q    ),
        .ioctl_wr   ( ioctl_wr      ),
        .ioctl_addr ( ioctl_addr    ),
        .ioctl_dout ( ioctl_dout    ),
        .hsync      ( hsync         ),
        .vsync      ( vsync         ),
        .hblank     ( hblank        ),
        .vblank     ( vblank        ),
        .video_r    ( video_r       ),
        .video_g    ( video_g       ),
        .video_b    ( video_b       )
    );

    Turbo_Audio audio_system (
        .clk_sys    ( clk_sys    ),
        .reset      ( reset      ),
        .core_mod   ( core_mod   ),
        .ppi2_a     ( snd_ppi_a  ),
        .ppi2_b     ( snd_ppi_b  ),
        .ppi2_c     ( snd_ppi_c  ),
        .outlatch   ( outlatch   ),
        .cockpit    ( dsw3[7]    ),
        .ioctl_wr   ( ioctl_wr   ),
        .ioctl_addr ( ioctl_addr ),
        .ioctl_dout ( ioctl_dout ),
        .audio_l    ( audio_l    ),
        .audio_r    ( audio_r    )
    );

endmodule

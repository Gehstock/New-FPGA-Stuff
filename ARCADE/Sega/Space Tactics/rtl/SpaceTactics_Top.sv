module SpaceTactics_Top (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic        pause,

    input  logic        rom_write_en,
    input  logic [24:0] rom_write_addr,
    input  logic  [7:0] rom_write_data,

    input  logic [47:0] io_ports_bus,
    input  logic        crt_flip,
    input  logic  [3:0] h_offset,
    input  logic  [3:0] v_offset,

    output logic        pixel_ce,
    output logic  [1:0] video_r,
    output logic  [1:0] video_g,
    output logic  [1:0] video_b,
    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [15:0] audio_pcm
);

    logic [3:0] pixel_div_cnt = 4'd0;
    logic [4:0] cpu_div_cnt   = 5'd0;
    logic [8:0] raster_h      = 9'd0;
    logic [8:0] raster_v      = 9'd0;
    wire        pixel_tick    = (pixel_div_cnt == 4'd8);
    wire        cpu_clk_en    = (cpu_div_cnt == 5'd23) && !pause;

    always_ff @(posedge clk_sys) begin
        pixel_div_cnt <= pixel_tick ? 4'd0 : (pixel_div_cnt + 4'd1);
        cpu_div_cnt   <= (cpu_div_cnt == 5'd23) ? 5'd0 : (cpu_div_cnt + 5'd1);
        if (pixel_tick) begin
            if (raster_h == 9'd327) begin
                raster_h <= 9'd0;
                raster_v <= (raster_v == 9'd261) ? 9'd0 : (raster_v + 9'd1);
            end else begin
                raster_h <= raster_h + 9'd1;
            end
        end
    end

    wire vblank_pulse = pixel_tick && (raster_h == 9'd327) && (raster_v == 9'd231);

    wire [15:0] cpu_addr;
    wire  [7:0] cpu_data_out, cpu_data_in;
    wire        cpu_wr_n, cpu_sync;
    logic [7:0] cpu_status_reg = 8'd0;
    logic       cpu_int_req    = 1'b0;

    T8080se #(
        .Mode    ( 2 ),
        .T2Write ( 0 )
    ) cpu_8080 (
        .RESET_n ( ~reset         ),
        .CLK     ( clk_sys        ),
        .CLKEN   ( cpu_clk_en     ),
        .READY   ( 1'b1           ),
        .HOLD    ( 1'b0           ),
        .INT     ( cpu_int_req    ),
        .INTE    (                ),
        .DBIN    (                ),
        .SYNC    ( cpu_sync       ),
        .VAIT    (                ),
        .HLDA    (                ),
        .WR_n    ( cpu_wr_n       ),
        .A       ( cpu_addr       ),
        .DI      ( cpu_data_in    ),
        .DO      ( cpu_data_out   )
    );

    wire sel_work_ram = (cpu_addr[15:11] == 5'b01000);
    wire sel_vram_b   = (cpu_addr[15:12] == 4'hB);
    wire sel_vram_d   = (cpu_addr[15:12] == 4'hD);
    wire sel_vram_e   = (cpu_addr[15:12] == 4'hE);
    wire sel_vram_f   = (cpu_addr[15:12] == 4'hF);
    wire cpu_mem_wr   = ~cpu_wr_n & ~cpu_status_reg[4];
    logic cpu_mem_wr_d = 1'b0;
    wire  io_write_stb = cpu_mem_wr & ~cpu_mem_wr_d;

    wire [7:0] io_port_in0 = io_ports_bus[7:0];
    wire [7:0] io_port_in1 = io_ports_bus[15:8];
    wire [7:0] io_port_in2 = io_ports_bus[23:16];
    wire [7:0] io_port_in3 = io_ports_bus[31:24];
    wire [7:0] io_port_inf = io_ports_bus[39:32];

    logic [7:0]        video_ctrl_latch = 8'd0;
    logic [7:0]        audio_ctrl_latch = 8'd0;
    logic [7:0]        scroll_y_layer_d = 8'd0;
    logic [7:0]        scroll_y_layer_e = 8'd0;
    logic [7:0]        scroll_y_layer_f = 8'd0;
    logic [3:0]        vblank_frame_cnt = 4'd0;
    logic              laser_ready      = 1'b1;
    logic              laser_hit_flag   = 1'b0;
    logic [8:0]        laser_progress   = 9'd0;
    logic [3:0]        laser_step_rate  = 4'd0;
    logic signed [8:0] aim_pos_y        = 9'sd0;
    logic signed [8:0] aim_pos_x        = 9'sd0;
    logic [15:0]       random_lfsr      = 16'hACE1;

    wire       thruster_on     = audio_ctrl_latch[6];
    wire [1:0] palette_bank    = video_ctrl_latch[7:6];
    wire       thruster_off_xy = !thruster_on && ((aim_pos_x != 9'sd0) || (aim_pos_y != 9'sd0));
    wire [8:0] laser_next_pos  = laser_progress + {5'd0, laser_step_rate};

    function automatic [3:0] decode_laser_rate(input [7:0] pattern);
        logic [2:0] edge_count;
        edge_count = 3'd0;
        for (int i = 0; i < 8; i++)
            if (pattern[i] && !pattern[(i + 1) % 8])
                edge_count = edge_count + 3'd1;
        case (edge_count)
            3'd0:    decode_laser_rate = 4'd0;
            3'd1:    decode_laser_rate = 4'd2;
            3'd2:    decode_laser_rate = 4'd4;
            3'd3:    decode_laser_rate = 4'd7;
            default: decode_laser_rate = 4'd9;
        endcase
    endfunction

    always_ff @(posedge clk_sys) begin
        random_lfsr  <= {random_lfsr[14:0], random_lfsr[15] ^ random_lfsr[13] ^ random_lfsr[12] ^ random_lfsr[10]};
        cpu_mem_wr_d <= cpu_mem_wr;
        if (reset) begin
            cpu_status_reg   <= 8'd0;
            cpu_int_req      <= 1'b0;
            video_ctrl_latch <= 8'd0;
            audio_ctrl_latch <= 8'd0;
            scroll_y_layer_d <= 8'd0;
            scroll_y_layer_e <= 8'd0;
            scroll_y_layer_f <= 8'd0;
            vblank_frame_cnt <= 4'd0;
            laser_ready      <= 1'b1;
            laser_hit_flag   <= 1'b0;
            laser_progress   <= 9'd0;
            laser_step_rate  <= 4'd0;
            aim_pos_y        <= 9'sd0;
            aim_pos_x        <= 9'sd0;
        end else begin
            if (cpu_clk_en && cpu_sync)
                cpu_status_reg <= cpu_data_out;
            if (cpu_clk_en && cpu_sync && cpu_data_out[0])
                cpu_int_req <= 1'b0;

            if (io_write_stb && (cpu_addr[15:12] == 4'h6)) begin
                case (cpu_addr[7:4])
                    4'h0: video_ctrl_latch[cpu_addr[2:0]] <= cpu_data_out[0];
                    4'h1: audio_ctrl_latch[cpu_addr[2:0]] <= cpu_data_out[0];
                    4'h3: laser_step_rate                 <= decode_laser_rate(cpu_data_out);
                    4'h4: laser_ready                     <= 1'b0;
                    4'h5: laser_hit_flag                  <= 1'b0;
                    default: ;
                endcase
            end

            if (io_write_stb && (cpu_addr[15:12] == 4'h8) && cpu_data_out[0]) begin
                case (cpu_addr[10:8])
                    3'd4: scroll_y_layer_d <= cpu_addr[7:0];
                    3'd5: scroll_y_layer_e <= cpu_addr[7:0];
                    3'd6: scroll_y_layer_f <= cpu_addr[7:0];
                    default: ;
                endcase
            end

            if (vblank_pulse) begin
                cpu_int_req      <= 1'b1;
                vblank_frame_cnt <= vblank_frame_cnt + 4'd1;
                if (!laser_ready) begin
                    if (((laser_progress < 9'h08B) && (laser_next_pos >= 9'h08B)) ||
                        ((laser_progress < 9'h0CA) && (laser_next_pos >= 9'h0CA)))
                        laser_hit_flag <= 1'b1;
                    if (laser_next_pos >= 9'h100) begin
                        laser_progress <= 9'd0;
                        laser_ready    <= 1'b1;
                    end else begin
                        laser_progress <= laser_next_pos;
                    end
                end
                if (thruster_on) begin
                    if (!io_port_inf[0])
                        aim_pos_y <= (aim_pos_y > -9'sd126) ? (aim_pos_y - 9'sd2) : -9'sd128;
                    if (!io_port_inf[1])
                        aim_pos_y <= (aim_pos_y < 9'sd125)  ? (aim_pos_y + 9'sd2) : 9'sd127;
                    if (!io_port_in3[5])
                        aim_pos_x <= (aim_pos_x < 9'sd125)  ? (aim_pos_x + 9'sd2) : 9'sd127;
                    if (!io_port_in3[6])
                        aim_pos_x <= (aim_pos_x > -9'sd126) ? (aim_pos_x - 9'sd2) : -9'sd128;
                end else begin
                    if (aim_pos_x > 9'sd0)
                        aim_pos_x <= aim_pos_x - 9'sd1;
                    else if (aim_pos_x < 9'sd0)
                        aim_pos_x <= aim_pos_x + 9'sd1;
                    if (aim_pos_y > 9'sd0)
                        aim_pos_y <= aim_pos_y - 9'sd1;
                    else if (aim_pos_y < 9'sd0)
                        aim_pos_y <= aim_pos_y + 9'sd1;
                end
            end
        end
    end

    wire        wr_program_rom = rom_write_en && (rom_write_addr < 25'h003000);
    wire        wr_laser_rom   = rom_write_en && (rom_write_addr[15:11] == 5'b00110);
    wire  [8:0] laser_row_off  = raster_v - 9'd233;
    wire  [2:0] laser_row_idx  = laser_row_off[2:0];
    wire  [7:0] program_rom_q, laser_rom_q, work_ram_q;
    wire  [7:0] vram_rdata_b, vram_rdata_d, vram_rdata_e, vram_rdata_f;
    wire [11:0] vram_raddr_b, vram_raddr_d, vram_raddr_e, vram_raddr_f;

    dpram #( 14, 8 ) rom_program (
        .clk_a    ( clk_sys              ),
        .enable_a ( 1'b1                 ),
        .we_a     ( wr_program_rom       ),
        .addr_a   ( rom_write_addr[13:0] ),
        .din_a    ( rom_write_data       ),
        .dout_a   (                      ),
        .clk_b    ( clk_sys              ),
        .enable_b ( 1'b1                 ),
        .we_b     ( 1'b0                 ),
        .addr_b   ( cpu_addr[13:0]       ),
        .din_b    ( 8'd0                 ),
        .dout_b   ( program_rom_q        )
    );

    dpram #( 11, 8 ) rom_laser_beam (
        .clk_a    ( clk_sys                                                  ),
        .enable_a ( 1'b1                                                     ),
        .we_a     ( wr_laser_rom                                             ),
        .addr_a   ( rom_write_addr[10:0]                                     ),
        .din_a    ( rom_write_data                                           ),
        .dout_a   (                                                          ),
        .clk_b    ( clk_sys                                                  ),
        .enable_b ( 1'b1                                                     ),
        .we_b     ( 1'b0                                                     ),
        .addr_b   ( {laser_row_idx[0], laser_row_idx[2:1], laser_progress[7:0]} ),
        .din_b    ( 8'd0                                                     ),
        .dout_b   ( laser_rom_q                                              )
    );

    logic [63:0] laser_beam_mask = 64'd0;
    always_ff @(posedge clk_sys) begin
        if (pixel_tick && (raster_h == 9'd300) && (raster_v >= 9'd233) && (raster_v < 9'd241))
            laser_beam_mask[{laser_row_idx, 3'd0} +: 8] <= laser_rom_q;
    end

    dpram #( 8, 8 ) ram_scratchpad (
        .clk_a    ( clk_sys                 ),
        .enable_a ( 1'b1                    ),
        .we_a     ( cpu_mem_wr & sel_work_ram ),
        .addr_a   ( cpu_addr[7:0]           ),
        .din_a    ( cpu_data_out            ),
        .dout_a   ( work_ram_q              ),
        .clk_b    ( clk_sys                 ),
        .enable_b ( 1'b0                    ),
        .we_b     ( 1'b0                    ),
        .addr_b   ( 8'd0                    ),
        .din_b    ( 8'd0                    ),
        .dout_b   (                         )
    );

    wire [7:0] cpu_vram_rdata_b, cpu_vram_rdata_d, cpu_vram_rdata_e, cpu_vram_rdata_f;

    dpram #( 12, 8 ) ram_video_layer_b (
        .clk_a    ( clk_sys               ),
        .enable_a ( 1'b1                  ),
        .we_a     ( cpu_mem_wr & sel_vram_b ),
        .addr_a   ( cpu_addr[11:0]        ),
        .din_a    ( cpu_data_out          ),
        .dout_a   ( cpu_vram_rdata_b      ),
        .clk_b    ( clk_sys               ),
        .enable_b ( 1'b1                  ),
        .we_b     ( 1'b0                  ),
        .addr_b   ( vram_raddr_b          ),
        .din_b    ( 8'd0                  ),
        .dout_b   ( vram_rdata_b          )
    );

    dpram #( 12, 8 ) ram_video_layer_d (
        .clk_a    ( clk_sys               ),
        .enable_a ( 1'b1                  ),
        .we_a     ( cpu_mem_wr & sel_vram_d ),
        .addr_a   ( cpu_addr[11:0]        ),
        .din_a    ( cpu_data_out          ),
        .dout_a   ( cpu_vram_rdata_d      ),
        .clk_b    ( clk_sys               ),
        .enable_b ( 1'b1                  ),
        .we_b     ( 1'b0                  ),
        .addr_b   ( vram_raddr_d          ),
        .din_b    ( 8'd0                  ),
        .dout_b   ( vram_rdata_d          )
    );

    dpram #( 12, 8 ) ram_video_layer_e (
        .clk_a    ( clk_sys               ),
        .enable_a ( 1'b1                  ),
        .we_a     ( cpu_mem_wr & sel_vram_e ),
        .addr_a   ( cpu_addr[11:0]        ),
        .din_a    ( cpu_data_out          ),
        .dout_a   ( cpu_vram_rdata_e      ),
        .clk_b    ( clk_sys               ),
        .enable_b ( 1'b1                  ),
        .we_b     ( 1'b0                  ),
        .addr_b   ( vram_raddr_e          ),
        .din_b    ( 8'd0                  ),
        .dout_b   ( vram_rdata_e          )
    );

    dpram #( 12, 8 ) ram_video_layer_f (
        .clk_a    ( clk_sys               ),
        .enable_a ( 1'b1                  ),
        .we_a     ( cpu_mem_wr & sel_vram_f ),
        .addr_a   ( cpu_addr[11:0]        ),
        .din_a    ( cpu_data_out          ),
        .dout_a   ( cpu_vram_rdata_f      ),
        .clk_b    ( clk_sys               ),
        .enable_b ( 1'b1                  ),
        .we_b     ( 1'b0                  ),
        .addr_b   ( vram_raddr_f          ),
        .din_b    ( 8'd0                  ),
        .dout_b   ( vram_rdata_f          )
    );

    logic [7:0] cpu_data_in_mux;
    always_comb begin
        case (cpu_addr[15:12])
            4'h0, 4'h1, 4'h2: cpu_data_in_mux = program_rom_q;
            4'h4:             cpu_data_in_mux = work_ram_q;
            4'h5:             cpu_data_in_mux = {thruster_off_xy, io_port_in0[6:0]};
            4'h6:             cpu_data_in_mux = io_port_in1;
            4'h7:             cpu_data_in_mux = {io_port_in2[7:4], vblank_frame_cnt[3], random_lfsr[2:0]};
            4'h8:             cpu_data_in_mux = {~laser_hit_flag, io_port_in3[6:2], laser_ready, io_port_in3[0]};
            4'h9:             cpu_data_in_mux = 8'h70 - aim_pos_y[7:0];
            4'hA:             cpu_data_in_mux = aim_pos_x[7:0] + 8'h88;
            4'hB:             cpu_data_in_mux = cpu_vram_rdata_b;
            4'hD:             cpu_data_in_mux = cpu_vram_rdata_d;
            4'hE:             cpu_data_in_mux = cpu_vram_rdata_e;
            4'hF:             cpu_data_in_mux = cpu_vram_rdata_f;
            default:          cpu_data_in_mux = 8'h00;
        endcase
    end
    assign cpu_data_in = cpu_status_reg[0] ? 8'hFF : cpu_data_in_mux;

    SpaceTactics_Video video_inst (
        .clk_sys          ( clk_sys          ),
        .reset            ( reset            ),
        .pixel_div_cnt    ( pixel_div_cnt    ),
        .pixel_tick       ( pixel_tick       ),
        .rom_write_en     ( rom_write_en     ),
        .rom_write_addr   ( rom_write_addr   ),
        .rom_write_data   ( rom_write_data   ),
        .raster_h         ( raster_h         ),
        .raster_v         ( raster_v         ),
        .crt_flip         ( crt_flip         ),
        .h_offset         ( h_offset         ),
        .v_offset         ( v_offset         ),
        .palette_bank     ( palette_bank     ),
        .thruster_on      ( thruster_on      ),
        .aim_pos_x        ( aim_pos_x        ),
        .aim_pos_y        ( aim_pos_y        ),
        .scroll_y_layer_d ( scroll_y_layer_d ),
        .scroll_y_layer_e ( scroll_y_layer_e ),
        .scroll_y_layer_f ( scroll_y_layer_f ),
        .laser_beam_mask  ( laser_beam_mask  ),
        .vram_raddr_b     ( vram_raddr_b     ),
        .vram_raddr_d     ( vram_raddr_d     ),
        .vram_raddr_e     ( vram_raddr_e     ),
        .vram_raddr_f     ( vram_raddr_f     ),
        .vram_rdata_b     ( vram_rdata_b     ),
        .vram_rdata_d     ( vram_rdata_d     ),
        .vram_rdata_e     ( vram_rdata_e     ),
        .vram_rdata_f     ( vram_rdata_f     ),
        .pixel_ce         ( pixel_ce         ),
        .video_r          ( video_r          ),
        .video_g          ( video_g          ),
        .video_b          ( video_b          ),
        .hsync            ( hsync            ),
        .vsync            ( vsync            ),
        .hblank           ( hblank           ),
        .vblank           ( vblank           )
    );

//    SpaceTactics_Sound sound_inst (
//        .clk_sys          ( clk_sys           ),
//        .reset            ( reset             ),
//        .vblank_pulse     ( vblank_pulse      ),
//        .cpu_addr         ( cpu_addr          ),
//        .cpu_mem_wr       ( cpu_mem_wr        ),
//        .audio_ctrl_latch ( audio_ctrl_latch  ),
//        .laser_beam_mask  ( laser_beam_mask   ),
//        .laser_far_bit    ( laser_progress[7] ),
//        .audio_pcm        ( audio_pcm         )
//    );

endmodule

module RollRace_Top (
    input  logic        clk_sys,
    input  logic        reset,

    input  logic        ioctl_clk,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [7:0]  p1_in,
    input  logic [7:0]  p2_in,
    input  logic [7:0]  sys_in,
    input  logic [7:0]  dsw1_in,
    input  logic [7:0]  dsw2_in,

    output logic [15:0] main_rom_addr,
    input  logic [7:0]  main_rom_data,

    output logic [17:0] tile_rom_addr,
    input  logic [7:0]  tile_rom_data,

    output logic [14:0] road_lay_addr,
    input  logic [7:0]  road_lay_data,

    output logic [16:0] sp_rom_addr,
    input  logic [7:0]  sp_rom_data_0,
    input  logic [7:0]  sp_rom_data_1,
    input  logic [7:0]  sp_rom_data_2,

    output logic        hsync,
    output logic        vsync,
    output logic        hblank,
    output logic        vblank,
    output logic [3:0]  r,
    output logic [3:0]  g,
    output logic [3:0]  b,

    output logic signed [15:0] audio_l,
    output logic signed [15:0] audio_r
);

    logic [3:0] div16;
    logic       cen_video;
    logic       cen_cpu;
    logic       cen_snd;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            div16 <= 4'd0;
        end else begin
            div16 <= div16 + 4'd1;
        end
    end

    assign cen_video = (div16[1:0] == 2'd3);
    assign cen_cpu   = (div16[2:0] == 3'd7);
    assign cen_snd   = (div16 == 4'd15);

    logic [15:0] m_addr;
    logic [7:0]  m_dout;
    logic [7:0]  m_din;
    logic        m_mreq_n;
    logic        m_iorq_n;
    logic        m_rd_n;
    logic        m_wr_n;
    logic        m_m1_n;
    logic        m_nmi_n;

    logic [7:0]  mainlatch;
    logic        nmi_mask;
    logic        vblank_d;

    assign nmi_mask = mainlatch[1];

    logic vblank_edge;
    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            vblank_d    <= 1'b0;
            vblank_edge <= 1'b0;
            m_nmi_n     <= 1'b1;
        end else begin
            vblank_d <= vblank;
            if (!vblank_d && vblank && nmi_mask) begin
                vblank_edge <= 1'b1;
            end
            if (cen_cpu) begin
                if (vblank_edge) begin
                    m_nmi_n     <= 1'b0;
                    vblank_edge <= 1'b0;
                end else begin
                    m_nmi_n <= 1'b1;
                end
            end
        end
    end


    T80s #(
        .Mode    ( 0 ),
        .T2Write ( 1 ),
        .IOWait  ( 1 )
    ) main_cpu (
        .RESET_n ( ~reset   ),
        .CLK     ( clk_sys  ),
        .CEN     ( cen_cpu  ),
        .WAIT_n  ( 1'b1     ),
        .INT_n   ( 1'b1     ),
        .NMI_n   ( m_nmi_n  ),
        .BUSRQ_n ( 1'b1     ),
        .M1_n    ( m_m1_n   ),
        .MREQ_n  ( m_mreq_n ),
        .IORQ_n  ( m_iorq_n ),
        .RD_n    ( m_rd_n   ),
        .WR_n    ( m_wr_n   ),
        .RFSH_n  (),
        .HALT_n  (),
        .BUSAK_n (),
        .A       ( m_addr   ),
        .DI      ( m_din    ),
        .DO      ( m_dout   )
    );

    assign main_rom_addr = m_addr;

    logic work_ram_cs, vram_cs, cram_cs, spram_cs;
    assign work_ram_cs = !m_mreq_n && (m_addr[15:12] == 4'hC);
    assign vram_cs     = !m_mreq_n && (m_addr[15:10] == 6'b111000);
    assign cram_cs     = !m_mreq_n && (m_addr[15:7]  == 9'b111001000);
    assign spram_cs    = !m_mreq_n && (m_addr[15:8]  == 8'hF0);

    logic [7:0] work_ram_q;
    logic [7:0] vram_q;
    logic [7:0] cram_q;
    logic [7:0] spram_q;

    spram #(12, 8) work_ram (
        .clk    ( clk_sys                           ),
        .enable ( work_ram_cs                       ),
        .we     ( work_ram_cs && !m_wr_n),
        .addr   ( m_addr[11:0]                      ),
        .din    ( m_dout                            ),
        .dout   ( work_ram_q                        )
    );

    logic [4:0] bkgpage;
    logic       bkgflip;
    logic [7:0] bkgpen;
    logic [7:0] bkgcol;
    logic       flipy;
    logic [7:0] soundlatch_din;
    logic       soundlatch_wr;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            mainlatch      <= 8'd0;
            bkgpage        <= 5'd0;
            bkgflip        <= 1'b0;
            bkgpen         <= 8'd0;
            bkgcol         <= 8'd0;
            flipy          <= 1'b0;
            soundlatch_din <= 8'd0;
            soundlatch_wr  <= 1'b0;
        end else begin
            soundlatch_wr <= 1'b0;

            if (cen_cpu && !m_mreq_n && !m_wr_n) begin
                if (m_addr == 16'hE800) begin
                    soundlatch_din <= m_dout;
                    soundlatch_wr  <= 1'b1;
                end else if (m_addr == 16'hF400) begin
                    bkgcol <= m_dout;
                end else if (m_addr == 16'hF801) begin
                    bkgpen <= m_dout;
                end else if (m_addr == 16'hF802) begin
                    bkgpage <= m_dout[4:0];
                    bkgflip <= m_dout[7];
                end else if (m_addr == 16'hF803) begin
                    flipy <= m_dout[0];
                end else if (m_addr[15:3] == 13'b1111110000000) begin
                    mainlatch[m_addr[2:0]] <= m_dout[0];
                end
            end
        end
    end

    always_comb begin
        m_din = 8'hFF;
        if (!m_mreq_n && !m_rd_n) begin
            if (m_addr <= 16'h9FFF)         m_din = main_rom_data;
            else if (work_ram_cs)           m_din = work_ram_q;
            else if (m_addr == 16'hD806)    m_din = 8'h00;
            else if (m_addr == 16'hD900)    m_din = 8'h51;
            else if (vram_cs)               m_din = vram_q;
            else if (cram_cs)               m_din = cram_q;
            else if (spram_cs)              m_din = spram_q;
            else if (m_addr == 16'hF800)    m_din = p1_in;
            else if (m_addr == 16'hF801)    m_din = p2_in;
            else if (m_addr == 16'hF802)    m_din = sys_in;
            else if (m_addr == 16'hF804)    m_din = dsw1_in;
            else if (m_addr == 16'hF805)    m_din = dsw2_in;
        end
    end

    RollRace_Video video_inst (
        .clk_sys        ( clk_sys                         ),
        .cen_video      ( cen_video                       ),
        .reset          ( reset                           ),
        .ioctl_clk      ( ioctl_clk                       ),
        .ioctl_downl    ( ioctl_downl                     ),
        .ioctl_wr       ( ioctl_wr                        ),
        .ioctl_addr     ( ioctl_addr                      ),
        .ioctl_dout     ( ioctl_dout                      ),
        .vram_addr      ( m_addr[9:0]                     ),
        .vram_din       ( m_dout                          ),
        .vram_we        ( vram_cs && !m_wr_n   ),
        .vram_dout      ( vram_q                          ),
        .cram_addr      ( m_addr[6:0]                     ),
        .cram_din       ( m_dout                          ),
        .cram_we        ( cram_cs && !m_wr_n   ),
        .cram_dout      ( cram_q                          ),
        .spriteram_addr ( m_addr[7:0]                     ),
        .spriteram_din  ( m_dout                          ),
        .spriteram_we   ( spram_cs && !m_wr_n  ),
        .spriteram_dout ( spram_q                         ),
        .bkgpage        ( bkgpage                         ),
        .bkgflip        ( bkgflip                         ),
        .chrbank        ( mainlatch[5:4]                  ),
        .bkgpen         ( bkgpen                          ),
        .bkgcol         ( bkgcol                          ),
        .flipy          ( flipy                           ),
        .flipx          ( mainlatch[0]                    ),
        .spritebank     ( mainlatch[6]                    ),
        .tile_rom_addr  ( tile_rom_addr                   ),
        .tile_rom_data  ( tile_rom_data                   ),
        .road_lay_addr  ( road_lay_addr                   ),
        .road_lay_data  ( road_lay_data                   ),
        .sp_rom_addr    ( sp_rom_addr                     ),
        .sp_rom_data_0  ( sp_rom_data_0                   ),
        .sp_rom_data_1  ( sp_rom_data_1                   ),
        .sp_rom_data_2  ( sp_rom_data_2                   ),
        .hsync          ( hsync                           ),
        .vsync          ( vsync                           ),
        .hblank         ( hblank                          ),
        .vblank         ( vblank                          ),
        .r              ( r                               ),
        .g              ( g                               ),
        .b              ( b                               )
    );
	 
    logic [15:0] ec_active;
    logic [15:0] ec_wr;
    logic        ec_cs_wr;
    logic        ec_cs_wr_d;

    assign ec_cs_wr = !m_mreq_n && !m_wr_n && (m_addr[15:4] == 12'hEC0);

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            ec_active  <= 16'd0;
            ec_wr      <= 16'd0;
            ec_cs_wr_d <= 1'b0;
        end else begin
            ec_cs_wr_d <= ec_cs_wr;
            ec_wr      <= 16'd0;
            if (!ec_cs_wr_d && ec_cs_wr) begin
                ec_active[m_addr[3:0]] <= (m_dout != 8'h00);
                if (m_dout != 8'h00) begin
                    ec_wr[m_addr[3:0]] <= 1'b1;
                end
            end
        end
    end


    RollRace_Audio audio_inst (
        .clk_sys        ( clk_sys        ),
        .cen_snd        ( cen_snd        ),
        .reset          ( reset          ),
        .ioctl_clk      ( ioctl_clk      ),
        .ioctl_downl    ( ioctl_downl    ),
        .ioctl_wr       ( ioctl_wr       ),
        .ioctl_addr     ( ioctl_addr     ),
        .ioctl_dout     ( ioctl_dout     ),
        .soundlatch_din ( soundlatch_din ),
        .soundlatch_wr  ( soundlatch_wr  ),
        .ec_active      ( ec_active      ),
		  .ec_wr				( ec_wr          ),
        .audio_l        ( audio_l        ),
        .audio_r        ( audio_r        )
    );



endmodule

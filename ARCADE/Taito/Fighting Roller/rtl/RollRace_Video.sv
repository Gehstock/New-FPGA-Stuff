module RollRace_Video (
    input  logic        clk_sys,
    input  logic        cen_video,
    input  logic        reset,

    input  logic        ioctl_clk,
    input  logic        ioctl_downl,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    input  logic [9:0]  vram_addr,
    input  logic [7:0]  vram_din,
    input  logic        vram_we,
    output logic [7:0]  vram_dout,

    input  logic [6:0]  cram_addr,
    input  logic [7:0]  cram_din,
    input  logic        cram_we,
    output logic [7:0]  cram_dout,

    input  logic [7:0]  spriteram_addr,
    input  logic [7:0]  spriteram_din,
    input  logic        spriteram_we,
    output logic [7:0]  spriteram_dout,

    input  logic [4:0]  bkgpage,
    input  logic        bkgflip,
    input  logic [1:0]  chrbank,
    input  logic [7:0]  bkgpen,
    input  logic [7:0]  bkgcol,
    input  logic        flipy,
    input  logic        flipx,
    input  logic        spritebank,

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
    output logic [3:0]  b
);

    logic [8:0] hcnt;
    logic [8:0] vcnt;

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            hcnt <= 9'd0;
            vcnt <= 9'd0;
        end else if (cen_video) begin
            if (hcnt == 9'd383) begin
                hcnt <= 9'd0;
                if (vcnt == 9'd263) begin
                    vcnt <= 9'd0;
                end else begin
                    vcnt <= vcnt + 9'd1;
                end
            end else begin
                hcnt <= hcnt + 9'd1;
            end
        end
    end

    assign hsync  = (hcnt >= 9'd288) && (hcnt < 9'd320);
    assign vsync  = (vcnt >= 9'd248) && (vcnt < 9'd256);
	 assign hblank = (hcnt >= 9'd264);
    assign vblank = (vcnt < 9'd16) || (vcnt >= 9'd240);

    logic [7:0] x_pos;
    logic [7:0] y_pos;
    assign x_pos = hcnt[7:0];
    assign y_pos = vcnt[7:0];

    logic [7:0] fg_out;
    logic [7:0] bg_out;
    logic [7:0] sp_out;

  RollRace_Tiles tiles_inst (
      .clk_sys       ( clk_sys       ),
      .cen_video     ( cen_video     ),
      .ioctl_clk     ( ioctl_clk     ),
      .ioctl_downl   ( ioctl_downl   ),
      .ioctl_wr      ( ioctl_wr      ),
      .ioctl_addr    ( ioctl_addr    ),
      .ioctl_dout    ( ioctl_dout    ),
      .vram_addr     ( vram_addr     ),
      .vram_din      ( vram_din      ),
      .vram_we       ( vram_we       ),
      .vram_dout     ( vram_dout     ),
      .cram_addr     ( cram_addr     ),
      .cram_din      ( cram_din      ),
      .cram_we       ( cram_we       ),
      .cram_dout     ( cram_dout     ),
      .hcnt          ( hcnt          ),
      .x_pos         ( x_pos         ),
      .y_pos         ( y_pos         ),
      .bkgpage       ( bkgpage       ),
      .bkgflip       ( bkgflip       ),
      .chrbank       ( chrbank       ),
      .bkgcol        ( bkgcol        ),
      .flipy         ( flipy         ),
      .flipx         ( flipx         ),
      .tile_rom_addr ( tile_rom_addr ),
      .tile_rom_data ( tile_rom_data ),
      .road_lay_addr ( road_lay_addr ),
      .road_lay_data ( road_lay_data ),
      .fg_out        ( fg_out        ),
      .bg_out        ( bg_out        )
  );


    RollRace_Sprites sprites_inst (
        .clk_sys        ( clk_sys        ),
        .cen_video      ( cen_video      ),
        .reset          ( reset          ),
        .spriteram_addr ( spriteram_addr ),
        .spriteram_din  ( spriteram_din  ),
        .spriteram_we   ( spriteram_we   ),
        .spriteram_dout ( spriteram_dout ),
        .hcnt           ( hcnt           ),
        .x_pos          ( x_pos          ),
        .y_pos          ( y_pos          ),
        .hblank         ( hblank         ),
        .flipy          ( flipy          ),
        .flipx          ( flipx          ),
        .spritebank     ( spritebank     ),
        .sp_rom_addr    ( sp_rom_addr    ),
        .sp_rom_data_0  ( sp_rom_data_0  ),
        .sp_rom_data_1  ( sp_rom_data_1  ),
        .sp_rom_data_2  ( sp_rom_data_2  ),
        .sp_out         ( sp_out         )
    );

    logic [7:0] final_pen;
    always_comb begin
        if (fg_out[2:0] != 3'd0) begin
            final_pen = fg_out;
        end else if (sp_out[2:0] != 3'd0) begin
            final_pen = sp_out;
        end else if (bg_out[2:0] != 3'd0) begin
            final_pen = bg_out;
        end else begin
            final_pen = bkgpen;
        end
    end

    logic prom_r_we, prom_g_we, prom_b_we;
    assign prom_r_we = ioctl_downl && ioctl_wr && (ioctl_addr >= 25'h1E000 && ioctl_addr < 25'h1E100);
    assign prom_g_we = ioctl_downl && ioctl_wr && (ioctl_addr >= 25'h1E100 && ioctl_addr < 25'h1E200);
    assign prom_b_we = ioctl_downl && ioctl_wr && (ioctl_addr >= 25'h1E200 && ioctl_addr < 25'h1E300);

    logic [7:0] prom_r_q, prom_g_q, prom_b_q;

    dpram #(8, 8) prom_r (
        .clk_a    ( ioctl_clk       ),
        .enable_a ( 1'b1            ),
        .we_a     ( prom_r_we       ),
        .addr_a   ( ioctl_addr[7:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( final_pen       ),
        .din_b    ( 8'd0            ),
        .dout_b   ( prom_r_q        )
    );

    dpram #(8, 8) prom_g (
        .clk_a    ( ioctl_clk       ),
        .enable_a ( 1'b1            ),
        .we_a     ( prom_g_we       ),
        .addr_a   ( ioctl_addr[7:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( final_pen       ),
        .din_b    ( 8'd0            ),
        .dout_b   ( prom_g_q        )
    );

    dpram #(8, 8) prom_b (
        .clk_a    ( ioctl_clk       ),
        .enable_a ( 1'b1            ),
        .we_a     ( prom_b_we       ),
        .addr_a   ( ioctl_addr[7:0] ),
        .din_a    ( ioctl_dout      ),
        .dout_a   (),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( final_pen       ),
        .din_b    ( 8'd0            ),
        .dout_b   ( prom_b_q        )
    );

    function automatic [3:0] prom_to_4bit(input [3:0] p);
        logic [7:0] val;
        begin
            val = (p[0] ? 8'h0e : 8'h00) +
                  (p[1] ? 8'h1f : 8'h00) +
                  (p[2] ? 8'h42 : 8'h00) +
                  (p[3] ? 8'h90 : 8'h00);
            prom_to_4bit = val[7:4];
        end
    endfunction

    logic hblank_d, vblank_d;
    always_ff @(posedge clk_sys) begin
        if (cen_video) begin
            hblank_d <= hblank;
            vblank_d <= vblank;
        end
    end

    always_comb begin
        if (hblank_d || vblank_d) begin
            r = 4'd0;
            g = 4'd0;
            b = 4'd0;
        end else begin
            r = prom_to_4bit(prom_r_q[3:0]);
            g = prom_to_4bit(prom_g_q[3:0]);
            b = prom_to_4bit(prom_b_q[3:0]);
        end
    end
	 
endmodule

module Buck_BG (
    input  logic        clk_sys,
    input  logic        reset,
    input  logic [8:0]  h,
    input  logic [8:0]  v,
    input  logic        pix_ce,

    input  logic [5:0]  mov,
    input  logic [2:0]  fchg,
    input  logic [2:0]  obch,

    input  logic        sub_we,
    input  logic [15:0] sub_addr,
    input  logic [7:0]  sub_din,

    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,

    output logic [14:0] bg_rgb,
    output logic        bg_prio
);

    wire        bg_rom_wr   = ioctl_wr && (ioctl_addr >= 25'h00A000) && (ioctl_addr < 25'h00C000);
    wire [12:0] bg_rom_addr = {mov[4:0], v[7:0]};
    wire  [7:0] bg_rom_q;

    dpram #( 13, 8 ) bg_rom_inst (
        .clk_a    ( clk_sys          ),
        .enable_a ( 1'b1             ),
        .we_a     ( bg_rom_wr        ),
        .addr_a   ( ioctl_addr[12:0] ),
        .din_a    ( ioctl_dout       ),
        .dout_a   (                  ),
        .clk_b    ( clk_sys          ),
        .enable_b ( 1'b1             ),
        .we_b     ( 1'b0             ),
        .addr_b   ( bg_rom_addr      ),
        .din_b    ( 8'd0             ),
        .dout_b   ( bg_rom_q         )
    );

    logic        sub_wr_d;
    logic [12:0] bm_a;
    logic  [2:0] bm_bit;
    logic        bm_val, bm_we;
    logic  [1:0] bm_st;
    wire   [7:0] bm_q;

    wire s_wr_go = sub_we && !sub_wr_d && (sub_addr < 16'hE000);

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            sub_wr_d <= 1'b0;
            bm_st    <= 2'd0;
            bm_we    <= 1'b0;
            bm_a     <= 13'd0;
            bm_bit   <= 3'd0;
            bm_val   <= 1'b0;
        end else begin
            sub_wr_d <= sub_we;
            bm_we    <= 1'b0;
            case (bm_st)
                2'd0: if (s_wr_go) begin
                    bm_a   <= sub_addr[15:3];
                    bm_bit <= sub_addr[2:0];
                    bm_val <= sub_din[0];
                    bm_st  <= 2'd1;
                end
                2'd1: bm_st <= 2'd2;
                default: begin
                    bm_we <= 1'b1;
                    bm_st <= 2'd0;
                end
            endcase
        end
    end

    logic [7:0] bm_wd;
    always_comb begin
        bm_wd         = bm_q;
        bm_wd[bm_bit] = bm_val;
    end

    wire [7:0] star_byte;

    dpram #( 13, 8 ) star_bmp_inst (
        .clk_a    ( clk_sys         ),
        .enable_a ( 1'b1            ),
        .we_a     ( bm_we           ),
        .addr_a   ( bm_a            ),
        .din_a    ( bm_wd           ),
        .dout_a   ( bm_q            ),
        .clk_b    ( clk_sys         ),
        .enable_b ( 1'b1            ),
        .we_b     ( 1'b0            ),
        .addr_b   ( {v[7:0], h[7:3]} ),
        .din_b    ( 8'd0            ),
        .dout_b   ( star_byte       )
    );

    always_ff @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            bg_rgb  <= 15'd0;
            bg_prio <= 1'b0;
        end else if (pix_ce) begin
            bg_prio <= star_byte[h[2:0]];
            bg_rgb  <= {7'd0, bg_rom_q};
        end
    end

endmodule

module bking3_subpcb (
    input  logic        clk,
    input  logic        cen_mcu,
    input  logic        rst_n,
    input  logic        ioctl_clk,
    input  logic        ioctl_wr,
    input  logic [24:0] ioctl_addr,
    input  logic [7:0]  ioctl_dout,
    input  logic        mcu_data_wr,
    input  logic        mcu_data_rd,
    input  logic [7:0]  z80_dout,
    output logic [7:0]  mcu_data_out,
    output logic [7:0]  mcu_status_out,
    input  logic        addr_h_wr,
    input  logic        addr_l_wr,
    output logic [7:0]  ext_rom_out
);

    logic [7:0]  pa_in, pa_out, pa_ddr;
    logic [7:0]  pb_in, pb_out, pb_ddr;
    logic [3:0]  pc_in, pc_out, pc_ddr;
    logic [10:0] mcu_rom_addr;
    logic [7:0]  mcu_rom_data;

    logic        mcu_rom_we;
    logic [10:0] mcu_rom_wr_addr;

    always_comb begin
        mcu_rom_we      = 1'b0;
        mcu_rom_wr_addr = 11'd0;
        if (ioctl_wr && (ioctl_addr >= 25'h12B20) && (ioctl_addr <= 25'h1331F)) begin
            mcu_rom_we      = 1'b1;
            mcu_rom_wr_addr = ioctl_addr[10:0] - 11'h320;
        end
    end

    dpram #(11,8) mcu_rom (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(mcu_rom_we),
        .addr_a(mcu_rom_wr_addr),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b(mcu_rom_addr),
        .din_b(8'h00),
        .dout_b(mcu_rom_data)
    );

    logic [7:0] from_main;
    logic [7:0] to_main;
    logic       host_semaphore;
    logic       mcu_semaphore;
    logic [3:0] pc_eff, pc_eff_d;

    assign mcu_status_out = {6'b000000, mcu_semaphore, !host_semaphore};
    assign mcu_data_out   = to_main;

    assign pa_in  = from_main;
    assign pb_in  = 8'hFF;
    assign pc_in  = {2'b11, mcu_semaphore, host_semaphore};
    assign pc_eff = (pc_out & pc_ddr) | ~pc_ddr;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            from_main      <= 8'h00;
            to_main        <= 8'h00;
            host_semaphore <= 1'b0;
            mcu_semaphore  <= 1'b0;
            pc_eff_d       <= 4'hF;
        end else begin
            pc_eff_d <= pc_eff;

            if (mcu_data_wr) begin
                from_main      <= z80_dout;
                host_semaphore <= 1'b1;
            end

            if (mcu_data_rd) begin
                mcu_semaphore <= 1'b0;
            end

            if (pc_eff_d[2] && !pc_eff[2]) begin
                host_semaphore <= 1'b0;
            end

            if (pc_eff_d[3] && !pc_eff[3]) begin
                to_main       <= pb_out;
                mcu_semaphore <= 1'b1;
            end
        end
    end

    mc68705 mcu_core (
        .clk(clk),
        .cen(cen_mcu),
        .rst_n(rst_n),
        .irq_n(!host_semaphore),
        .timer_in(1'b1),
        .pa_in(pa_in),
        .pa_out(pa_out),
        .pa_ddr(pa_ddr),
        .pb_in(pb_in),
        .pb_out(pb_out),
        .pb_ddr(pb_ddr),
        .pc_in(pc_in),
        .pc_out(pc_out),
        .pc_ddr(pc_ddr),
        .rom_addr(mcu_rom_addr),
        .rom_data(mcu_rom_data)
    );

    logic        ext_rom_we;
    logic [11:0] ext_rom_wr_addr;
    logic [7:0]  ext_addr_h, ext_addr_l;

    always_comb begin
        ext_rom_we      = 1'b0;
        ext_rom_wr_addr = 12'd0;
        if (ioctl_wr && (ioctl_addr >= 25'h11B20) && (ioctl_addr <= 25'h12B1F)) begin
            ext_rom_we      = 1'b1;
            ext_rom_wr_addr = ioctl_addr[11:0] - 12'hB20;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ext_addr_h <= 8'h00;
            ext_addr_l <= 8'h00;
        end else begin
            if (addr_h_wr) ext_addr_h <= z80_dout;
            if (addr_l_wr) ext_addr_l <= z80_dout;
        end
    end

    dpram #(12,8) extra_rom (
        .clk_a(ioctl_clk),
        .enable_a(1'b1),
        .we_a(ext_rom_we),
        .addr_a(ext_rom_wr_addr),
        .din_a(ioctl_dout),
        .dout_a(),
        .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b({ext_addr_h[3:0], ext_addr_l}),
        .din_b(8'h00),
        .dout_b(ext_rom_out)
    );

endmodule

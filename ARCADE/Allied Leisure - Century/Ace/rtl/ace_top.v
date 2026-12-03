module ace_top (
    input  wire         clk_18m,
    input  wire         hw_reset,
    output wire         debug_led,

    input  wire [7:0]   p1_inputs,
    input  wire [7:0]   p2_inputs,
    input  wire [7:0]   sys_inputs,
    input  wire [3:0]   sw_range,
    input  wire [3:0]   sw_time,
    input  wire         overlay,

    output wire [3:0]   r,
    output wire [3:0]   g,
    output wire [3:0]   b,
    output wire         hsync,
    output wire         vsync,
    output wire         hblank,
    output wire         vblank,
    output wire [9:0]   audio
);

    reg  [3:0]  clk_cnt;
    reg         cpu_en;

    reg         sys_reset;
    wire        sys_reset_n = ~sys_reset;

    wire [15:0] cpu_addr;
    wire [7:0]  cpu_data_to_bus;
    reg  [7:0]  cpu_data_from_bus;

    wire        cpu_wr_n;
    wire        cpu_dbin;

    wire [7:0]  rom_data;
    wire [7:0]  sram_data;
    wire [7:0]  video_score_out;
    wire [7:0]  video_char_out;

    assign debug_led = cpu_addr[14];

    always @(posedge clk_18m or posedge hw_reset) begin
        if (hw_reset) begin
            clk_cnt  <= 4'd0;
            cpu_en   <= 1'b0;
        end else begin
            if (clk_cnt == 4'd8) begin
                clk_cnt <= 4'd0;
                cpu_en  <= 1'b1;
            end else begin
                clk_cnt <= clk_cnt + 1'b1;
                cpu_en  <= 1'b0;
            end
        end
    end

    always @(posedge clk_18m or posedge hw_reset) begin
        if (hw_reset) begin
            sys_reset <= 1'b1;
        end else begin
            sys_reset <= 1'b0;
        end
    end

    wire cs_rom       = (cpu_addr <= 16'h09FF);
    wire cs_score_ram = (cpu_addr >= 16'h2000 && cpu_addr <= 16'h20FF);
    wire cs_char_ram  = (cpu_addr >= 16'h8000 && cpu_addr <= 16'h80FF);
    wire cs_sram      = (cpu_addr >= 16'h8300 && cpu_addr <= 16'h83FF);

    wire cs_in0       = (cpu_addr >= 16'hc008 && cpu_addr <= 16'hc00c);
    wire cs_in1       = (cpu_addr >= 16'hc00d && cpu_addr <= 16'hc011);
    wire cs_in2       = (cpu_addr >= 16'hc012 && cpu_addr <= 16'hc017) && (cpu_addr != 16'hc013);
    wire cs_range     = (cpu_addr == 16'hc018);
    wire cs_time      = (cpu_addr == 16'hc019);

    wire [2:0] in0_idx = cpu_addr[2:0];
    wire [2:0] in1_idx = cpu_addr[2:0] - 3'd5;
    wire [2:0] in2_idx = cpu_addr[2:0] - 3'd2;

    wire [7:0] in2_combined = {
        sys_inputs[7:5],
        ~sys_inputs[4],
        sys_inputs[3],
        vblank,
        1'b0,
        sys_inputs[0]
    };

    always @(*) begin
        cpu_data_from_bus = 8'hFF;
        if (cs_rom)            cpu_data_from_bus = rom_data;
        else if (cs_score_ram) cpu_data_from_bus = video_score_out;
        else if (cs_char_ram)  cpu_data_from_bus = {5'b00000, video_char_out[2:0]};
        else if (cs_sram)      cpu_data_from_bus = sram_data;
        else if (cs_in0)       cpu_data_from_bus = {7'b0000000, p1_inputs[in0_idx]};
        else if (cs_in1)       cpu_data_from_bus = {7'b0000000, p2_inputs[in1_idx]};
        else if (cs_in2)       cpu_data_from_bus = {7'b0000000, in2_combined[in2_idx]};
        else if (cs_range)     cpu_data_from_bus = {4'b0000, sw_range};
        else if (cs_time)      cpu_data_from_bus = {4'b0000, sw_time};
    end

    T8080se #(
        .Mode(2),
        .T2Write(0)
    ) cpu_inst (
        .RESET_n(sys_reset_n),
        .CLK(clk_18m),
        .CLKEN(cpu_en),
        .READY(1'b1),
        .HOLD(1'b0),
        .INT(1'b0),
        .INTE(),
        .DBIN(cpu_dbin),
        .SYNC(),
        .VAIT(),
        .HLDA(),
        .WR_n(cpu_wr_n),
        .A(cpu_addr),
        .DI(cpu_data_from_bus),
        .DO(cpu_data_to_bus)
    );

    ace_prog rom_inst (
        .clk(clk_18m),
        .addr(cpu_addr[11:0]),
        .data(rom_data)
    );

    spram #(8,8) sram_inst (
        .clk(clk_18m),
        .addr(cpu_addr[7:0]),
        .din(cpu_data_to_bus),
        .we(cs_sram && !cpu_wr_n && cpu_en),
        .dout(sram_data)
    );

    ace_video video_inst (
        .clk_18m(clk_18m),
        .video_en(1'b1),
        .reset(sys_reset),
        .overlay(overlay),
        .cpu_addr(cpu_addr),
        .cpu_data_in(cpu_data_to_bus),
        .cpu_wr_n(cpu_wr_n),
        .cpu_en(cpu_en),
        .score_ram_cpu_out(video_score_out),
        .char_ram_cpu_out(video_char_out),
        .r(r),
        .g(g),
        .b(b),
        .hsync(hsync),
        .vsync(vsync),
        .hblank(hblank),
        .vblank(vblank)
    );

    ace_sound sound_inst (
        .clk_18m(clk_18m),
        .reset(sys_reset),
        .cpu_addr(cpu_addr),
        .cpu_data_in(cpu_data_to_bus),
        .cpu_wr_n(cpu_wr_n),
        .cpu_en(cpu_en),
        .p1_inputs(p1_inputs),
        .p2_inputs(p2_inputs),
        .coin_in(sys_inputs[3]),
        .sw_time(sw_time),
        .audio(audio)
    );

endmodule

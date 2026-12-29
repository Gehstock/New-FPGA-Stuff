module killcom_video (
    input  wire       clk,
    input  wire       pix_en,
    input  wire       reset,
    input  wire       flip_screen,
    input  wire [7:0] video_data,
    input  wire [2:0] video_cmd,
    input  wire       video_trig,
    output reg  [2:0] video_prev,
    output wire       video_busy,
    output reg  [3:0] r,
    output reg  [3:0] g,
    output reg  [3:0] b,
    output reg        hsync,
    output reg        vsync,
    output wire       hblank,
    output wire       vblank
);

    parameter H_ACTIVE = 256;
    parameter H_FRONT  = 16;
    parameter H_SYNC   = 32;
    parameter H_BACK   = 48;
    parameter H_TOTAL  = 352;

    parameter V_ACTIVE = 256;
    parameter V_FRONT  = 8;
    parameter V_SYNC   = 4;
    parameter V_BACK   = 12;
    parameter V_TOTAL  = 280;

    reg [8:0] h_count;
    reg [8:0] v_count;

    assign hblank = (h_count >= H_ACTIVE);
    assign vblank = (v_count >= V_ACTIVE);

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            h_count <= 9'd0;
            v_count <= 9'd0;
        end else if (pix_en) begin
            if (h_count == H_TOTAL - 1) begin
                h_count <= 9'd0;
                if (v_count == V_TOTAL - 1) begin
                    v_count <= 9'd0;
                end else begin
                    v_count <= v_count + 1'b1;
                end
            end else begin
                h_count <= h_count + 1'b1;
            end
        end
    end

    always @(posedge clk) begin
        hsync <= ~((h_count >= (H_ACTIVE + H_FRONT)) && (h_count < (H_ACTIVE + H_FRONT + H_SYNC)));
        vsync <= ~((v_count >= (V_ACTIVE + V_FRONT)) && (v_count < (V_ACTIVE + V_FRONT + V_SYNC)));
    end

    reg [7:0]  vid_x;
    reg [7:0]  vid_y;
    reg        trig_d;
    reg        clearing;
    reg [15:0] clear_addr;
    reg [2:0]  clear_color;
    reg [1:0]  plot_step;
    reg [2:0]  plot_color;

    assign video_busy = clearing || (plot_step != 2'd0);

    wire        vram_we    = clearing || (plot_step == 2'd2);
    wire [15:0] vram_addr  = clearing ? clear_addr : {vid_y, vid_x};
    wire [2:0]  vram_wdata = clearing ? clear_color : plot_color;
    wire [2:0]  vram_rdata;

    wire [7:0] disp_x = h_count[7:0];//flip_screen ? ~h_count[7:0] : h_count[7:0];
    wire [7:0] disp_y = v_count[7:0];//flip_screen ? ~v_count[7:0] + 8'd16 : v_count[7:0] + 8'd16;
    wire [2:0] pix_out;

    dpram #(16,3) vram_inst (
        .clk_a(clk),
        .enable_a(1'b1),
        .we_a(vram_we),
        .addr_a(vram_addr),
        .din_a(vram_wdata),
        .dout_a(vram_rdata),
		  .clk_b(clk),
        .enable_b(1'b1),
        .we_b(1'b0),
        .addr_b({disp_y, disp_x}),
        .din_b(3'd0),
        .dout_b(pix_out)
    );

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            vid_x       <= 8'd0;
            vid_y       <= 8'd0;
            video_prev  <= 3'd0;
            trig_d      <= 1'b0;
            clearing    <= 1'b0;
            clear_addr  <= 16'd0;
            clear_color <= 3'd0;
            plot_step   <= 2'd0;
            plot_color  <= 3'd0;
        end else begin
            trig_d <= video_trig;

            if (clearing) begin
                if (clear_addr == 16'hFFFF) begin
                    clearing <= 1'b0;
                end else begin
                    clear_addr <= clear_addr + 16'd1;
                end
            end else if (plot_step == 2'd1) begin
                plot_step <= 2'd2;
            end else if (plot_step == 2'd2) begin
                video_prev <= vram_rdata;
                plot_step  <= 2'd0;
            end else if (video_trig && !trig_d) begin
                case (video_cmd)
                    3'd0: begin
                        if (video_data[4]) begin
                            vid_x <= video_data[6] ? (vid_x - 8'd1) : (vid_x + 8'd1);
                        end
                        if (video_data[5]) begin
                            vid_y <= video_data[7] ? (vid_y - 8'd1) : (vid_y + 8'd1);
                        end
                        plot_color <= video_data[2:0];
                        plot_step  <= 2'd1;
                    end
                    3'd1: begin
                        vid_x <= video_data;
                    end
                    3'd2: begin
                        vid_y <= video_data;
                    end
                    3'd3: begin
                        clearing    <= 1'b1;
                        clear_addr  <= 16'd0;
                        clear_color <= video_data[2:0];
                    end
                    default: begin
                    end
                endcase
            end
        end
    end

    reg hblank_d, vblank_d;
    always @(posedge clk) begin
        hblank_d <= hblank;
        vblank_d <= vblank;
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            r <= 4'h0;
            g <= 4'h0;
            b <= 4'h0;
        end else if (hblank_d || vblank_d) begin
            r <= 4'h0;
            g <= 4'h0;
            b <= 4'h0;
        end else begin
            r <= pix_out[0] ? 4'hF : 4'h0;
            g <= pix_out[1] ? 4'hF : 4'h0;
            b <= pix_out[2] ? 4'hF : 4'h0;
        end
    end

endmodule

module MiniVadr_Video (
    input  logic        clk,
    input  logic        reset,
    output logic        ce_pix,
    output logic [12:0] vram_addr,
    input  logic [7:0]  vram_dout,
    output logic        int_n,
    input  logic        int_ack,
    output logic        Video_HS,
    output logic        Video_VS,
    output logic        Video_HB,
    output logic        Video_VB,
    output logic        Video_Pixel
);

    logic [1:0] pix_div;
    always_ff @(posedge clk) begin
        if (reset)
            pix_div <= 2'd0;
        else
            pix_div <= pix_div + 2'd1;
    end
    assign ce_pix = (pix_div == 2'd3);

    logic [8:0] h_cnt;
    logic [8:0] v_cnt;

    always_ff @(posedge clk) begin
        if (reset) begin
            h_cnt <= 9'd0;
            v_cnt <= 9'd0;
        end else if (ce_pix) begin
            if (h_cnt == 9'd383) begin
                h_cnt <= 9'd0;
                if (v_cnt == 9'd259)
                    v_cnt <= 9'd0;
                else
                    v_cnt <= v_cnt + 9'd1;
            end else begin
                h_cnt <= h_cnt + 9'd1;
            end
        end
    end

    logic hb_pre, vb_pre;
    assign hb_pre = (h_cnt >= 9'd256);
    assign vb_pre = (v_cnt < 9'd16) || (v_cnt >= 9'd240);

    always_ff @(posedge clk) begin
        if (ce_pix) begin
            Video_HB <= hb_pre;
            Video_VB <= vb_pre;
        end
    end

    assign Video_HS = (h_cnt >= 9'd288) && (h_cnt < 9'd320);
    assign Video_VS = (v_cnt >= 9'd244) && (v_cnt < 9'd248);
    logic [7:0] next_x;
    assign next_x    = (h_cnt == 9'd383) ? 8'd0 : (h_cnt[7:0] + 8'd1);
    assign vram_addr = {v_cnt[7:0], next_x[7:3]};


    logic [7:0] shift_reg;
    always_ff @(posedge clk) begin
        if (ce_pix) begin
            if (h_cnt[2:0] == 3'd7)
                shift_reg <= vram_dout;
            else
                shift_reg <= {shift_reg[6:0], 1'b0};
        end
    end

    assign Video_Pixel = (!Video_HB && !Video_VB) ? shift_reg[7] : 1'b0;

    always_ff @(posedge clk) begin
        if (reset) begin
            int_n <= 1'b1;
        end else begin
            if (int_ack)
                int_n <= 1'b1;
            else if (ce_pix && (v_cnt == 9'd240) && (h_cnt == 9'd0))
                int_n <= 1'b0;
        end
    end

endmodule

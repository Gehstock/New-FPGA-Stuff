module ZeroHour_stars (
    input  wire       clk_vid,
    input  wire       ce_pix,
    input  wire       rst_n,
    input  wire       core_mod,
    input  wire [8:0] h_cnt,
    input  wire [8:0] v_cnt,
    input  wire       hblank,
    input  wire       vblank,
    input  wire       flip_screen,
    input  wire       stars_enable,
    input  wire [2:0] stars_speed,
    output reg        star_en_o,
    output reg  [4:0] star_color_o
);

    localparam [15:0] POS_START = 16'h2000 - 16'd9;

    reg [16:0] m_state, n_state, work, cur;
    reg [15:0] m_offset, n_offset, steps, i_work, cur_i;
    reg        stars_en_d, m_count, n_count, prep_done, running;

    function [16:0] lfsr_step;
        input [16:0] s;
        reg tempbit, fb;
        begin
            tempbit   = ~s[16:16];
            fb        = s[4:4] ? ~tempbit : tempbit;
            lfsr_step = {s[15:0], fb};
        end
    endfunction

    wire [7:0]  x_beam = h_cnt[7:0];
    wire [7:0]  y_beam = v_cnt[7:0];
    wire [15:0] pos    = {y_beam, x_beam} - 16'd9;
    wire [7:0]  xloc   = pos[7:0];
    wire        y_vis  = (y_beam >= 8'h20) && (y_beam <= 8'hDF);
    wire        trig   = vblank && (y_beam == 8'hE8);
    wire        start  = (y_beam == 8'h20) && (x_beam == 8'h00);

    always @(posedge clk_vid or negedge rst_n) begin
        if (!rst_n) begin
            stars_en_d <= 1'b0;
            m_count    <= 1'b0;
            m_offset   <= 16'h0000;
            m_state    <= 17'h00000;
            n_count    <= 1'b0;
            n_offset   <= 16'h0000;
            n_state    <= 17'h00000;
            work       <= 17'h00000;
            steps      <= 16'h0000;
            i_work     <= 16'h0000;
            prep_done  <= 1'b0;
            cur        <= 17'h00000;
            cur_i      <= 16'h0000;
            running    <= 1'b0;
        end else begin
            stars_en_d <= stars_enable;

            if (trig && !prep_done) begin
                prep_done <= 1'b1;
                if (stars_enable) begin
                    n_count <= ~m_count;
                    if (m_count) begin
                        n_offset <= m_offset + {12'd0, stars_speed, 1'b0} - 16'd9;
                        n_state  <= 17'h00000;
                        work     <= 17'h00000;
                        steps    <= POS_START - (m_offset + {12'd0, stars_speed, 1'b0} - 16'd9);
                        i_work   <= 16'h0000;
                    end else begin
                        n_offset <= m_offset;
                        n_state  <= 17'h1FC71;
                        work     <= 17'h1FC71;
                        steps    <= POS_START - m_offset;
                        i_work   <= 16'h0000;
                    end
                end else begin
                    n_count  <= m_count;
                    n_offset <= m_offset;
                    n_state  <= m_state;
                    work     <= m_state;
                    steps    <= POS_START - m_offset;
                    i_work   <= 16'h0000;
                end
            end else if (steps >= 16'd2) begin
                work   <= lfsr_step(lfsr_step(work));
                steps  <= steps - 16'd2;
                i_work <= i_work + 16'd2;
            end else if (steps == 16'd1) begin
                work   <= lfsr_step(work);
                steps  <= 16'd0;
                i_work <= i_work + 16'd1;
            end

            if (ce_pix && start) begin
                prep_done <= 1'b0;
                m_count   <= n_count;
                m_offset  <= n_offset;
                m_state   <= n_state;
                cur       <= (i_work == 16'hFFFF) ? n_state : lfsr_step(work);
                cur_i     <= i_work + 16'd1;
                running   <= 1'b1;
            end else if (ce_pix && running) begin
                cur_i <= cur_i + 16'd1;
                if (cur_i == 16'hFFFF) cur <= m_state;
                else                   cur <= lfsr_step(cur);
                if (y_beam == 8'hE1) running <= 1'b0;
            end

            if (stars_enable && !stars_en_d) begin
                m_offset <= 16'h0000;
                n_offset <= 16'h0000;
            end
        end
    end

    wire       fb_cur   = cur[4:4] ? cur[16:16] : ~cur[16:16];
    wire [8:0] x_plus_8 = {1'b0, xloc} + 9'd8;
    wire       hcond    = x_plus_8[4:4];
    wire       vcond    = core_mod ? y_beam[0:0] : 1'b1;
    wire       in_win   = flip_screen ? (xloc >= 8'h27) : (xloc <= 8'hD8);

    always @(*) begin
        star_en_o    = 1'b0;
        star_color_o = 5'd0;
        if (stars_enable && running && !hblank && !vblank && y_vis && in_win &&
            (hcond == vcond) && (cur[7:0] == 8'hFF) && !fb_cur) begin
            star_en_o    = 1'b1;
            star_color_o = cur[13:9];
        end
    end

endmodule

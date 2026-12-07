// HDMI_Start : sortie HDMI 640x480 @ 60 Hz avec le coeur open source hdl-util/hdmi
// Carte : QMTECH Cyclone 10 Starter Kit V3 (10CL080YU484C8G)
//
//  sys_clk   : 50 MHz (PIN_G1)
//  sys_rst_n : bouton reset, actif bas (PIN_P4)
//  key_1     : bouton, actif bas (PIN_P3) -> change de mire
//  led_1     : LED (PIN_Y4) -> clignote quand la PLL est verrouillee
//  TMDS/TMDS_clock : vers le connecteur HDMI (LVDS emule, brochage de l'exemple QMTECH Test13)
//
// Son : en mire 0 (barres), une tonalite 1 kHz a faible volume est envoyee sur l'HDMI
// (48 kHz, 16 bits). Les autres mires sont muettes.
module hdmi_start_top (
    input  logic       sys_clk,
    input  logic       sys_rst_n,
    input  logic       key_1,
    output logic       led_1,
    output logic [2:0] TMDS,
    output logic       TMDS_clock
);
    // ------------------------------------------------------------------ horloges
    logic clk_pixel, clk_pixel_x5, pll_locked;
    pll_hdmi u_pll (
        .areset (~sys_rst_n),
        .inclk0 (sys_clk),
        .c0     (clk_pixel),      // 25,2 MHz
        .c1     (clk_pixel_x5),   // 126 MHz
        .locked (pll_locked)
    );

    // reset synchrone au domaine pixel
    logic [2:0] rst_sync = 3'b111;
    always_ff @(posedge clk_pixel or negedge pll_locked)
        if (!pll_locked) rst_sync <= 3'b111;
        else             rst_sync <= {rst_sync[1:0], 1'b0};
    logic reset;
    assign reset = rst_sync[2];

    // horloge audio 48 kHz = 25,2 MHz / 525 (division exacte)
    logic [9:0] audio_div = '0;
    logic       clk_audio = 1'b0;
    always_ff @(posedge clk_pixel) begin
        audio_div <= (audio_div == 10'd524) ? 10'd0 : audio_div + 10'd1;
        clk_audio <= (audio_div < 10'd262);
    end

    // ------------------------------------------------------------------ bouton -> mode
    logic [1:0]  key_meta = 2'b11;
    logic [17:0] deb_cnt  = '0;           // ~10 ms a 25,2 MHz
    logic        key_stable = 1'b1, key_prev = 1'b1;
    logic [1:0]  mode = 2'd0;
    always_ff @(posedge clk_pixel) begin
        key_meta <= {key_meta[0], key_1};
        if (key_meta[1] != key_stable) begin
            deb_cnt <= deb_cnt + 18'd1;
            if (&deb_cnt) begin
                key_stable <= key_meta[1];
                deb_cnt    <= '0;
            end
        end else
            deb_cnt <= '0;
        key_prev <= key_stable;
        if (reset)                         mode <= 2'd0;
        else if (key_prev && !key_stable)  mode <= mode + 2'd1;   // appui (front descendant)
    end

    // ------------------------------------------------------------------ LED
    logic [24:0] blink = '0;
    always_ff @(posedge clk_pixel) blink <= blink + 25'd1;
    assign led_1 = pll_locked & blink[24];   // ~0,75 Hz

    // ------------------------------------------------------------------ audio : 1 kHz
    localparam int AUDIO_RATE      = 48000;
    localparam int AUDIO_BIT_WIDTH = 16;
    logic [5:0]  tone_cnt = '0;          // 48 echantillons par periode
    logic signed [AUDIO_BIT_WIDTH-1:0] sample = '0;
    logic [1:0]  mode_audio_meta = '0;
    always_ff @(posedge clk_audio) begin
        mode_audio_meta <= {mode_audio_meta[0], (mode == 2'd0)};
        tone_cnt <= (tone_cnt == 6'd47) ? 6'd0 : tone_cnt + 6'd1;
        // signal carre +/- 1024 (environ -30 dBFS) : volume modere
        if (!mode_audio_meta[1])     sample <= '0;
        else if (tone_cnt < 6'd24)   sample <= 16'sd1024;
        else                         sample <= -16'sd1024;
    end
    logic [AUDIO_BIT_WIDTH-1:0] audio_sample_word [1:0];
    assign audio_sample_word[0] = sample;
    assign audio_sample_word[1] = sample;

    // ------------------------------------------------------------------ HDMI
    logic [23:0] rgb;
    logic [9:0]  cx, cy;
    logic [9:0]  frame_width, screen_width;
    logic [9:0]  frame_height, screen_height;

    test_pattern u_pattern (
        .clk_pixel (clk_pixel),
        .mode      (mode),
        .cx        (cx),
        .cy        (cy),
        .rgb       (rgb)
    );

    // 640x480 @ 60 Hz (CEA-861 VIC 1), vrai signal HDMI (avec audio et InfoFrames)
    hdmi #(
        .VIDEO_ID_CODE      (1),
        .DVI_OUTPUT         (1'b0),
        .VIDEO_REFRESH_RATE (60.0),
        .AUDIO_RATE         (AUDIO_RATE),
        .AUDIO_BIT_WIDTH    (AUDIO_BIT_WIDTH),
        .VENDOR_NAME        ({"FPGA", 32'd0}),
        .PRODUCT_DESCRIPTION({"Cyclone10 HDMI", 16'd0})
    ) u_hdmi (
        .clk_pixel_x5      (clk_pixel_x5),
        .clk_pixel         (clk_pixel),
        .clk_audio         (clk_audio),
        .reset             (reset),
        .rgb               (rgb),
        .audio_sample_word (audio_sample_word),
        .tmds              (TMDS),
        .tmds_clock        (TMDS_clock),
        .cx                (cx),
        .cy                (cy),
        .frame_width       (frame_width),
        .frame_height      (frame_height),
        .screen_width      (screen_width),
        .screen_height     (screen_height)
    );
endmodule

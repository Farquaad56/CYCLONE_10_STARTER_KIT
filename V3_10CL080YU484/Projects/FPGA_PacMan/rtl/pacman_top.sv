// FPGA_PacMan : Pac-Man arcade sur QMTECH Cyclone 10 Starter Kit V3 (10CL080YU484C8G)
//
//  - coeur Pac-Man de MiSTer (MikeJ / Sorgelig, Z80 T80) : pacman_core/, non modifie
//  - sortie HDMI 640x480 @ 60 Hz avec le son : coeur hdl-util/hdmi (projet HDMI_Start)
//  - ROM chargees depuis la carte SD par un menu en surimpression (rtl/menu/, firmware/)
//  - deux manettes PS2 par le module Sipeed PMOD-2xDS2 sur le connecteur J11
//  - boutons de secours : KEY1 (piece / depart), RESET, et 4 boutons optionnels sur J10
//
// Horloges :
//   sys_clk 50 MHz -> pll_game : 24,615 MHz (coeur Pac-Man, pixel arcade = /4)
//                  -> pll_hdmi : 25,2 MHz (pixel HDMI) et 126 MHz (serialisation TMDS)
module pacman_top #(
    // DIP switches du jeu (voir README). C9 = 1 piece/1 credit, 3 vies,
    // vie bonus a 10 000 points, difficulte normale, noms des fantomes normaux.
    parameter logic [7:0] DIPSW1 = 8'hC9,
    // 1 = prendre en compte les 4 boutons de direction optionnels sur J10
    parameter bit USE_J10_BUTTONS = 1'b0
) (
    input  logic       sys_clk,      // 50 MHz
    input  logic       sys_rst_n,    // bouton RESET (P4), actif bas : relance le jeu
    input  logic       key_1,        // bouton KEY1 (P3), actif bas : piece / depart
    output logic       led_1,

    // HDMI
    output logic [2:0] TMDS,
    output logic       TMDS_clock,

    // Manettes PS2 (PMOD-2xDS2 sur J11)
    output logic       ps2a_cs_n, ps2a_mosi, ps2a_sclk,
    input  logic       ps2a_miso,
    output logic       ps2b_cs_n, ps2b_mosi, ps2b_sclk,
    input  logic       ps2b_miso,

    // Boutons de direction optionnels sur J10 (vers GND, tirage interne vers 3V3)
    input  logic       btn_up_n, btn_down_n, btn_left_n, btn_right_n,

    // Afficheur 7 segments : diagnostic des manettes (voir seg7_diag.sv)
    output logic [7:0] seg_n,
    output logic [2:0] seg_dig,

    // Carte microSD (support J3), en mode SPI
    output logic       sd_cs_n,      // DAT3
    output logic       sd_sck,
    output logic       sd_mosi,      // CMD
    input  logic       sd_miso,      // DAT0
    input  logic       sd_cd         // detection de carte (niveau brut, information seulement)
);
    // ================================================================== horloges
    logic clk_game, game_locked;
    logic clk_pixel, clk_pixel_x5, hdmi_locked;

    pll_game u_pll_game (
        .areset (1'b0),
        .inclk0 (sys_clk),
        .c0     (clk_game),
        .locked (game_locked)
    );

    pll_hdmi u_pll_hdmi (
        .areset (1'b0),
        .inclk0 (sys_clk),
        .c0     (clk_pixel),
        .c1     (clk_pixel_x5),
        .locked (hdmi_locked)
    );

    localparam int CLK_GAME_HZ = 24_615_000;

    // ================================================================== resets
    // domaine jeu : PLL verrouillee + bouton RESET
    logic [1:0] rst_btn_meta = 2'b00;
    logic [3:0] game_rst_sync = 4'hF;
    logic       game_rst;
    always_ff @(posedge clk_game or negedge game_locked)
        if (!game_locked) game_rst_sync <= 4'hF;
        else              game_rst_sync <= {game_rst_sync[2:0], 1'b0};
    always_ff @(posedge clk_game) rst_btn_meta <= {rst_btn_meta[0], sys_rst_n};
    assign game_rst = game_rst_sync[3];

    // domaine pixel
    logic [2:0] pix_rst_sync = 3'b111;
    logic       pix_rst;
    always_ff @(posedge clk_pixel or negedge hdmi_locked)
        if (!hdmi_locked) pix_rst_sync <= 3'b111;
        else              pix_rst_sync <= {pix_rst_sync[1:0], 1'b0};
    assign pix_rst = pix_rst_sync[2];

    // ================================================================== menu SD et chargement des ROM
    // Le menu (processeur PicoRV32 + firmware/) lit la carte SD, affiche la liste des .rom
    // et envoie celle choisie au coeur par le bus dn_*. Il tient le coeur en reset tant
    // qu'aucune ROM n'est chargee, et en pause quand le menu est rouvert (L1).
    logic [26:0] dn_addr;
    logic [7:0]  dn_data;
    logic        dn_wr;
    logic        menu_core_reset, menu_visible, menu_pause;
    logic [31:0] menu_buttons;
    logic        osd_we;
    logic [10:0] osd_addr, osd_data;

    menu_system #(.CLK_HZ(CLK_GAME_HZ)) u_menu (
        .clk         (clk_game),
        .reset       (game_rst),
        .sd_cs_n     (sd_cs_n),
        .sd_sck      (sd_sck),
        .sd_mosi     (sd_mosi),
        .sd_miso     (sd_miso),
        .buttons     (menu_buttons),
        .dn_addr     (dn_addr),
        .dn_data     (dn_data),
        .dn_wr       (dn_wr),
        .dn_wait     (1'b0),
        .core_reset  (menu_core_reset),
        .osd_visible (menu_visible),
        .core_pause  (menu_pause),
        .core_cfg    (),
        .led         (),
        .osd_we      (osd_we),
        .osd_addr    (osd_addr),
        .osd_data    (osd_data),
        .cpu_trap    ()
    );

    logic core_reset;
    always_ff @(posedge clk_game)
        core_reset <= game_rst | menu_core_reset | ~rst_btn_meta[1];

    // ================================================================== validations d'horloge
    // memes divisions que le top MiSTer : 6 MHz (/4), 4 MHz (/6), 1,79 MHz (/13)
    logic [1:0] div6 = '0;
    logic [2:0] div4 = '0;
    logic [3:0] div1m79 = '0;
    logic       ce_6m, ce_4m, ce_1m79;
    always_ff @(posedge clk_game) begin
        div6  <= div6 + 2'd1;
        ce_6m <= (div6 == 2'd0);

        div4  <= (div4 == 3'd5) ? 3'd0 : div4 + 3'd1;
        ce_4m <= (div4 == 3'd0);

        div1m79 <= (div1m79 == 4'd12) ? 4'd0 : div1m79 + 4'd1;
        ce_1m79 <= (div1m79 == 4'd0);
    end

    // ================================================================== commandes
    logic pa_conn, pa_up, pa_down, pa_left, pa_right, pa_start, pa_select, pa_r1, pa_any;
    logic pb_conn, pb_up, pb_down, pb_left, pb_right, pb_start, pb_select, pb_r1, pb_any;
    logic pa_cross, pa_circle, pa_square, pa_triangle, pa_l1;
    logic pb_cross, pb_circle, pb_square, pb_triangle, pb_l1;
    logic [7:0] pa_id, pb_id;

    ps2_pad #(.CLK_HZ(CLK_GAME_HZ)) u_pad_a (
        .clk (clk_game), .reset (game_rst),
        .ps_cs_n (ps2a_cs_n), .ps_mosi (ps2a_mosi), .ps_miso (ps2a_miso), .ps_sclk (ps2a_sclk),
        .connected (pa_conn), .id (pa_id), .any_button (pa_any),
        .up (pa_up), .down (pa_down), .left (pa_left), .right (pa_right),
        .start (pa_start), .select_ (pa_select),
        .b_cross (pa_cross), .b_circle (pa_circle), .b_square (pa_square), .b_triangle (pa_triangle),
        .l1 (pa_l1), .r1 (pa_r1)
    );

    ps2_pad #(.CLK_HZ(CLK_GAME_HZ)) u_pad_b (
        .clk (clk_game), .reset (game_rst),
        .ps_cs_n (ps2b_cs_n), .ps_mosi (ps2b_mosi), .ps_miso (ps2b_miso), .ps_sclk (ps2b_sclk),
        .connected (pb_conn), .id (pb_id), .any_button (pb_any),
        .up (pb_up), .down (pb_down), .left (pb_left), .right (pb_right),
        .start (pb_start), .select_ (pb_select),
        .b_cross (pb_cross), .b_circle (pb_circle), .b_square (pb_square), .b_triangle (pb_triangle),
        .l1 (pb_l1), .r1 (pb_r1)
    );

    // boutons de la carte : KEY1 appui court = piece, appui long (> 1 s) = depart 1 joueur
    logic key_coin, key_start;
    board_buttons #(.CLK_HZ(CLK_GAME_HZ)) u_buttons (
        .clk       (clk_game),
        .key_n     (key_1),
        .coin      (key_coin),
        .start     (key_start)
    );

    // boutons optionnels J10 (resynchronises ; un rebond ne gene pas un joystick)
    logic [3:0] dir_meta1, dir_meta2;
    always_ff @(posedge clk_game) begin
        dir_meta1 <= USE_J10_BUTTONS ? ~{btn_up_n, btn_down_n, btn_left_n, btn_right_n} : 4'b0000;
        dir_meta2 <= dir_meta1;
    end

    // boutons pour le menu (les deux manettes combinees, ordre de firmware/src/hw.h)
    logic [1:0] key_meta, cd_meta;
    always_ff @(posedge clk_game) begin
        key_meta <= {key_meta[0], ~key_1};
        cd_meta  <= {cd_meta[0], sd_cd};
        menu_buttons <= {16'd0,
                         cd_meta[1], pb_conn, pa_conn, key_meta[1],
                         pa_r1 | pb_r1, pa_l1 | pb_l1, pa_select | pb_select, pa_start | pb_start,
                         pa_triangle | pb_triangle, pa_square | pb_square,
                         pa_circle | pb_circle, pa_cross | pb_cross,
                         pa_right | pb_right, pa_left | pb_left, pa_down | pb_down, pa_up | pb_up};
    end

    // Pac-Man se joue a tour de role : comme sur MiSTer, les deux manettes pilotent
    // le joueur en cours. Les deux manettes sont equivalentes (peu importe la rangee de J11) :
    // START = partie 1 joueur, R1 = partie 2 joueurs, SELECT = piece.
    logic j_up, j_down, j_left, j_right, j_coin, j_start1, j_start2;
    // Quand le menu est affiche, le jeu ne recoit aucune commande.
    always_ff @(posedge clk_game) begin
        j_up     <= ~menu_visible & (pa_up    | pb_up    | dir_meta2[3]);
        j_down   <= ~menu_visible & (pa_down  | pb_down  | dir_meta2[2]);
        j_left   <= ~menu_visible & (pa_left  | pb_left  | dir_meta2[1]);
        j_right  <= ~menu_visible & (pa_right | pb_right | dir_meta2[0]);
        j_coin   <= ~menu_visible & (pa_select | pb_select | key_coin);
        j_start1 <= ~menu_visible & (pa_start | pb_start | key_start);
        j_start2 <= ~menu_visible & (pa_r1 | pb_r1);
    end

    // ports d'entree du jeu, actifs a 0 (meme cablage que le top MiSTer, jeu "Pac-Man")
    //  IN0 : b7 -, b6 -, b5 piece 1, b4 test de niveau, b3 bas, b2 droite, b1 gauche, b0 haut
    //  IN1 : b7 meuble (1 = borne), b6 depart 2, b5 depart 1, b4 test (1 = non), b3-b0 joueur 2
    logic [7:0] in0, in1;
    assign in0 = ~{1'b0, 1'b0, j_coin, 1'b0, j_down, j_right, j_left, j_up};
    assign in1 = ~{1'b0, j_start2, j_start1, 1'b0, j_down, j_right, j_left, j_up};

    // ================================================================== coeur Pac-Man
    logic [2:0] core_r, core_g;
    logic [1:0] core_b;
    logic       core_hblank, core_vblank;
    logic [9:0] core_audio;

    PACMAN u_core (
        .O_VIDEO_R  (core_r),
        .O_VIDEO_G  (core_g),
        .O_VIDEO_B  (core_b),
        .O_HSYNC    (),
        .O_VSYNC    (),
        .O_HBLANK   (core_hblank),
        .O_VBLANK   (core_vblank),
        .O_AUDIO    (core_audio),

        .in0        (in0),
        .in1        (in1),
        .dipsw1     (DIPSW1),
        .dipsw2     (8'hFF),

        // variantes du materiel : toutes a 0 = Pac-Man / Puck Man d'origine
        .mod_plus   (1'b0), .mod_jmpst (1'b0), .mod_bird (1'b0), .mod_mrtnt (1'b0),
        .mod_ms     (1'b0), .mod_woodp (1'b0), .mod_eeek (1'b0), .mod_glob  (1'b0),
        .mod_alib   (1'b0), .mod_ponp  (1'b0), .mod_van  (1'b0), .mod_dshop (1'b0),
        .mod_club   (1'b0),

        .flip_screen (1'b0),
        .h_offset    (3'd0),
        .v_offset    (3'd0),

        .dn_addr    (dn_addr[15:0]),
        .dn_data    (dn_data),
        .dn_wr      (dn_wr),

        .pause      (menu_pause),

        // sauvegarde des meilleurs scores (non utilisee ici)
        .hs_address      (12'd0),
        .hs_data_in      (8'd0),
        .hs_data_out     (),
        .hs_write_enable (1'b0),
        .hs_access_read  (1'b0),
        .hs_access_write (1'b0),

        .RESET      (core_reset),
        .CLK        (clk_game),
        .ENA_6      (ce_6m),
        .ENA_4      (ce_4m),
        .ENA_1M79   (ce_1m79)
    );

    // ================================================================== video
    logic [23:0] rgb_game, rgb;
    logic [9:0]  cx, cy;
    logic [9:0]  frame_width, frame_height, screen_width, screen_height;

    video_rotate_scale u_video (
        .clk_game  (clk_game),
        .ce_pix    (ce_6m),
        .hblank    (core_hblank),
        .vblank    (core_vblank),
        .rgb332    ({core_r, core_g, core_b}),
        .clk_pixel (clk_pixel),
        .cx        (cx),
        .cy        (cy),
        .rgb       (rgb_game)
    );

    // menu en surimpression
    osd_text u_osd (
        .clk_sys     (clk_game),
        .we          (osd_we),
        .waddr       (osd_addr),
        .wdata       (osd_data),
        .visible_sys (menu_visible),
        .clk_pixel   (clk_pixel),
        .cx          (cx),
        .cy          (cy),
        .rgb_in      (rgb_game),
        .rgb_out     (rgb)
    );

    // ================================================================== audio
    // horloge audio 48 kHz = 25,2 MHz / 525 (comme HDMI_Start)
    logic [9:0] audio_div = '0;
    logic       clk_audio = 1'b0;
    always_ff @(posedge clk_pixel) begin
        audio_div <= (audio_div == 10'd524) ? 10'd0 : audio_div + 10'd1;
        clk_audio <= (audio_div < 10'd262);
    end

    // passage du son 10 bits du domaine jeu au domaine pixel :
    // double bascule puis on n'accepte qu'une valeur stable sur deux cycles
    logic [9:0] aud_m1, aud_m2, aud_stable;
    always_ff @(posedge clk_pixel) begin
        aud_m1 <= core_audio;
        aud_m2 <= aud_m1;
        if (aud_m1 == aud_m2) aud_stable <= aud_m2;
    end

    // le coeur sort un son non signe (0 = silence) : on le garde positif, a mi-volume,
    // pour eviter tout claquement a la mise sous tension
    logic signed [15:0] sample;
    always_ff @(posedge clk_audio)
        sample <= {2'b00, aud_stable, 4'b0000};

    logic [15:0] audio_sample_word [1:0];
    assign audio_sample_word[0] = sample;
    assign audio_sample_word[1] = sample;

    hdmi #(
        .VIDEO_ID_CODE      (1),            // 640x480 @ 60 Hz
        .DVI_OUTPUT         (1'b0),
        .VIDEO_REFRESH_RATE (60.0),
        .AUDIO_RATE         (48000),
        .AUDIO_BIT_WIDTH    (16),
        .VENDOR_NAME        ({"FPGA", 32'd0}),
        .PRODUCT_DESCRIPTION({"Pac-Man C10LP", 24'd0})
    ) u_hdmi (
        .clk_pixel_x5      (clk_pixel_x5),
        .clk_pixel         (clk_pixel),
        .clk_audio         (clk_audio),
        .reset             (pix_rst),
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

    // ================================================================== diagnostic 7 segments
    seg7_diag #(.CLK_HZ(CLK_GAME_HZ)) u_diag (
        .clk   (clk_game),
        .id_a     (pa_id),
        .btn_a    (pa_any),
        .pad_b    (pb_conn),
        .j_up     (j_up),
        .j_down   (j_down),
        .j_left   (j_left),
        .j_right  (j_right),
        .j_action (j_coin | j_start1 | j_start2),
        .seg_n (seg_n),
        .dig   (seg_dig)
    );

    // ================================================================== LED
    // clignotement rapide (~3 Hz) si une manette PS2 repond, lent (~0,7 Hz) sinon
    logic [24:0] blink = '0;
    always_ff @(posedge clk_game) blink <= blink + 25'd1;
    assign led_1 = (pa_conn | pb_conn) ? blink[22] : blink[24];
endmodule

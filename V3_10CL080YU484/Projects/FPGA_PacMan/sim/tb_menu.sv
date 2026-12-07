// Banc de test du menu SD complet : PicoRV32 + firmware reel + modele de carte SD + OSD.
// A lancer depuis le dossier FPGA_PacMan (chemins des .hex) :
//   python sim/make_sd_images.py
//   iverilog -g2012 -o sim/tb_menu sim/tb_menu.sv sim/sd_card_model.sv rtl/menu/*.sv rtl/menu/picorv32.v
//   vvp sim/tb_menu +img=sim/sd_fat32.img         (scenario 0)
//   vvp sim/tb_menu +img=sim/sd_fat16.img +scen=1 (scenario 1 : sous-dossier)
// Ecrit des captures d'ecran sim/menu_*.ppm.
`timescale 1ns/1ps
module tb_menu;
    logic clk = 0, clk_pixel = 0, reset = 1;
    always #20.31 clk = ~clk;         // 24,6 MHz
    always #19.84 clk_pixel = ~clk_pixel;  // 25,2 MHz

    logic sd_cs_n, sd_sck, sd_mosi, sd_miso;
    logic [31:0] buttons = 0;
    logic [26:0] dn_addr;
    logic [7:0]  dn_data;
    logic dn_wr, core_reset, osd_visible, core_pause, led, trap;
    logic [31:0] core_cfg;
    logic osd_we;
    logic [10:0] osd_addr, osd_data;

    menu_system #(.CLK_HZ(24_615_000)) dut (
        .clk(clk), .reset(reset),
        .sd_cs_n(sd_cs_n), .sd_sck(sd_sck), .sd_mosi(sd_mosi), .sd_miso(sd_miso),
        .buttons(buttons),
        .dn_addr(dn_addr), .dn_data(dn_data), .dn_wr(dn_wr), .dn_wait(1'b0),
        .core_reset(core_reset), .osd_visible(osd_visible), .core_pause(core_pause),
        .core_cfg(core_cfg), .led(led),
        .osd_we(osd_we), .osd_addr(osd_addr), .osd_data(osd_data),
        .cpu_trap(trap)
    );

    string img;
    integer scen;
    initial begin
        if (!$value$plusargs("img=%s", img)) img = "sim/sd_fat32.img";
        if (!$value$plusargs("scen=%d", scen)) scen = 0;
    end
    sd_card_model #(.IMAGE("")) card (.cs_n(sd_cs_n), .sck(sd_sck), .mosi(sd_mosi), .miso(sd_miso));
    initial begin #1; card.fd = $fopen(img, "rb"); end

    // ---------------------------------------------------------------- video
    logic [9:0] cx = 0, cy = 0;
    always_ff @(posedge clk_pixel) begin
        cx <= (cx == 799) ? 0 : cx + 1;
        if (cx == 799) cy <= (cy == 524) ? 0 : cy + 1;
    end
    logic [23:0] game_rgb, rgb;
    assign game_rgb = (cx[5] ^ cy[5]) ? 24'hC08000 : 24'h204080;  // damier "jeu"
    osd_text u_osd (
        .clk_sys(clk), .we(osd_we), .waddr(osd_addr), .wdata(osd_data), .visible_sys(osd_visible),
        .clk_pixel(clk_pixel), .cx(cx), .cy(cy), .rgb_in(game_rgb), .rgb_out(rgb)
    );

    task automatic snap(input string name);
        integer f, x, y;
        logic [23:0] fr [0:640*480-1];
        // attendre le debut d'une image
        do @(posedge clk_pixel); while (!(cx == 0 && cy == 0));
        for (y = 0; y < 480; y++)
            for (x = 0; x < 800; x++) begin
                @(posedge clk_pixel);
                // rgb est en retard d'un pixel sur cx (comme dans le projet)
                if (cx >= 1 && cx <= 640 && cy < 480) fr[cy * 640 + cx - 1] = rgb;
            end
        f = $fopen(name, "wb");
        $fwrite(f, "P6\n640 480\n255\n");
        for (x = 0; x < 640 * 480; x++) $fwrite(f, "%c%c%c", fr[x][23:16], fr[x][15:8], fr[x][7:0]);
        $fclose(f);
        $display("[%0.3f ms] capture %s", $realtime / 1e6, name);
    endtask

    // ---------------------------------------------------------------- memoire du "coeur"
    logic [7:0] core_mem [0:65535];
    logic [7:0] expected [0:'hC31F];
    integer n_wr = 0;
    initial $readmemh("sim/expected.hex", expected);
    always @(posedge clk) if (dn_wr) begin core_mem[dn_addr[15:0]] = dn_data; n_wr++; end

    integer errors = 0;
    task automatic check_rom();
        integer i, bad = 0;
        for (i = 0; i < 'hC320; i++) if (core_mem[i] !== expected[i]) bad++;
        $display("[%0.3f ms] ROM recue : %0d octets ecrits, %0d differences", $realtime / 1e6, n_wr, bad);
        if (bad || n_wr != 'hC320) errors++;
        n_wr = 0;
    endtask

    task automatic press(input logic [31:0] b, input integer ms = 2);
        buttons = b;
        #(ms * 1e6);
        buttons = 0;
        #(2e6);
    endtask

    always @(posedge clk) if (trap) begin $display("ERREUR : le processeur s'est arrete (trap)"); $finish; end

    localparam logic [31:0] UP = 1, DOWN = 2, LEFT = 4, RIGHT = 8, CROSS = 16, CIRCLE = 32, L1 = 1 << 10;

    // compte les ecritures ecran pour wait_quiet
    integer osd_writes = 0;
    always @(posedge clk) if (osd_we) osd_writes++;
    always @(posedge sd_sck) osd_writes++;           // l'activite SD compte aussi

    task automatic settle(input integer ms);
        integer last;
        last = -1;
        while (last != osd_writes) begin last = osd_writes; #(ms * 1e6); end
    endtask

    always @(osd_visible or core_pause or core_reset)
        $display("[%0.3f ms] SYS : reset=%b osd=%b pause=%b  boutons=%h", $realtime / 1e6, core_reset, osd_visible, core_pause, buttons);
    always @(buttons) $display("[%0.3f ms] boutons=%h", $realtime / 1e6, buttons);
    initial begin
        #200 reset = 0;
        wait (osd_visible);
        settle(3);
        $display("[%0.3f ms] menu affiche, %0d secteurs lus, reset coeur = %b, OSD = %b",
                 $realtime / 1e6, card.reads, core_reset, osd_visible);
        if (!osd_visible || !core_reset) errors++;
        if (scen == 0) begin
            snap("sim/menu_1_liste.ppm");
            press(RIGHT); settle(1);                       // page suivante : selection 23
            repeat (9) begin press(DOWN); end              // -> 32 = pacman.rom
            settle(1);
            snap("sim/menu_2_selection.ppm");
            press(CROSS);
            wait (!core_reset);
            $display("[%0.3f ms] coeur demarre, OSD = %b", $realtime / 1e6, osd_visible);
            if (osd_visible) errors++;
            check_rom();
            #(2e6);
                        press(L1); settle(3);                          // rouvrir le menu
            $display("[%0.3f ms] L1 : OSD = %b, pause = %b, reset = %b", $realtime / 1e6, osd_visible, core_pause, core_reset);
            if (!osd_visible || !core_pause || core_reset) errors++;
            snap("sim/menu_3_reouvert.ppm");
            press(L1); #(1e6);                             // et le refermer
            $display("[%0.3f ms] L1 : OSD = %b, pause = %b", $realtime / 1e6, osd_visible, core_pause);
            if (osd_visible || core_pause) errors++;
        end else begin
            press(DOWN); press(CROSS); settle(2);          // entrer dans Hacks
            snap("sim/menu_4_sous_dossier.ppm");
            press(DOWN); press(CROSS);                     // Speedup.rom
            wait (!core_reset);
            check_rom();
            press(L1); settle(3);
            press(CIRCLE); settle(2);                      // dossier parent : Hacks reste selectionne
            snap("sim/menu_5_retour.ppm");
        end
        if (errors) $display("ECHEC (%0d erreurs)", errors);
        else        $display("OK : aucune erreur");
        $finish;
    end

    initial begin #(3e9); $display("ECHEC : delai depasse"); $finish; end
endmodule

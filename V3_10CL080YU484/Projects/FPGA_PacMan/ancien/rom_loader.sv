// Chargeur de ROM pour le coeur Pac-Man MiSTer.
//
// Le coeur MiSTer n'a pas de ROM figee : il recoit ses ROM au demarrage par un bus
// de telechargement (dn_addr / dn_data / dn_wr), comme le fait le menu MiSTer avec
// le fichier .mra. Ici, les ROM sont dans une memoire du FPGA initialisee par
// roms/pacman_rom.mif (32 Ko, produit par tools/make_rom_mif.py). Au demarrage, ce
// module recopie cette memoire dans le coeur, en reproduisant la disposition du
// fichier "Pac-Man (Midway).mra" :
//
//   adresse dn       contenu                         adresse dans le .mif
//   0000-3FFF        programme 16 Ko (6E 6F 6H 6J)   0000-3FFF
//   4000-7FFF        copie du programme              0000-3FFF
//   8000-8FFF        tuiles 5E (4 Ko)                4000-4FFF
//   9000-9FFF        sprites 5F (4 Ko)               5000-5FFF
//   C000-C0FF        PROM son 1M                     6000-60FF
//   C100-C1FF        PROM couleurs 4A                6100-61FF
//   C200-C2FF        PROM son 3M                     6200-62FF
//   C300-C31F        PROM palette 7F                 6300-631F
//
// Pendant la copie (environ 4 ms), busy = 1 : le coeur est tenu en reset.
module rom_loader (
    input  logic        clk,
    input  logic        reset,        // relance une copie complete
    output logic        busy,
    output logic [15:0] dn_addr,
    output logic [7:0]  dn_data,
    output logic        dn_wr
);
    // ---------------------------------------------------------------- ROM 32 Ko (.mif)
    logic [14:0] rom_addr;
    logic [7:0]  rom_q;

    altsyncram #(
        .operation_mode          ("ROM"),
        .width_a                 (8),
        .widthad_a               (15),
        .numwords_a              (32768),
        .outdata_reg_a           ("UNREGISTERED"),
        .address_aclr_a          ("NONE"),
        .outdata_aclr_a          ("NONE"),
        .clock_enable_input_a    ("BYPASS"),
        .clock_enable_output_a   ("BYPASS"),
        .init_file               ("roms/pacman_rom.mif"),
        .intended_device_family  ("Cyclone 10 LP"),
        .lpm_type                ("altsyncram"),
        .lpm_hint                ("ENABLE_RUNTIME_MOD=NO")
    ) u_rom (
        .clock0         (clk),
        .address_a      (rom_addr),
        .q_a            (rom_q),
        // ports inutilises
        .aclr0 (1'b0), .aclr1 (1'b0), .address_b (1'b1), .addressstall_a (1'b0),
        .addressstall_b (1'b0), .byteena_a (1'b1), .byteena_b (1'b1), .clock1 (1'b1),
        .clocken0 (1'b1), .clocken1 (1'b1), .clocken2 (1'b1), .clocken3 (1'b1),
        .data_a ({8{1'b1}}), .data_b (1'b1), .eccstatus (), .q_b (), .rden_a (1'b1),
        .rden_b (1'b1), .wren_a (1'b0), .wren_b (1'b0)
    );

    // ---------------------------------------------------------------- correspondance dn -> .mif
    function automatic logic [14:0] map_addr(input logic [15:0] a);
        if (a[15] == 1'b0)          map_addr = {1'b0, a[13:0]};          // programme (et sa copie)
        else if (a[15:12] == 4'h8)  map_addr = {3'b100, a[11:0]};        // 4000 + : tuiles
        else if (a[15:12] == 4'h9)  map_addr = {3'b101, a[11:0]};        // 5000 + : sprites
        else                        map_addr = {5'b11000, a[9:0]};       // 6000 + : PROM
    endfunction

    // ---------------------------------------------------------------- sequenceur
    // Un octet tous les 2 cycles : cycle 0 = adresse vers la ROM, cycle 1 = ecriture.
    logic [15:0] cnt;
    logic        phase;

    assign rom_addr = map_addr(cnt);

    always_ff @(posedge clk) begin
        dn_wr <= 1'b0;
        if (reset) begin
            cnt   <= 16'h0000;
            phase <= 1'b0;
            busy  <= 1'b1;
        end else if (busy) begin
            phase <= ~phase;
            if (phase) begin
                dn_addr <= cnt;
                dn_data <= rom_q;
                dn_wr   <= 1'b1;
                if (cnt == 16'h9FFF)       cnt <= 16'hC000;   // saute A000-BFFF (inutilise)
                else if (cnt == 16'hC31F)  busy <= 1'b0;      // fin
                else                       cnt <= cnt + 16'd1;
            end
        end
    end
endmodule

// Tampon d'image : remet l'ecran Pac-Man a la verticale et l'agrandit pour le 640x480.
//
// Le jeu produit 224 lignes de 288 pixels (6,15 MHz, environ 60,6 Hz), pour un
// moniteur tourne de 90 degres dans la borne. Chaque pixel est ecrit dans une memoire
// double port deja tournee (image debout : 224 de large x 288 de haut, 8 bits RGB332).
// Cote HDMI (25,2 MHz, 60 Hz), l'image est lue avec un facteur 5/3 :
// 288 x 5/3 = 480 lignes (toute la hauteur) et 224 x 5/3 = 373 colonnes, centrees.
// Les bandes de chaque cote sont noires.
//
// Rotation (identique a screen_rotate de MiSTer, sens horaire) :
//   pixel natif (x = 0..287 le long de la ligne, y = 0..223 numero de ligne)
//   -> pixel debout (u = 223 - y en colonne, w = x en ligne)
//   adresse = w * 224 + u
module video_rotate_scale #(
    parameter int SCREEN_W = 640,
    parameter int SCREEN_H = 480
) (
    // ---- cote jeu
    input  logic        clk_game,
    input  logic        ce_pix,       // 6 MHz (1 cycle sur 4)
    input  logic        hblank,
    input  logic        vblank,
    input  logic [7:0]  rgb332,       // {R[2:0], G[2:0], B[1:0]}
    // ---- cote HDMI
    input  logic        clk_pixel,
    input  logic [9:0]  cx,
    input  logic [9:0]  cy,
    output logic [23:0] rgb
);
    localparam int SRC_W   = 224;              // largeur debout
    localparam int SRC_H   = 288;              // hauteur debout
    localparam int OUT_W   = 373;              // 224 * 5 / 3
    localparam int X0      = (SCREEN_W - OUT_W) / 2;   // 133
    localparam int LAT     = 3;                // cycles de pipeline compenses

    // ================================================================ ecriture (domaine jeu)
    logic [8:0] wx;          // position dans la ligne native (0..287)
    logic [7:0] wy;          // ligne native (0..223)
    logic       de, de_d;
    logic       we;
    logic [15:0] waddr;
    logic [7:0]  wdata;

    assign de = ~hblank & ~vblank;

    always_ff @(posedge clk_game) begin
        we <= 1'b0;
        if (ce_pix) begin
            de_d <= de;
            if (vblank) begin
                wy <= 8'd0;
                wx <= 9'd0;
            end else if (de) begin
                if (wx < 9'(SRC_H) && wy < 8'(SRC_W)) begin
                    we    <= 1'b1;
                    // w * 224 + u, avec w = wx et u = 223 - wy
                    waddr <= 16'((16'(wx) << 8) - (16'(wx) << 5) + 16'(8'd223 - wy));
                    wdata <= rgb332;
                end
                wx <= wx + 9'd1;
            end else begin
                wx <= 9'd0;
                if (de_d) wy <= wy + 8'd1;     // fin de ligne
            end
        end
    end

    // memoire double horloge 64 Ko x 8 (64 512 octets utilises) -> blocs M9K
    logic [7:0] fb [0:65535];
    always_ff @(posedge clk_game)
        if (we) fb[waddr] <= wdata;

    // ================================================================ lecture (domaine HDMI)
    // etage 1 : coordonnees source.  floor(v * 3 / 5) = (v * 39322) >> 16, exact pour v < 480
    logic [10:0] ox;
    logic        vis1, vis2, vis3;
    logic [7:0]  su;
    logic [8:0]  sw;
    logic [15:0] raddr;
    logic [7:0]  q;

    always_comb ox = 11'(cx) + 11'(LAT) - 11'(X0);

    always_ff @(posedge clk_pixel) begin
        vis1 <= (11'(cx) + 11'(LAT) >= 11'(X0)) && (ox < 11'(OUT_W)) && (cy < 10'(SCREEN_H));
        su   <= 8'((27'(ox[8:0]) * 27'd39322) >> 16);
        sw   <= 9'((27'(cy)      * 27'd39322) >> 16);
        // etage 2 : adresse
        raddr <= 16'((16'(sw) << 8) - (16'(sw) << 5) + 16'(su));
        vis2  <= vis1;
        // etage 3 : lecture memoire
        q     <= fb[raddr];
        vis3  <= vis2;
        // etage 4 : RGB332 -> RGB888
        if (vis3)
            rgb <= {q[7:5], q[7:5], q[7:6],          // R
                    q[4:2], q[4:2], q[4:3],          // G
                    q[1:0], q[1:0], q[1:0], q[1:0]}; // B
        else
            rgb <= 24'h000000;
    end
endmodule

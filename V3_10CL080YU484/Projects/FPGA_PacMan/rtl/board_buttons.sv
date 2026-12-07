// Bouton KEY1 de la carte, en secours quand aucune manette n'est branchee.
//   appui court (< 1 s)  : insere une piece  (impulsion de 150 ms au relachement)
//   appui long  (>= 1 s) : depart 1 joueur   (impulsion de 150 ms au bout d'1 s)
module board_buttons #(
    parameter int CLK_HZ = 24_615_000
) (
    input  logic clk,
    input  logic key_n,      // actif bas, tirage 4,7 k sur la carte
    output logic coin,
    output logic start
);
    localparam int DEBOUNCE = CLK_HZ / 100;      // 10 ms
    localparam int LONG     = CLK_HZ;            // 1 s
    localparam int PULSE    = CLK_HZ / 1000 * 150;  // 150 ms

    logic [1:0] meta = 2'b11;
    logic       stable = 1'b1;                   // 1 = relache
    logic [$clog2(DEBOUNCE+1)-1:0] deb = '0;
    logic [$clog2(LONG+1)-1:0]     held = '0;
    logic       long_done = 1'b0;
    logic [$clog2(PULSE+1)-1:0]    coin_t = '0, start_t = '0;

    always_ff @(posedge clk) begin
        meta <= {meta[0], key_n};

        // anti-rebond
        if (meta[1] != stable) begin
            if (deb == DEBOUNCE[$bits(deb)-1:0]) begin
                stable <= meta[1];
                deb    <= '0;
            end else
                deb <= deb + 1'b1;
        end else
            deb <= '0;

        // duree d'appui
        if (coin_t  != '0) coin_t  <= coin_t  - 1'b1;
        if (start_t != '0) start_t <= start_t - 1'b1;

        if (!stable) begin                              // bouton enfonce
            if (held != LONG[$bits(held)-1:0]) held <= held + 1'b1;
            else if (!long_done) begin
                long_done <= 1'b1;
                start_t   <= PULSE[$bits(start_t)-1:0];
            end
        end else begin                                  // bouton relache
            if (held != '0 && !long_done)
                coin_t <= PULSE[$bits(coin_t)-1:0];
            held      <= '0;
            long_done <= 1'b0;
        end
    end

    assign coin  = (coin_t  != '0);
    assign start = (start_t != '0);
endmodule

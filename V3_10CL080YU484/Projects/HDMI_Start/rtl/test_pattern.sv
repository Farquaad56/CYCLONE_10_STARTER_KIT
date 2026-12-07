// Generateur de mires pour 640x480.
// mode 0 : barres de couleur 75 % + rampe de gris en bas
// mode 1 : degrades R/G/B
// mode 2 : damier 32x32 + croix centrale
// mode 3 : cadre (gauche rouge, haut vert, droite/bas bleu, comme la demo hdl-util)
module test_pattern (
    input  logic        clk_pixel,
    input  logic [1:0]  mode,
    input  logic [9:0]  cx,
    input  logic [9:0]  cy,
    output logic [23:0] rgb
);
    localparam int W = 640;
    localparam int H = 480;

    logic [7:0] r, g, b;
    logic [2:0] bar;
    logic [7:0] grey;

    always_comb begin
        bar  = 3'(cx / 10'd80);              // 8 barres de 80 pixels
        grey = 8'((16'(cx) * 16'd51) >> 7);  // 0..254 sur 640 pixels
        r = 8'd0; g = 8'd0; b = 8'd0;
        unique case (mode)
            2'd0: begin
                if (cy < 10'd360) begin
                    // blanc, jaune, cyan, vert, magenta, rouge, bleu, noir
                    r = (bar == 3'd0 || bar == 3'd1 || bar == 3'd4 || bar == 3'd5) ? 8'd191 : 8'd0;
                    g = (bar == 3'd0 || bar == 3'd1 || bar == 3'd2 || bar == 3'd3) ? 8'd191 : 8'd0;
                    b = (bar == 3'd0 || bar == 3'd2 || bar == 3'd4 || bar == 3'd6) ? 8'd191 : 8'd0;
                end else begin
                    r = grey; g = grey; b = grey;
                end
            end
            2'd1: begin
                if (cy < 10'd120)      r = grey;
                else if (cy < 10'd240) g = grey;
                else if (cy < 10'd360) b = grey;
                else begin r = grey; g = grey; b = grey; end
            end
            2'd2: begin
                if (cx[5] ^ cy[5]) begin r = 8'd255; g = 8'd255; b = 8'd255; end
                if (cx == 10'(W/2) || cy == 10'(H/2)) begin r = 8'd255; g = 8'd0; b = 8'd0; end
            end
            default: begin
                r = (cx == 10'd0) ? 8'd255 : 8'd0;
                g = (cy == 10'd0) ? 8'd255 : 8'd0;
                b = (cx == 10'(W-1) || cy == 10'(H-1)) ? 8'd255 : 8'd0;
            end
        endcase
    end

    always_ff @(posedge clk_pixel)
        rgb <= {r, g, b};
endmodule

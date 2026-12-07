// Test du tampon d'image : une mire synthetique au format natif Pac-Man (288 x 224,
// avec les memes blancs que le coeur) doit ressortir debout et agrandie en 640x480.
`timescale 1ns/1ps
module tb_video;
    logic clk_game = 0, clk_pixel = 0;
    always #20.31 clk_game  = ~clk_game;   // 24,615 MHz
    always #19.84 clk_pixel = ~clk_pixel;  // 25,2 MHz

    // ---- generateur de timing identique au coeur (hcnt 080-1FF, vcnt 0F8-1FF)
    logic [1:0] div = 0; logic ce = 0;
    always @(posedge clk_game) begin div <= div + 1; ce <= (div == 0); end
    logic [8:0] hcnt = 9'h080, vcnt = 9'h0F8;
    logic hblank = 1, vblank = 1;
    always @(posedge clk_game) if (ce) begin
        if (hcnt == 9'h1FF) hcnt <= 9'h080; else hcnt <= hcnt + 1;
        if (hcnt == 9'h0AF) begin
            if (vcnt == 9'h1FF) vcnt <= 9'h0F8; else vcnt <= vcnt + 1;
            if (vcnt == 9'h1EF) vblank <= 1; else if (vcnt == 9'h10F) vblank <= 0;
        end
        if (hcnt == 9'h097) hblank <= 1; else if (hcnt == 9'h0F7) hblank <= 0;
    end
    // position native du pixel en cours, pour fabriquer la mire
    integer nx = 0, ny = 0; logic de_d = 0;
    wire de = ~hblank & ~vblank;
    always @(posedge clk_game) if (ce) begin
        de_d <= de;
        if (vblank) begin nx <= 0; ny <= 0; end
        else if (de) nx <= nx + 1;
        else begin nx <= 0; if (de_d) ny <= ny + 1; end
    end
    function automatic [7:0] pat(input integer x, input integer y);
        pat = (x * 7 + y * 13) & 8'hFF;
    endfunction
    wire [7:0] rgb332 = de ? pat(nx, ny) : 8'h00;

    // ---- compteurs HDMI 800 x 525
    logic [9:0] cx = 0, cy = 0;
    always @(posedge clk_pixel) begin
        if (cx == 799) begin cx <= 0; cy <= (cy == 524) ? 0 : cy + 1; end
        else cx <= cx + 1;
    end
    logic [23:0] rgb;
    video_rotate_scale dut (.clk_game(clk_game), .ce_pix(ce), .hblank(hblank), .vblank(vblank),
        .rgb332(rgb332), .clk_pixel(clk_pixel), .cx(cx), .cy(cy), .rgb(rgb));

    // la sortie rgb correspond au pixel (cx, cy) d'un cycle plus tot (comme une mire registree)
    logic [9:0] px, py;
    always @(posedge clk_pixel) begin px <= cx; py <= cy; end

    integer errors = 0, checked = 0, f, frame = 0;
    function automatic [23:0] expand(input [7:0] q);
        expand = {q[7:5], q[7:5], q[7:6], q[4:2], q[4:2], q[4:3], q[1:0], q[1:0], q[1:0], q[1:0]};
    endfunction
    always @(posedge clk_pixel) begin
        if (px == 0 && py == 0) frame = frame + 1;
        if (frame == 3 && px < 640 && py < 480) begin
            integer u, w; logic [23:0] exp;
            if (px >= 133 && px < 133 + 373) begin
                u = ((px - 133) * 3) / 5; w = (py * 3) / 5;
                exp = expand(pat(w, 223 - u));     // natif : x = w, y = 223 - u
            end else exp = 24'h0;
            if (rgb !== exp) begin
                if (errors < 10) $display("ERREUR (%0d,%0d) : %h au lieu de %h", px, py, rgb, exp);
                errors = errors + 1;
            end
            checked = checked + 1;
            $fwrite(f, "%c%c%c", rgb[23:16], rgb[15:8], rgb[7:0]);
        end
        if (frame == 4) begin
            $display("pixels verifies : %0d, erreurs : %0d", checked, errors);
            $fclose(f); $finish;
        end
    end
    initial begin f = $fopen("tb_video_out.ppm", "wb"); $fwrite(f, "P6\n640 480\n255\n"); end
endmodule

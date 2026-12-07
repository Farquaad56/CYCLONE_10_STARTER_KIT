// Test de ps2_pad avec un modele simple de DualShock 2 en mode analogique
`timescale 1ns/1ps
module tb_ps2;
    logic clk = 0; always #20.31 clk = ~clk;
    logic reset = 1;
    logic cs_n, mosi, sclk; wire miso;
    logic [7:0] id; logic any_button;
    logic connected, up, down, left, right, start, select_, b_cross, b_circle, b_square, b_triangle, l1, r1;
    ps2_pad #(.CLK_HZ(24_615_000)) dut (.clk(clk), .reset(reset), .ps_cs_n(cs_n), .ps_mosi(mosi),
        .ps_miso(miso), .ps_sclk(sclk), .*);

    // ---- modele de manette
    logic present = 1;
    logic [7:0] resp [0:8];
    initial begin
        resp[0] = 8'hFF; resp[1] = 8'h73; resp[2] = 8'h5A;
        resp[3] = 8'b1111_0111;   // START appuye
        resp[4] = 8'b1011_1111;   // CROIX appuyee
        resp[5] = 8'h80; resp[6] = 8'h80;
        resp[7] = 8'h10;          // stick gauche X a gauche
        resp[8] = 8'h80;
    end
    integer bi = 0, bt = 0; logic dout = 1; logic [7:0] cmd = 0; logic [7:0] cmds [0:8];
    assign miso = (present && !cs_n) ? dout : 1'b1;     // tirage vers le haut
    always @(negedge cs_n) begin bi = 0; bt = 0; end
    always @(negedge sclk) if (!cs_n) dout = resp[bi][bt];
    always @(posedge sclk) if (!cs_n) begin
        cmd[bt] = mosi;
        if (bt == 7) begin cmds[bi] = cmd; bi = bi + 1; bt = 0; end else bt = bt + 1;
    end

    initial begin
        #1000 reset = 0;
        @(negedge cs_n); @(posedge cs_n); repeat (10) @(posedge clk);
        $display("commande : %h %h %h", cmds[0], cmds[1], cmds[2]);
        $display("id=%h bouton=%b connecte=%b start=%b select=%b gauche=%b droite=%b haut=%b croix=%b", id, any_button,
                 connected, start, select_, left, right, up, b_cross);
        if (connected && start && !select_ && left && !right && !up && b_cross && cmds[0]==8'h01 && cmds[1]==8'h42)
            $display("OK manette");
        else $display("ECHEC manette");
        present = 0;
        @(negedge cs_n); @(posedge cs_n); repeat (10) @(posedge clk);
        $display("sans manette : connecte=%b start=%b gauche=%b id=%h", connected, start, left, id);
        if (!connected && !start && !left && id == 8'hFF) $display("OK debranchee"); else $display("ECHEC debranchee");
        $finish;
    end
endmodule

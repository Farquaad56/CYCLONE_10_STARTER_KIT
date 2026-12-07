// Test du chargeur : chaque octet ecrit sur le bus dn doit venir de la bonne adresse du .mif
`timescale 1ns/1ps
module tb_loader;
    logic clk = 0; always #20 clk = ~clk;
    logic reset = 1, busy, dn_wr; logic [15:0] dn_addr; logic [7:0] dn_data;
    rom_loader dut (.*);
    function automatic [14:0] ref_map(input [15:0] a);
        if (a < 16'h8000) ref_map = a & 16'h3FFF;
        else if (a < 16'h9000) ref_map = 15'h4000 + (a - 16'h8000);
        else if (a < 16'hA000) ref_map = 15'h5000 + (a - 16'h9000);
        else ref_map = 15'h6000 + (a - 16'hC000);
    endfunction
    integer n = 0, err = 0; logic [15:0] last = 16'hFFFF;
    always @(posedge clk) if (dn_wr) begin
        logic [14:0] m; m = ref_map(dn_addr);
        if (dn_data !== (m[7:0] ^ {1'b0, m[14:8]})) begin err++; if (err < 5) $display("ERREUR %h", dn_addr); end
        if (dn_addr >= 16'hA000 && dn_addr < 16'hC000) err++;
        n++; last = dn_addr;
    end
    initial begin
        repeat (5) @(posedge clk); reset = 0;
        wait (!busy); repeat (5) @(posedge clk);
        $display("octets ecrits : %0d (attendu %0d), dernier %h, erreurs %0d", n, 16'hA000 + 16'h320, last, err);
        $finish;
    end
endmodule

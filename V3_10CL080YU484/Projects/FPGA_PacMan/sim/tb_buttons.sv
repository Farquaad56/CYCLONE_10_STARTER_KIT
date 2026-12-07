// Test de board_buttons avec une horloge reduite (CLK_HZ = 10 kHz) : 1 s = 10 000 cycles
`timescale 1us/1ns
module tb_buttons;
    logic clk = 0; always #50 clk = ~clk;
    logic key_n = 1, coin, start;
    board_buttons #(.CLK_HZ(10_000)) dut (.*);
    integer ncoin = 0, nstart = 0; logic pc = 0, ps = 0;
    always @(posedge clk) begin pc <= coin; ps <= start;
        if (coin & !pc) ncoin++; if (start & !ps) nstart++; end
    initial begin
        #100000 key_n = 0; #300000 key_n = 1;      // appui court 0,3 s
        #500000 key_n = 0; #1500000 key_n = 1;     // appui long 1,5 s
        #500000;
        $display("pieces=%0d departs=%0d -> %s", ncoin, nstart, (ncoin==1 && nstart==1) ? "OK" : "ECHEC");
        $finish;
    end
endmodule

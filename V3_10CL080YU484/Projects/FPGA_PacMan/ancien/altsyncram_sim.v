// Modele de simulation minimal de la ROM altsyncram (mode ROM, sortie non registree)
module altsyncram #(parameter operation_mode="ROM", width_a=8, widthad_a=15, numwords_a=32768,
    outdata_reg_a="UNREGISTERED", address_aclr_a="NONE", outdata_aclr_a="NONE",
    clock_enable_input_a="BYPASS", clock_enable_output_a="BYPASS", init_file="",
    intended_device_family="", lpm_type="", lpm_hint="")
 (input clock0, input [widthad_a-1:0] address_a, output [width_a-1:0] q_a,
  input aclr0, aclr1, address_b, addressstall_a, addressstall_b, byteena_a, byteena_b,
  clock1, clocken0, clocken1, clocken2, clocken3, input [width_a-1:0] data_a, input data_b,
  output eccstatus, output q_b, input rden_a, rden_b, wren_a, wren_b);
    reg [width_a-1:0] mem [0:numwords_a-1];
    reg [widthad_a-1:0] a;
    integer i;
    initial for (i = 0; i < numwords_a; i = i + 1) mem[i] = i[7:0] ^ i[14:8];  // contenu de test
    always @(posedge clock0) a <= address_a;
    assign q_a = mem[a];
endmodule

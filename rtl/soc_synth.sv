`include "soc.sv"

module soc_synth_top(
    input logic clk,
    input logic rst,
    output logic [31:0] observe
);
  soc soc_inst (
      .clk(clk),
      .rst(rst),
      .synth_observe(observe)
  );
endmodule

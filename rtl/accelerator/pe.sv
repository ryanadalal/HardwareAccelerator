module pe #(
  parameter int DATA_WIDTH = 8,
  parameter int ACC_WIDTH = 32
) (
  input logic clk, rst,
  input logic valid_in, clr_acc,
  input logic signed [DATA_WIDTH-1:0] a_in, b_in,
  output logic signed [DATA_WIDTH-1:0] a_out, b_out,
  output logic valid_out,
  output logic signed [ACC_WIDTH-1:0] acc_out
);
  always_ff @(posedge clk)
    if (rst) begin
      a_out <= '0;
      b_out <= '0;
      acc_out <= '0;
      valid_out <= '0;
    end else begin
      a_out <= a_in;
      b_out <= b_in;
      valid_out <= valid_in;
      if (clr_acc) acc_out <= '0;
      else if (valid_in) acc_out <= acc_out + a_in * b_in;
    end
endmodule

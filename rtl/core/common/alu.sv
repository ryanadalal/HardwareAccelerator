// alu.sv - 32-bit RV32I Arithmetic Logic Unit
module alu (
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic [ 3:0] alu_ctrl,
    output logic [31:0] result
);

  always_comb begin
    case (alu_ctrl)
      4'b0000: result = a + b;  // ADD
      4'b0001: result = a - b;  // SUB
      4'b0010: result = a << b[4:0];  // SLL (Shift Left Logical)
      4'b0011: result = ($signed(a) < $signed(b)) ? 32'd1 : 32'd0;  // SLT (Set Less Than Signed)
      4'b0100: result = (a < b) ? 32'd1 : 32'd0;  // SLTU (Set Less Than Unsigned)
      4'b0101: result = a ^ b;  // XOR
      4'b0110: result = a >> b[4:0];  // SRL (Shift Right Logical)
      4'b0111: result = $signed(a) >>> b[4:0];  // SRA
      4'b1000: result = a | b;  // OR
      4'b1001: result = a & b;  // AND
      default: result = 32'b0;
    endcase
  end

endmodule

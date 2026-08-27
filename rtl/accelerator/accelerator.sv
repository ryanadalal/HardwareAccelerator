`include "accelerator/controller.sv"
`include "accelerator/array.sv"

module accelerator #(
    parameter int DATA_WIDTH = 8,   // bit width of quantized input data
    parameter int ACC_WIDTH  = 32,  // bit width of output data
    parameter int ARRAY_ROWS = 16,  // matrix rows
    parameter int ARRAY_COLS = 16   // matrix columns
) (
    input logic clk,
    input logic rst,
    input logic start,  // CPU signal to trigger start
    input logic [15:0] K_dim,  // inner dimension of the matrix mul
    // M*K x K*N = M*N

    output logic busy,
    done,  // done triggers when c is correct & stable

    // SRAM Address Lines (driven to external input memory)
    output logic [15:0] a_addr,
    output logic [15:0] b_addr,

    // Matrix Data Inputs (from external SRAM)
    input logic signed [DATA_WIDTH-1:0] a_in[0:ARRAY_ROWS-1],
    input logic signed [DATA_WIDTH-1:0] b_in[0:ARRAY_COLS-1],

    // Result Matrix Output
    output logic signed [ACC_WIDTH-1:0] c_out[0:ARRAY_ROWS-1][0:ARRAY_COLS-1]
);
  logic clr_acc, valid_in;

  controller #(
      .ARRAY_ROWS(ARRAY_ROWS),
      .ARRAY_COLS(ARRAY_COLS)
  ) ctrl (
      .clk(clk),
      .rst(rst),
      .start(start),
      .K_dim(K_dim),
      .busy(busy),
      .done(done),
      .clr_acc(clr_acc),
      .valid_in(valid_in),
      .a_addr(a_addr),
      .b_addr(b_addr)
  );

  array #(
      .DATA_WIDTH(DATA_WIDTH),
      .ACC_WIDTH (ACC_WIDTH),
      .ARRAY_ROWS(ARRAY_ROWS),
      .ARRAY_COLS(ARRAY_COLS)
  ) arr (
      .clk(clk),
      .rst(rst),
      .valid_in(valid_in),
      .clr_acc(clr_acc),
      .a_in(a_in),
      .b_in(b_in),
      .c_out(c_out)
  );

endmodule

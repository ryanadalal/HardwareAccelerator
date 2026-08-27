`include "accelerator/pe.sv"

module array #(
    parameter int DATA_WIDTH = 8,   // bit width of quantized input data
    parameter int ACC_WIDTH  = 32,  // bit width of output data
    parameter int ARRAY_ROWS = 16,  // matrix rows
    parameter int ARRAY_COLS = 16   // matrix columns
) (
    input logic clk,
    rst,
    input logic valid_in,
    clr_acc,
    input logic signed [DATA_WIDTH-1:0] a_in[0:ARRAY_ROWS-1],
    input logic signed [DATA_WIDTH-1:0] b_in[0:ARRAY_COLS-1],
    output logic signed [ACC_WIDTH-1:0] c_out[0:ARRAY_ROWS-1][0:ARRAY_COLS-1]
);
  // wires between PEs
  logic signed [DATA_WIDTH-1:0] a_reg[0:ARRAY_ROWS-1][0:ARRAY_COLS];
  logic signed [DATA_WIDTH-1:0] b_reg[0:ARRAY_ROWS][0:ARRAY_COLS-1];
  logic valid_pe[0:ARRAY_ROWS-1][0:ARRAY_COLS-1];

  genvar i, j;
  generate
    for (i = 0; i < ARRAY_ROWS; i++) begin : row_loop
      if (i == 0) begin : gen_direct_a
        assign a_reg[i][0] = a_in[i];
      end else begin : gen_delay_a
        logic signed [DATA_WIDTH-1:0] delay_pipe[0: i-1]; // create a delay pipe for each row to delay the input data
        always_ff @(posedge clk) begin
          if (rst) begin
            for (int k = 0; k < i; k++) delay_pipe[k] <= '0;
          end else begin
            delay_pipe[0] <= a_in[i];  // get the new data
            for (int k = 1; k < i; k++)
            delay_pipe[k] <= delay_pipe[k-1];  // pass data through the pipe
          end
        end
        assign a_reg[i][0] = delay_pipe[i-1];  // move data from the pipe into the array
      end
    end
  endgenerate

  generate
    for (j = 0; j < ARRAY_COLS; j++) begin : col_loop
      if (j == 0) begin : gen_direct_b
        assign b_reg[0][j] = b_in[j];
      end else begin : gen_delay_b
        logic signed [DATA_WIDTH-1:0] delay_pipe[0:j-1];
        always_ff @(posedge clk) begin
          if (rst) begin
            for (int k = 0; k < j; k++) delay_pipe[k] <= '0;
          end else begin
            delay_pipe[0] <= b_in[j];
            for (int k = 1; k < j; k++) delay_pipe[k] <= delay_pipe[k-1];
          end
        end
        assign b_reg[0][j] = delay_pipe[j-1];
      end
    end
  endgenerate

  generate
    for (i = 0; i < ARRAY_ROWS; i++) begin : pe_row_loop
      for (j = 0; j < ARRAY_COLS; j++) begin : pe_col_loop
        localparam int VALID_DELAY = i + j;
        if (VALID_DELAY == 0) begin : gen_valid_direct
          assign valid_pe[i][j] = valid_in;
        end else begin : gen_valid_delay
          logic valid_pipe[0:VALID_DELAY-1];
          always_ff @(posedge clk) begin
            if (rst) begin
              for (int k = 0; k < VALID_DELAY; k++) valid_pipe[k] <= 1'b0;
            end else begin
              valid_pipe[0] <= valid_in;
              for (int k = 1; k < VALID_DELAY; k++) valid_pipe[k] <= valid_pipe[k-1];
            end
          end
          assign valid_pe[i][j] = valid_pipe[VALID_DELAY-1];
        end
        pe #(
            .DATA_WIDTH(DATA_WIDTH),
            .ACC_WIDTH (ACC_WIDTH)
        ) pe_inst (
            .clk(clk),
            .rst(rst),
            .valid_in(valid_pe[i][j]),
            .clr_acc(clr_acc),
            .a_in(a_reg[i][j]),
            .b_in(b_reg[i][j]),
            .a_out(a_reg[i][j+1]),
            .b_out(b_reg[i+1][j]),
            .valid_out(),
            .acc_out(c_out[i][j])
        );
      end
    end
  endgenerate
endmodule

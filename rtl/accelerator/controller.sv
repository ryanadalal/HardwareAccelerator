module controller #(
    parameter logic [15:0] ARRAY_ROWS = 16,  // matrix rows
    parameter logic [15:0] ARRAY_COLS = 16   // matrix columns
) (
    input logic clk,
    rst,

    input logic start,  // cpu start trigger
    input logic [15:0] K_dim,  // inner dimension of the matrix mul
    // M*K x K*N = M*N

    output logic busy,
    done,  // done triggers when c is correct & stable

    output logic clr_acc,  // clears the PEs
    output logic valid_in, // prevent garbage data from being accumulated into the PEs

    output logic [15:0] a_addr,
    b_addr  // addresses for input matrices A & B
);
  typedef enum logic [2:0] {
    ST_IDLE = 3'b000,
    ST_CLEAR   = 3'b001,
    ST_COMPUTE = 3'b010,
    ST_DRAIN   = 3'b011,
    ST_DONE    = 3'b100
  } state_t;

  state_t state, next_state;

  logic [15:0] k_count;  // tracks count for elements entering array
  logic [15:0] drain_count;  // tracks count for data propograting through array

  localparam logic [15:0] DRAIN_LATENCY = ARRAY_ROWS + ARRAY_COLS - 16'd2;

  always_ff @(posedge clk) begin
    if (rst) begin
      state <= ST_IDLE;
      k_count <= 16'd0;
      drain_count <= 16'd0;
    end else begin
      state <= next_state;
      if (state == ST_COMPUTE) k_count <= k_count + 16'd1;
      else k_count <= 16'd0;

      if (state == ST_DRAIN) drain_count <= drain_count + 16'd1;
      else drain_count <= 16'd0;
    end
  end

  always_comb begin
    next_state = state;
    case (state)
      ST_IDLE: begin
        if (start) next_state = ST_CLEAR;
      end
      ST_CLEAR: begin
        next_state = ST_COMPUTE;
      end
      ST_COMPUTE: begin
        if ((K_dim == 16'd0) || (k_count == K_dim - 1)) next_state = ST_DRAIN;
      end
      ST_DRAIN: begin
        if (drain_count == DRAIN_LATENCY) next_state = ST_DONE;
      end
      ST_DONE: begin
        next_state = ST_IDLE;
      end
      default: next_state = ST_IDLE;
    endcase
  end

  assign busy = (state != ST_IDLE);
  assign done = (state == ST_DONE);
  assign clr_acc = (state == ST_CLEAR);
  assign valid_in = (state == ST_COMPUTE);
  assign a_addr = (state == ST_COMPUTE) ? k_count : 16'd0;
  assign b_addr = (state == ST_COMPUTE) ? k_count : 16'd0;
endmodule

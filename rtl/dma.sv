// pipelined dma 
// write for i is performed concurrently with read for i+1
// intended only for the accelerator not general purpose
module dma (
    input logic clk,
    input logic rst,

    input logic [31:0] src_addr,
    input logic [31:0] dest_addr,
    input logic [15:0] transfer_size,
    input logic start_transfer,

    output logic [31:0] read_addr,
    output logic [31:0] write_addr,
    input logic [31:0] read_data,
    output logic [31:0] write_data,
    output logic read_en,
    output logic write_en,

    output logic transfer_done
);
  typedef enum logic [1:0] {
    IDLE,
    TRANSFER,
    DONE
  } status_e;

  status_e state;

  logic [15:0] read_counter;

  assign read_en    = (state == TRANSFER);
  assign read_addr  = src_addr + {16'd0, read_counter};
  assign write_data = read_data;
  assign write_en   = (state == TRANSFER);
  assign write_addr = dest_addr + {16'd0, read_counter};

  always_ff @(posedge clk) begin
    if (rst) begin
      state         <= IDLE;
      read_counter  <= 16'b0;
      transfer_done <= 1'b0;
    end else begin
      case (state)
        IDLE: begin
          transfer_done <= 1'b0;
          if (start_transfer) begin
            read_counter <= 16'b0;
            state        <= (transfer_size == 16'd0) ? DONE : TRANSFER;
          end
        end

        TRANSFER: begin
          if (read_counter + 16'd4 < transfer_size) begin
            read_counter <= read_counter + 16'd4;
          end else begin
            state <= DONE;
          end
        end

        DONE: begin
          transfer_done <= 1'b1;
          state         <= IDLE;
        end

        default: begin
          state         <= IDLE;
          read_counter  <= 16'b0;
          transfer_done <= 1'b0;
        end
      endcase
    end
  end
endmodule

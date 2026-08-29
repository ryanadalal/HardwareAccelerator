// pipelined dma 
// use capture phase to minimize crit path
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
  typedef enum logic [2:0] {
    IDLE,
    READ,
    CAPTURE,
    WRITE,
    DONE
  } status_e;

  status_e state;

  logic [15:0] transfer_counter;
  logic [31:0] source_base;
  logic [31:0] destination_base;
  logic [15:0] transfer_bytes;
  logic [31:0] captured_read_data;
  logic [31:0] next_read_data;
  logic source_is_cpu;
  logic destination_is_cpu;

  assign source_is_cpu = (source_base[31:24] == 8'h80);
  assign destination_is_cpu = (destination_base[31:24] == 8'h80);
  assign read_en    = (state == READ) ||
                      ((state == CAPTURE) &&
                       !(source_is_cpu && destination_is_cpu) &&
                       (transfer_counter + 16'd4 < transfer_bytes)) ||
                      ((state == WRITE) && source_is_cpu && !destination_is_cpu &&
                       (transfer_counter + 16'd4 < transfer_bytes));
  assign read_addr  = source_base + {16'd0, transfer_counter} +
                      ((state == WRITE) &&
                       (transfer_counter + 16'd4 < transfer_bytes) ? 32'd8 :
                       (((state == CAPTURE) || (state == WRITE)) &&
                        (transfer_counter + 16'd4 < transfer_bytes) ? 32'd4 : 32'd0));
  assign write_data = captured_read_data;
  assign write_en = (state == WRITE);
  assign write_addr = destination_base + {16'd0, transfer_counter};

  always_ff @(posedge clk) begin
    if (rst) begin
      state              <= IDLE;
      transfer_counter   <= 16'b0;
      source_base        <= 32'b0;
      destination_base   <= 32'b0;
      transfer_bytes     <= 16'b0;
      captured_read_data <= 32'b0;
      next_read_data     <= 32'b0;
      transfer_done      <= 1'b0;
    end else begin
      case (state)
        IDLE: begin
          if (start_transfer) begin
            transfer_done <= 1'b0;
            transfer_counter <= 16'b0;
            source_base <= src_addr;
            destination_base <= dest_addr;
            transfer_bytes <= transfer_size;
            state <= (transfer_size == 16'd0) ? DONE : READ;
          end
        end

        READ: begin
          if (!source_is_cpu) captured_read_data <= read_data;
          state <= CAPTURE;
        end

        CAPTURE: begin
          if (source_is_cpu) captured_read_data <= read_data;
          else next_read_data <= read_data;
          state <= WRITE;
        end

        WRITE: begin
          if (transfer_counter + 16'd4 < transfer_bytes) begin
            transfer_counter <= transfer_counter + 16'd4;
            if (source_is_cpu && destination_is_cpu) begin
              state <= READ;
            end else begin
              if (source_is_cpu) captured_read_data <= read_data;
              else begin
                captured_read_data <= next_read_data;
                next_read_data <= read_data;
              end
              state <= WRITE;
            end
          end else state <= DONE;
        end

        DONE: begin
          transfer_done <= 1'b1;
          state         <= IDLE;
        end

        default: begin
          state            <= IDLE;
          transfer_counter <= 16'b0;
          transfer_done    <= 1'b0;
        end
      endcase
    end
  end
endmodule

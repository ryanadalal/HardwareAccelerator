module memory #(
    parameter int MEM_SIZE = 262144,
`ifdef YOSYS
    parameter HEX_FILE = "program.hex"
`else
    parameter string HEX_FILE = "program.hex"
`endif
) (
    input logic clk,
    input logic [31:0] instr_addr,
    output logic [31:0] instr_data,
    input logic [31:0] data_addr,
    input logic [31:0] data_write_data,
    output logic [31:0] data_read_data,
    input logic data_mem_write_en,
    input logic data_mem_read_en,
    input logic [1:0] data_size,
    input logic data_load_unsigned,
    output logic data_misaligned
);

  logic [31:0] mem[0:MEM_SIZE-1];
`ifndef YOSYS
  string image_file;
  initial begin
    if (!$value$plusargs("hex=%s", image_file)) image_file = HEX_FILE;
    $readmemh(image_file, mem);
  end
`endif

  assign instr_data = mem[instr_addr[19:2]];

  always_comb begin
    data_read_data = 32'b0;
    if (data_mem_read_en) begin
      case (data_size)
        2'd0: begin
          if (data_load_unsigned)
            data_read_data = {24'b0, mem[data_addr[19:2]][8*data_addr[1:0] +: 8]};
          else
            data_read_data = {{24{mem[data_addr[19:2]][8*data_addr[1:0] + 7]}},
                              mem[data_addr[19:2]][8*data_addr[1:0] +: 8]};
        end
        2'd1: begin
          if (data_load_unsigned)
            data_read_data = {16'b0, mem[data_addr[19:2]][8*data_addr[1:0] +: 16]};
          else
            data_read_data = {{16{mem[data_addr[19:2]][8*data_addr[1:0] + 15]}},
                              mem[data_addr[19:2]][8*data_addr[1:0] +: 16]};
        end
        2'd2: data_read_data = mem[data_addr[19:2]];
        default: data_read_data = 32'b0;
      endcase
    end
  end

  assign data_misaligned = (data_mem_read_en || data_mem_write_en) &&
    ((data_size == 2'd1 && data_addr[0]) ||
     (data_size == 2'd2 && (|data_addr[1:0])));

  always_ff @(posedge clk) begin
    if (data_mem_write_en && !data_misaligned) begin
      case (data_size)
        2'd0: mem[data_addr[19:2]][8*data_addr[1:0]+:8] <= data_write_data[7:0];
        2'd1: mem[data_addr[19:2]][8*data_addr[1:0]+:16] <= data_write_data[15:0];
        default: mem[data_addr[19:2]] <= data_write_data;
      endcase
    end
  end
endmodule

`include "core/cpu.sv"
`include "mmio.sv"
`include "accelerator/accelerator.sv"

// the soc uses the riscv cpu + the accelerator (thru a mmio interface)

module soc #(
`ifdef YOSYS
    parameter HEX_FILE = "program.hex"
`else
    parameter string HEX_FILE = "program.hex"
`endif
) (
    input logic clk,
    input logic rst,
    output logic [31:0] synth_observe
);
  logic [31:0] cpu_imem_addr, cpu_imem_rdata;
  logic [31:0] cpu_dmem_addr, cpu_dmem_wdata, cpu_dmem_rdata;
  logic cpu_dmem_write_en, cpu_dmem_read_en;
  logic [1:0] cpu_dmem_size;
  logic cpu_dmem_load_unsigned;
  logic [31:0] cpu_debug_pc, cpu_debug_inst, cpu_debug_alu_result;
  logic [31:0] cpu_debug_bp_predictions, cpu_debug_bp_mispredicts;
  logic [31:0] cpu_debug_bp_hits, cpu_debug_load_use_stalls;
  logic [31:0] cpu_debug_instructions;
  logic [31:0] ram_rdata;
  logic [31:0] mmio_rdata;
  logic [31:0] cpu_mmio_rdata;
  logic cpu_read_mmio;
  logic signed [7:0] accelerator_a_mem[0:65535];
  logic signed [7:0] accelerator_b_mem[0:65535];
  logic signed [31:0] accelerator_c_mem[0:255];
  logic signed [7:0] accelerator_a_in[0:15];
  logic signed [7:0] accelerator_b_in[0:15];
  logic signed [31:0] accelerator_c_out[0:15][0:15];
  logic [31:0] dma_src_addr, dma_read_addr, dma_write_data;
  logic [31:0] dma_read_data;
  logic [31:0] dma_dest_addr, dma_write_addr;
  logic [15:0] dma_transfer_size;
  logic dma_start, dma_read_en, dma_write_en, dma_done;
  logic        dma_busy;
  logic        accelerator_start;
  logic [15:0] accelerator_k_dim;
  logic [15:0] accelerator_a_base;
  logic [15:0] accelerator_b_base;
  logic [15:0] accelerator_a_offset;
  logic [15:0] accelerator_b_offset;
  logic        accelerator_busy;
  logic        accelerator_done;
  // --- Address Decoding Logic ---
  // 0x8000_0000 - 0x800F_FFFF: Main RAM
  // 0x9000_0000 - 0x9000_003F: MMIO Registers (Accel + DMA)
  // 0x9300_0000 - 0x9300_03FF: Accelerator Matrix C (DMA source only)
  // NEED TO MOVE RAM TO BELOW 0x8 to enable larger RAM sizes
  // keep for now bc simpler for testing
  logic        sel_mmio;

  assign sel_mmio = (cpu_dmem_addr[31:16] == 16'h9000);

  assign cpu_dmem_rdata = cpu_read_mmio ? cpu_mmio_rdata : ram_rdata;

  always_ff @(posedge clk) begin
    if (rst) begin
      cpu_mmio_rdata <= 32'b0;
      cpu_read_mmio <= 1'b0;
    end else begin
      cpu_read_mmio <= cpu_dmem_read_en && sel_mmio;
      if (cpu_dmem_read_en && sel_mmio) cpu_mmio_rdata <= mmio_rdata;
    end
  end

  cpu #(
      .HEX_FILE(HEX_FILE),
      .INTERNAL_MEMORY(1'b0)
  ) cpu_inst (
      .clk(clk),
      .rst_n(!rst),
      .instruction_memory_address(cpu_imem_addr),
      .instruction_memory_read_data(cpu_imem_rdata),
      .data_memory_address(cpu_dmem_addr),
      .datamemory_write_data(cpu_dmem_wdata),
      .datamemory_read_data(cpu_dmem_rdata),
      .data_memory_write_en(cpu_dmem_write_en),
      .data_memory_read_en(cpu_dmem_read_en),
      .data_memory_size(cpu_dmem_size),
      .data_memory_load_unsigned(cpu_dmem_load_unsigned),
      .debug_pc(cpu_debug_pc),
      .debug_inst(cpu_debug_inst),
      .debug_alu_result(cpu_debug_alu_result),
      .debug_bp_predictions(cpu_debug_bp_predictions),
      .debug_bp_mispredicts(cpu_debug_bp_mispredicts),
      .debug_bp_hits(cpu_debug_bp_hits),
      .debug_load_use_stalls(cpu_debug_load_use_stalls),
      .debug_instructions(cpu_debug_instructions)
  );

  always_ff @(posedge clk) begin
    if (rst) dma_busy <= 1'b0;
    else if (dma_start) dma_busy <= 1'b1;
    else if (dma_done) dma_busy <= 1'b0;
  end

  logic [31:0] final_ram_addr;
  logic        final_ram_read_en;

  logic        dma_source_cpu;
  logic        dma_dest_cpu;
  // in the future need to support multiple masters and more options
  assign dma_source_cpu = (dma_read_addr[31:24] == 8'h80);
  assign dma_dest_cpu = (dma_write_addr[31:24] == 8'h80);
  assign final_ram_addr = dma_busy ? (dma_source_cpu ? dma_read_addr : dma_write_addr) : cpu_dmem_addr;
  assign final_ram_read_en = dma_busy ? (dma_source_cpu && dma_read_en) :
                             (cpu_dmem_read_en && !sel_mmio);

  memory #(
      .MEM_SIZE(262144),
      .HEX_FILE(HEX_FILE)
  ) ram_inst (
      .clk(clk),
      .instr_addr(cpu_imem_addr),
      .instr_data(cpu_imem_rdata),
      .data_addr(final_ram_addr),
      .data_read_data(ram_rdata),
      .data_mem_write_en(dma_busy ? (dma_dest_cpu && dma_write_en) :
                         (cpu_dmem_write_en && !sel_mmio)),
      .data_mem_read_en(final_ram_read_en),
      .data_write_data(dma_busy ? dma_write_data : cpu_dmem_wdata),
      .data_size(dma_busy ? 2'd2 : cpu_dmem_size),
      .data_load_unsigned(dma_busy ? 1'b1 : cpu_dmem_load_unsigned),
      .data_misaligned()
  );

  accelerator accelerator_inst (
      .clk(clk),
      .rst(rst),
      .start(accelerator_start),
      .K_dim(accelerator_k_dim),
      .a_addr(accelerator_a_offset),
      .b_addr(accelerator_b_offset),
      .a_in(accelerator_a_in),
      .b_in(accelerator_b_in),
      .c_out(accelerator_c_out),
      .busy(accelerator_busy),
      .done(accelerator_done)
  );

  always_comb begin
    for (int i = 0; i < 16; i++) begin
      accelerator_a_in[i] = accelerator_a_mem[{16'b0, accelerator_a_base} +
                                               {16'b0, accelerator_a_offset} + i * accelerator_k_dim];
      accelerator_b_in[i] = accelerator_b_mem[{16'b0, accelerator_b_base} +
                                               {16'b0, accelerator_b_offset} * 16 + i];
    end

    for (int i = 0; i < 16; i++) begin
      for (int j = 0; j < 16; j++) begin
        accelerator_c_mem[i*16+j] = accelerator_c_out[i][j];
      end
    end

    dma_read_data = ram_rdata;
    if (dma_read_addr[31:24] == 8'h91)
      dma_read_data = {
        accelerator_a_mem[dma_read_addr[15:0]+16'd3],
        accelerator_a_mem[dma_read_addr[15:0]+16'd2],
        accelerator_a_mem[dma_read_addr[15:0]+16'd1],
        accelerator_a_mem[dma_read_addr[15:0]+16'd0]
      };
    else if (dma_read_addr[31:24] == 8'h92)
      dma_read_data = {
        accelerator_b_mem[dma_read_addr[15:0]+16'd3],
        accelerator_b_mem[dma_read_addr[15:0]+16'd2],
        accelerator_b_mem[dma_read_addr[15:0]+16'd1],
        accelerator_b_mem[dma_read_addr[15:0]+16'd0]
      };
    else if (dma_read_addr[31:24] == 8'h93) dma_read_data = accelerator_c_mem[dma_read_addr[9:2]];
  end

  always_ff @(posedge clk) begin
    if (dma_write_en && (dma_write_addr[31:24] == 8'h91)) begin
      accelerator_a_mem[dma_write_addr[15:0]+16'd0] <= dma_write_data[7:0];
      accelerator_a_mem[dma_write_addr[15:0]+16'd1] <= dma_write_data[15:8];
      accelerator_a_mem[dma_write_addr[15:0]+16'd2] <= dma_write_data[23:16];
      accelerator_a_mem[dma_write_addr[15:0]+16'd3] <= dma_write_data[31:24];
    end
  end

  always_ff @(posedge clk) begin
    if (dma_write_en && (dma_write_addr[31:24] == 8'h92)) begin
      accelerator_b_mem[dma_write_addr[15:0]+16'd0] <= dma_write_data[7:0];
      accelerator_b_mem[dma_write_addr[15:0]+16'd1] <= dma_write_data[15:8];
      accelerator_b_mem[dma_write_addr[15:0]+16'd2] <= dma_write_data[23:16];
      accelerator_b_mem[dma_write_addr[15:0]+16'd3] <= dma_write_data[31:24];
    end
  end

  dma dma_inst (
      .clk           (clk),
      .rst           (rst),
      .src_addr      (dma_src_addr),
      .dest_addr     (dma_dest_addr),
      .transfer_size (dma_transfer_size),
      .start_transfer(dma_start),
      .read_addr     (dma_read_addr),
      .write_addr    (dma_write_addr),
      .read_data     (dma_read_data),
      .write_data    (dma_write_data),
      .read_en       (dma_read_en),
      .write_en      (dma_write_en),
      .transfer_done (dma_done)
  );

  mmio mmio_inst (
      .clk(clk),
      .rst(rst),
      .addr(cpu_dmem_addr[5:0]),
      .wdata(cpu_dmem_wdata),
      .rdata(mmio_rdata),
      .write_en(cpu_dmem_write_en && sel_mmio),
      .read_en(cpu_dmem_read_en && sel_mmio),

      .accelerator_start (accelerator_start),
      .accelerator_done  (accelerator_done),
      .accelerator_busy  (accelerator_busy),
      .accelerator_K_dim (accelerator_k_dim),
      .accelerator_a_addr(accelerator_a_base),
      .accelerator_b_addr(accelerator_b_base),

      .dma_src_addr(dma_src_addr),
      .dma_dest_addr(dma_dest_addr),
      .dma_transfer_size(dma_transfer_size),
      .dma_start(dma_start),
      .dma_done(dma_done)
  );

  assign synth_observe = cpu_debug_pc ^
                         cpu_debug_inst ^
                         cpu_debug_alu_result ^
                         cpu_debug_bp_predictions ^
                         cpu_debug_bp_mispredicts ^
                         cpu_debug_bp_hits ^
                         cpu_debug_load_use_stalls ^
                         cpu_debug_instructions ^
                         ram_rdata ^
                         mmio_rdata ^
                         {30'b0, dma_busy, accelerator_busy};

endmodule

`include "common/cpu_types.svh"
`include "common/memory.sv"
`include "common/alu.sv"
`include "common/decoder.sv"
`include "common/regfile.sv"
`include "common/control_unit.sv"
`include "frontend/btb.sv"
`include "hazards/hazard.sv"
`include "pipeline/pipeline_regs.sv"
`include "decode/decode.sv"
`include "execute/execute.sv"
`include "csr/csr.sv"

import cpu_types::*;

// riscv rv321 5 stage pipelined cpu

module cpu #(
`ifdef YOSYS
    parameter HEX_FILE = "program.hex",
`else
    parameter string HEX_FILE = "program.hex",
`endif
    parameter bit INTERNAL_MEMORY = 1'b1
) (
    input logic clk,
    input logic rst_n,

    output logic [31:0] instruction_memory_address,
    input  logic [31:0] instruction_memory_read_data,

    output logic [31:0] data_memory_address,
    output logic [31:0] datamemory_write_data,
    input logic [31:0] datamemory_read_data,
    output logic data_memory_write_en,
    output logic data_memory_read_en,
    output logic [1:0] data_memory_size,
    output logic data_memory_load_unsigned,

    output logic [31:0] debug_pc,
    output logic [31:0] debug_inst,
    output logic [31:0] debug_alu_result,
    output logic [31:0] debug_bp_predictions,
    output logic [31:0] debug_bp_mispredicts,
    output logic [31:0] debug_bp_hits,
    output logic [31:0] debug_load_use_stalls,
    output logic [31:0] debug_instructions
);

  instruction_port_t instruction_port;
  data_port_t data_port;
  performance_counters_t performance_counters;

  decode_stage_t id;
  decode_stage_t id_next;
  decode_wires_t id_wires;
  execute_stage_t ex;
  execute_stage_t ex_next;
  execute_alu_wires_t ex_alu_wires;
  logic [31:0] ex_alu_result;
  execute_control_wires_t ex_control;
  memory_stage_t mem;
  memory_stage_t mem_next;
  memory_response_stage_t mem_response;
  memory_wires_t mem_wires;
  writeback_stage_t wb;
  writeback_stage_t wb_next;
  writeback_wires_t wb_wires;
  csr_state_t csr;
  csr_wires_t csr_wires;
  trap_check_wires_t trap_check;
  trap_action_wires_t trap_action;
  forwarding_wires_t forwarding;
  hazard_control_t hazard;

  logic [31:0] if_pc;
  logic [31:0] if_response_pc;
  logic [31:0] if_instruction;
  logic if_response_valid;
  logic discard_in_flight;
  decode_stage_t fetch_buffer;
  logic fetch_buffer_valid;
  logic [31:0] internal_instruction_memory_read_data;
  logic [31:0] internal_datamemory_read_data;
  logic [31:0] reg_rs1_data;
  logic [31:0] reg_rs2_data;
  logic [31:0] trap_vector;
  logic ex_instruction_misaligned;
  logic ex_flush_redirect;
  logic id_illegal;
  logic id_trap_taken;
  logic older_trap_taken;
  logic trap_taken;
  logic load_use_hazard;
  logic [31:0] bp_predictions;
  logic [31:0] bp_mispredicts;
  logic [31:0] bp_hits;
  logic [31:0] load_use_stalls;
  logic [31:0] retired_instructions;
  logic if_predict_taken;
  logic if_btb_hit;
  logic if_is_branch;
  logic if_is_jump;
  logic [31:0] if_predicted_next_pc;
  logic btb_redirect_valid;
  logic redirect_valid;
  logic [31:0] redirect_target;

  assign instruction_port.address = if_pc;
  assign instruction_port.read_data = INTERNAL_MEMORY ?
      internal_instruction_memory_read_data : instruction_memory_read_data;
  assign instruction_memory_address = instruction_port.address;
  assign if_instruction = instruction_port.read_data;

  assign data_port.address = mem.alu_result;
  assign data_port.write_data = mem.rs2_data;
  assign data_port.write_en = mem.mem_write_en;
  assign data_port.read_en = mem.mem_read_en;
  assign data_port.size = mem.size;
  assign data_port.load_unsigned = mem.load_unsigned;
  assign data_port.read_data = INTERNAL_MEMORY ?
      internal_datamemory_read_data : datamemory_read_data;
  assign data_memory_address = data_port.address;
  assign datamemory_write_data = data_port.write_data;
  assign data_memory_write_en = data_port.write_en;
  assign data_memory_read_en = data_port.read_en;
  assign data_memory_size = data_port.size;
  assign data_memory_load_unsigned = data_port.load_unsigned;
  assign mem_wires.read_data = data_port.read_data;

  memory #(
      .MEM_SIZE(262144),
      .HEX_FILE(HEX_FILE)
  ) memory_inst (
      .clk(clk),
      .instr_addr(instruction_port.address),
      .instr_data(internal_instruction_memory_read_data),
      .data_addr(data_port.address),
      .data_write_data(data_port.write_data),
      .data_read_data(internal_datamemory_read_data),
      .data_mem_write_en(INTERNAL_MEMORY && data_port.write_en),
      .data_mem_read_en(INTERNAL_MEMORY && data_port.read_en),
      .data_size(data_port.size),
      .data_load_unsigned(data_port.load_unsigned),
      .data_misaligned()
  );

  always_comb begin
    id_next = '0;
    if (fetch_buffer_valid) begin
      id_next = fetch_buffer;
    end else begin
      id_next.pc = if_response_pc;
      id_next.valid = if_response_valid && !discard_in_flight;
      id_next.instruction = discard_in_flight ? 32'h0000_0013 : if_instruction;
      id_next.pred_next_pc = if_predicted_next_pc;
    end
  end

  btb btb_inst (
      .clk(clk),
      .rst_n(rst_n),
      .if_pc(if_response_pc),
      .if_instruction(if_instruction),
      .predicted_next_pc(if_predicted_next_pc),
      .predict_taken(if_predict_taken),
      .btb_hit(if_btb_hit),
      .is_branch(if_is_branch),
      .is_jump(if_is_jump),
      .update_pc(ex.pc),
      .update_control_transfer(ex_control.control_transfer),
      .update_target(ex_control.branch_target),
      .update_mispredict(ex_control.mispredict),
      .update_jump(ex.jump_en),
      .update_branch_taken(ex_control.branch_taken),
      .update_enable(!trap_taken),
      .predictions(bp_predictions),
      .mispredicts(bp_mispredicts),
      .hits(bp_hits)
  );

  assign ex_flush_redirect = ex_control.mispredict || ex.mret_en;
  assign btb_redirect_valid = if_response_valid && !discard_in_flight &&
      !fetch_buffer_valid && !hazard.stall_pc && if_predict_taken;
  assign redirect_valid = ex_flush_redirect || btb_redirect_valid;
  assign redirect_target = ex.mret_en ? csr.mepc :
                           ex_control.mispredict ? ex_control.actual_next_pc :
                           if_predicted_next_pc;

  // use a buffer to hold instructions that arrive after deciding to stall
  // use discard in flight to discard uneeded instructions already fetched
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      if_pc <= 32'h8000_0000;
      if_response_pc <= 32'b0;
      if_response_valid <= 1'b0;
      discard_in_flight <= 1'b0;
      fetch_buffer <= '0;
      fetch_buffer_valid <= 1'b0;
    end else begin
      if_response_pc <= if_pc;
      if_response_valid <= 1'b1;
      if (trap_taken) begin
        if_pc <= trap_vector;
        discard_in_flight <= 1'b1;
        fetch_buffer_valid <= 1'b0;
      end else if (redirect_valid) begin
        if_pc <= redirect_target;
        discard_in_flight <= 1'b1;
        fetch_buffer_valid <= 1'b0;
      end else if (discard_in_flight) begin
        if (!hazard.stall_pc) begin
          discard_in_flight <= 1'b0;
          if_pc <= if_pc + 32'd4;
        end
      end else if (!hazard.stall_pc) begin
        if (fetch_buffer_valid) begin
          if_pc <= fetch_buffer.pc + 32'd4;
          if_response_valid <= 1'b0;
          fetch_buffer_valid <= 1'b0;
        end else if (!if_response_valid) begin
          if_pc <= if_pc + 32'd4;
        end else begin
          if_pc <= if_predicted_next_pc + 32'd4;
        end
      end else begin
        if (!fetch_buffer_valid && if_response_valid) begin
          fetch_buffer.pc <= if_response_pc;
          fetch_buffer.instruction <= if_instruction;
          fetch_buffer.pred_next_pc <= if_response_pc + 32'd4;
          fetch_buffer.valid <= 1'b1;
          fetch_buffer_valid <= 1'b1;
        end
        if_response_valid <= 1'b0;
      end
    end
  end

  assign debug_pc = if_response_pc;
  assign debug_inst = if_instruction;
  assign debug_alu_result = ex_alu_result;
  assign performance_counters.predictions = bp_predictions;
  assign performance_counters.mispredicts = bp_mispredicts;
  assign performance_counters.hits = bp_hits;
  assign performance_counters.load_use_stalls = load_use_stalls;
  assign performance_counters.instructions = retired_instructions;
  assign debug_bp_predictions = performance_counters.predictions;
  assign debug_bp_mispredicts = performance_counters.mispredicts;
  assign debug_bp_hits = performance_counters.hits;
  assign debug_load_use_stalls = performance_counters.load_use_stalls;
  assign debug_instructions = performance_counters.instructions;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) load_use_stalls <= 32'b0;
    else if (load_use_hazard) load_use_stalls <= load_use_stalls + 1'b1;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) retired_instructions <= 32'b0;
    else if (wb.valid && !trap_taken) retired_instructions <= retired_instructions + 1'b1;
  end

  if_id_register if_id_reg (
      .clk(clk),
      .rst_n(rst_n),
      .flush(hazard.flush_if_id),
      .trap_taken(trap_taken),
      .stall(hazard.stall_if_id),
      .next_stage(id_next),
      .stage(id)
  );

  regfile regfile_inst (
      .clk(clk),
      .rst_n(rst_n),
      .rd_write_en(wb.reg_write_en),
      .rs1_addr(id_wires.rs1),
      .rs1_data(reg_rs1_data),
      .rs2_addr(id_wires.rs2),
      .rs2_data(reg_rs2_data),
      .rd_addr(wb.rd),
      .rd_data(wb_wires.rd_data)
  );

  decode decode_inst (
      .stage(id),
      .csr(csr),
      .rs1_data(reg_rs1_data),
      .rs2_data(reg_rs2_data),
      .decode(id_wires),
      .illegal(id_illegal)
  );

  assign trap_check.illegal = id_illegal;

  always_comb begin
    case (mem.size)
      2'b01:
      trap_check.data_misaligned = (mem.mem_read_en || mem.mem_write_en) && mem.alu_result[0];
      2'b10:
      trap_check.data_misaligned = (mem.mem_read_en || mem.mem_write_en) && (|mem.alu_result[1:0]);
      default: trap_check.data_misaligned = 1'b0;
    endcase
  end

  csr csr_inst (
      .clk(clk),
      .rst_n(rst_n),
      .ex(ex),
      .ex_alu(ex_alu_wires),
      .ex_control(ex_control),
      .mem(mem),
      .id(id),
      .decode(id_wires),
      .trap_check(trap_check),
      .ex_instruction_misaligned(ex_instruction_misaligned),
      .ex_flush_redirect(ex_flush_redirect),
      .csr(csr),
      .csr_wires(csr_wires),
      .trap_action(trap_action)
  );

  assign ex_instruction_misaligned = ex_control.actual_taken && (|ex_control.actual_next_pc[1:0]);
  assign id_trap_taken = trap_check.illegal || id_wires.ecall || id_wires.ebreak;
  assign older_trap_taken = trap_check.data_misaligned || ex_instruction_misaligned;
  assign trap_taken = older_trap_taken || (!ex_flush_redirect && id_trap_taken);
  assign trap_vector = {trap_action.mtvec[31:2], 2'b00} +
      ((trap_action.mtvec[1:0] == 2'b01) ? (trap_action.cause << 2) : 32'b0);

  always_comb begin
    ex_next = '0;
    if (id.valid) begin
      ex_next.valid = 1'b1;
      ex_next.reg_write_en = id_wires.reg_write_en;
      ex_next.mem_to_reg_sel = id_wires.mem_to_reg_sel;
      ex_next.mem_read_en = id_wires.mem_read_en;
      ex_next.mem_write_en = id_wires.mem_write_en;
      ex_next.branch_en = id_wires.branch_en;
      ex_next.jump_en = id_wires.jump_en;
      ex_next.jalr = (id_wires.opcode == 7'b1100111);
      ex_next.mem_size = id_wires.mem_size;
      ex_next.load_unsigned = id_wires.load_unsigned;
      ex_next.funct3 = id_wires.funct3;
      ex_next.lui_en = id_wires.lui_en;
      ex_next.auipc_en = id_wires.auipc_en;
      ex_next.csr_en = id_wires.csr_en;
      ex_next.mret_en = id_wires.mret_en;
      ex_next.csr_imm = id_wires.funct3[2];
      ex_next.csr_cmd = id_wires.csr_cmd;
      ex_next.csr_addr = id_wires.csr_addr;
      ex_next.csr_rdata = id_wires.csr_rdata;
      ex_next.pred_next_pc = id.pred_next_pc;
      ex_next.alu_src_sel = id_wires.alu_src_sel;
      ex_next.alu_ctrl = id_wires.alu_ctrl;
      ex_next.pc = id.pc;
      ex_next.rs1_data = id_wires.rs1_data;
      ex_next.rs2_data = id_wires.rs2_data;
      ex_next.imm = id_wires.imm;
      ex_next.rs1 = id_wires.rs1;
      ex_next.rs2 = id_wires.rs2;
      ex_next.rd = id_wires.rd;
    end
  end

  id_ex_register id_ex_reg (
      .clk(clk),
      .rst_n(rst_n),
      .flush(hazard.flush_id_ex),
      .trap_taken(trap_taken),
      .next_stage(ex_next),
      .stage(ex)
  );

  hazard hazard_inst (
      .id_valid(id.valid),
      .decode(id_wires),
      .ex(ex),
      .mem(mem),
      .mem_response(mem_response),
      .wb(wb),
      .ex_flush_redirect(ex_flush_redirect),
      .trap_taken(trap_taken),
      .forwarding(forwarding),
      .hazard(hazard),
      .load_use_hazard(load_use_hazard)
  );

  execute execute_inst (
      .ex(ex),
      .mem(mem),
      .mem_response(mem_response),
      .forwarding(forwarding),
      .wb_rd_data(wb_wires.rd_data),
      .alu_wires(ex_alu_wires),
      .alu_result(ex_alu_result),
      .control(ex_control)
  );

  always_comb begin
    mem_next = '0;
    if (ex.valid) begin
      mem_next.valid = 1'b1;
      mem_next.reg_write_en = ex.reg_write_en;
      mem_next.mem_to_reg_sel = ex.mem_to_reg_sel;
      mem_next.mem_read_en = ex.mem_read_en;
      mem_next.mem_write_en = ex.mem_write_en;
      mem_next.size = ex.mem_size;
      mem_next.load_unsigned = ex.load_unsigned;
      mem_next.alu_result = ex.csr_en ? ex.csr_rdata : ex_alu_result;
      mem_next.rs2_data = ex_alu_wires.forwarded_rs2;
      mem_next.rd = ex.rd;
      mem_next.pc = ex.pc;
    end
  end

  ex_mem_register ex_mem_reg (
      .clk(clk),
      .rst_n(rst_n),
      .next_stage(mem_next),
      .stage(mem)
  );

  mem_response_register mem_response_reg (
      .clk(clk),
      .rst_n(rst_n),
      .next_stage(mem),
      .stage(mem_response)
  );

  always_comb begin
    wb_next = '0;
    if (mem_response.valid) begin
      wb_next.valid = 1'b1;
      wb_next.reg_write_en = mem_response.reg_write_en;
      wb_next.mem_to_reg_sel = mem_response.mem_to_reg_sel;
      wb_next.alu_result = mem_response.alu_result;
      wb_next.read_data = mem_wires.read_data;
      wb_next.rd = mem_response.rd;
    end
  end

  mem_wb_register mem_wb_reg (
      .clk(clk),
      .rst_n(rst_n),
      .next_stage(wb_next),
      .stage(wb)
  );

  assign wb_wires.rd_data = wb.mem_to_reg_sel ? wb.read_data : wb.alu_result;

endmodule

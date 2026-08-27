import cpu_types::*;

module csr (
    input logic clk,
    input logic rst_n,
    input execute_stage_t ex,
    input execute_alu_wires_t ex_alu,
    input execute_control_wires_t ex_control,
    input memory_stage_t mem,
    input decode_stage_t id,
    input decode_wires_t decode,
    input trap_check_wires_t trap_check,
    input logic ex_instruction_misaligned,
    input logic ex_flush_redirect,
    output csr_state_t csr,
    output csr_wires_t csr_wires,
    output trap_action_wires_t trap_action
);

  always_comb begin
    csr_wires.operand = ex.csr_imm ? {27'b0, ex.rs1} : ex_alu.alu_operand_a;
    csr_wires.write_allowed = ex.csr_en &&
        ((ex.csr_addr == 12'h300) || (ex.csr_addr == 12'h304) ||
         (ex.csr_addr == 12'h305) || (ex.csr_addr == 12'h340) ||
         (ex.csr_addr == 12'h341) || (ex.csr_addr == 12'h342) ||
         (ex.csr_addr == 12'h343));
    csr_wires.commit = csr_wires.write_allowed &&
        ((ex.csr_cmd == 2'b01) || (csr_wires.operand != 32'b0));
    case (ex.csr_cmd)
      2'b01:   csr_wires.write_value = csr_wires.operand;
      2'b10:   csr_wires.write_value = ex.csr_rdata | csr_wires.operand;
      2'b11:   csr_wires.write_value = ex.csr_rdata & ~csr_wires.operand;
      default: csr_wires.write_value = ex.csr_rdata;
    endcase
  end

  // assign the code with priority to the most severe trap
  // do not change the prioity order causes to fail the tests
  // must priotize older traps
  // enviornment / system call support is incomplete
  assign trap_action.cause = trap_check.data_misaligned ?
      (mem.mem_write_en ? 32'd6 : 32'd4) :
      ex_instruction_misaligned ? 32'd0 :
      decode.ecall ? 32'd11 : 
      decode.ebreak ? 32'd3 : 32'd2;
  // forward new trap mtvec through if it is written close to the trap being taken
  assign trap_action.mtvec = (csr_wires.commit && (ex.csr_addr == 12'h305)) ?
      csr_wires.write_value : csr.mtvec;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      csr.mstatus <= 32'h0000_1800;
      csr.misa <= 32'h4000_0100;
      csr.mie <= 32'b0;
      csr.mip <= 32'b0;
      csr.mtvec <= 32'h8000_0100;
      csr.mscratch <= 32'b0;
      csr.mepc <= 32'b0;
      csr.mcause <= 32'b0;
      csr.mtval <= 32'b0;
    end else begin
      if (csr_wires.commit) begin
        case (ex.csr_addr)
          12'h300: csr.mstatus <= csr_wires.write_value;
          12'h304: csr.mie <= csr_wires.write_value;
          12'h305: csr.mtvec <= csr_wires.write_value;
          12'h340: csr.mscratch <= csr_wires.write_value;
          12'h341: csr.mepc <= csr_wires.write_value;
          12'h342: csr.mcause <= csr_wires.write_value;
          12'h343: csr.mtval <= csr_wires.write_value;
          default: ;
        endcase
      end
      // this stuff needs to match the priority order of before
      if (trap_check.data_misaligned) begin
        csr.mepc <= mem.pc;
        csr.mcause <= trap_action.cause;
        csr.mtval <= mem.alu_result;
        csr.mstatus[7] <= csr.mstatus[3];
        csr.mstatus[3] <= 1'b0;
        csr.mstatus[12:11] <= 2'b11;
      end else if (ex_instruction_misaligned) begin
        csr.mepc <= ex.pc;
        csr.mcause <= 32'd0;
        csr.mtval <= ex_control.actual_next_pc;
        csr.mstatus[7] <= csr.mstatus[3];
        csr.mstatus[3] <= 1'b0;
        csr.mstatus[12:11] <= 2'b11;
      end else if (ex.mret_en) begin
        csr.mstatus[3] <= csr.mstatus[7];
        csr.mstatus[7] <= 1'b1;
        csr.mstatus[12:11] <= 2'b00;
      end else if (!ex_flush_redirect && trap_check.illegal) begin
        csr.mepc <= id.pc;
        csr.mcause <= trap_action.cause;
        csr.mtval <= id.instruction;
        csr.mstatus[7] <= csr.mstatus[3];
        csr.mstatus[3] <= 1'b0;
        csr.mstatus[12:11] <= 2'b11;
      end else if (!ex_flush_redirect && (decode.ecall || decode.ebreak)) begin
        csr.mepc <= id.pc;
        csr.mcause <= trap_action.cause;
        csr.mtval <= 32'b0;
        csr.mstatus[7] <= csr.mstatus[3];
        csr.mstatus[3] <= 1'b0;
        csr.mstatus[12:11] <= 2'b11;
      end
    end
  end

endmodule

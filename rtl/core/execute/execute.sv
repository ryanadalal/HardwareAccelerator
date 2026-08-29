import cpu_types::*;

module execute (
    input execute_stage_t ex,
    input memory_stage_t mem,
    input memory_response_stage_t mem_response,
    input forwarding_wires_t forwarding,
    input logic [31:0] wb_rd_data,
    output execute_alu_wires_t alu_wires,
    output logic [31:0] alu_result,
    output execute_control_wires_t control
);

  always_comb begin
    if (ex.jump_en) alu_wires.alu_operand_a = ex.pc;
    else if (ex.lui_en) alu_wires.alu_operand_a = 32'b0;
    else if (ex.auipc_en) alu_wires.alu_operand_a = ex.pc;
    else begin
      case (forwarding.forward_a)
        2'b10:   alu_wires.alu_operand_a = mem.alu_result;
        2'b11:   alu_wires.alu_operand_a = mem_response.alu_result;
        2'b01:   alu_wires.alu_operand_a = wb_rd_data;
        default: alu_wires.alu_operand_a = ex.rs1_data;
      endcase
    end
  end

  always_comb begin
    case (forwarding.forward_b)
      2'b10:   alu_wires.forwarded_rs2 = mem.alu_result;
      2'b11:   alu_wires.forwarded_rs2 = mem_response.alu_result;
      2'b01:   alu_wires.forwarded_rs2 = wb_rd_data;
      default: alu_wires.forwarded_rs2 = ex.rs2_data;
    endcase
  end

  assign alu_wires.alu_operand_b = ex.jump_en ? 32'd4 :
      (ex.alu_src_sel ? ex.imm : alu_wires.forwarded_rs2);
  assign alu_wires.jump_base = (forwarding.forward_a == 2'b10) ? mem.alu_result :
      (forwarding.forward_a == 2'b11) ? mem_response.alu_result :
      (forwarding.forward_a == 2'b01) ? wb_rd_data : ex.rs1_data;

  alu alu_inst (
      .a(alu_wires.alu_operand_a),
      .b(alu_wires.alu_operand_b),
      .alu_ctrl(ex.alu_ctrl),
      .result(alu_result)
  );

  assign control.branch_target = ex.jalr ?
      ((alu_wires.jump_base + ex.imm) & 32'hffff_fffe) : (ex.pc + ex.imm);

  always_comb begin
    case (ex.funct3)
      3'b000: control.branch_taken = (alu_wires.alu_operand_a == alu_wires.forwarded_rs2);
      3'b001: control.branch_taken = (alu_wires.alu_operand_a != alu_wires.forwarded_rs2);
      3'b100:
      control.branch_taken = ($signed(alu_wires.alu_operand_a) < $signed(alu_wires.forwarded_rs2));
      3'b101:
      control.branch_taken = ($signed(alu_wires.alu_operand_a) >= $signed(alu_wires.forwarded_rs2));
      3'b110: control.branch_taken = (alu_wires.alu_operand_a < alu_wires.forwarded_rs2);
      3'b111: control.branch_taken = (alu_wires.alu_operand_a >= alu_wires.forwarded_rs2);
      default: control.branch_taken = 1'b0;
    endcase
    control.branch_taken = ex.branch_en && control.branch_taken;
  end

  // checks if th epreidcition was wrong
  // need to reexaming this for future improvements to branch prediction
  assign control.control_transfer = ex.branch_en || ex.jump_en;
  assign control.actual_taken = control.branch_taken || ex.jump_en;
  assign control.actual_next_pc = control.actual_taken ? control.branch_target : (ex.pc + 32'd4);
  assign control.mispredict = control.control_transfer &&
      (control.actual_next_pc != ex.pred_next_pc);

endmodule

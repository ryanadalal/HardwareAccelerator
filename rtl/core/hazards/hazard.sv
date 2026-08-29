import cpu_types::*;

module hazard (
    input logic id_valid,
    input decode_wires_t decode,
    input execute_stage_t ex,
    input memory_stage_t mem,
    input memory_response_stage_t mem_response,
    input writeback_stage_t wb,
    input logic ex_flush_redirect,
    input logic trap_taken,
    output forwarding_wires_t forwarding,
    output hazard_control_t hazard,
    output logic load_use_hazard
);

  logic id_uses_rs1;
  logic id_uses_rs2;
  logic id_data_hazard;

  always_comb begin
    forwarding.forward_a = 2'b00;
    forwarding.forward_b = 2'b00;
    // forward logic prioritize mem or wb bc its newer
    // don't allow forwards to zero reg
    if (mem.valid && mem.reg_write_en && !mem.mem_read_en && (mem.rd != 5'd0) && (mem.rd == ex.rs1))
      forwarding.forward_a = 2'b10;
    else if (mem_response.valid && mem_response.reg_write_en && !mem_response.mem_read_en &&
             (mem_response.rd != 5'd0) && (mem_response.rd == ex.rs1))
      forwarding.forward_a = 2'b11;
    else if (wb.reg_write_en && (wb.rd != 5'd0) && (wb.rd == ex.rs1)) forwarding.forward_a = 2'b01;
    if (mem.valid && mem.reg_write_en && !mem.mem_read_en && (mem.rd != 5'd0) && (mem.rd == ex.rs2))
      forwarding.forward_b = 2'b10;
    else if (mem_response.valid && mem_response.reg_write_en && !mem_response.mem_read_en &&
             (mem_response.rd != 5'd0) && (mem_response.rd == ex.rs2))
      forwarding.forward_b = 2'b11;
    else if (wb.reg_write_en && (wb.rd != 5'd0) && (wb.rd == ex.rs2)) forwarding.forward_b = 2'b01;
  end

  always_comb begin
    id_uses_rs1 = 1'b0;
    id_uses_rs2 = 1'b0;
    case (decode.opcode)
      7'b0110011, 7'b1100011: begin
        id_uses_rs1 = 1'b1;
        id_uses_rs2 = 1'b1;
      end
      7'b0000011, 7'b0010011, 7'b1100111: id_uses_rs1 = 1'b1;
      7'b0100011: begin
        id_uses_rs1 = 1'b1;
        id_uses_rs2 = 1'b1;
      end
      7'b1110011: id_uses_rs1 = !decode.funct3[2];
      default: ;
    endcase
  end

  // prevent stalls when the instruction in decode is invalid
  // fixes the earlier bubble isuse 
  assign id_data_hazard = id_valid &&
      ((ex.valid && ex.mem_read_en && (ex.rd != 5'd0)) ||
       (mem.valid && mem.mem_read_en && (mem.rd != 5'd0)) ||
       (mem_response.valid && mem_response.mem_read_en && (mem_response.rd != 5'd0))) &&
      ((id_uses_rs1 && ((ex.valid && ex.mem_read_en && (ex.rd == decode.rs1)) ||
                        (mem.valid && mem.mem_read_en && (mem.rd == decode.rs1)) ||
                        (mem_response.valid && mem_response.mem_read_en &&
                         (mem_response.rd == decode.rs1)))) ||
       (id_uses_rs2 && ((ex.valid && ex.mem_read_en && (ex.rd == decode.rs2)) ||
                        (mem.valid && mem.mem_read_en && (mem.rd == decode.rs2)) ||
                        (mem_response.valid && mem_response.mem_read_en &&
                         (mem_response.rd == decode.rs2)))));
  assign load_use_hazard = id_data_hazard;
  // stall if id is using a register being loaded in ex
  assign hazard.stall_pc = load_use_hazard;
  assign hazard.stall_if_id = load_use_hazard;
  // flush if a branch prediction was wrong
  assign hazard.flush_id_ex = load_use_hazard || ex_flush_redirect;
  assign hazard.flush_if_id = ex_flush_redirect || trap_taken;

endmodule

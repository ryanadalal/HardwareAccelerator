import cpu_types::*;

module decode (
    input decode_stage_t stage,
    input csr_state_t csr,
    input logic [31:0] rs1_data,
    input logic [31:0] rs2_data,
    output decode_wires_t decode,
    output logic illegal
);

  decoder decoder_inst (
      .instruction(stage.instruction),
      .opcode(decode.opcode),
      .rd(decode.rd),
      .funct3(decode.funct3),
      .rs1(decode.rs1),
      .rs2(decode.rs2),
      .funct7(decode.funct7),
      .imm_out(decode.imm)
  );

  control_unit control_unit_inst (
      .opcode(decode.opcode),
      .funct3(decode.funct3),
      .funct7(decode.funct7),
      .reg_write_en(decode.reg_write_en),
      .alu_src_sel(decode.alu_src_sel),
      .mem_to_reg_sel(decode.mem_to_reg_sel),
      .mem_read_en(decode.mem_read_en),
      .mem_write_en(decode.mem_write_en),
      .mem_size(decode.mem_size),
      .load_unsigned(decode.load_unsigned),
      .branch_en(decode.branch_en),
      .lui_en(decode.lui_en),
      .auipc_en(decode.auipc_en),
      .csr_en(decode.csr_en),
      .mret_en(decode.mret_en),
      .csr_cmd(decode.csr_cmd),
      .alu_ctrl(decode.alu_ctrl)
  );

  assign decode.rs1_data = rs1_data;
  assign decode.rs2_data = rs2_data;
  assign decode.csr_addr = stage.instruction[31:20];
  assign decode.ecall = (stage.instruction == 32'h0000_0073);
  assign decode.ebreak = (stage.instruction == 32'h0010_0073);
  // csr write intent is used to determine if its read only
  assign decode.csr_write_intent = (decode.funct3[1:0] == 2'b01) || (decode.rs1 != 5'b0);
  assign decode.jump_en = (decode.opcode == 7'b1101111) || (decode.opcode == 7'b1100111);

  always_comb begin
    case (decode.csr_addr)
      12'h300: decode.csr_rdata = csr.mstatus;
      12'h301: decode.csr_rdata = csr.misa;
      12'h304: decode.csr_rdata = csr.mie;
      12'h305: decode.csr_rdata = csr.mtvec;
      12'h340: decode.csr_rdata = csr.mscratch;
      12'h341: decode.csr_rdata = csr.mepc;
      12'h342: decode.csr_rdata = csr.mcause;
      12'h343: decode.csr_rdata = csr.mtval;
      12'h344: decode.csr_rdata = csr.mip;
      default: decode.csr_rdata = 32'b0;
    endcase
  end

  // check for illegal instructions or encodings
  always_comb begin
    illegal = 1'b0;
    case (decode.opcode)
      7'b0110111, 7'b0010111: ;
      7'b0010011: begin
        if (decode.funct3 == 3'b001) illegal = (decode.funct7 != 7'b0000000);
        else if (decode.funct3 == 3'b101)
          illegal = (decode.funct7 != 7'b0000000 && decode.funct7 != 7'b0100000);
      end
      7'b0110011: begin
        if (decode.funct3 == 3'b000)
          illegal = (decode.funct7 != 7'b0000000 && decode.funct7 != 7'b0100000);
        else if (decode.funct3 == 3'b001 || decode.funct3 == 3'b010 ||
                 decode.funct3 == 3'b011 || decode.funct3 == 3'b100 ||
                 decode.funct3 == 3'b110 || decode.funct3 == 3'b111)
          illegal = (decode.funct7 != 7'b0000000);
        else if (decode.funct3 == 3'b101)
          illegal = (decode.funct7 != 7'b0000000 && decode.funct7 != 7'b0100000);
      end
      7'b0000011:
      illegal = !((decode.funct3 == 3'b000) || (decode.funct3 == 3'b001) ||
                     (decode.funct3 == 3'b010) || (decode.funct3 == 3'b100) ||
                     (decode.funct3 == 3'b101));
      7'b0100011:
      illegal = !((decode.funct3 == 3'b000) || (decode.funct3 == 3'b001) ||
                     (decode.funct3 == 3'b010));
      7'b1100011: illegal = 1'b0;
      7'b0001111: illegal = (decode.funct3 != 3'b000);
      7'b1101111: ;
      7'b1100111: illegal = (decode.funct3 != 3'b000);
      7'b1110011: begin
        if (decode.funct3 == 3'b000) begin
          illegal = !(stage.instruction == 32'h3020_0073) && !decode.ecall && !decode.ebreak;
        end else begin
          illegal = !((decode.funct3 == 3'b001) || (decode.funct3 == 3'b010) ||
                       (decode.funct3 == 3'b011) || (decode.funct3 == 3'b101) ||
                       (decode.funct3 == 3'b110) || (decode.funct3 == 3'b111));
          illegal = illegal || !((decode.csr_addr == 12'h300) ||
                                 (decode.csr_addr == 12'h301) ||
                                 (decode.csr_addr == 12'h304) ||
                                 (decode.csr_addr == 12'h305) ||
                                 (decode.csr_addr == 12'h340) ||
                                 (decode.csr_addr == 12'h341) ||
                                 (decode.csr_addr == 12'h342) ||
                                 (decode.csr_addr == 12'h343) ||
                                 (decode.csr_addr == 12'h344));
          if ((decode.csr_addr == 12'h301 || decode.csr_addr == 12'h344) && decode.csr_write_intent)
            illegal = 1'b1;
        end
      end
      7'b0000000: illegal = 1'b1;
      default: illegal = 1'b1;
    endcase
  end

endmodule

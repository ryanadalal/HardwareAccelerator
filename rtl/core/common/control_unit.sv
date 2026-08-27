module control_unit (
    input logic [6:0] opcode,
    input logic [2:0] funct3,
    input logic [6:0] funct7,
    output logic reg_write_en,
    output logic alu_src_sel,
    output logic mem_to_reg_sel,
    output logic mem_read_en,
    output logic mem_write_en,
    output logic [1:0] mem_size,
    output logic load_unsigned,
    output logic branch_en,
    output logic lui_en,
    output logic auipc_en,
    output logic mret_en,
    output logic csr_en,
    output logic [1:0] csr_cmd,
    output logic [3:0] alu_ctrl
);

  logic [1:0] alu_op;

  always_comb begin
    reg_write_en = 1'b0;
    alu_src_sel = 1'b0;
    mem_to_reg_sel = 1'b0;
    mem_read_en = 1'b0;
    mem_write_en = 1'b0;
    mem_size = 2'd2;
    load_unsigned = 1'b0;
    branch_en = 1'b0;
    lui_en = 1'b0;
    auipc_en = 1'b0;
    csr_en = 1'b0;
    mret_en = 1'b0;
    csr_cmd = 2'b00;
    alu_op = 2'b00;

    case (opcode)
      7'b0110011: begin reg_write_en = 1'b1; alu_op = 2'b10; end
      7'b0010011: begin reg_write_en = 1'b1; alu_src_sel = 1'b1; alu_op = 2'b10; end
      7'b0110111: begin reg_write_en = 1'b1; alu_src_sel = 1'b1; lui_en = 1'b1; end
      7'b0010111: begin reg_write_en = 1'b1; alu_src_sel = 1'b1; auipc_en = 1'b1; end
      7'b1101111, 7'b1100111: begin reg_write_en = 1'b1; alu_src_sel = 1'b1; end
      7'b0000011: begin
        reg_write_en = 1'b1;
        alu_src_sel = 1'b1;
        mem_to_reg_sel = 1'b1;
        mem_read_en = 1'b1;
        case (funct3)
          3'b000: begin mem_size = 2'd0; load_unsigned = 1'b0; end
          3'b001: begin mem_size = 2'd1; load_unsigned = 1'b0; end
          3'b010: begin mem_size = 2'd2; load_unsigned = 1'b0; end
          3'b100: begin mem_size = 2'd0; load_unsigned = 1'b1; end
          3'b101: begin mem_size = 2'd1; load_unsigned = 1'b1; end
          default: begin mem_size = 2'd2; load_unsigned = 1'b0; end
        endcase
      end
      7'b0100011: begin
        alu_src_sel = 1'b1;
        mem_write_en = 1'b1;
        case (funct3)
          3'b000: mem_size = 2'd0;
          3'b001: mem_size = 2'd1;
          default: mem_size = 2'd2;
        endcase
      end
      7'b1100011: begin branch_en = 1'b1; alu_op = 2'b01; end
      7'b0001111: ;
      7'b1110011: begin
        if (funct3 == 3'b000) begin
          mret_en = (funct7 == 7'b0011000);
        end else begin
          csr_en = 1'b1;
          reg_write_en = 1'b1;
          case (funct3)
            3'b001, 3'b101: csr_cmd = 2'b01;
            3'b010, 3'b110: csr_cmd = 2'b10;
            3'b011, 3'b111: csr_cmd = 2'b11;
            default: csr_cmd = 2'b00;
          endcase
        end
      end
      default: ;
    endcase
  end

  always_comb begin
    case (alu_op)
      2'b00: alu_ctrl = 4'b0000;
      2'b01: alu_ctrl = 4'b0001;
      2'b10: begin
        case (funct3)
          3'b000: alu_ctrl = (opcode == 7'b0110011 && funct7[5]) ? 4'b0001 : 4'b0000;
          3'b001: alu_ctrl = 4'b0010;
          3'b010: alu_ctrl = 4'b0011;
          3'b011: alu_ctrl = 4'b0100;
          3'b100: alu_ctrl = 4'b0101;
          3'b101: alu_ctrl = (funct7 == 7'b0100000) ? 4'b0111 : 4'b0110;
          3'b110: alu_ctrl = 4'b1000;
          3'b111: alu_ctrl = 4'b1001;
          default: alu_ctrl = 4'b0000;
        endcase
      end
      default: alu_ctrl = 4'b0000;
    endcase
  end

endmodule

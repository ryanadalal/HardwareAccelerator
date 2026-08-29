`ifndef CPU_TYPES_SVH
`define CPU_TYPES_SVH

package cpu_types;

  typedef struct packed {
    logic [31:0] address;
    logic [31:0] read_data;
  } instruction_port_t;

  typedef struct packed {
    logic [31:0] address;
    logic [31:0] write_data;
    logic [31:0] read_data;
    logic write_en;
    logic read_en;
    logic [1:0] size;
    logic load_unsigned;
  } data_port_t;

  typedef struct packed {
    logic [31:0] predictions;
    logic [31:0] mispredicts;
    logic [31:0] hits;
    logic [31:0] load_use_stalls;
    logic [31:0] instructions;
  } performance_counters_t;

  typedef struct packed {
    logic valid;
    logic [31:0] pc;
    logic [31:0] instruction;
    logic [31:0] pred_next_pc;
  } decode_stage_t;

  typedef struct packed {
    logic valid;
    logic [31:0] pc;
    logic [31:0] imm;
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [31:0] csr_rdata;
    logic [31:0] pred_next_pc;
    logic [4:0] rs1;
    logic [4:0] rs2;
    logic [4:0] rd;
    logic reg_write_en;
    logic alu_src_sel;
    logic mem_to_reg_sel;
    logic mem_read_en;
    logic mem_write_en;
    logic branch_en;
    logic jump_en;
    logic jalr;
    logic lui_en;
    logic auipc_en;
    logic csr_en;
    logic mret_en;
    logic csr_imm;
    logic load_unsigned;
    logic [1:0] csr_cmd;
    logic [1:0] mem_size;
    logic [11:0] csr_addr;
    logic [2:0] funct3;
    logic [3:0] alu_ctrl;
  } execute_stage_t;

  typedef struct packed {
    logic [31:0] alu_operand_a;
    logic [31:0] alu_operand_b;
    logic [31:0] forwarded_rs2;
    logic [31:0] jump_base;
  } execute_alu_wires_t;

  typedef struct packed {
    logic [31:0] branch_target;
    logic [31:0] actual_next_pc;
    logic branch_taken;
    logic control_transfer;
    logic actual_taken;
    logic mispredict;
  } execute_control_wires_t;

  typedef struct packed {
    logic valid;
    logic [31:0] alu_result;
    logic [31:0] rs2_data;
    logic [31:0] read_data;
    logic [31:0] pc;
    logic [4:0] rd;
    logic reg_write_en;
    logic mem_to_reg_sel;
    logic mem_read_en;
    logic mem_write_en;
    logic [1:0] size;
    logic load_unsigned;
  } memory_stage_t;

  typedef memory_stage_t memory_response_stage_t;

  typedef struct packed {
    logic valid;
    logic [31:0] alu_result;
    logic [31:0] read_data;
    logic [4:0] rd;
    logic reg_write_en;
    logic mem_to_reg_sel;
  } writeback_stage_t;

  typedef struct packed {
    logic [31:0] rd_data;
  } writeback_wires_t;

  typedef struct packed {
    logic [31:0] imm;
    logic [31:0] rs1_data;
    logic [31:0] rs2_data;
    logic [31:0] csr_rdata;
    logic [6:0] opcode;
    logic [6:0] funct7;
    logic [4:0] rd;
    logic [4:0] rs1;
    logic [4:0] rs2;
    logic [2:0] funct3;
    logic reg_write_en;
    logic alu_src_sel;
    logic mem_to_reg_sel;
    logic mem_read_en;
    logic mem_write_en;
    logic branch_en;
    logic jump_en;
    logic lui_en;
    logic auipc_en;
    logic csr_en;
    logic mret_en;
    logic load_unsigned;
    logic [1:0] csr_cmd;
    logic [1:0] mem_size;
    logic [11:0] csr_addr;
    logic [3:0] alu_ctrl;
    logic ecall;
    logic ebreak;
    logic csr_write_intent;
  } decode_wires_t;

  typedef struct packed { logic [31:0] read_data; } memory_wires_t;

  typedef struct packed {
    logic [31:0] mstatus;
    logic [31:0] mtvec;
    logic [31:0] mscratch;
    logic [31:0] mepc;
    logic [31:0] mcause;
    logic [31:0] mtval;
    logic [31:0] mie;
    logic [31:0] mip;
    logic [31:0] misa;
  } csr_state_t;

  typedef struct packed {
    logic illegal;
    logic data_misaligned;
  } trap_check_wires_t;

  typedef struct packed {
    logic [31:0] cause;
    logic [31:0] mtvec;
  } trap_action_wires_t;

  typedef struct packed {
    logic [1:0] forward_a;
    logic [1:0] forward_b;
  } forwarding_wires_t;

  typedef struct packed {
    logic stall_pc;
    logic stall_if_id;
    logic flush_id_ex;
    logic flush_if_id;
  } hazard_control_t;

  typedef struct packed {
    logic commit;
    logic write_allowed;
    logic [31:0] write_value;
    logic [31:0] operand;
  } csr_wires_t;

endpackage

`endif

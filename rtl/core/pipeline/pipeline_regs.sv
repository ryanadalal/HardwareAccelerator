import cpu_types::*;

module if_id_register (
    input logic clk,
    input logic rst_n,
    input logic flush,
    input logic trap_taken,
    input logic stall,
    input decode_stage_t next_stage,
    output decode_stage_t stage
  );
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      stage.valid <= 1'b0;
      stage.pc <= 32'b0;
      stage.instruction <= 32'h0000_0013;
      stage.pred_next_pc <= 32'h8000_0004;
    end else if (flush || trap_taken) begin
      stage.valid <= 1'b0;
      stage.pc <= 32'b0;
      stage.instruction <= 32'h0000_0013;
      stage.pred_next_pc <= 32'h8000_0004;
    end else if (!stall) begin
      stage <= next_stage;
    end
  end
endmodule

module id_ex_register (
    input logic clk,
    input logic rst_n,
    input logic flush,
    input logic trap_taken,
    input execute_stage_t next_stage,
    output execute_stage_t stage
  );
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) stage <= '0;
    else if (flush || trap_taken) stage <= '0;
    else stage <= next_stage;
  end
endmodule

module ex_mem_register (
    input logic clk,
    input logic rst_n,
    input memory_stage_t next_stage,
    output memory_stage_t stage
);
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) stage <= '0;
    else stage <= next_stage;
  end
endmodule

module mem_wb_register (
    input logic clk,
    input logic rst_n,
    input writeback_stage_t next_stage,
    output writeback_stage_t stage
);
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) stage <= '0;
    else stage <= next_stage;
  end
endmodule

module mem_response_register (
    input logic clk,
    input logic rst_n,
    input memory_response_stage_t next_stage,
    output memory_response_stage_t stage
);
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) stage <= '0;
    else stage <= next_stage;
  end
endmodule

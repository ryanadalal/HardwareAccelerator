import cpu_types::*;

module btb #(
    parameter int ENTRIES = 16
) (
    input logic clk,
    input logic rst_n,
    input logic [31:0] if_pc,
    input logic [31:0] if_instruction,
    output logic [31:0] predicted_next_pc,
    output logic predict_taken,
    output logic btb_hit,
    output logic is_branch,
    output logic is_jump,
    input logic [31:0] update_pc,
    input logic update_control_transfer,
    input logic [31:0] update_target,
    input logic update_mispredict,
    input logic update_jump,
    input logic update_branch_taken,
    input logic update_enable,
    output logic [31:0] predictions,
    output logic [31:0] mispredicts,
    output logic [31:0] hits
);

  logic [25:0] btb_tag[0:ENTRIES-1];
  logic [31:0] btb_target[0:ENTRIES-1];
  logic [1:0] btb_counter[0:ENTRIES-1];
  logic btb_valid[0:ENTRIES-1];
  logic [3:0] if_index;
  logic [31:0] prediction_target;

  assign if_index  = if_pc[5:2];
  assign btb_hit   = btb_valid[if_index] && (btb_tag[if_index] == if_pc[31:6]);
  assign is_branch = (if_instruction[6:0] == 7'b1100011);
  assign is_jump   = (if_instruction[6:0] == 7'b1101111) || (if_instruction[6:0] == 7'b1100111);

  always_comb begin
    prediction_target = if_pc + 32'd4;
    if (if_instruction[6:0] == 7'b1101111) begin  // checks for jump and link
      // for unconditional jump predict taken
      prediction_target = if_pc + {{12{if_instruction[31]}}, if_instruction[19:12],
          if_instruction[20], if_instruction[30:21], 1'b0};
    end else if (btb_hit) begin
      prediction_target = btb_target[if_index];  // retrieve the stored address for prev jumps
    end else if (is_branch) begin
      // calculate the address for conditional branches
      // useful if the branch will be taken or is predicted taken
      prediction_target = if_pc + {{19{if_instruction[31]}}, if_instruction[31],
          if_instruction[7], if_instruction[30:25], if_instruction[11:8], 1'b0};
    end
  end

  // for this cpu use dynamic branch prediction based on seen behavior
  // predict taken on unconditional jumps and conditional brnaches previously taken
  assign predict_taken = (if_instruction[6:0] == 7'b1101111) ||
                          (btb_hit && btb_counter[if_index][1]);
  assign predicted_next_pc = predict_taken ? prediction_target : (if_pc + 32'd4);


  // performance monitoring
  // included for completeness and future expansion
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      predictions <= 32'b0;
      mispredicts <= 32'b0;
      hits <= 32'b0;
    end else begin
      if (predict_taken) predictions <= predictions + 1'b1;
      if (btb_hit && (is_branch || is_jump)) hits <= hits + 1'b1;
      if (update_enable && update_mispredict) mispredicts <= mispredicts + 1'b1;
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < ENTRIES; i++) begin
        btb_valid[i] <= 1'b0;
        btb_tag[i] <= 26'b0;
        btb_target[i] <= 32'b0;
        btb_counter[i] <= 2'b01;
      end
    end else if (update_enable && update_control_transfer) begin
      btb_valid[update_pc[5:2]] <= 1'b1;
      btb_tag[update_pc[5:2]] <= update_pc[31:6];
      btb_target[update_pc[5:2]] <= update_target;
      // increment / decemrenet counters depending on taken status
      if (update_jump || update_branch_taken) begin
        if (btb_counter[update_pc[5:2]] != 2'b11)
          btb_counter[update_pc[5:2]] <= btb_counter[update_pc[5:2]] + 2'b01;
      end else if (btb_counter[update_pc[5:2]] != 2'b00) begin
        btb_counter[update_pc[5:2]] <= btb_counter[update_pc[5:2]] - 2'b01;
      end
    end
  end

endmodule

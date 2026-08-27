module regfile (
    input logic clk,
    input logic rst_n,
    input logic [4:0] rs1_addr,
    output logic [31:0] rs1_data,
    input logic [4:0] rs2_addr,
    output logic [31:0] rs2_data,
    input logic [4:0] rd_addr,
    input logic [31:0] rd_data,
    input logic rd_write_en
);
  logic [31:0] rf[31:0];

  assign rs1_data = (rs1_addr == 5'd0) ? 32'b0 :
    (rd_write_en && (rs1_addr == rd_addr)) ? rd_data : rf[rs1_addr];
  assign rs2_data = (rs2_addr == 5'd0) ? 32'b0 :
    (rd_write_en && (rs2_addr == rd_addr)) ? rd_data : rf[rs2_addr];

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < 32; i++) rf[i] <= 32'b0;
    end else if (rd_write_en && rd_addr != 5'b0) begin
      rf[rd_addr] <= rd_data;
    end
  end

endmodule

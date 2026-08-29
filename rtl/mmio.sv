// chose mmio to avoid changing the cpu interface
// future: for optimal speed could change the isa and use a single ram block
module mmio (
    input logic clk,
    rst,

    input logic [5:0] addr,
    input logic [31:0] wdata,
    output logic [31:0] rdata,
    input logic write_en,
    read_en,

    output logic accelerator_start,
    input logic accelerator_done,
    input logic accelerator_busy,
    output logic [15:0] accelerator_K_dim,
    output logic [15:0] accelerator_a_addr,
    output logic [15:0] accelerator_b_addr,
    output logic [31:0] dma_src_addr,
    output logic [31:0] dma_dest_addr,
    output logic [15:0] dma_transfer_size,
    output logic dma_start,
    input logic dma_done
);
  logic [31:0] reg_ctrl;
  logic [31:0] reg_k_dim;
  logic [31:0] reg_a_addr;
  logic [31:0] reg_b_addr;

  assign accelerator_start  = write_en && (addr == 6'h00) && wdata[0];
  assign accelerator_K_dim  = reg_k_dim[15:0];
  assign accelerator_a_addr = reg_a_addr[15:0];
  assign accelerator_b_addr = reg_b_addr[15:0];

  always_ff @(posedge clk) begin
    if (rst) begin
      reg_ctrl <= 32'd0;
      reg_k_dim <= 32'd0;
      reg_a_addr <= 32'd0;
      reg_b_addr <= 32'd0;
      dma_src_addr <= 32'd0;
      dma_dest_addr <= 32'd0;
      dma_transfer_size <= 16'd0;
    end else if (write_en) begin
      case (addr)
        6'h00:   reg_ctrl <= wdata;
        6'h04:   reg_k_dim <= wdata;
        6'h0C:   reg_a_addr <= wdata;
        6'h10:   reg_b_addr <= wdata;
        6'h20:   dma_src_addr <= wdata;
        6'h24:   dma_dest_addr <= wdata;
        6'h28:   dma_transfer_size <= wdata[15:0];
        default: ;
      endcase
    end
  end

  assign dma_start = write_en && (addr == 6'h2C) && wdata[0];

  always_comb begin
    rdata = 32'd0;
    if (read_en) begin
      case (addr[5:0])
        6'h00:   rdata = reg_ctrl;
        6'h04:   rdata = reg_k_dim;
        6'h08:   rdata = {30'b0, accelerator_done, accelerator_busy};
        6'h0C:   rdata = reg_a_addr;
        6'h10:   rdata = reg_b_addr;
        6'h20:   rdata = dma_src_addr;
        6'h24:   rdata = dma_dest_addr;
        6'h28:   rdata = {16'b0, dma_transfer_size};
        6'h2C:   rdata = {31'b0, dma_done};
        default: rdata = 32'd0;
      endcase
    end
  end
endmodule

module dma (
	clk,
	rst,
	src_addr,
	dest_addr,
	transfer_size,
	start_transfer,
	read_addr,
	write_addr,
	read_data,
	write_data,
	read_en,
	write_en,
	transfer_done
);
	input wire clk;
	input wire rst;
	input wire [31:0] src_addr;
	input wire [31:0] dest_addr;
	input wire [15:0] transfer_size;
	input wire start_transfer;
	output wire [31:0] read_addr;
	output wire [31:0] write_addr;
	input wire [31:0] read_data;
	output wire [31:0] write_data;
	output wire read_en;
	output wire write_en;
	output reg transfer_done;
	reg [2:0] state;
	reg [15:0] transfer_counter;
	reg [31:0] source_base;
	reg [31:0] destination_base;
	reg [15:0] transfer_bytes;
	reg [31:0] captured_read_data;
	reg [31:0] next_read_data;
	wire source_is_cpu;
	wire destination_is_cpu;
	assign source_is_cpu = source_base[31:24] == 8'h80;
	assign destination_is_cpu = destination_base[31:24] == 8'h80;
	assign read_en = ((state == 3'd1) || (((state == 3'd2) && !(source_is_cpu && destination_is_cpu)) && ((transfer_counter + 16'd4) < transfer_bytes))) || ((((state == 3'd3) && source_is_cpu) && !destination_is_cpu) && ((transfer_counter + 16'd4) < transfer_bytes));
	assign read_addr = (source_base + {16'd0, transfer_counter}) + ((state == 3'd3) && ((transfer_counter + 16'd4) < transfer_bytes) ? 32'd8 : (((state == 3'd2) || (state == 3'd3)) && ((transfer_counter + 16'd4) < transfer_bytes) ? 32'd4 : 32'd0));
	assign write_data = captured_read_data;
	assign write_en = state == 3'd3;
	assign write_addr = destination_base + {16'd0, transfer_counter};
	always @(posedge clk)
		if (rst) begin
			state <= 3'd0;
			transfer_counter <= 16'b0000000000000000;
			source_base <= 32'b00000000000000000000000000000000;
			destination_base <= 32'b00000000000000000000000000000000;
			transfer_bytes <= 16'b0000000000000000;
			captured_read_data <= 32'b00000000000000000000000000000000;
			next_read_data <= 32'b00000000000000000000000000000000;
			transfer_done <= 1'b0;
		end
		else
			case (state)
				3'd0:
					if (start_transfer) begin
						transfer_done <= 1'b0;
						transfer_counter <= 16'b0000000000000000;
						source_base <= src_addr;
						destination_base <= dest_addr;
						transfer_bytes <= transfer_size;
						state <= (transfer_size == 16'd0 ? 3'd4 : 3'd1);
					end
				3'd1: begin
					if (!source_is_cpu)
						captured_read_data <= read_data;
					state <= 3'd2;
				end
				3'd2: begin
					if (source_is_cpu)
						captured_read_data <= read_data;
					else
						next_read_data <= read_data;
					state <= 3'd3;
				end
				3'd3:
					if ((transfer_counter + 16'd4) < transfer_bytes) begin
						transfer_counter <= transfer_counter + 16'd4;
						if (source_is_cpu && destination_is_cpu)
							state <= 3'd1;
						else begin
							if (source_is_cpu)
								captured_read_data <= read_data;
							else begin
								captured_read_data <= next_read_data;
								next_read_data <= read_data;
							end
							state <= 3'd3;
						end
					end
					else
						state <= 3'd4;
				3'd4: begin
					transfer_done <= 1'b1;
					state <= 3'd0;
				end
				default: begin
					state <= 3'd0;
					transfer_counter <= 16'b0000000000000000;
					transfer_done <= 1'b0;
				end
			endcase
endmodule
module memory (
	clk,
	instr_addr,
	instr_data,
	data_addr,
	data_write_data,
	data_read_data,
	data_mem_write_en,
	data_mem_read_en,
	data_size,
	data_load_unsigned,
	data_misaligned
);
	parameter signed [31:0] MEM_SIZE = 262144;
	parameter HEX_FILE = "program.hex";
	input wire clk;
	input wire [31:0] instr_addr;
	output reg [31:0] instr_data;
	input wire [31:0] data_addr;
	input wire [31:0] data_write_data;
	output reg [31:0] data_read_data;
	input wire data_mem_write_en;
	input wire data_mem_read_en;
	input wire [1:0] data_size;
	input wire data_load_unsigned;
	output wire data_misaligned;
	reg [31:0] mem [0:MEM_SIZE - 1];
	always @(posedge clk) begin
		instr_data <= mem[instr_addr[19:2]];
		data_read_data <= 32'b00000000000000000000000000000000;
		if (data_mem_read_en)
			case (data_size)
				2'd0:
					if (data_load_unsigned)
						data_read_data <= {24'b000000000000000000000000, mem[data_addr[19:2]][8 * data_addr[1:0]+:8]};
					else
						data_read_data <= {{24 {mem[data_addr[19:2]][(8 * data_addr[1:0]) + 7]}}, mem[data_addr[19:2]][8 * data_addr[1:0]+:8]};
				2'd1:
					if (data_load_unsigned)
						data_read_data <= {16'b0000000000000000, mem[data_addr[19:2]][8 * data_addr[1:0]+:16]};
					else
						data_read_data <= {{16 {mem[data_addr[19:2]][(8 * data_addr[1:0]) + 15]}}, mem[data_addr[19:2]][8 * data_addr[1:0]+:16]};
				2'd2: data_read_data <= mem[data_addr[19:2]];
				default: data_read_data <= 32'b00000000000000000000000000000000;
			endcase
		if (data_mem_write_en && !data_misaligned)
			case (data_size)
				2'd0: mem[data_addr[19:2]][8 * data_addr[1:0]+:8] <= data_write_data[7:0];
				2'd1: mem[data_addr[19:2]][8 * data_addr[1:0]+:16] <= data_write_data[15:0];
				default: mem[data_addr[19:2]] <= data_write_data;
			endcase
	end
	assign data_misaligned = (data_mem_read_en || data_mem_write_en) && (((data_size == 2'd1) && data_addr[0]) || ((data_size == 2'd2) && |data_addr[1:0]));
endmodule
module alu (
	a,
	b,
	alu_ctrl,
	result
);
	reg _sv2v_0;
	input wire [31:0] a;
	input wire [31:0] b;
	input wire [3:0] alu_ctrl;
	output reg [31:0] result;
	always @(*) begin
		if (_sv2v_0)
			;
		case (alu_ctrl)
			4'b0000: result = a + b;
			4'b0001: result = a - b;
			4'b0010: result = a << b[4:0];
			4'b0011: result = ($signed(a) < $signed(b) ? 32'd1 : 32'd0);
			4'b0100: result = (a < b ? 32'd1 : 32'd0);
			4'b0101: result = a ^ b;
			4'b0110: result = a >> b[4:0];
			4'b0111: result = $signed(a) >>> b[4:0];
			4'b1000: result = a | b;
			4'b1001: result = a & b;
			default: result = 32'b00000000000000000000000000000000;
		endcase
	end
	initial _sv2v_0 = 0;
endmodule
module decoder (
	instruction,
	opcode,
	funct3,
	funct7,
	rs1,
	rs2,
	rd,
	imm_out
);
	reg _sv2v_0;
	input wire [31:0] instruction;
	output wire [6:0] opcode;
	output wire [2:0] funct3;
	output wire [6:0] funct7;
	output wire [4:0] rs1;
	output wire [4:0] rs2;
	output wire [4:0] rd;
	output reg [31:0] imm_out;
	assign opcode = instruction[6:0];
	assign funct3 = instruction[14:12];
	assign funct7 = instruction[31:25];
	assign rs1 = instruction[19:15];
	assign rs2 = instruction[24:20];
	assign rd = instruction[11:7];
	always @(*) begin
		if (_sv2v_0)
			;
		case (opcode)
			7'b0000011, 7'b0010011, 7'b1100111: imm_out = {{20 {instruction[31]}}, instruction[31:20]};
			7'b0100011: imm_out = {{20 {instruction[31]}}, instruction[31:25], instruction[11:7]};
			7'b1100011: imm_out = {{20 {instruction[31]}}, instruction[7], instruction[30:25], instruction[11:8], 1'b0};
			7'b0110111, 7'b0010111: imm_out = {instruction[31:12], 12'b000000000000};
			7'b1101111: imm_out = {{12 {instruction[31]}}, instruction[19:12], instruction[20], instruction[30:21], 1'b0};
			default: imm_out = 32'b00000000000000000000000000000000;
		endcase
	end
	initial _sv2v_0 = 0;
endmodule
module regfile (
	clk,
	rst_n,
	rs1_addr,
	rs1_data,
	rs2_addr,
	rs2_data,
	rd_addr,
	rd_data,
	rd_write_en
);
	input wire clk;
	input wire rst_n;
	input wire [4:0] rs1_addr;
	output wire [31:0] rs1_data;
	input wire [4:0] rs2_addr;
	output wire [31:0] rs2_data;
	input wire [4:0] rd_addr;
	input wire [31:0] rd_data;
	input wire rd_write_en;
	reg [31:0] rf [31:0];
	assign rs1_data = (rs1_addr == 5'd0 ? 32'b00000000000000000000000000000000 : (rd_write_en && (rs1_addr == rd_addr) ? rd_data : rf[rs1_addr]));
	assign rs2_data = (rs2_addr == 5'd0 ? 32'b00000000000000000000000000000000 : (rd_write_en && (rs2_addr == rd_addr) ? rd_data : rf[rs2_addr]));
	always @(posedge clk or negedge rst_n)
		if (!rst_n) begin : sv2v_autoblock_1
			reg signed [31:0] i;
			for (i = 0; i < 32; i = i + 1)
				rf[i] <= 32'b00000000000000000000000000000000;
		end
		else if (rd_write_en && (rd_addr != 5'b00000))
			rf[rd_addr] <= rd_data;
endmodule
module control_unit (
	opcode,
	funct3,
	funct7,
	reg_write_en,
	alu_src_sel,
	mem_to_reg_sel,
	mem_read_en,
	mem_write_en,
	mem_size,
	load_unsigned,
	branch_en,
	lui_en,
	auipc_en,
	mret_en,
	csr_en,
	csr_cmd,
	alu_ctrl
);
	reg _sv2v_0;
	input wire [6:0] opcode;
	input wire [2:0] funct3;
	input wire [6:0] funct7;
	output reg reg_write_en;
	output reg alu_src_sel;
	output reg mem_to_reg_sel;
	output reg mem_read_en;
	output reg mem_write_en;
	output reg [1:0] mem_size;
	output reg load_unsigned;
	output reg branch_en;
	output reg lui_en;
	output reg auipc_en;
	output reg mret_en;
	output reg csr_en;
	output reg [1:0] csr_cmd;
	output reg [3:0] alu_ctrl;
	reg [1:0] alu_op;
	always @(*) begin
		if (_sv2v_0)
			;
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
			7'b0110011: begin
				reg_write_en = 1'b1;
				alu_op = 2'b10;
			end
			7'b0010011: begin
				reg_write_en = 1'b1;
				alu_src_sel = 1'b1;
				alu_op = 2'b10;
			end
			7'b0110111: begin
				reg_write_en = 1'b1;
				alu_src_sel = 1'b1;
				lui_en = 1'b1;
			end
			7'b0010111: begin
				reg_write_en = 1'b1;
				alu_src_sel = 1'b1;
				auipc_en = 1'b1;
			end
			7'b1101111, 7'b1100111: begin
				reg_write_en = 1'b1;
				alu_src_sel = 1'b1;
			end
			7'b0000011: begin
				reg_write_en = 1'b1;
				alu_src_sel = 1'b1;
				mem_to_reg_sel = 1'b1;
				mem_read_en = 1'b1;
				case (funct3)
					3'b000: begin
						mem_size = 2'd0;
						load_unsigned = 1'b0;
					end
					3'b001: begin
						mem_size = 2'd1;
						load_unsigned = 1'b0;
					end
					3'b010: begin
						mem_size = 2'd2;
						load_unsigned = 1'b0;
					end
					3'b100: begin
						mem_size = 2'd0;
						load_unsigned = 1'b1;
					end
					3'b101: begin
						mem_size = 2'd1;
						load_unsigned = 1'b1;
					end
					default: begin
						mem_size = 2'd2;
						load_unsigned = 1'b0;
					end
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
			7'b1100011: begin
				branch_en = 1'b1;
				alu_op = 2'b01;
			end
			7'b0001111:
				;
			7'b1110011:
				if (funct3 == 3'b000)
					mret_en = funct7 == 7'b0011000;
				else begin
					csr_en = 1'b1;
					reg_write_en = 1'b1;
					case (funct3)
						3'b001, 3'b101: csr_cmd = 2'b01;
						3'b010, 3'b110: csr_cmd = 2'b10;
						3'b011, 3'b111: csr_cmd = 2'b11;
						default: csr_cmd = 2'b00;
					endcase
				end
			default:
				;
		endcase
	end
	always @(*) begin
		if (_sv2v_0)
			;
		case (alu_op)
			2'b00: alu_ctrl = 4'b0000;
			2'b01: alu_ctrl = 4'b0001;
			2'b10:
				case (funct3)
					3'b000: alu_ctrl = ((opcode == 7'b0110011) && funct7[5] ? 4'b0001 : 4'b0000);
					3'b001: alu_ctrl = 4'b0010;
					3'b010: alu_ctrl = 4'b0011;
					3'b011: alu_ctrl = 4'b0100;
					3'b100: alu_ctrl = 4'b0101;
					3'b101: alu_ctrl = (funct7 == 7'b0100000 ? 4'b0111 : 4'b0110);
					3'b110: alu_ctrl = 4'b1000;
					3'b111: alu_ctrl = 4'b1001;
					default: alu_ctrl = 4'b0000;
				endcase
			default: alu_ctrl = 4'b0000;
		endcase
	end
	initial _sv2v_0 = 0;
endmodule
module btb (
	clk,
	rst_n,
	if_pc,
	if_instruction,
	predicted_next_pc,
	predict_taken,
	btb_hit,
	is_branch,
	is_jump,
	update_pc,
	update_control_transfer,
	update_target,
	update_mispredict,
	update_jump,
	update_branch_taken,
	update_enable,
	predictions,
	mispredicts,
	hits
);
	reg _sv2v_0;
	parameter signed [31:0] ENTRIES = 16;
	input wire clk;
	input wire rst_n;
	input wire [31:0] if_pc;
	input wire [31:0] if_instruction;
	output wire [31:0] predicted_next_pc;
	output wire predict_taken;
	output wire btb_hit;
	output wire is_branch;
	output wire is_jump;
	input wire [31:0] update_pc;
	input wire update_control_transfer;
	input wire [31:0] update_target;
	input wire update_mispredict;
	input wire update_jump;
	input wire update_branch_taken;
	input wire update_enable;
	output reg [31:0] predictions;
	output reg [31:0] mispredicts;
	output reg [31:0] hits;
	reg [25:0] btb_tag [0:ENTRIES - 1];
	reg [31:0] btb_target [0:ENTRIES - 1];
	reg [1:0] btb_counter [0:ENTRIES - 1];
	reg btb_valid [0:ENTRIES - 1];
	wire [3:0] if_index;
	reg [31:0] prediction_target;
	assign if_index = if_pc[5:2];
	assign btb_hit = btb_valid[if_index] && (btb_tag[if_index] == if_pc[31:6]);
	assign is_branch = if_instruction[6:0] == 7'b1100011;
	assign is_jump = (if_instruction[6:0] == 7'b1101111) || (if_instruction[6:0] == 7'b1100111);
	always @(*) begin
		if (_sv2v_0)
			;
		prediction_target = if_pc + 32'd4;
		if (if_instruction[6:0] == 7'b1101111)
			prediction_target = if_pc + {{12 {if_instruction[31]}}, if_instruction[19:12], if_instruction[20], if_instruction[30:21], 1'b0};
		else if (btb_hit)
			prediction_target = btb_target[if_index];
		else if (is_branch)
			prediction_target = if_pc + {{19 {if_instruction[31]}}, if_instruction[31], if_instruction[7], if_instruction[30:25], if_instruction[11:8], 1'b0};
	end
	assign predict_taken = (btb_hit && is_branch) && btb_counter[if_index][1];
	assign predicted_next_pc = (predict_taken ? prediction_target : if_pc + 32'd4);
	always @(posedge clk or negedge rst_n)
		if (!rst_n) begin
			predictions <= 32'b00000000000000000000000000000000;
			mispredicts <= 32'b00000000000000000000000000000000;
			hits <= 32'b00000000000000000000000000000000;
		end
		else begin
			if (predict_taken)
				predictions <= predictions + 1'b1;
			if (btb_hit && (is_branch || is_jump))
				hits <= hits + 1'b1;
			if (update_enable && update_mispredict)
				mispredicts <= mispredicts + 1'b1;
		end
	always @(posedge clk or negedge rst_n)
		if (!rst_n) begin : sv2v_autoblock_1
			reg signed [31:0] i;
			for (i = 0; i < ENTRIES; i = i + 1)
				begin
					btb_valid[i] <= 1'b0;
					btb_tag[i] <= 26'b00000000000000000000000000;
					btb_target[i] <= 32'b00000000000000000000000000000000;
					btb_counter[i] <= 2'b01;
				end
		end
		else if (update_enable && update_control_transfer) begin
			btb_valid[update_pc[5:2]] <= 1'b1;
			btb_tag[update_pc[5:2]] <= update_pc[31:6];
			btb_target[update_pc[5:2]] <= update_target;
			if (update_jump || update_branch_taken) begin
				if (btb_counter[update_pc[5:2]] != 2'b11)
					btb_counter[update_pc[5:2]] <= btb_counter[update_pc[5:2]] + 2'b01;
			end
			else if (btb_counter[update_pc[5:2]] != 2'b00)
				btb_counter[update_pc[5:2]] <= btb_counter[update_pc[5:2]] - 2'b01;
		end
	initial _sv2v_0 = 0;
endmodule
module hazard (
	id_valid,
	decode,
	ex,
	mem,
	mem_response,
	wb,
	ex_flush_redirect,
	trap_taken,
	forwarding,
	hazard,
	load_use_hazard
);
	reg _sv2v_0;
	input wire id_valid;
	input wire [194:0] decode;
	input wire [244:0] ex;
	input wire [140:0] mem;
	input wire [140:0] mem_response;
	input wire [71:0] wb;
	input wire ex_flush_redirect;
	input wire trap_taken;
	output reg [3:0] forwarding;
	output wire [3:0] hazard;
	output wire load_use_hazard;
	reg id_uses_rs1;
	reg id_uses_rs2;
	wire id_data_hazard;
	always @(*) begin
		if (_sv2v_0)
			;
		forwarding[3-:2] = 2'b00;
		forwarding[1-:2] = 2'b00;
		if ((((mem[140] && mem[6]) && !mem[4]) && (mem[11-:5] != 5'd0)) && (mem[11-:5] == ex[51-:5]))
			forwarding[3-:2] = 2'b10;
		else if ((((mem_response[140] && mem_response[6]) && !mem_response[4]) && (mem_response[11-:5] != 5'd0)) && (mem_response[11-:5] == ex[51-:5]))
			forwarding[3-:2] = 2'b11;
		else if ((wb[1] && (wb[6-:5] != 5'd0)) && (wb[6-:5] == ex[51-:5]))
			forwarding[3-:2] = 2'b01;
		if ((((mem[140] && mem[6]) && !mem[4]) && (mem[11-:5] != 5'd0)) && (mem[11-:5] == ex[46-:5]))
			forwarding[1-:2] = 2'b10;
		else if ((((mem_response[140] && mem_response[6]) && !mem_response[4]) && (mem_response[11-:5] != 5'd0)) && (mem_response[11-:5] == ex[46-:5]))
			forwarding[1-:2] = 2'b11;
		else if ((wb[1] && (wb[6-:5] != 5'd0)) && (wb[6-:5] == ex[46-:5]))
			forwarding[1-:2] = 2'b01;
	end
	always @(*) begin
		if (_sv2v_0)
			;
		id_uses_rs1 = 1'b0;
		id_uses_rs2 = 1'b0;
		case (decode[66-:7])
			7'b0110011, 7'b1100011: begin
				id_uses_rs1 = 1'b1;
				id_uses_rs2 = 1'b1;
			end
			7'b0000011, 7'b0010011, 7'b1100111: id_uses_rs1 = 1'b1;
			7'b0100011: begin
				id_uses_rs1 = 1'b1;
				id_uses_rs2 = 1'b1;
			end
			7'b1110011: id_uses_rs1 = !decode[37];
			default:
				;
		endcase
	end
	assign id_data_hazard = (id_valid && ((((ex[244] && ex[33]) && (ex[41-:5] != 5'd0)) || ((mem[140] && mem[4]) && (mem[11-:5] != 5'd0))) || ((mem_response[140] && mem_response[4]) && (mem_response[11-:5] != 5'd0)))) && ((id_uses_rs1 && ((((ex[244] && ex[33]) && (ex[41-:5] == decode[47-:5])) || ((mem[140] && mem[4]) && (mem[11-:5] == decode[47-:5]))) || ((mem_response[140] && mem_response[4]) && (mem_response[11-:5] == decode[47-:5])))) || (id_uses_rs2 && ((((ex[244] && ex[33]) && (ex[41-:5] == decode[42-:5])) || ((mem[140] && mem[4]) && (mem[11-:5] == decode[42-:5]))) || ((mem_response[140] && mem_response[4]) && (mem_response[11-:5] == decode[42-:5])))));
	assign load_use_hazard = id_data_hazard;
	assign hazard[3] = load_use_hazard;
	assign hazard[2] = load_use_hazard;
	assign hazard[1] = load_use_hazard || ex_flush_redirect;
	assign hazard[0] = ex_flush_redirect || trap_taken;
	initial _sv2v_0 = 0;
endmodule
module if_id_register (
	clk,
	rst_n,
	flush,
	trap_taken,
	stall,
	next_stage,
	stage
);
	input wire clk;
	input wire rst_n;
	input wire flush;
	input wire trap_taken;
	input wire stall;
	input wire [96:0] next_stage;
	output reg [96:0] stage;
	always @(posedge clk or negedge rst_n)
		if (!rst_n) begin
			stage[96] <= 1'b0;
			stage[95-:32] <= 32'b00000000000000000000000000000000;
			stage[63-:32] <= 32'h00000013;
			stage[31-:32] <= 32'h80000004;
		end
		else if (flush || trap_taken) begin
			stage[96] <= 1'b0;
			stage[95-:32] <= 32'b00000000000000000000000000000000;
			stage[63-:32] <= 32'h00000013;
			stage[31-:32] <= 32'h80000004;
		end
		else if (!stall)
			stage <= next_stage;
endmodule
module id_ex_register (
	clk,
	rst_n,
	flush,
	trap_taken,
	next_stage,
	stage
);
	input wire clk;
	input wire rst_n;
	input wire flush;
	input wire trap_taken;
	input wire [244:0] next_stage;
	output reg [244:0] stage;
	always @(posedge clk or negedge rst_n)
		if (!rst_n)
			stage <= 1'sb0;
		else if (flush || trap_taken)
			stage <= 1'sb0;
		else
			stage <= next_stage;
endmodule
module ex_mem_register (
	clk,
	rst_n,
	next_stage,
	stage
);
	input wire clk;
	input wire rst_n;
	input wire [140:0] next_stage;
	output reg [140:0] stage;
	always @(posedge clk or negedge rst_n)
		if (!rst_n)
			stage <= 1'sb0;
		else
			stage <= next_stage;
endmodule
module mem_wb_register (
	clk,
	rst_n,
	next_stage,
	stage
);
	input wire clk;
	input wire rst_n;
	input wire [71:0] next_stage;
	output reg [71:0] stage;
	always @(posedge clk or negedge rst_n)
		if (!rst_n)
			stage <= 1'sb0;
		else
			stage <= next_stage;
endmodule
module mem_response_register (
	clk,
	rst_n,
	next_stage,
	stage
);
	input wire clk;
	input wire rst_n;
	input wire [140:0] next_stage;
	output reg [140:0] stage;
	always @(posedge clk or negedge rst_n)
		if (!rst_n)
			stage <= 1'sb0;
		else
			stage <= next_stage;
endmodule
module decode (
	stage,
	csr,
	rs1_data,
	rs2_data,
	decode,
	illegal
);
	reg _sv2v_0;
	input wire [96:0] stage;
	input wire [287:0] csr;
	input wire [31:0] rs1_data;
	input wire [31:0] rs2_data;
	output reg [194:0] decode;
	output reg illegal;
	wire [7:1] sv2v_tmp_decoder_inst_opcode;
	always @(*) decode[66-:7] = sv2v_tmp_decoder_inst_opcode;
	wire [5:1] sv2v_tmp_decoder_inst_rd;
	always @(*) decode[52-:5] = sv2v_tmp_decoder_inst_rd;
	wire [3:1] sv2v_tmp_decoder_inst_funct3;
	always @(*) decode[37-:3] = sv2v_tmp_decoder_inst_funct3;
	wire [5:1] sv2v_tmp_decoder_inst_rs1;
	always @(*) decode[47-:5] = sv2v_tmp_decoder_inst_rs1;
	wire [5:1] sv2v_tmp_decoder_inst_rs2;
	always @(*) decode[42-:5] = sv2v_tmp_decoder_inst_rs2;
	wire [7:1] sv2v_tmp_decoder_inst_funct7;
	always @(*) decode[59-:7] = sv2v_tmp_decoder_inst_funct7;
	wire [32:1] sv2v_tmp_decoder_inst_imm_out;
	always @(*) decode[194-:32] = sv2v_tmp_decoder_inst_imm_out;
	decoder decoder_inst(
		.instruction(stage[63-:32]),
		.opcode(sv2v_tmp_decoder_inst_opcode),
		.rd(sv2v_tmp_decoder_inst_rd),
		.funct3(sv2v_tmp_decoder_inst_funct3),
		.rs1(sv2v_tmp_decoder_inst_rs1),
		.rs2(sv2v_tmp_decoder_inst_rs2),
		.funct7(sv2v_tmp_decoder_inst_funct7),
		.imm_out(sv2v_tmp_decoder_inst_imm_out)
	);
	wire [1:1] sv2v_tmp_control_unit_inst_reg_write_en;
	always @(*) decode[34] = sv2v_tmp_control_unit_inst_reg_write_en;
	wire [1:1] sv2v_tmp_control_unit_inst_alu_src_sel;
	always @(*) decode[33] = sv2v_tmp_control_unit_inst_alu_src_sel;
	wire [1:1] sv2v_tmp_control_unit_inst_mem_to_reg_sel;
	always @(*) decode[32] = sv2v_tmp_control_unit_inst_mem_to_reg_sel;
	wire [1:1] sv2v_tmp_control_unit_inst_mem_read_en;
	always @(*) decode[31] = sv2v_tmp_control_unit_inst_mem_read_en;
	wire [1:1] sv2v_tmp_control_unit_inst_mem_write_en;
	always @(*) decode[30] = sv2v_tmp_control_unit_inst_mem_write_en;
	wire [2:1] sv2v_tmp_control_unit_inst_mem_size;
	always @(*) decode[20-:2] = sv2v_tmp_control_unit_inst_mem_size;
	wire [1:1] sv2v_tmp_control_unit_inst_load_unsigned;
	always @(*) decode[23] = sv2v_tmp_control_unit_inst_load_unsigned;
	wire [1:1] sv2v_tmp_control_unit_inst_branch_en;
	always @(*) decode[29] = sv2v_tmp_control_unit_inst_branch_en;
	wire [1:1] sv2v_tmp_control_unit_inst_lui_en;
	always @(*) decode[27] = sv2v_tmp_control_unit_inst_lui_en;
	wire [1:1] sv2v_tmp_control_unit_inst_auipc_en;
	always @(*) decode[26] = sv2v_tmp_control_unit_inst_auipc_en;
	wire [1:1] sv2v_tmp_control_unit_inst_csr_en;
	always @(*) decode[25] = sv2v_tmp_control_unit_inst_csr_en;
	wire [1:1] sv2v_tmp_control_unit_inst_mret_en;
	always @(*) decode[24] = sv2v_tmp_control_unit_inst_mret_en;
	wire [2:1] sv2v_tmp_control_unit_inst_csr_cmd;
	always @(*) decode[22-:2] = sv2v_tmp_control_unit_inst_csr_cmd;
	wire [4:1] sv2v_tmp_control_unit_inst_alu_ctrl;
	always @(*) decode[6-:4] = sv2v_tmp_control_unit_inst_alu_ctrl;
	control_unit control_unit_inst(
		.opcode(decode[66-:7]),
		.funct3(decode[37-:3]),
		.funct7(decode[59-:7]),
		.reg_write_en(sv2v_tmp_control_unit_inst_reg_write_en),
		.alu_src_sel(sv2v_tmp_control_unit_inst_alu_src_sel),
		.mem_to_reg_sel(sv2v_tmp_control_unit_inst_mem_to_reg_sel),
		.mem_read_en(sv2v_tmp_control_unit_inst_mem_read_en),
		.mem_write_en(sv2v_tmp_control_unit_inst_mem_write_en),
		.mem_size(sv2v_tmp_control_unit_inst_mem_size),
		.load_unsigned(sv2v_tmp_control_unit_inst_load_unsigned),
		.branch_en(sv2v_tmp_control_unit_inst_branch_en),
		.lui_en(sv2v_tmp_control_unit_inst_lui_en),
		.auipc_en(sv2v_tmp_control_unit_inst_auipc_en),
		.csr_en(sv2v_tmp_control_unit_inst_csr_en),
		.mret_en(sv2v_tmp_control_unit_inst_mret_en),
		.csr_cmd(sv2v_tmp_control_unit_inst_csr_cmd),
		.alu_ctrl(sv2v_tmp_control_unit_inst_alu_ctrl)
	);
	wire [32:1] sv2v_tmp_9DC64;
	assign sv2v_tmp_9DC64 = rs1_data;
	always @(*) decode[162-:32] = sv2v_tmp_9DC64;
	wire [32:1] sv2v_tmp_3F480;
	assign sv2v_tmp_3F480 = rs2_data;
	always @(*) decode[130-:32] = sv2v_tmp_3F480;
	wire [12:1] sv2v_tmp_3B568;
	assign sv2v_tmp_3B568 = stage[63:52];
	always @(*) decode[18-:12] = sv2v_tmp_3B568;
	wire [1:1] sv2v_tmp_35AB2;
	assign sv2v_tmp_35AB2 = stage[63-:32] == 32'h00000073;
	always @(*) decode[2] = sv2v_tmp_35AB2;
	wire [1:1] sv2v_tmp_D2EB0;
	assign sv2v_tmp_D2EB0 = stage[63-:32] == 32'h00100073;
	always @(*) decode[1] = sv2v_tmp_D2EB0;
	wire [1:1] sv2v_tmp_94073;
	assign sv2v_tmp_94073 = (decode[36:35] == 2'b01) || (decode[47-:5] != 5'b00000);
	always @(*) decode[0] = sv2v_tmp_94073;
	wire [1:1] sv2v_tmp_C3262;
	assign sv2v_tmp_C3262 = (decode[66-:7] == 7'b1101111) || (decode[66-:7] == 7'b1100111);
	always @(*) decode[28] = sv2v_tmp_C3262;
	always @(*) begin
		if (_sv2v_0)
			;
		case (decode[18-:12])
			12'h300: decode[98-:32] = csr[287-:32];
			12'h301: decode[98-:32] = csr[31-:32];
			12'h304: decode[98-:32] = csr[95-:32];
			12'h305: decode[98-:32] = csr[255-:32];
			12'h340: decode[98-:32] = csr[223-:32];
			12'h341: decode[98-:32] = csr[191-:32];
			12'h342: decode[98-:32] = csr[159-:32];
			12'h343: decode[98-:32] = csr[127-:32];
			12'h344: decode[98-:32] = csr[63-:32];
			default: decode[98-:32] = 32'b00000000000000000000000000000000;
		endcase
	end
	always @(*) begin
		if (_sv2v_0)
			;
		illegal = 1'b0;
		case (decode[66-:7])
			7'b0110111, 7'b0010111:
				;
			7'b0010011:
				if (decode[37-:3] == 3'b001)
					illegal = decode[59-:7] != 7'b0000000;
				else if (decode[37-:3] == 3'b101)
					illegal = (decode[59-:7] != 7'b0000000) && (decode[59-:7] != 7'b0100000);
			7'b0110011:
				if (decode[37-:3] == 3'b000)
					illegal = (decode[59-:7] != 7'b0000000) && (decode[59-:7] != 7'b0100000);
				else if ((((((decode[37-:3] == 3'b001) || (decode[37-:3] == 3'b010)) || (decode[37-:3] == 3'b011)) || (decode[37-:3] == 3'b100)) || (decode[37-:3] == 3'b110)) || (decode[37-:3] == 3'b111))
					illegal = decode[59-:7] != 7'b0000000;
				else if (decode[37-:3] == 3'b101)
					illegal = (decode[59-:7] != 7'b0000000) && (decode[59-:7] != 7'b0100000);
			7'b0000011: illegal = !(((((decode[37-:3] == 3'b000) || (decode[37-:3] == 3'b001)) || (decode[37-:3] == 3'b010)) || (decode[37-:3] == 3'b100)) || (decode[37-:3] == 3'b101));
			7'b0100011: illegal = !(((decode[37-:3] == 3'b000) || (decode[37-:3] == 3'b001)) || (decode[37-:3] == 3'b010));
			7'b1100011: illegal = 1'b0;
			7'b0001111: illegal = decode[37-:3] != 3'b000;
			7'b1101111:
				;
			7'b1100111: illegal = decode[37-:3] != 3'b000;
			7'b1110011:
				if (decode[37-:3] == 3'b000)
					illegal = ((stage[63-:32] != 32'h30200073) && !decode[2]) && !decode[1];
				else begin
					illegal = !((((((decode[37-:3] == 3'b001) || (decode[37-:3] == 3'b010)) || (decode[37-:3] == 3'b011)) || (decode[37-:3] == 3'b101)) || (decode[37-:3] == 3'b110)) || (decode[37-:3] == 3'b111));
					illegal = illegal || !(((((((((decode[18-:12] == 12'h300) || (decode[18-:12] == 12'h301)) || (decode[18-:12] == 12'h304)) || (decode[18-:12] == 12'h305)) || (decode[18-:12] == 12'h340)) || (decode[18-:12] == 12'h341)) || (decode[18-:12] == 12'h342)) || (decode[18-:12] == 12'h343)) || (decode[18-:12] == 12'h344));
					if (((decode[18-:12] == 12'h301) || (decode[18-:12] == 12'h344)) && decode[0])
						illegal = 1'b1;
				end
			7'b0000000: illegal = 1'b1;
			default: illegal = 1'b1;
		endcase
	end
	initial _sv2v_0 = 0;
endmodule
module execute (
	ex,
	mem,
	mem_response,
	forwarding,
	wb_rd_data,
	alu_wires,
	alu_result,
	control
);
	reg _sv2v_0;
	input wire [244:0] ex;
	input wire [140:0] mem;
	input wire [140:0] mem_response;
	input wire [3:0] forwarding;
	input wire [31:0] wb_rd_data;
	output reg [127:0] alu_wires;
	output wire [31:0] alu_result;
	output reg [67:0] control;
	always @(*) begin
		if (_sv2v_0)
			;
		if (ex[30])
			alu_wires[127-:32] = ex[243-:32];
		else if (ex[28])
			alu_wires[127-:32] = 32'b00000000000000000000000000000000;
		else if (ex[27])
			alu_wires[127-:32] = ex[243-:32];
		else
			case (forwarding[3-:2])
				2'b10: alu_wires[127-:32] = mem[139-:32];
				2'b11: alu_wires[127-:32] = mem_response[139-:32];
				2'b01: alu_wires[127-:32] = wb_rd_data;
				default: alu_wires[127-:32] = ex[179-:32];
			endcase
	end
	always @(*) begin
		if (_sv2v_0)
			;
		case (forwarding[1-:2])
			2'b10: alu_wires[63-:32] = mem[139-:32];
			2'b11: alu_wires[63-:32] = mem_response[139-:32];
			2'b01: alu_wires[63-:32] = wb_rd_data;
			default: alu_wires[63-:32] = ex[147-:32];
		endcase
	end
	wire [32:1] sv2v_tmp_DF07C;
	assign sv2v_tmp_DF07C = (ex[30] ? 32'd4 : (ex[35] ? ex[211-:32] : alu_wires[63-:32]));
	always @(*) alu_wires[95-:32] = sv2v_tmp_DF07C;
	wire [32:1] sv2v_tmp_7C43F;
	assign sv2v_tmp_7C43F = (forwarding[3-:2] == 2'b10 ? mem[139-:32] : (forwarding[3-:2] == 2'b11 ? mem_response[139-:32] : (forwarding[3-:2] == 2'b01 ? wb_rd_data : ex[179-:32])));
	always @(*) alu_wires[31-:32] = sv2v_tmp_7C43F;
	alu alu_inst(
		.a(alu_wires[127-:32]),
		.b(alu_wires[95-:32]),
		.alu_ctrl(ex[3-:4]),
		.result(alu_result)
	);
	wire [32:1] sv2v_tmp_96EFE;
	assign sv2v_tmp_96EFE = (ex[29] ? (alu_wires[31-:32] + ex[211-:32]) & 32'hfffffffe : ex[243-:32] + ex[211-:32]);
	always @(*) control[67-:32] = sv2v_tmp_96EFE;
	always @(*) begin
		if (_sv2v_0)
			;
		case (ex[6-:3])
			3'b000: control[3] = alu_wires[127-:32] == alu_wires[63-:32];
			3'b001: control[3] = alu_wires[127-:32] != alu_wires[63-:32];
			3'b100: control[3] = $signed(alu_wires[127-:32]) < $signed(alu_wires[63-:32]);
			3'b101: control[3] = $signed(alu_wires[127-:32]) >= $signed(alu_wires[63-:32]);
			3'b110: control[3] = alu_wires[127-:32] < alu_wires[63-:32];
			3'b111: control[3] = alu_wires[127-:32] >= alu_wires[63-:32];
			default: control[3] = 1'b0;
		endcase
		control[3] = ex[31] && control[3];
	end
	wire [1:1] sv2v_tmp_49C27;
	assign sv2v_tmp_49C27 = ex[31] || ex[30];
	always @(*) control[2] = sv2v_tmp_49C27;
	wire [1:1] sv2v_tmp_59B03;
	assign sv2v_tmp_59B03 = control[3] || ex[30];
	always @(*) control[1] = sv2v_tmp_59B03;
	wire [32:1] sv2v_tmp_0F5D8;
	assign sv2v_tmp_0F5D8 = (control[1] ? control[67-:32] : ex[243-:32] + 32'd4);
	always @(*) control[35-:32] = sv2v_tmp_0F5D8;
	wire [1:1] sv2v_tmp_9EABA;
	assign sv2v_tmp_9EABA = control[2] && (control[35-:32] != ex[83-:32]);
	always @(*) control[0] = sv2v_tmp_9EABA;
	initial _sv2v_0 = 0;
endmodule
module csr (
	clk,
	rst_n,
	ex,
	ex_alu,
	ex_control,
	mem,
	id,
	decode,
	trap_check,
	ex_instruction_misaligned,
	ex_flush_redirect,
	csr,
	csr_wires,
	trap_action
);
	reg _sv2v_0;
	input wire clk;
	input wire rst_n;
	input wire [244:0] ex;
	input wire [127:0] ex_alu;
	input wire [67:0] ex_control;
	input wire [140:0] mem;
	input wire [96:0] id;
	input wire [194:0] decode;
	input wire [1:0] trap_check;
	input wire ex_instruction_misaligned;
	input wire ex_flush_redirect;
	output reg [287:0] csr;
	output reg [65:0] csr_wires;
	output wire [63:0] trap_action;
	always @(*) begin
		if (_sv2v_0)
			;
		csr_wires[31-:32] = (ex[24] ? {27'b000000000000000000000000000, ex[51-:5]} : ex_alu[127-:32]);
		csr_wires[64] = ex[26] && (((((((ex[18-:12] == 12'h300) || (ex[18-:12] == 12'h304)) || (ex[18-:12] == 12'h305)) || (ex[18-:12] == 12'h340)) || (ex[18-:12] == 12'h341)) || (ex[18-:12] == 12'h342)) || (ex[18-:12] == 12'h343));
		csr_wires[65] = csr_wires[64] && ((ex[22-:2] == 2'b01) || (csr_wires[31-:32] != 32'b00000000000000000000000000000000));
		case (ex[22-:2])
			2'b01: csr_wires[63-:32] = csr_wires[31-:32];
			2'b10: csr_wires[63-:32] = ex[115-:32] | csr_wires[31-:32];
			2'b11: csr_wires[63-:32] = ex[115-:32] & ~csr_wires[31-:32];
			default: csr_wires[63-:32] = ex[115-:32];
		endcase
	end
	assign trap_action[63-:32] = (trap_check[0] ? (mem[3] ? 32'd6 : 32'd4) : (ex_instruction_misaligned ? 32'd0 : (decode[2] ? 32'd11 : (decode[1] ? 32'd3 : 32'd2))));
	assign trap_action[31-:32] = (csr_wires[65] && (ex[18-:12] == 12'h305) ? csr_wires[63-:32] : csr[255-:32]);
	always @(posedge clk or negedge rst_n)
		if (!rst_n) begin
			csr[287-:32] <= 32'h00001800;
			csr[31-:32] <= 32'h40000100;
			csr[95-:32] <= 32'b00000000000000000000000000000000;
			csr[63-:32] <= 32'b00000000000000000000000000000000;
			csr[255-:32] <= 32'h80000100;
			csr[223-:32] <= 32'b00000000000000000000000000000000;
			csr[191-:32] <= 32'b00000000000000000000000000000000;
			csr[159-:32] <= 32'b00000000000000000000000000000000;
			csr[127-:32] <= 32'b00000000000000000000000000000000;
		end
		else begin
			if (csr_wires[65])
				case (ex[18-:12])
					12'h300: csr[287-:32] <= csr_wires[63-:32];
					12'h304: csr[95-:32] <= csr_wires[63-:32];
					12'h305: csr[255-:32] <= csr_wires[63-:32];
					12'h340: csr[223-:32] <= csr_wires[63-:32];
					12'h341: csr[191-:32] <= csr_wires[63-:32];
					12'h342: csr[159-:32] <= csr_wires[63-:32];
					12'h343: csr[127-:32] <= csr_wires[63-:32];
					default:
						;
				endcase
			if (trap_check[0]) begin
				csr[191-:32] <= mem[43-:32];
				csr[159-:32] <= trap_action[63-:32];
				csr[127-:32] <= mem[139-:32];
				csr[263] <= csr[259];
				csr[259] <= 1'b0;
				csr[268:267] <= 2'b11;
			end
			else if (ex_instruction_misaligned) begin
				csr[191-:32] <= ex[243-:32];
				csr[159-:32] <= 32'd0;
				csr[127-:32] <= ex_control[35-:32];
				csr[263] <= csr[259];
				csr[259] <= 1'b0;
				csr[268:267] <= 2'b11;
			end
			else if (ex[25]) begin
				csr[259] <= csr[263];
				csr[263] <= 1'b1;
				csr[268:267] <= 2'b00;
			end
			else if (!ex_flush_redirect && trap_check[1]) begin
				csr[191-:32] <= id[95-:32];
				csr[159-:32] <= trap_action[63-:32];
				csr[127-:32] <= id[63-:32];
				csr[263] <= csr[259];
				csr[259] <= 1'b0;
				csr[268:267] <= 2'b11;
			end
			else if (!ex_flush_redirect && (decode[2] || decode[1])) begin
				csr[191-:32] <= id[95-:32];
				csr[159-:32] <= trap_action[63-:32];
				csr[127-:32] <= 32'b00000000000000000000000000000000;
				csr[263] <= csr[259];
				csr[259] <= 1'b0;
				csr[268:267] <= 2'b11;
			end
		end
	initial _sv2v_0 = 0;
endmodule
module cpu (
	clk,
	rst_n,
	instruction_memory_address,
	instruction_memory_read_data,
	data_memory_address,
	datamemory_write_data,
	datamemory_read_data,
	data_memory_write_en,
	data_memory_read_en,
	data_memory_size,
	data_memory_load_unsigned,
	debug_pc,
	debug_inst,
	debug_alu_result,
	debug_bp_predictions,
	debug_bp_mispredicts,
	debug_bp_hits,
	debug_load_use_stalls,
	debug_instructions
);
	reg _sv2v_0;
	parameter HEX_FILE = "program.hex";
	parameter [0:0] INTERNAL_MEMORY = 1'b1;
	input wire clk;
	input wire rst_n;
	output wire [31:0] instruction_memory_address;
	input wire [31:0] instruction_memory_read_data;
	output wire [31:0] data_memory_address;
	output wire [31:0] datamemory_write_data;
	input wire [31:0] datamemory_read_data;
	output wire data_memory_write_en;
	output wire data_memory_read_en;
	output wire [1:0] data_memory_size;
	output wire data_memory_load_unsigned;
	output wire [31:0] debug_pc;
	output wire [31:0] debug_inst;
	output wire [31:0] debug_alu_result;
	output wire [31:0] debug_bp_predictions;
	output wire [31:0] debug_bp_mispredicts;
	output wire [31:0] debug_bp_hits;
	output wire [31:0] debug_load_use_stalls;
	output wire [31:0] debug_instructions;
	wire [63:0] instruction_port;
	wire [100:0] data_port;
	wire [159:0] performance_counters;
	wire [96:0] id;
	reg [96:0] id_next;
	wire [194:0] id_wires;
	wire [244:0] ex;
	reg [244:0] ex_next;
	wire [127:0] ex_alu_wires;
	wire [31:0] ex_alu_result;
	wire [67:0] ex_control;
	wire [140:0] mem;
	reg [140:0] mem_next;
	wire [140:0] mem_response;
	wire [31:0] mem_wires;
	wire [71:0] wb;
	reg [71:0] wb_next;
	wire [31:0] wb_wires;
	wire [287:0] csr;
	wire [65:0] csr_wires;
	reg [1:0] trap_check;
	wire [63:0] trap_action;
	wire [3:0] forwarding;
	wire [3:0] hazard;
	reg [31:0] if_pc;
	reg [31:0] if_response_pc;
	wire [31:0] if_instruction;
	reg if_response_valid;
	reg discard_in_flight;
	reg [96:0] fetch_buffer;
	reg fetch_buffer_valid;
	wire [31:0] internal_instruction_memory_read_data;
	wire [31:0] internal_datamemory_read_data;
	wire [31:0] reg_rs1_data;
	wire [31:0] reg_rs2_data;
	wire [31:0] trap_vector;
	wire ex_instruction_misaligned;
	wire ex_flush_redirect;
	wire id_illegal;
	wire id_trap_taken;
	wire older_trap_taken;
	wire trap_taken;
	wire load_use_hazard;
	wire [31:0] bp_predictions;
	wire [31:0] bp_mispredicts;
	wire [31:0] bp_hits;
	reg [31:0] load_use_stalls;
	reg [31:0] retired_instructions;
	wire if_predict_taken;
	wire if_btb_hit;
	wire if_is_branch;
	wire if_is_jump;
	wire [31:0] if_predicted_next_pc;
	wire btb_redirect_valid;
	wire redirect_valid;
	wire [31:0] redirect_target;
	assign instruction_port[63-:32] = if_pc;
	assign instruction_port[31-:32] = (INTERNAL_MEMORY ? internal_instruction_memory_read_data : instruction_memory_read_data);
	assign instruction_memory_address = instruction_port[63-:32];
	assign if_instruction = instruction_port[31-:32];
	assign data_port[100-:32] = mem[139-:32];
	assign data_port[68-:32] = mem[107-:32];
	assign data_port[4] = mem[3];
	assign data_port[3] = mem[4];
	assign data_port[2-:2] = mem[2-:2];
	assign data_port[0] = mem[0];
	assign data_port[36-:32] = (INTERNAL_MEMORY ? internal_datamemory_read_data : datamemory_read_data);
	assign data_memory_address = data_port[100-:32];
	assign datamemory_write_data = data_port[68-:32];
	assign data_memory_write_en = data_port[4];
	assign data_memory_read_en = data_port[3];
	assign data_memory_size = data_port[2-:2];
	assign data_memory_load_unsigned = data_port[0];
	assign mem_wires[31-:32] = data_port[36-:32];
	memory #(
		.MEM_SIZE(262144),
		.HEX_FILE(HEX_FILE)
	) memory_inst(
		.clk(clk),
		.instr_addr(instruction_port[63-:32]),
		.instr_data(internal_instruction_memory_read_data),
		.data_addr(data_port[100-:32]),
		.data_write_data(data_port[68-:32]),
		.data_read_data(internal_datamemory_read_data),
		.data_mem_write_en(INTERNAL_MEMORY && data_port[4]),
		.data_mem_read_en(INTERNAL_MEMORY && data_port[3]),
		.data_size(data_port[2-:2]),
		.data_load_unsigned(data_port[0]),
		.data_misaligned()
	);
	always @(*) begin
		if (_sv2v_0)
			;
		id_next = 1'sb0;
		if (fetch_buffer_valid)
			id_next = fetch_buffer;
		else begin
			id_next[95-:32] = if_response_pc;
			id_next[96] = if_response_valid && !discard_in_flight;
			id_next[63-:32] = (discard_in_flight ? 32'h00000013 : if_instruction);
			id_next[31-:32] = if_predicted_next_pc;
		end
	end
	btb btb_inst(
		.clk(clk),
		.rst_n(rst_n),
		.if_pc(if_response_pc),
		.if_instruction(if_instruction),
		.predicted_next_pc(if_predicted_next_pc),
		.predict_taken(if_predict_taken),
		.btb_hit(if_btb_hit),
		.is_branch(if_is_branch),
		.is_jump(if_is_jump),
		.update_pc(ex[243-:32]),
		.update_control_transfer(ex_control[2]),
		.update_target(ex_control[67-:32]),
		.update_mispredict(ex_control[0]),
		.update_jump(ex[30]),
		.update_branch_taken(ex_control[3]),
		.update_enable(!trap_taken),
		.predictions(bp_predictions),
		.mispredicts(bp_mispredicts),
		.hits(bp_hits)
	);
	assign ex_flush_redirect = ex_control[0] || ex[25];
	assign btb_redirect_valid = (((if_response_valid && !discard_in_flight) && !fetch_buffer_valid) && !hazard[3]) && if_predict_taken;
	assign redirect_valid = ex_flush_redirect || btb_redirect_valid;
	assign redirect_target = (ex[25] ? csr[191-:32] : (ex_control[0] ? ex_control[35-:32] : if_predicted_next_pc));
	always @(posedge clk or negedge rst_n)
		if (!rst_n) begin
			if_pc <= 32'h80000000;
			if_response_pc <= 32'b00000000000000000000000000000000;
			if_response_valid <= 1'b0;
			discard_in_flight <= 1'b0;
			fetch_buffer <= 1'sb0;
			fetch_buffer_valid <= 1'b0;
		end
		else begin
			if_response_pc <= if_pc;
			if_response_valid <= 1'b1;
			if (trap_taken) begin
				if_pc <= trap_vector;
				discard_in_flight <= 1'b1;
				fetch_buffer_valid <= 1'b0;
			end
			else if (redirect_valid) begin
				if_pc <= redirect_target;
				discard_in_flight <= 1'b1;
				fetch_buffer_valid <= 1'b0;
			end
			else if (discard_in_flight) begin
				if (!hazard[3]) begin
					discard_in_flight <= 1'b0;
					if_pc <= if_pc + 32'd4;
				end
			end
			else if (!hazard[3]) begin
				if (fetch_buffer_valid) begin
					if_pc <= fetch_buffer[95-:32] + 32'd4;
					if_response_valid <= 1'b0;
					fetch_buffer_valid <= 1'b0;
				end
				else if (!if_response_valid)
					if_pc <= if_pc + 32'd4;
				else
					if_pc <= if_predicted_next_pc + 32'd4;
			end
			else begin
				if (!fetch_buffer_valid && if_response_valid) begin
					fetch_buffer[95-:32] <= if_response_pc;
					fetch_buffer[63-:32] <= if_instruction;
					fetch_buffer[31-:32] <= if_response_pc + 32'd4;
					fetch_buffer[96] <= 1'b1;
					fetch_buffer_valid <= 1'b1;
				end
				if_response_valid <= 1'b0;
			end
		end
	assign debug_pc = if_response_pc;
	assign debug_inst = if_instruction;
	assign debug_alu_result = ex_alu_result;
	assign performance_counters[159-:32] = bp_predictions;
	assign performance_counters[127-:32] = bp_mispredicts;
	assign performance_counters[95-:32] = bp_hits;
	assign performance_counters[63-:32] = load_use_stalls;
	assign performance_counters[31-:32] = retired_instructions;
	assign debug_bp_predictions = performance_counters[159-:32];
	assign debug_bp_mispredicts = performance_counters[127-:32];
	assign debug_bp_hits = performance_counters[95-:32];
	assign debug_load_use_stalls = performance_counters[63-:32];
	assign debug_instructions = performance_counters[31-:32];
	always @(posedge clk or negedge rst_n)
		if (!rst_n)
			load_use_stalls <= 32'b00000000000000000000000000000000;
		else if (load_use_hazard)
			load_use_stalls <= load_use_stalls + 1'b1;
	always @(posedge clk or negedge rst_n)
		if (!rst_n)
			retired_instructions <= 32'b00000000000000000000000000000000;
		else if (wb[71] && !trap_taken)
			retired_instructions <= retired_instructions + 1'b1;
	if_id_register if_id_reg(
		.clk(clk),
		.rst_n(rst_n),
		.flush(hazard[0]),
		.trap_taken(trap_taken),
		.stall(hazard[2]),
		.next_stage(id_next),
		.stage(id)
	);
	regfile regfile_inst(
		.clk(clk),
		.rst_n(rst_n),
		.rd_write_en(wb[1]),
		.rs1_addr(id_wires[47-:5]),
		.rs1_data(reg_rs1_data),
		.rs2_addr(id_wires[42-:5]),
		.rs2_data(reg_rs2_data),
		.rd_addr(wb[6-:5]),
		.rd_data(wb_wires[31-:32])
	);
	decode decode_inst(
		.stage(id),
		.csr(csr),
		.rs1_data(reg_rs1_data),
		.rs2_data(reg_rs2_data),
		.decode(id_wires),
		.illegal(id_illegal)
	);
	wire [1:1] sv2v_tmp_D0EEF;
	assign sv2v_tmp_D0EEF = id_illegal;
	always @(*) trap_check[1] = sv2v_tmp_D0EEF;
	always @(*) begin
		if (_sv2v_0)
			;
		case (mem[2-:2])
			2'b01: trap_check[0] = (mem[4] || mem[3]) && mem[108];
			2'b10: trap_check[0] = (mem[4] || mem[3]) && |mem[109:108];
			default: trap_check[0] = 1'b0;
		endcase
	end
	csr csr_inst(
		.clk(clk),
		.rst_n(rst_n),
		.ex(ex),
		.ex_alu(ex_alu_wires),
		.ex_control(ex_control),
		.mem(mem),
		.id(id),
		.decode(id_wires),
		.trap_check(trap_check),
		.ex_instruction_misaligned(ex_instruction_misaligned),
		.ex_flush_redirect(ex_flush_redirect),
		.csr(csr),
		.csr_wires(csr_wires),
		.trap_action(trap_action)
	);
	assign ex_instruction_misaligned = ex_control[1] && |ex_control[5:4];
	assign id_trap_taken = (trap_check[1] || id_wires[2]) || id_wires[1];
	assign older_trap_taken = trap_check[0] || ex_instruction_misaligned;
	assign trap_taken = older_trap_taken || (!ex_flush_redirect && id_trap_taken);
	assign trap_vector = {trap_action[31:2], 2'b00} + (trap_action[1:0] == 2'b01 ? trap_action[63-:32] << 2 : 32'b00000000000000000000000000000000);
	always @(*) begin
		if (_sv2v_0)
			;
		ex_next = 1'sb0;
		if (id[96]) begin
			ex_next[244] = 1'b1;
			ex_next[36] = id_wires[34];
			ex_next[34] = id_wires[32];
			ex_next[33] = id_wires[31];
			ex_next[32] = id_wires[30];
			ex_next[31] = id_wires[29];
			ex_next[30] = id_wires[28];
			ex_next[29] = id_wires[66-:7] == 7'b1100111;
			ex_next[20-:2] = id_wires[20-:2];
			ex_next[23] = id_wires[23];
			ex_next[6-:3] = id_wires[37-:3];
			ex_next[28] = id_wires[27];
			ex_next[27] = id_wires[26];
			ex_next[26] = id_wires[25];
			ex_next[25] = id_wires[24];
			ex_next[24] = id_wires[37];
			ex_next[22-:2] = id_wires[22-:2];
			ex_next[18-:12] = id_wires[18-:12];
			ex_next[115-:32] = id_wires[98-:32];
			ex_next[83-:32] = id[31-:32];
			ex_next[35] = id_wires[33];
			ex_next[3-:4] = id_wires[6-:4];
			ex_next[243-:32] = id[95-:32];
			ex_next[179-:32] = id_wires[162-:32];
			ex_next[147-:32] = id_wires[130-:32];
			ex_next[211-:32] = id_wires[194-:32];
			ex_next[51-:5] = id_wires[47-:5];
			ex_next[46-:5] = id_wires[42-:5];
			ex_next[41-:5] = id_wires[52-:5];
		end
	end
	id_ex_register id_ex_reg(
		.clk(clk),
		.rst_n(rst_n),
		.flush(hazard[1]),
		.trap_taken(trap_taken),
		.next_stage(ex_next),
		.stage(ex)
	);
	hazard hazard_inst(
		.id_valid(id[96]),
		.decode(id_wires),
		.ex(ex),
		.mem(mem),
		.mem_response(mem_response),
		.wb(wb),
		.ex_flush_redirect(ex_flush_redirect),
		.trap_taken(trap_taken),
		.forwarding(forwarding),
		.hazard(hazard),
		.load_use_hazard(load_use_hazard)
	);
	execute execute_inst(
		.ex(ex),
		.mem(mem),
		.mem_response(mem_response),
		.forwarding(forwarding),
		.wb_rd_data(wb_wires[31-:32]),
		.alu_wires(ex_alu_wires),
		.alu_result(ex_alu_result),
		.control(ex_control)
	);
	always @(*) begin
		if (_sv2v_0)
			;
		mem_next = 1'sb0;
		if (ex[244]) begin
			mem_next[140] = 1'b1;
			mem_next[6] = ex[36];
			mem_next[5] = ex[34];
			mem_next[4] = ex[33];
			mem_next[3] = ex[32];
			mem_next[2-:2] = ex[20-:2];
			mem_next[0] = ex[23];
			mem_next[139-:32] = (ex[26] ? ex[115-:32] : ex_alu_result);
			mem_next[107-:32] = ex_alu_wires[63-:32];
			mem_next[11-:5] = ex[41-:5];
			mem_next[43-:32] = ex[243-:32];
		end
	end
	ex_mem_register ex_mem_reg(
		.clk(clk),
		.rst_n(rst_n),
		.next_stage(mem_next),
		.stage(mem)
	);
	mem_response_register mem_response_reg(
		.clk(clk),
		.rst_n(rst_n),
		.next_stage(mem),
		.stage(mem_response)
	);
	always @(*) begin
		if (_sv2v_0)
			;
		wb_next = 1'sb0;
		if (mem_response[140]) begin
			wb_next[71] = 1'b1;
			wb_next[1] = mem_response[6];
			wb_next[0] = mem_response[5];
			wb_next[70-:32] = mem_response[139-:32];
			wb_next[38-:32] = mem_wires[31-:32];
			wb_next[6-:5] = mem_response[11-:5];
		end
	end
	mem_wb_register mem_wb_reg(
		.clk(clk),
		.rst_n(rst_n),
		.next_stage(wb_next),
		.stage(wb)
	);
	assign wb_wires[31-:32] = (wb[0] ? wb[38-:32] : wb[70-:32]);
	initial _sv2v_0 = 0;
endmodule
module mmio (
	clk,
	rst,
	addr,
	wdata,
	rdata,
	write_en,
	read_en,
	accelerator_start,
	accelerator_done,
	accelerator_busy,
	accelerator_K_dim,
	accelerator_a_addr,
	accelerator_b_addr,
	dma_src_addr,
	dma_dest_addr,
	dma_transfer_size,
	dma_start,
	dma_done
);
	reg _sv2v_0;
	input wire clk;
	input wire rst;
	input wire [5:0] addr;
	input wire [31:0] wdata;
	output reg [31:0] rdata;
	input wire write_en;
	input wire read_en;
	output wire accelerator_start;
	input wire accelerator_done;
	input wire accelerator_busy;
	output wire [15:0] accelerator_K_dim;
	output wire [15:0] accelerator_a_addr;
	output wire [15:0] accelerator_b_addr;
	output reg [31:0] dma_src_addr;
	output reg [31:0] dma_dest_addr;
	output reg [15:0] dma_transfer_size;
	output wire dma_start;
	input wire dma_done;
	reg [31:0] reg_ctrl;
	reg [31:0] reg_k_dim;
	reg [31:0] reg_a_addr;
	reg [31:0] reg_b_addr;
	assign accelerator_start = (write_en && (addr == 6'h00)) && wdata[0];
	assign accelerator_K_dim = reg_k_dim[15:0];
	assign accelerator_a_addr = reg_a_addr[15:0];
	assign accelerator_b_addr = reg_b_addr[15:0];
	always @(posedge clk)
		if (rst) begin
			reg_ctrl <= 32'd0;
			reg_k_dim <= 32'd0;
			reg_a_addr <= 32'd0;
			reg_b_addr <= 32'd0;
			dma_src_addr <= 32'd0;
			dma_dest_addr <= 32'd0;
			dma_transfer_size <= 16'd0;
		end
		else if (write_en)
			case (addr)
				6'h00: reg_ctrl <= wdata;
				6'h04: reg_k_dim <= wdata;
				6'h0c: reg_a_addr <= wdata;
				6'h10: reg_b_addr <= wdata;
				6'h20: dma_src_addr <= wdata;
				6'h24: dma_dest_addr <= wdata;
				6'h28: dma_transfer_size <= wdata[15:0];
				default:
					;
			endcase
	assign dma_start = (write_en && (addr == 6'h2c)) && wdata[0];
	always @(*) begin
		if (_sv2v_0)
			;
		rdata = 32'd0;
		if (read_en)
			case (addr[5:0])
				6'h00: rdata = reg_ctrl;
				6'h04: rdata = reg_k_dim;
				6'h08: rdata = {30'b000000000000000000000000000000, accelerator_done, accelerator_busy};
				6'h0c: rdata = reg_a_addr;
				6'h10: rdata = reg_b_addr;
				6'h20: rdata = dma_src_addr;
				6'h24: rdata = dma_dest_addr;
				6'h28: rdata = {16'b0000000000000000, dma_transfer_size};
				6'h2c: rdata = {31'b0000000000000000000000000000000, dma_done};
				default: rdata = 32'd0;
			endcase
	end
	initial _sv2v_0 = 0;
endmodule
module controller (
	clk,
	rst,
	start,
	K_dim,
	busy,
	done,
	clr_acc,
	valid_in,
	a_addr,
	b_addr
);
	reg _sv2v_0;
	parameter [15:0] ARRAY_ROWS = 16;
	parameter [15:0] ARRAY_COLS = 16;
	input wire clk;
	input wire rst;
	input wire start;
	input wire [15:0] K_dim;
	output wire busy;
	output wire done;
	output wire clr_acc;
	output wire valid_in;
	output wire [15:0] a_addr;
	output wire [15:0] b_addr;
	reg [2:0] state;
	reg [2:0] next_state;
	reg [15:0] k_count;
	reg [15:0] drain_count;
	localparam [15:0] DRAIN_LATENCY = (ARRAY_ROWS + ARRAY_COLS) - 16'd2;
	always @(posedge clk)
		if (rst) begin
			state <= 3'b000;
			k_count <= 16'd0;
			drain_count <= 16'd0;
		end
		else begin
			state <= next_state;
			if (state == 3'b010)
				k_count <= k_count + 16'd1;
			else
				k_count <= 16'd0;
			if (state == 3'b011)
				drain_count <= drain_count + 16'd1;
			else
				drain_count <= 16'd0;
		end
	always @(*) begin
		if (_sv2v_0)
			;
		next_state = state;
		case (state)
			3'b000:
				if (start)
					next_state = 3'b001;
			3'b001: next_state = 3'b010;
			3'b010:
				if ((K_dim == 16'd0) || (k_count == (K_dim - 1)))
					next_state = 3'b011;
			3'b011:
				if (drain_count == DRAIN_LATENCY)
					next_state = 3'b100;
			3'b100: next_state = 3'b000;
			default: next_state = 3'b000;
		endcase
	end
	assign busy = state != 3'b000;
	assign done = state == 3'b100;
	assign clr_acc = state == 3'b001;
	assign valid_in = state == 3'b010;
	assign a_addr = (state == 3'b010 ? k_count : 16'd0);
	assign b_addr = (state == 3'b010 ? k_count : 16'd0);
	initial _sv2v_0 = 0;
endmodule
module pe (
	clk,
	rst,
	valid_in,
	clr_acc,
	a_in,
	b_in,
	a_out,
	b_out,
	valid_out,
	acc_out
);
	parameter signed [31:0] DATA_WIDTH = 8;
	parameter signed [31:0] ACC_WIDTH = 32;
	input wire clk;
	input wire rst;
	input wire valid_in;
	input wire clr_acc;
	input wire signed [DATA_WIDTH - 1:0] a_in;
	input wire signed [DATA_WIDTH - 1:0] b_in;
	output reg signed [DATA_WIDTH - 1:0] a_out;
	output reg signed [DATA_WIDTH - 1:0] b_out;
	output reg valid_out;
	output reg signed [ACC_WIDTH - 1:0] acc_out;
	always @(posedge clk)
		if (rst) begin
			a_out <= 1'sb0;
			b_out <= 1'sb0;
			acc_out <= 1'sb0;
			valid_out <= 1'sb0;
		end
		else begin
			a_out <= a_in;
			b_out <= b_in;
			valid_out <= valid_in;
			if (clr_acc)
				acc_out <= 1'sb0;
			else if (valid_in)
				acc_out <= acc_out + (a_in * b_in);
		end
endmodule
module array (
	clk,
	rst,
	valid_in,
	clr_acc,
	a_in,
	b_in,
	c_out
);
	parameter signed [31:0] DATA_WIDTH = 8;
	parameter signed [31:0] ACC_WIDTH = 32;
	parameter signed [31:0] ARRAY_ROWS = 16;
	parameter signed [31:0] ARRAY_COLS = 16;
	input wire clk;
	input wire rst;
	input wire valid_in;
	input wire clr_acc;
	input wire signed [(ARRAY_ROWS * DATA_WIDTH) - 1:0] a_in;
	input wire signed [(ARRAY_COLS * DATA_WIDTH) - 1:0] b_in;
	output wire signed [((ARRAY_ROWS * ARRAY_COLS) * ACC_WIDTH) - 1:0] c_out;
	wire signed [DATA_WIDTH - 1:0] a_reg [0:ARRAY_ROWS - 1][0:ARRAY_COLS];
	wire signed [DATA_WIDTH - 1:0] b_reg [0:ARRAY_ROWS][0:ARRAY_COLS - 1];
	wire valid_pe [0:ARRAY_ROWS - 1][0:ARRAY_COLS - 1];
	genvar _gv_i_1;
	genvar _gv_j_1;
	generate
		for (_gv_i_1 = 0; _gv_i_1 < ARRAY_ROWS; _gv_i_1 = _gv_i_1 + 1) begin : row_loop
			localparam i = _gv_i_1;
			if (i == 0) begin : gen_direct_a
				assign a_reg[i][0] = a_in[((ARRAY_ROWS - 1) - i) * DATA_WIDTH+:DATA_WIDTH];
			end
			else begin : gen_delay_a
				reg signed [DATA_WIDTH - 1:0] delay_pipe [0:i - 1];
				always @(posedge clk)
					if (rst) begin : sv2v_autoblock_1
						reg signed [31:0] k;
						for (k = 0; k < i; k = k + 1)
							delay_pipe[k] <= 1'sb0;
					end
					else begin
						delay_pipe[0] <= a_in[((ARRAY_ROWS - 1) - i) * DATA_WIDTH+:DATA_WIDTH];
						begin : sv2v_autoblock_2
							reg signed [31:0] k;
							for (k = 1; k < i; k = k + 1)
								delay_pipe[k] <= delay_pipe[k - 1];
						end
					end
				assign a_reg[i][0] = delay_pipe[i - 1];
			end
		end
		for (_gv_j_1 = 0; _gv_j_1 < ARRAY_COLS; _gv_j_1 = _gv_j_1 + 1) begin : col_loop
			localparam j = _gv_j_1;
			if (j == 0) begin : gen_direct_b
				assign b_reg[0][j] = b_in[((ARRAY_COLS - 1) - j) * DATA_WIDTH+:DATA_WIDTH];
			end
			else begin : gen_delay_b
				reg signed [DATA_WIDTH - 1:0] delay_pipe [0:j - 1];
				always @(posedge clk)
					if (rst) begin : sv2v_autoblock_3
						reg signed [31:0] k;
						for (k = 0; k < j; k = k + 1)
							delay_pipe[k] <= 1'sb0;
					end
					else begin
						delay_pipe[0] <= b_in[((ARRAY_COLS - 1) - j) * DATA_WIDTH+:DATA_WIDTH];
						begin : sv2v_autoblock_4
							reg signed [31:0] k;
							for (k = 1; k < j; k = k + 1)
								delay_pipe[k] <= delay_pipe[k - 1];
						end
					end
				assign b_reg[0][j] = delay_pipe[j - 1];
			end
		end
		for (_gv_i_1 = 0; _gv_i_1 < ARRAY_ROWS; _gv_i_1 = _gv_i_1 + 1) begin : pe_row_loop
			localparam i = _gv_i_1;
			for (_gv_j_1 = 0; _gv_j_1 < ARRAY_COLS; _gv_j_1 = _gv_j_1 + 1) begin : pe_col_loop
				localparam j = _gv_j_1;
				localparam signed [31:0] VALID_DELAY = i + j;
				if (VALID_DELAY == 0) begin : gen_valid_direct
					assign valid_pe[i][j] = valid_in;
				end
				else begin : gen_valid_delay
					reg valid_pipe [0:VALID_DELAY - 1];
					always @(posedge clk)
						if (rst) begin : sv2v_autoblock_5
							reg signed [31:0] k;
							for (k = 0; k < VALID_DELAY; k = k + 1)
								valid_pipe[k] <= 1'b0;
						end
						else begin
							valid_pipe[0] <= valid_in;
							begin : sv2v_autoblock_6
								reg signed [31:0] k;
								for (k = 1; k < VALID_DELAY; k = k + 1)
									valid_pipe[k] <= valid_pipe[k - 1];
							end
						end
					assign valid_pe[i][j] = valid_pipe[VALID_DELAY - 1];
				end
				pe #(
					.DATA_WIDTH(DATA_WIDTH),
					.ACC_WIDTH(ACC_WIDTH)
				) pe_inst(
					.clk(clk),
					.rst(rst),
					.valid_in(valid_pe[i][j]),
					.clr_acc(clr_acc),
					.a_in(a_reg[i][j]),
					.b_in(b_reg[i][j]),
					.a_out(a_reg[i][j + 1]),
					.b_out(b_reg[i + 1][j]),
					.valid_out(),
					.acc_out(c_out[((((ARRAY_ROWS - 1) - i) * ARRAY_COLS) + ((ARRAY_COLS - 1) - j)) * ACC_WIDTH+:ACC_WIDTH])
				);
			end
		end
	endgenerate
endmodule
module accelerator (
	clk,
	rst,
	start,
	K_dim,
	busy,
	done,
	a_addr,
	b_addr,
	a_in,
	b_in,
	c_out
);
	parameter signed [31:0] DATA_WIDTH = 8;
	parameter signed [31:0] ACC_WIDTH = 32;
	parameter signed [31:0] ARRAY_ROWS = 16;
	parameter signed [31:0] ARRAY_COLS = 16;
	input wire clk;
	input wire rst;
	input wire start;
	input wire [15:0] K_dim;
	output wire busy;
	output wire done;
	output wire [15:0] a_addr;
	output wire [15:0] b_addr;
	input wire signed [(ARRAY_ROWS * DATA_WIDTH) - 1:0] a_in;
	input wire signed [(ARRAY_COLS * DATA_WIDTH) - 1:0] b_in;
	output wire signed [((ARRAY_ROWS * ARRAY_COLS) * ACC_WIDTH) - 1:0] c_out;
	wire clr_acc;
	wire valid_in;
	controller #(
		.ARRAY_ROWS(ARRAY_ROWS),
		.ARRAY_COLS(ARRAY_COLS)
	) ctrl(
		.clk(clk),
		.rst(rst),
		.start(start),
		.K_dim(K_dim),
		.busy(busy),
		.done(done),
		.clr_acc(clr_acc),
		.valid_in(valid_in),
		.a_addr(a_addr),
		.b_addr(b_addr)
	);
	array #(
		.DATA_WIDTH(DATA_WIDTH),
		.ACC_WIDTH(ACC_WIDTH),
		.ARRAY_ROWS(ARRAY_ROWS),
		.ARRAY_COLS(ARRAY_COLS)
	) arr(
		.clk(clk),
		.rst(rst),
		.valid_in(valid_in),
		.clr_acc(clr_acc),
		.a_in(a_in),
		.b_in(b_in),
		.c_out(c_out)
	);
endmodule
module soc (
	clk,
	rst,
	synth_observe
);
	reg _sv2v_0;
	parameter HEX_FILE = "program.hex";
	input wire clk;
	input wire rst;
	output wire [31:0] synth_observe;
	wire [31:0] cpu_imem_addr;
	wire [31:0] cpu_imem_rdata;
	wire [31:0] cpu_dmem_addr;
	wire [31:0] cpu_dmem_wdata;
	wire [31:0] cpu_dmem_rdata;
	wire cpu_dmem_write_en;
	wire cpu_dmem_read_en;
	wire [1:0] cpu_dmem_size;
	wire cpu_dmem_load_unsigned;
	wire [31:0] cpu_debug_pc;
	wire [31:0] cpu_debug_inst;
	wire [31:0] cpu_debug_alu_result;
	wire [31:0] cpu_debug_bp_predictions;
	wire [31:0] cpu_debug_bp_mispredicts;
	wire [31:0] cpu_debug_bp_hits;
	wire [31:0] cpu_debug_load_use_stalls;
	wire [31:0] cpu_debug_instructions;
	wire [31:0] ram_rdata;
	wire [31:0] mmio_rdata;
	reg [31:0] accelerator_c_rdata;
	reg [31:0] cpu_mmio_rdata;
	reg [31:0] cpu_accelerator_c_rdata;
	reg cpu_read_mmio;
	reg cpu_read_accelerator_c;
	reg signed [7:0] accelerator_a_mem [0:65535];
	reg signed [7:0] accelerator_b_mem [0:65535];
	reg signed [31:0] accelerator_c_mem [0:255];
	reg signed [127:0] accelerator_a_in;
	reg signed [127:0] accelerator_b_in;
	wire signed [8191:0] accelerator_c_out;
	wire [31:0] dma_src_addr;
	wire [31:0] dma_read_addr;
	wire [31:0] dma_write_data;
	reg [31:0] dma_read_data;
	wire [31:0] dma_dest_addr;
	wire [31:0] dma_write_addr;
	wire [15:0] dma_transfer_size;
	wire dma_start;
	wire dma_read_en;
	wire dma_write_en;
	wire dma_done;
	reg dma_busy;
	wire accelerator_start;
	wire [15:0] accelerator_k_dim;
	wire [15:0] accelerator_a_base;
	wire [15:0] accelerator_b_base;
	wire [15:0] accelerator_a_offset;
	wire [15:0] accelerator_b_offset;
	wire accelerator_busy;
	wire accelerator_done;
	wire sel_mmio;
	wire sel_accelerator_c;
	assign sel_mmio = cpu_dmem_addr[31:16] == 16'h9000;
	assign sel_accelerator_c = cpu_dmem_addr[31:24] == 8'h93;
	assign cpu_dmem_rdata = (cpu_read_mmio ? cpu_mmio_rdata : (cpu_read_accelerator_c ? cpu_accelerator_c_rdata : ram_rdata));
	always @(posedge clk)
		if (rst) begin
			cpu_mmio_rdata <= 32'b00000000000000000000000000000000;
			cpu_accelerator_c_rdata <= 32'b00000000000000000000000000000000;
			cpu_read_mmio <= 1'b0;
			cpu_read_accelerator_c <= 1'b0;
		end
		else begin
			cpu_read_mmio <= cpu_dmem_read_en && sel_mmio;
			cpu_read_accelerator_c <= cpu_dmem_read_en && sel_accelerator_c;
			if (cpu_dmem_read_en && sel_mmio)
				cpu_mmio_rdata <= mmio_rdata;
			if (cpu_dmem_read_en && sel_accelerator_c)
				cpu_accelerator_c_rdata <= accelerator_c_rdata;
		end
	cpu #(
		.HEX_FILE(HEX_FILE),
		.INTERNAL_MEMORY(1'b0)
	) cpu_inst(
		.clk(clk),
		.rst_n(!rst),
		.instruction_memory_address(cpu_imem_addr),
		.instruction_memory_read_data(cpu_imem_rdata),
		.data_memory_address(cpu_dmem_addr),
		.datamemory_write_data(cpu_dmem_wdata),
		.datamemory_read_data(cpu_dmem_rdata),
		.data_memory_write_en(cpu_dmem_write_en),
		.data_memory_read_en(cpu_dmem_read_en),
		.data_memory_size(cpu_dmem_size),
		.data_memory_load_unsigned(cpu_dmem_load_unsigned),
		.debug_pc(cpu_debug_pc),
		.debug_inst(cpu_debug_inst),
		.debug_alu_result(cpu_debug_alu_result),
		.debug_bp_predictions(cpu_debug_bp_predictions),
		.debug_bp_mispredicts(cpu_debug_bp_mispredicts),
		.debug_bp_hits(cpu_debug_bp_hits),
		.debug_load_use_stalls(cpu_debug_load_use_stalls),
		.debug_instructions(cpu_debug_instructions)
	);
	always @(posedge clk)
		if (rst)
			dma_busy <= 1'b0;
		else if (dma_start)
			dma_busy <= 1'b1;
		else if (dma_done)
			dma_busy <= 1'b0;
	wire [31:0] final_ram_addr;
	wire final_ram_read_en;
	wire dma_source_cpu;
	wire dma_dest_cpu;
	assign dma_source_cpu = dma_read_addr[31:24] == 8'h80;
	assign dma_dest_cpu = dma_write_addr[31:24] == 8'h80;
	assign final_ram_addr = (dma_busy ? (dma_source_cpu ? dma_read_addr : dma_write_addr) : cpu_dmem_addr);
	assign final_ram_read_en = (dma_busy ? dma_source_cpu && dma_read_en : (cpu_dmem_read_en && !sel_mmio) && !sel_accelerator_c);
	memory #(
		.MEM_SIZE(262144),
		.HEX_FILE(HEX_FILE)
	) ram_inst(
		.clk(clk),
		.instr_addr(cpu_imem_addr),
		.instr_data(cpu_imem_rdata),
		.data_addr(final_ram_addr),
		.data_read_data(ram_rdata),
		.data_mem_write_en((dma_busy ? dma_dest_cpu && dma_write_en : (cpu_dmem_write_en && !sel_mmio) && !sel_accelerator_c)),
		.data_mem_read_en(final_ram_read_en),
		.data_write_data((dma_busy ? dma_write_data : cpu_dmem_wdata)),
		.data_size((dma_busy ? 2'd2 : cpu_dmem_size)),
		.data_load_unsigned((dma_busy ? 1'b1 : cpu_dmem_load_unsigned)),
		.data_misaligned()
	);
	accelerator accelerator_inst(
		.clk(clk),
		.rst(rst),
		.start(accelerator_start),
		.K_dim(accelerator_k_dim),
		.a_addr(accelerator_a_offset),
		.b_addr(accelerator_b_offset),
		.a_in(accelerator_a_in),
		.b_in(accelerator_b_in),
		.c_out(accelerator_c_out),
		.busy(accelerator_busy),
		.done(accelerator_done)
	);
	always @(*) begin
		if (_sv2v_0)
			;
		begin : sv2v_autoblock_1
			reg signed [31:0] i;
			for (i = 0; i < 16; i = i + 1)
				begin
					accelerator_a_in[(15 - i) * 8+:8] = accelerator_a_mem[({16'b0000000000000000, accelerator_a_base} + {16'b0000000000000000, accelerator_a_offset}) + (i * accelerator_k_dim)];
					accelerator_b_in[(15 - i) * 8+:8] = accelerator_b_mem[({16'b0000000000000000, accelerator_b_base} + ({16'b0000000000000000, accelerator_b_offset} * 16)) + i];
				end
		end
		begin : sv2v_autoblock_2
			reg signed [31:0] i;
			for (i = 0; i < 16; i = i + 1)
				begin : sv2v_autoblock_3
					reg signed [31:0] j;
					for (j = 0; j < 16; j = j + 1)
						accelerator_c_mem[(i * 16) + j] = accelerator_c_out[(((15 - i) * 16) + (15 - j)) * 32+:32];
				end
		end
		accelerator_c_rdata = accelerator_c_mem[cpu_dmem_addr[9:2]];
		dma_read_data = ram_rdata;
		if (dma_read_addr[31:24] == 8'h91)
			dma_read_data = {accelerator_a_mem[dma_read_addr[15:0] + 16'd3], accelerator_a_mem[dma_read_addr[15:0] + 16'd2], accelerator_a_mem[dma_read_addr[15:0] + 16'd1], accelerator_a_mem[dma_read_addr[15:0] + 16'd0]};
		else if (dma_read_addr[31:24] == 8'h92)
			dma_read_data = {accelerator_b_mem[dma_read_addr[15:0] + 16'd3], accelerator_b_mem[dma_read_addr[15:0] + 16'd2], accelerator_b_mem[dma_read_addr[15:0] + 16'd1], accelerator_b_mem[dma_read_addr[15:0] + 16'd0]};
		else if (dma_read_addr[31:24] == 8'h93)
			dma_read_data = accelerator_c_mem[dma_read_addr[9:2]];
	end
	always @(posedge clk)
		if (dma_write_en && (dma_write_addr[31:24] == 8'h91)) begin
			accelerator_a_mem[dma_write_addr[15:0] + 16'd0] <= dma_write_data[7:0];
			accelerator_a_mem[dma_write_addr[15:0] + 16'd1] <= dma_write_data[15:8];
			accelerator_a_mem[dma_write_addr[15:0] + 16'd2] <= dma_write_data[23:16];
			accelerator_a_mem[dma_write_addr[15:0] + 16'd3] <= dma_write_data[31:24];
		end
	always @(posedge clk)
		if (dma_write_en && (dma_write_addr[31:24] == 8'h92)) begin
			accelerator_b_mem[dma_write_addr[15:0] + 16'd0] <= dma_write_data[7:0];
			accelerator_b_mem[dma_write_addr[15:0] + 16'd1] <= dma_write_data[15:8];
			accelerator_b_mem[dma_write_addr[15:0] + 16'd2] <= dma_write_data[23:16];
			accelerator_b_mem[dma_write_addr[15:0] + 16'd3] <= dma_write_data[31:24];
		end
	dma dma_inst(
		.clk(clk),
		.rst(rst),
		.src_addr(dma_src_addr),
		.dest_addr(dma_dest_addr),
		.transfer_size(dma_transfer_size),
		.start_transfer(dma_start),
		.read_addr(dma_read_addr),
		.write_addr(dma_write_addr),
		.read_data(dma_read_data),
		.write_data(dma_write_data),
		.read_en(dma_read_en),
		.write_en(dma_write_en),
		.transfer_done(dma_done)
	);
	mmio mmio_inst(
		.clk(clk),
		.rst(rst),
		.addr(cpu_dmem_addr[5:0]),
		.wdata(cpu_dmem_wdata),
		.rdata(mmio_rdata),
		.write_en(cpu_dmem_write_en && sel_mmio),
		.read_en(cpu_dmem_read_en && sel_mmio),
		.accelerator_start(accelerator_start),
		.accelerator_done(accelerator_done),
		.accelerator_busy(accelerator_busy),
		.accelerator_K_dim(accelerator_k_dim),
		.accelerator_a_addr(accelerator_a_base),
		.accelerator_b_addr(accelerator_b_base),
		.dma_src_addr(dma_src_addr),
		.dma_dest_addr(dma_dest_addr),
		.dma_transfer_size(dma_transfer_size),
		.dma_start(dma_start),
		.dma_done(dma_done)
	);
	assign synth_observe = ((((((((((cpu_debug_pc ^ cpu_debug_inst) ^ cpu_debug_alu_result) ^ cpu_debug_bp_predictions) ^ cpu_debug_bp_mispredicts) ^ cpu_debug_bp_hits) ^ cpu_debug_load_use_stalls) ^ cpu_debug_instructions) ^ ram_rdata) ^ mmio_rdata) ^ accelerator_c_rdata) ^ {30'b000000000000000000000000000000, dma_busy, accelerator_busy};
	initial _sv2v_0 = 0;
endmodule
module soc_synth_top (
	clk,
	rst,
	observe
);
	input wire clk;
	input wire rst;
	output wire [31:0] observe;
	soc soc_inst(
		.clk(clk),
		.rst(rst),
		.synth_observe(observe)
	);
endmodule

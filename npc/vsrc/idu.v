module IDU (
  input  [31:0] instruction,
  output  [3:0] rs1_addr,
  output  [3:0] rs2_addr,
  input  [31:0] rs1_data,
  input  [31:0] rs2_data,
  output [31:0] rs1_val,
  output [31:0] rs2_val,
  output [31:0] imm,
  output  [3:0] rd_addr,
  output        reg_write,
  output        alu_op,
  output        alu_src_b,
  output        mem_read,
  output        mem_write,
  output        mem_byte,
  output        mem_unsigned,
  output        wb_sel,
  output        jump,
  output        ebreak
);
  wire [6:0] opcode = instruction[6:0];
  wire [2:0] funct3 = instruction[14:12];
  wire [6:0] funct7 = instruction[31:25];
  wire [4:0] rd     = instruction[11:7];
  wire [4:0] rs1    = instruction[19:15];
  wire [4:0] rs2    = instruction[24:20];

  assign rs1_addr = rs1[3:0];
  assign rs2_addr = rs2[3:0];
  assign rd_addr  = rd[3:0];

  assign rs1_val = rs1_data;
  assign rs2_val = rs2_data;

  wire [31:0] i_imm = {{20{instruction[31]}}, instruction[31:20]};
  wire [31:0] s_imm = {{20{instruction[31]}}, instruction[31:25], instruction[11:7]};
  wire [31:0] u_imm = {instruction[31:12], 12'b0};

  wire is_i_type = (opcode == 7'b0010011) || (opcode == 7'b0000011) || (opcode == 7'b1100111);
  wire is_s_type = (opcode == 7'b0100011);
  wire is_u_type = (opcode == 7'b0110111);

  assign imm = is_u_type ? u_imm : (is_s_type ? s_imm : i_imm);

  wire is_add  = (opcode == 7'b0110011) && (funct3 == 3'b000) && (funct7 == 7'b0000000);
  wire is_addi = (opcode == 7'b0010011) && (funct3 == 3'b000);
  wire is_lui  = (opcode == 7'b0110111);
  wire is_lw   = (opcode == 7'b0000011) && (funct3 == 3'b010);
  wire is_lbu  = (opcode == 7'b0000011) && (funct3 == 3'b100);
  wire is_sw   = (opcode == 7'b0100011) && (funct3 == 3'b010);
  wire is_sb   = (opcode == 7'b0100011) && (funct3 == 3'b000);
  wire is_jalr  = (opcode == 7'b1100111) && (funct3 == 3'b000);
  wire is_ebreak = (opcode == 7'b1110011) && (funct3 == 3'b000) && (instruction[31:20] == 12'h001);

  assign reg_write   = is_add || is_addi || is_lui || is_lw || is_lbu || is_jalr;
  assign alu_op      = is_lui;
  assign alu_src_b   = is_addi || is_lui || is_lw || is_lbu || is_sw || is_sb || is_jalr;
  assign mem_read    = is_lw || is_lbu;
  assign mem_write   = is_sw || is_sb;
  assign mem_byte    = is_lbu || is_sb;
  assign mem_unsigned = is_lbu;
  assign wb_sel      = is_lw || is_lbu;
  assign jump        = is_jalr;
  assign ebreak      = is_ebreak;
endmodule

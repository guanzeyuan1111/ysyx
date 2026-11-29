module ysyx_23112027_idu (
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
  output  [3:0] alu_op,
  output        alu_src_imm,
  output        alu_src_pc,
  output        mem_read,
  output        mem_write,
  output  [1:0] mem_width,
  output        mem_signed,
  output  [1:0] wb_sel,
  output  [2:0] br_type,
  output        branch,
  output        jump,
  output        jal,
  output        ebreak,
  output        ecall,
  output        mret,
  output        fence_i,
  output [11:0] csr_addr,
  output        csr_we,
  output        csr_rs
`ifdef VERILATOR
  , output [2:0] perf_decode_class
`endif
);
  localparam ALU_ADD  = 4'b0000;
  localparam ALU_SUB  = 4'b0001;
  localparam ALU_SLL  = 4'b0010;
  localparam ALU_SLT  = 4'b0011;
  localparam ALU_SLTU = 4'b0100;
  localparam ALU_XOR  = 4'b0101;
  localparam ALU_SRL  = 4'b0110;
  localparam ALU_SRA  = 4'b0111;
  localparam ALU_OR   = 4'b1000;
  localparam ALU_AND  = 4'b1001;
  localparam ALU_MOV  = 4'b1010;

  localparam WB_ALU = 2'b00;
  localparam WB_MEM = 2'b01;
  localparam WB_PC4 = 2'b10;
  localparam WB_CSR = 2'b11;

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
  wire [31:0] b_imm = {{19{instruction[31]}}, instruction[31], instruction[7],
                       instruction[30:25], instruction[11:8], 1'b0};
  wire [31:0] u_imm = {instruction[31:12], 12'b0};
  wire [31:0] j_imm = {{11{instruction[31]}}, instruction[31], instruction[19:12],
                       instruction[20], instruction[30:21], 1'b0};

  wire is_r_type = (opcode == 7'b0110011);
  wire is_alu_imm = (opcode == 7'b0010011);
  wire is_load    = (opcode == 7'b0000011);
  wire is_store   = (opcode == 7'b0100011);
  wire is_branch  = (opcode == 7'b1100011);
  wire is_jal     = (opcode == 7'b1101111);
  wire is_jalr    = (opcode == 7'b1100111);
  wire is_lui     = (opcode == 7'b0110111);
  wire is_auipc   = (opcode == 7'b0010111);
  wire is_system  = (opcode == 7'b1110011);

  wire is_u_type = is_lui || is_auipc;

  assign imm = is_u_type ? u_imm :
               is_store  ? s_imm :
               is_branch ? b_imm :
               is_jal    ? j_imm :
                           i_imm;

  wire is_add  = is_r_type && (funct3 == 3'b000) && (funct7 == 7'b0000000);
  wire is_sub  = is_r_type && (funct3 == 3'b000) && (funct7 == 7'b0100000);
  wire is_sll  = is_r_type && (funct3 == 3'b001);
  wire is_slt  = is_r_type && (funct3 == 3'b010);
  wire is_sltu = is_r_type && (funct3 == 3'b011);
  wire is_xor  = is_r_type && (funct3 == 3'b100);
  wire is_srl  = is_r_type && (funct3 == 3'b101) && (funct7 == 7'b0000000);
  wire is_sra  = is_r_type && (funct3 == 3'b101) && (funct7 == 7'b0100000);
  wire is_or   = is_r_type && (funct3 == 3'b110);
  wire is_and  = is_r_type && (funct3 == 3'b111);

  wire is_addi  = is_alu_imm && (funct3 == 3'b000);
  wire is_slti  = is_alu_imm && (funct3 == 3'b010);
  wire is_sltiu = is_alu_imm && (funct3 == 3'b011);
  wire is_xori  = is_alu_imm && (funct3 == 3'b100);
  wire is_ori   = is_alu_imm && (funct3 == 3'b110);
  wire is_andi  = is_alu_imm && (funct3 == 3'b111);
  wire is_slli  = is_alu_imm && (funct3 == 3'b001) && (funct7 == 7'b0000000);
  wire is_srli  = is_alu_imm && (funct3 == 3'b101) && (funct7 == 7'b0000000);
  wire is_srai  = is_alu_imm && (funct3 == 3'b101) && (funct7 == 7'b0100000);

  wire is_lb  = is_load && (funct3 == 3'b000);
  wire is_lh  = is_load && (funct3 == 3'b001);
  wire is_lw  = is_load && (funct3 == 3'b010);
  wire is_lbu = is_load && (funct3 == 3'b100);
  wire is_lhu = is_load && (funct3 == 3'b101);

  wire is_sb  = is_store && (funct3 == 3'b000);
  wire is_sh  = is_store && (funct3 == 3'b001);
  wire is_sw  = is_store && (funct3 == 3'b010);

  wire is_beq  = is_branch && (funct3 == 3'b000);
  wire is_bne  = is_branch && (funct3 == 3'b001);
  wire is_blt  = is_branch && (funct3 == 3'b100);
  wire is_bge  = is_branch && (funct3 == 3'b101);
  wire is_bltu = is_branch && (funct3 == 3'b110);
  wire is_bgeu = is_branch && (funct3 == 3'b111);

  wire is_ecall  = is_system && (instruction[31:20] == 12'h000);
  wire is_ebreak = is_system && (instruction[31:20] == 12'h001);
  wire is_mret   = is_system && (instruction[31:20] == 12'h302);

  wire is_csrrw = is_system && (funct3 == 3'b001);
  wire is_csrrs = is_system && (funct3 == 3'b010);
  wire is_csr_any = is_csrrw || is_csrrs;

  wire is_alu_r       = is_add || is_sub || is_sll || is_slt || is_sltu ||
                        is_xor || is_srl || is_sra || is_or || is_and;
  wire is_alu_imm_any = is_addi || is_slti || is_sltiu || is_xori || is_ori ||
                        is_andi || is_slli || is_srli || is_srai;
  wire is_branch_any  = is_beq || is_bne || is_blt || is_bge || is_bltu || is_bgeu;
  wire is_load_any    = is_lb || is_lh || is_lw || is_lbu || is_lhu;
  wire is_store_any   = is_sb || is_sh || is_sw;

  assign reg_write = is_alu_r || is_alu_imm_any || is_lui || is_auipc ||
                     is_load_any || is_jal || is_jalr || is_csr_any;

  assign alu_op = is_add   ? ALU_ADD  :
                  is_sub   ? ALU_SUB  :
                  is_sll   ? ALU_SLL  :
                  is_slt   ? ALU_SLT  :
                  is_sltu  ? ALU_SLTU :
                  is_xor   ? ALU_XOR  :
                  is_srl   ? ALU_SRL  :
                  is_sra   ? ALU_SRA  :
                  is_or    ? ALU_OR   :
                  is_and   ? ALU_AND  :
                  is_addi  ? ALU_ADD  :
                  is_slti  ? ALU_SLT  :
                  is_sltiu ? ALU_SLTU :
                  is_xori  ? ALU_XOR  :
                  is_ori   ? ALU_OR   :
                  is_andi  ? ALU_AND  :
                  is_slli  ? ALU_SLL  :
                  is_srli  ? ALU_SRL  :
                  is_srai  ? ALU_SRA  :
                  is_lui   ? ALU_MOV  :
                             ALU_ADD;

  assign alu_src_imm = is_alu_imm_any || is_lui || is_auipc || is_load_any ||
                       is_store_any || is_jal || is_jalr || is_branch_any;

  assign alu_src_pc = is_auipc || is_branch_any || is_jal;

  assign mem_read  = is_load_any;
  assign mem_write = is_store_any;

  assign mem_width  = (is_lb || is_lbu || is_sb) ? 2'b00 :
                      (is_lh || is_lhu || is_sh) ? 2'b01 :
                                                   2'b10;

  assign mem_signed = is_lb || is_lh;

  assign wb_sel = is_load_any           ? WB_MEM :
                  (is_jal || is_jalr)   ? WB_PC4 :
                  is_csr_any            ? WB_CSR :
                                          WB_ALU;

  assign br_type = funct3;
  assign branch  = is_branch_any;
  assign jump    = is_jalr;
  assign jal     = is_jal;

  assign ebreak   = is_ebreak;
  assign ecall    = is_ecall;
  assign mret     = is_mret;
  assign fence_i  = (opcode == 7'b0001111) && (funct3 == 3'b001);
  assign csr_addr = instruction[31:20];
  assign csr_we   = is_csr_any;
  assign csr_rs   = is_csrrs;

`ifdef VERILATOR
  // Class IDs match DecodeClass in csrc/perf.cpp.
  assign perf_decode_class = (is_alu_r || is_alu_imm_any || is_u_type) ? 3'd0 :
                             is_load_any ? 3'd1 :
                             is_store_any ? 3'd2 :
                             (is_branch_any || is_jal || is_jalr) ? 3'd3 :
                             is_csr_any ? 3'd4 :
                             (is_ecall || is_ebreak || is_mret || fence_i) ? 3'd5 :
                             3'd6;
`endif
endmodule

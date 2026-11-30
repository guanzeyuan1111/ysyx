// Integer decode and branch comparison adapted from jyd ID_stage.v (0f3ba32).
module ysyx_23112027_decode (
  input  [31:0] inst, pc, rs1_data, rs2_data,
  output [10:0] alu_op,
  output [31:0] alu_a, alu_b, next_pc, csr_operand,
  output        use_rs1, use_rs2, writes_rd, taken, illegal,
  output        load, store, mem_signed,
  output [1:0]  mem_width,
  output        csr, csr_write, ecall, mret, ebreak, fence_i,
  output [2:0]  instr_class
);
  wire [6 : 0] opcode = inst[6 : 0];
  wire [4 : 0] rd = inst[11 : 7];
  wire [2 : 0] funct3 = inst[14 : 12];
  wire [4 : 0] rs1 = inst[19 : 15];
  wire [4 : 0] rs2 = inst[24 : 20];
  wire [6 : 0] funct7 = inst[31 : 25];

  wire [31 : 0] imm_i = {{20{inst[31]}}, inst[31 : 20]};
  wire [31 : 0] imm_s = {{20{inst[31]}}, inst[31 : 25], inst[11 : 7]};
  wire [31 : 0] imm_b = {{19{inst[31]}}, inst[31], inst[7],
                       inst[30 : 25], inst[11 : 8], 1'b0};
  wire [31 : 0] imm_u = {inst[31 : 12], 12'b0};
  wire [31 : 0] imm_j = {{11{inst[31]}}, inst[31], inst[19 : 12],
                       inst[20], inst[30 : 21], 1'b0};

  wire inst_add = (opcode == 7'h33) & (funct3 == 3'h0) & (funct7 == 7'h00);
  wire inst_sub = (opcode == 7'h33) & (funct3 == 3'h0) & (funct7 == 7'h20);
  wire inst_sll = (opcode == 7'h33) & (funct3 == 3'h1) & (funct7 == 7'h00);
  wire inst_srl = (opcode == 7'h33) & (funct3 == 3'h5) & (funct7 == 7'h00);
  wire inst_sra = (opcode == 7'h33) & (funct3 == 3'h5) & (funct7 == 7'h20);
  wire inst_slt = (opcode == 7'h33) & (funct3 == 3'h2) & (funct7 == 7'h00);
  wire inst_sltu = (opcode == 7'h33) & (funct3 == 3'h3) & (funct7 == 7'h00);
  wire inst_xor = (opcode == 7'h33) & (funct3 == 3'h4) & (funct7 == 7'h00);
  wire inst_or = (opcode == 7'h33) & (funct3 == 3'h6) & (funct7 == 7'h00);
  wire inst_and = (opcode == 7'h33) & (funct3 == 3'h7) & (funct7 == 7'h00);
  wire inst_addi = (opcode == 7'h13) & (funct3 == 3'h0);
  wire inst_slti = (opcode == 7'h13) & (funct3 == 3'h2);
  wire inst_sltiu = (opcode == 7'h13) & (funct3 == 3'h3);
  wire inst_xori = (opcode == 7'h13) & (funct3 == 3'h4);
  wire inst_ori = (opcode == 7'h13) & (funct3 == 3'h6);
  wire inst_andi = (opcode == 7'h13) & (funct3 == 3'h7);
  wire inst_slli = (opcode == 7'h13) & (funct3 == 3'h1) & (funct7 == 7'h00);
  wire inst_srli = (opcode == 7'h13) & (funct3 == 3'h5) & (funct7 == 7'h00);
  wire inst_srai = (opcode == 7'h13) & (funct3 == 3'h5) & (funct7 == 7'h20);
  wire inst_lw = (opcode == 7'h03) & (funct3 == 3'h2);
  wire inst_lh = (opcode == 7'h03) & (funct3 == 3'h1);
  wire inst_lb = (opcode == 7'h03) & (funct3 == 3'h0);
  wire inst_lbu = (opcode == 7'h03) & (funct3 == 3'h4);
  wire inst_lhu = (opcode == 7'h03) & (funct3 == 3'h5);
  wire inst_sw = (opcode == 7'h23) & (funct3 == 3'h2);
  wire inst_sh = (opcode == 7'h23) & (funct3 == 3'h1);
  wire inst_sb = (opcode == 7'h23) & (funct3 == 3'h0);
  wire inst_beq = (opcode == 7'h63) & (funct3 == 3'h0);
  wire inst_bne = (opcode == 7'h63) & (funct3 == 3'h1);
  wire inst_blt = (opcode == 7'h63) & (funct3 == 3'h4);
  wire inst_bge = (opcode == 7'h63) & (funct3 == 3'h5);
  wire inst_bltu = (opcode == 7'h63) & (funct3 == 3'h6);
  wire inst_bgeu = (opcode == 7'h63) & (funct3 == 3'h7);
  wire inst_jal = (opcode == 7'h6f);
  wire inst_jalr = (opcode == 7'h67) & (funct3 == 3'h0);
  wire inst_lui = (opcode == 7'h37);
  wire inst_auipc = (opcode == 7'h17);

  assign alu_op[0] = inst_add | inst_addi | inst_lw | inst_lh | inst_lb | inst_lbu | inst_lhu | inst_sw | inst_sh | inst_sb | inst_jal | inst_jalr | inst_auipc;
  assign alu_op[1] = inst_sub;
  assign alu_op[2] = inst_slt | inst_slti;
  assign alu_op[3] = inst_sltu | inst_sltiu;
  assign alu_op[4] = inst_and | inst_andi;
  assign alu_op[5] = inst_or | inst_ori;
  assign alu_op[6] = inst_xor | inst_xori;
  assign alu_op[7] = inst_sll | inst_slli;
  assign alu_op[8] = inst_srl | inst_srli;
  assign alu_op[9] = inst_sra | inst_srai;
  assign alu_op[10] = inst_lui;

  wire op_r = inst_add | inst_sub | inst_sll | inst_srl | inst_sra |
              inst_slt | inst_sltu | inst_xor | inst_or | inst_and;
  wire op_i = inst_addi | inst_slti | inst_sltiu | inst_xori | inst_ori |
              inst_andi | inst_slli | inst_srli | inst_srai;
  wire branch = inst_beq | inst_bne | inst_blt | inst_bge | inst_bltu | inst_bgeu;
  wire jump = inst_jal | inst_jalr;
  assign load = inst_lw | inst_lh | inst_lb | inst_lbu | inst_lhu;
  assign store = inst_sw | inst_sh | inst_sb;
  assign mem_signed = inst_lb | inst_lh;
  assign mem_width = (inst_lb | inst_lbu | inst_sb) ? 2'd0 :
                     (inst_lh | inst_lhu | inst_sh) ? 2'd1 : 2'd2;

  wire [11:0] csr_addr = inst[31:20];
  wire csr_known = csr_addr == 12'h300 || csr_addr == 12'h305 ||
                   csr_addr == 12'h341 || csr_addr == 12'h342 ||
                   csr_addr == 12'hb00 || csr_addr == 12'hb80 ||
                   csr_addr == 12'hf11 || csr_addr == 12'hf12;
  assign csr = (opcode == 7'h73) && (funct3[1:0] != 2'b00);
  assign csr_write = csr && (funct3[1:0] == 2'b01 || rs1 != 5'd0);
  assign csr_operand = funct3[2] ? {27'b0, rs1} : rs1_data;
  assign ecall = inst == 32'h00000073;
  assign ebreak = inst == 32'h00100073;
  assign mret = inst == 32'h30200073;
  assign fence_i = opcode == 7'h0f && funct3 == 3'b001;
  wire fence = opcode == 7'h0f && funct3 == 3'b000;

  assign use_rs1 = op_r || op_i || load || store || branch || inst_jalr ||
                   (csr && !funct3[2]);
  assign use_rs2 = op_r || store || branch;
  assign writes_rd = op_r || op_i || load || jump || inst_lui || inst_auipc || csr;
  assign illegal = !(writes_rd || store || branch || ecall || ebreak || mret || fence_i || fence) ||
                   (csr && (!csr_known || (csr_write && csr_addr[11:10] == 2'b11))) ||
                   (use_rs1 && rs1[4]) || (use_rs2 && rs2[4]) || (writes_rd && rd[4]);

  assign alu_a = (jump || inst_auipc) ? pc : rs1_data;
  assign alu_b = jump ? 32'd4 :
                 (op_i || load) ? imm_i :
                 store ? imm_s :
                 (inst_lui || inst_auipc) ? imm_u : rs2_data;
  assign taken = jump ||
                 (inst_beq && rs1_data == rs2_data) ||
                 (inst_bne && rs1_data != rs2_data) ||
                 (inst_blt && $signed(rs1_data) < $signed(rs2_data)) ||
                 (inst_bge && $signed(rs1_data) >= $signed(rs2_data)) ||
                 (inst_bltu && rs1_data < rs2_data) ||
                 (inst_bgeu && rs1_data >= rs2_data);
  wire [31:0] target = inst_jalr ? ((rs1_data + imm_i) & 32'hfffffffe) :
                       pc + (inst_jal ? imm_j : imm_b);
  assign next_pc = taken ? target : pc + 32'd4;

  // Keep the class numbers aligned with csrc/perf.cpp.
  assign instr_class = load ? 3'd1 : store ? 3'd2 :
                       (branch || jump) ? 3'd3 : csr ? 3'd4 :
                       (ecall || ebreak || mret || fence_i || fence) ? 3'd5 :
                       writes_rd ? 3'd0 : 3'd6;
endmodule

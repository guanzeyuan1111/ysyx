module top (
  input  clk,
  input  rst
);
  import "DPI-C" function void ebreak(input int a0, input int pc);
  import "DPI-C" function void trace_inst(input int pc, input int inst);

  wire [31:0] instruction, pc, next_pc;
  wire  [3:0] rs1_addr, rs2_addr, rd_addr;
  wire [31:0] rs1_data, rs2_data;
  wire [31:0] rs1_val,  rs2_val;
  wire [31:0] imm;
  wire        reg_write, alu_src_imm, alu_src_pc;
  wire  [3:0] alu_op;
  wire        mem_read, mem_write, mem_signed;
  wire  [1:0] mem_width;
  wire  [1:0] wb_sel;
  wire  [2:0] br_type;
  wire        branch, jump, jal, br_taken;
  wire        is_ebreak, is_ecall, is_mret;
  wire [11:0] csr_addr;
  wire        csr_we, csr_rs;
  wire [31:0] alu_result, mem_rdata;
  wire [31:0] csr_rdata;
  wire [31:0] mtvec, mepc;
  wire [31:0] reg_wdata;
  wire  [3:0] reg_waddr;
  wire        reg_wen;
  wire [31:0] a0;

  IFU ifu (
    .clk(clk),
    .rst(rst),
    .next_pc(next_pc),
    .instruction(instruction),
    .pc(pc)
  );

  RegisterFile #(
    .ADDR_WIDTH(4),
    .DATA_WIDTH(32)
  ) rf (
    .clk(clk),
    .wdata(reg_wdata),
    .waddr(reg_waddr),
    .wen(reg_wen),
    .raddr1(rs1_addr),
    .raddr2(rs2_addr),
    .rdata1(rs1_data),
    .rdata2(rs2_data),
    .a0(a0)
  );

  IDU idu (
    .instruction(instruction),
    .rs1_addr(rs1_addr),
    .rs2_addr(rs2_addr),
    .rs1_data(rs1_data),
    .rs2_data(rs2_data),
    .rs1_val(rs1_val),
    .rs2_val(rs2_val),
    .imm(imm),
    .rd_addr(rd_addr),
    .reg_write(reg_write),
    .alu_op(alu_op),
    .alu_src_imm(alu_src_imm),
    .alu_src_pc(alu_src_pc),
    .mem_read(mem_read),
    .mem_write(mem_write),
    .mem_width(mem_width),
    .mem_signed(mem_signed),
    .wb_sel(wb_sel),
    .br_type(br_type),
    .branch(branch),
    .jump(jump),
    .jal(jal),
    .ebreak(is_ebreak),
    .ecall(is_ecall),
    .mret(is_mret),
    .csr_addr(csr_addr),
    .csr_we(csr_we),
    .csr_rs(csr_rs)
  );

  EXU exu (
    .rs1_val(rs1_val),
    .rs2_val(rs2_val),
    .imm(imm),
    .pc(pc),
    .alu_op(alu_op),
    .alu_src_imm(alu_src_imm),
    .alu_src_pc(alu_src_pc),
    .branch(branch),
    .br_type(br_type),
    .alu_result(alu_result),
    .br_taken(br_taken)
  );

  LSU lsu (
    .addr(alu_result),
    .wdata(rs2_val),
    .pc(pc),
    .mem_read(mem_read),
    .mem_write(mem_write),
    .mem_width(mem_width),
    .mem_signed(mem_signed),
    .mem_rdata(mem_rdata)
  );

  WBU wbu (
    .alu_result(alu_result),
    .mem_rdata(mem_rdata),
    .csr_rdata(csr_rdata),
    .pc(pc),
    .reg_write(reg_write),
    .wb_sel(wb_sel),
    .br_taken(br_taken),
    .jump(jump),
    .jal(jal),
    .is_ecall(is_ecall),
    .is_mret(is_mret),
    .mtvec(mtvec),
    .mepc(mepc),
    .rd_addr(rd_addr),
    .reg_wdata(reg_wdata),
    .reg_waddr(reg_waddr),
    .reg_wen(reg_wen),
    .next_pc(next_pc)
  );

  CSR csr (
    .clk(clk),
    .rst(rst),
    .csr_addr(csr_addr),
    .rs1_val(rs1_val),
    .csr_we(csr_we),
    .csr_rs(csr_rs),
    .pc(pc),
    .is_ecall(is_ecall),
    .csr_rdata(csr_rdata),
    .mtvec(mtvec),
    .mepc(mepc)
  );

  always @(*) begin
    if (!rst) trace_inst(pc, instruction);
    if (is_ebreak) ebreak(a0, pc);
  end
endmodule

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
  wire        reg_write, alu_op, alu_src_b;
  wire        mem_read, mem_write, mem_byte, mem_unsigned;
  wire        wb_sel, jump, is_ebreak;
  wire [31:0] alu_result, mem_rdata;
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
    .alu_src_b(alu_src_b),
    .mem_read(mem_read),
    .mem_write(mem_write),
    .mem_byte(mem_byte),
    .mem_unsigned(mem_unsigned),
    .wb_sel(wb_sel),
    .jump(jump),
    .ebreak(is_ebreak)
  );

  EXU exu (
    .rs1_val(rs1_val),
    .rs2_val(rs2_val),
    .imm(imm),
    .alu_op(alu_op),
    .alu_src_b(alu_src_b),
    .alu_result(alu_result)
  );

  LSU lsu (
    .addr(alu_result),
    .wdata(rs2_val),
    .pc(pc),
    .mem_read(mem_read),
    .mem_write(mem_write),
    .mem_byte(mem_byte),
    .mem_unsigned(mem_unsigned),
    .mem_rdata(mem_rdata)
  );

  WBU wbu (
    .alu_result(alu_result),
    .mem_rdata(mem_rdata),
    .pc(pc),
    .reg_write(reg_write),
    .wb_sel(wb_sel),
    .jump(jump),
    .rd_addr(rd_addr),
    .reg_wdata(reg_wdata),
    .reg_waddr(reg_waddr),
    .reg_wen(reg_wen),
    .next_pc(next_pc)
  );

  always @(*) begin
    if (!rst) trace_inst(pc, instruction);
    if (is_ebreak) ebreak(a0, pc);
  end
endmodule

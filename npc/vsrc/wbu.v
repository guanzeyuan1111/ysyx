module WBU (
  input  [31:0] alu_result,
  input  [31:0] mem_rdata,
  input  [31:0] pc,
  input         reg_write,
  input         wb_sel,
  input         jump,
  input   [3:0] rd_addr,
  output [31:0] reg_wdata,
  output  [3:0] reg_waddr,
  output        reg_wen,
  output [31:0] next_pc
);
  assign reg_wdata = jump ? (pc + 32'd4) : (wb_sel ? mem_rdata : alu_result);
  assign reg_waddr = rd_addr;
  assign reg_wen   = reg_write;

  assign next_pc = jump ? {alu_result[31:1], 1'b0} : (pc + 32'd4);
endmodule

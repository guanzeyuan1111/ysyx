module WBU (
  input  [31:0] alu_result,
  input  [31:0] mem_rdata,
  input  [31:0] pc,
  input         reg_write,
  input   [1:0] wb_sel,
  input         br_taken,
  input         jump,
  input         jal,
  input   [3:0] rd_addr,
  output [31:0] reg_wdata,
  output  [3:0] reg_waddr,
  output        reg_wen,
  output [31:0] next_pc
);
  localparam WB_ALU = 2'b00;
  localparam WB_MEM = 2'b01;
  localparam WB_PC4 = 2'b10;

  assign reg_wdata = (wb_sel == WB_PC4) ? (pc + 32'd4) :
                     (wb_sel == WB_MEM) ? mem_rdata   :
                                          alu_result;
  assign reg_waddr = rd_addr;
  assign reg_wen   = reg_write;

  assign next_pc = br_taken      ? alu_result :
                   (jump || jal) ? {alu_result[31:1], 1'b0} :
                                   (pc + 32'd4);
endmodule

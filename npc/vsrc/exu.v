module EXU (
  input  [31:0] rs1_val,
  input  [31:0] rs2_val,
  input  [31:0] imm,
  input         alu_op,
  input         alu_src_b,
  output [31:0] alu_result
);
  wire [31:0] operand_b = alu_src_b ? imm : rs2_val;

  assign alu_result = alu_op ? operand_b : (rs1_val + operand_b);
endmodule

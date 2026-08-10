module EXU (
  input  [31:0] rs1_val,
  input  [31:0] rs2_val,
  input  [31:0] imm,
  input  [31:0] pc,
  input   [3:0] alu_op,
  input         alu_src_imm,
  input         alu_src_pc,
  input         branch,
  input   [2:0] br_type,
  output [31:0] alu_result,
  output        br_taken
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

  wire [31:0] operand_a = alu_src_pc  ? pc      : rs1_val;
  wire [31:0] operand_b = alu_src_imm ? imm     : rs2_val;
  wire  [4:0] shamt     = alu_src_imm ? imm[4:0] : rs2_val[4:0];

  reg [31:0] alu_result;
  always @(*) begin
    case (alu_op)
      ALU_ADD:  alu_result = operand_a + operand_b;
      ALU_SUB:  alu_result = operand_a - operand_b;
      ALU_SLL:  alu_result = operand_a << shamt;
      ALU_SLT:  alu_result = ($signed(operand_a) < $signed(operand_b)) ? 32'd1 : 32'd0;
      ALU_SLTU: alu_result = (operand_a < operand_b) ? 32'd1 : 32'd0;
      ALU_XOR:  alu_result = operand_a ^ operand_b;
      ALU_SRL:  alu_result = operand_a >> shamt;
      ALU_SRA:  alu_result = $signed(operand_a) >>> shamt;
      ALU_OR:   alu_result = operand_a | operand_b;
      ALU_AND:  alu_result = operand_a & operand_b;
      ALU_MOV:  alu_result = operand_b;
      default:  alu_result = 32'b0;
    endcase
  end

  wire eq  = (rs1_val == rs2_val);
  wire lt  = ($signed(rs1_val) < $signed(rs2_val));
  wire ltu = (rs1_val < rs2_val);

  reg br_taken_r;
  always @(*) begin
    case (br_type)
      3'b000: br_taken_r = eq;
      3'b001: br_taken_r = ~eq;
      3'b100: br_taken_r = lt;
      3'b101: br_taken_r = ~lt;
      3'b110: br_taken_r = ltu;
      3'b111: br_taken_r = ~ltu;
      default: br_taken_r = 1'b0;
    endcase
  end

  assign br_taken = branch & br_taken_r;
endmodule

module IFU (
  input  clk,
  input  rst,
  input  [31:0] next_pc,
  output reg [31:0] instruction,
  output [31:0] pc
);
  import "DPI-C" function int pmem_ifetch(input int raddr);

  reg [31:0] pc_reg;

  assign pc = pc_reg;

  always @(*) begin
    instruction = pmem_ifetch(pc_reg);
  end

  always @(posedge clk) begin
    if (rst)
      pc_reg <= 32'h80000000;
    else
      pc_reg <= next_pc;
  end
endmodule

module ysyx_23112027_regfile #(
  parameter ADDR_WIDTH = 4,
  parameter DATA_WIDTH = 32
) (
  input  clk,
  input  [DATA_WIDTH-1:0] wdata,
  input  [ADDR_WIDTH-1:0] waddr,
  input  wen,
  input  [ADDR_WIDTH-1:0] raddr1,
  input  [ADDR_WIDTH-1:0] raddr2,
  output [DATA_WIDTH-1:0] rdata1,
  output [DATA_WIDTH-1:0] rdata2,
  output [DATA_WIDTH-1:0] a0
);
  import "DPI-C" function void set_gpr(input int index, input int value);

  localparam NUM_REGS = 1 << ADDR_WIDTH;
  reg [DATA_WIDTH-1:0] rf [0:NUM_REGS-1];

  assign rdata1 = (raddr1 == {ADDR_WIDTH{1'b0}}) ? {DATA_WIDTH{1'b0}} : rf[raddr1];
  assign rdata2 = (raddr2 == {ADDR_WIDTH{1'b0}}) ? {DATA_WIDTH{1'b0}} : rf[raddr2];
  assign a0     = rf[4'd10];

  always @(posedge clk) begin
    if (wen && (waddr != {ADDR_WIDTH{1'b0}})) begin
      rf[waddr] <= wdata;
      set_gpr(32'(waddr), wdata);
    end
  end
endmodule

module ysyx_23112027_csr (
  input  clk,
  input  rst,
  input  [11:0] csr_addr,
  input  [31:0] csr_wdata,
  input         csr_we,
  input         trap,
  input  [31:0] trap_pc,
  input  [3:0]  trap_cause,
  output [31:0] csr_rdata,
  output reg [31:0] mtvec,
  output reg [31:0] mepc
);
  reg [31:0] mstatus;
  reg [31:0] mcause;
  reg [63:0] mcycle;

  assign csr_rdata = (csr_addr == 12'h300) ? mstatus :
                     (csr_addr == 12'h305) ? mtvec   :
                     (csr_addr == 12'h341) ? mepc    :
                     (csr_addr == 12'h342) ? mcause  :
                     (csr_addr == 12'hb00) ? mcycle[31:0]  :
                     (csr_addr == 12'hb80) ? mcycle[63:32] :
                     (csr_addr == 12'hf11) ? 32'h79737978 :
                     (csr_addr == 12'hf12) ? 32'h0160a95b :
                                             32'b0;

  always @(posedge clk) begin
    if (rst) begin
      mstatus <= 32'h1800;
      mcause  <= 32'b0;
      mtvec   <= 32'b0;
      mepc    <= 32'b0;
      mcycle  <= 64'b0;
    end else begin
      mcycle  <= mcycle + 64'd1;
      if (csr_we) begin
        case (csr_addr)
          12'h300: mstatus <= csr_wdata;
          12'h305: mtvec   <= csr_wdata;
          12'h341: mepc    <= csr_wdata;
          12'h342: mcause  <= csr_wdata;
          12'hb00: mcycle[31:0]  <= csr_wdata;
          12'hb80: mcycle[63:32] <= csr_wdata;
          default: ;
        endcase
      end
      if (trap) begin
        mepc    <= trap_pc;
        mcause  <= {28'b0, trap_cause};
        mstatus <= 32'h1800;
      end
    end
  end
endmodule

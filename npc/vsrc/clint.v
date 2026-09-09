module ysyx_23112027_clint (
  input  clk,
  input  rst,

  input  [31:0] s_araddr,
  input   [3:0] s_arid,
  input   [7:0] s_arlen,
  input   [2:0] s_arsize,
  input   [1:0] s_arburst,
  input         s_arvalid,
  output        s_arready,
  output [31:0] s_rdata,
  output        s_rvalid,
  input         s_rready,
  output  [3:0] s_rid,
  output        s_rlast,

  input  [31:0] s_awaddr,
  input   [3:0] s_awid,
  input   [7:0] s_awlen,
  input   [2:0] s_awsize,
  input   [1:0] s_awburst,
  input         s_awvalid,
  output        s_awready,
  input  [31:0] s_wdata,
  input   [3:0] s_wstrb,
  input         s_wlast,
  input         s_wvalid,
  output        s_wready,
  output        s_bvalid,
  input         s_bready,
  output  [1:0] s_bresp,
  output  [3:0] s_bid
);
  reg [63:0] mtime;
  reg [31:0] rdata_reg;
  reg        rvalid_reg;
  reg        bvalid_reg;
  reg  [3:0] arid_reg;
  reg  [3:0] awid_reg;

  assign s_arready = ~rvalid_reg;
  assign s_rvalid  =  rvalid_reg;
  assign s_rdata   =  rdata_reg;
  assign s_rid     =  arid_reg;
  assign s_rlast   =  rvalid_reg;

  assign s_awready = ~bvalid_reg;
  assign s_wready  = ~bvalid_reg;
  assign s_bvalid  =  bvalid_reg;
  assign s_bresp   =  2'b00;
  assign s_bid     =  awid_reg;

  always @(posedge clk) begin
    if (rst) begin
      mtime      <= 64'b0;
      rdata_reg  <= 32'b0;
      rvalid_reg <= 1'b0;
      bvalid_reg <= 1'b0;
      arid_reg   <= 4'b0;
      awid_reg   <= 4'b0;
    end else begin
      mtime <= mtime + 64'd1;
      if (s_arvalid && s_arready) begin
        arid_reg <= s_arid;
        case (s_araddr[3:2])
          2'b00:   rdata_reg <= mtime[31:0];
          default: rdata_reg <= mtime[63:32];
        endcase
        rvalid_reg <= 1'b1;
      end else if (s_rvalid && s_rready) begin
        rvalid_reg <= 1'b0;
      end

      if (s_awvalid && s_awready && s_wvalid && s_wready) begin
        awid_reg <= s_awid;
        bvalid_reg <= 1'b1;
      end else if (s_bvalid && s_bready) begin
        bvalid_reg <= 1'b0;
      end
    end
  end
endmodule

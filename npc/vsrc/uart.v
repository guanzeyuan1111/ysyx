module uart (
  input  clk,
  input  rst,

  input  [31:0] s_araddr,
  input         s_arvalid,
  output        s_arready,
  output [31:0] s_rdata,
  output        s_rvalid,
  input         s_rready,

  input  [31:0] s_awaddr,
  input         s_awvalid,
  output        s_awready,
  input  [31:0] s_wdata,
  input   [3:0] s_wstrb,
  input         s_wvalid,
  output        s_wready,
  output        s_bvalid,
  input         s_bready,
  output  [1:0] s_bresp
);
  reg [31:0] rdata_reg;
  reg        rvalid_reg;
  reg        bvalid_reg;

  assign s_arready = ~rvalid_reg;
  assign s_rvalid  =  rvalid_reg;
  assign s_rdata   =  rdata_reg;

  assign s_awready = ~bvalid_reg;
  assign s_wready  = ~bvalid_reg;
  assign s_bvalid  =  bvalid_reg;
  assign s_bresp   =  2'b00;

  always @(posedge clk) begin
    if (rst) begin
      rdata_reg  <= 32'b0;
      rvalid_reg <= 1'b0;
      bvalid_reg <= 1'b0;
    end else begin
      if (s_arvalid && s_arready) begin
        rdata_reg  <= 32'b0;
        rvalid_reg <= 1'b1;
      end else if (s_rvalid && s_rready) begin
        rvalid_reg <= 1'b0;
      end

      if (s_awvalid && s_awready && s_wvalid && s_wready) begin
        if (s_awaddr[3:2] == 2'b00) $write("%c", s_wdata[7:0]);
        bvalid_reg <= 1'b1;
      end else if (s_bvalid && s_bready) begin
        bvalid_reg <= 1'b0;
      end
    end
  end
endmodule

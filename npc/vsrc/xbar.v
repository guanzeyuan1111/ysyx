module xbar (
  input  clk,
  input  rst,

  input  [31:0] m0_araddr,
  input         m0_arvalid,
  output        m0_arready,
  output [31:0] m0_rdata,
  output        m0_rvalid,
  input         m0_rready,

  input  [31:0] m1_araddr,
  input         m1_arvalid,
  output        m1_arready,
  output [31:0] m1_rdata,
  output        m1_rvalid,
  input         m1_rready,
  input  [31:0] m1_awaddr,
  input         m1_awvalid,
  output        m1_awready,
  input  [31:0] m1_wdata,
  input   [3:0] m1_wstrb,
  input         m1_wvalid,
  output        m1_wready,
  output        m1_bvalid,
  input         m1_bready,
  output  [1:0] m1_bresp,

  output  [1:0] m0_rresp,
  output  [1:0] m1_rresp,

  output [31:0] s0_araddr,
  output        s0_arvalid,
  input         s0_arready,
  input  [31:0] s0_rdata,
  input         s0_rvalid,
  output        s0_rready,
  output        s0_ar_ifetch,
  output [31:0] s0_awaddr,
  output        s0_awvalid,
  input         s0_awready,
  output [31:0] s0_wdata,
  output  [3:0] s0_wstrb,
  output        s0_wvalid,
  input         s0_wready,
  input         s0_bvalid,
  output        s0_bready,
  input   [1:0] s0_bresp,

  output [31:0] s1_araddr,
  output        s1_arvalid,
  input         s1_arready,
  input  [31:0] s1_rdata,
  input         s1_rvalid,
  output        s1_rready,
  output [31:0] s1_awaddr,
  output        s1_awvalid,
  input         s1_awready,
  output [31:0] s1_wdata,
  output  [3:0] s1_wstrb,
  output        s1_wvalid,
  input         s1_wready,
  input         s1_bvalid,
  output        s1_bready,
  input   [1:0] s1_bresp,

  output [31:0] s2_araddr,
  output        s2_arvalid,
  input         s2_arready,
  input  [31:0] s2_rdata,
  input         s2_rvalid,
  output        s2_rready,
  output [31:0] s2_awaddr,
  output        s2_awvalid,
  input         s2_awready,
  output [31:0] s2_wdata,
  output  [3:0] s2_wstrb,
  output        s2_wvalid,
  input         s2_wready,
  input         s2_bvalid,
  output        s2_bready,
  input   [1:0] s2_bresp
);
  localparam [1:0] TGT_SRAM = 2'd0;
  localparam [1:0] TGT_UART = 2'd1;
  localparam [1:0] TGT_CLINT = 2'd2;
  localparam [1:0] TGT_NONE = 2'd3;

  function [1:0] decode;
    input [31:0] a;
    begin
      if (a[31:24] == 8'h80)         decode = TGT_SRAM;
      else if (a[31:4] == 28'h1000001) decode = TGT_CLINT;
      else if (a[31:12] == 20'h10000) decode = TGT_UART;
      else                           decode = TGT_NONE;
    end
  endfunction

  wire [1:0] tgt0 = decode(m0_araddr);
  wire [1:0] tgt1 = decode(m1_araddr);
  wire [1:0] tgtw = decode(m1_awaddr);

  reg sram_busy, uart_busy, clint_busy;
  reg sram_src,  uart_src,  clint_src;
  reg none_busy, none_src, none_rvalid, none_wvalid;

  wire ifu_req_sram  = m0_arvalid && (tgt0 == TGT_SRAM);
  wire lsu_req_sram  = m1_arvalid && (tgt1 == TGT_SRAM);
  wire grant_ifu_sram = ~sram_busy && ifu_req_sram;
  wire grant_lsu_sram = ~sram_busy && lsu_req_sram && ~ifu_req_sram;

  wire ifu_req_uart  = m0_arvalid && (tgt0 == TGT_UART);
  wire lsu_req_uart  = m1_arvalid && (tgt1 == TGT_UART);
  wire grant_ifu_uart = ~uart_busy && ifu_req_uart;
  wire grant_lsu_uart = ~uart_busy && lsu_req_uart && ~ifu_req_uart;

  wire ifu_req_clint  = m0_arvalid && (tgt0 == TGT_CLINT);
  wire lsu_req_clint  = m1_arvalid && (tgt1 == TGT_CLINT);
  wire grant_ifu_clint = ~clint_busy && ifu_req_clint;
  wire grant_lsu_clint = ~clint_busy && lsu_req_clint && ~ifu_req_clint;

  wire ifu_req_none = m0_arvalid && (tgt0 == TGT_NONE);
  wire lsu_req_none = m1_arvalid && (tgt1 == TGT_NONE);
  wire grant_ifu_none = ~none_busy && ifu_req_none;
  wire grant_lsu_none = ~none_busy && lsu_req_none && ~ifu_req_none;

  assign s0_arvalid   = grant_ifu_sram || grant_lsu_sram;
  assign s0_araddr    = grant_ifu_sram ? m0_araddr : m1_araddr;
  assign s0_ar_ifetch = grant_ifu_sram;
  assign s0_rready    = sram_busy ? (sram_src ? m1_rready : m0_rready) : 1'b0;
  assign s0_awvalid   = m1_awvalid && (tgtw == TGT_SRAM);
  assign s0_awaddr    = m1_awaddr;
  assign s0_wvalid    = m1_wvalid && (tgtw == TGT_SRAM);
  assign s0_wdata     = m1_wdata;
  assign s0_wstrb     = m1_wstrb;
  assign s0_bready    = s0_bvalid ? m1_bready : 1'b0;

  assign s1_arvalid   = grant_ifu_uart || grant_lsu_uart;
  assign s1_araddr    = grant_ifu_uart ? m0_araddr : m1_araddr;
  assign s1_rready    = uart_busy ? (uart_src ? m1_rready : m0_rready) : 1'b0;
  assign s1_awvalid   = m1_awvalid && (tgtw == TGT_UART);
  assign s1_awaddr    = m1_awaddr;
  assign s1_wvalid    = m1_wvalid && (tgtw == TGT_UART);
  assign s1_wdata     = m1_wdata;
  assign s1_wstrb     = m1_wstrb;
  assign s1_bready    = s1_bvalid ? m1_bready : 1'b0;

  assign s2_arvalid   = grant_ifu_clint || grant_lsu_clint;
  assign s2_araddr    = grant_ifu_clint ? m0_araddr : m1_araddr;
  assign s2_rready    = clint_busy ? (clint_src ? m1_rready : m0_rready) : 1'b0;
  assign s2_awvalid   = m1_awvalid && (tgtw == TGT_CLINT);
  assign s2_awaddr    = m1_awaddr;
  assign s2_wvalid    = m1_wvalid && (tgtw == TGT_CLINT);
  assign s2_wdata     = m1_wdata;
  assign s2_wstrb     = m1_wstrb;
  assign s2_bready    = s2_bvalid ? m1_bready : 1'b0;

  assign m0_arready = (grant_ifu_sram && s0_arready)  ||
                      (grant_ifu_uart && s1_arready)  ||
                      (grant_ifu_clint && s2_arready) ||
                      grant_ifu_none;
  assign m1_arready = (grant_lsu_sram && s0_arready)  ||
                      (grant_lsu_uart && s1_arready)  ||
                      (grant_lsu_clint && s2_arready) ||
                      grant_lsu_none;

  assign m0_rvalid = (sram_busy && ~sram_src && s0_rvalid) ||
                     (uart_busy && ~uart_src && s1_rvalid) ||
                     (clint_busy && ~clint_src && s2_rvalid) ||
                     (none_busy && ~none_src && none_rvalid);
  assign m0_rdata  = (sram_busy && ~sram_src) ? s0_rdata :
                     (uart_busy && ~uart_src) ? s1_rdata :
                     (clint_busy && ~clint_src) ? s2_rdata : 32'b0;
  assign m1_rvalid = (sram_busy && sram_src && s0_rvalid) ||
                     (uart_busy && uart_src && s1_rvalid) ||
                     (clint_busy && clint_src && s2_rvalid) ||
                     (none_busy && none_src && none_rvalid);
  assign m1_rdata  = (sram_busy && sram_src) ? s0_rdata :
                     (uart_busy && uart_src) ? s1_rdata :
                     (clint_busy && clint_src) ? s2_rdata : 32'b0;

  assign m1_bvalid = s0_bvalid || s1_bvalid || s2_bvalid || none_wvalid;
  assign m1_bresp  = s0_bvalid ? s0_bresp :
                     s1_bvalid ? s1_bresp :
                     s2_bvalid ? s2_bresp :
                     none_wvalid ? 2'b11 : 2'b00;

  assign m0_rresp = (none_busy && ~none_src && none_rvalid) ? 2'b11 : 2'b00;
  assign m1_rresp = (none_busy &&  none_src && none_rvalid) ? 2'b11 : 2'b00;

  assign m1_awready = (tgtw == TGT_SRAM)  ? s0_awready :
                      (tgtw == TGT_UART)  ? s1_awready :
                      (tgtw == TGT_CLINT) ? s2_awready : ~none_wvalid;
  assign m1_wready  = (tgtw == TGT_SRAM)  ? s0_wready :
                      (tgtw == TGT_UART)  ? s1_wready :
                      (tgtw == TGT_CLINT) ? s2_wready : ~none_wvalid;

  always @(posedge clk) begin
    if (rst) begin
      sram_busy   <= 1'b0; sram_src <= 1'b0;
      uart_busy   <= 1'b0; uart_src <= 1'b0;
      clint_busy  <= 1'b0; clint_src <= 1'b0;
      none_busy   <= 1'b0; none_src <= 1'b0;
      none_rvalid <= 1'b0;
      none_wvalid <= 1'b0;
    end else begin
      if (sram_busy) begin
        if (s0_rvalid && s0_rready) sram_busy <= 1'b0;
      end else if (grant_ifu_sram || grant_lsu_sram) begin
        if (s0_arready) begin
          sram_busy <= 1'b1;
          sram_src  <= grant_ifu_sram ? 1'b0 : 1'b1;
        end
      end

      if (uart_busy) begin
        if (s1_rvalid && s1_rready) uart_busy <= 1'b0;
      end else if (grant_ifu_uart || grant_lsu_uart) begin
        if (s1_arready) begin
          uart_busy <= 1'b1;
          uart_src  <= grant_ifu_uart ? 1'b0 : 1'b1;
        end
      end

      if (clint_busy) begin
        if (s2_rvalid && s2_rready) clint_busy <= 1'b0;
      end else if (grant_ifu_clint || grant_lsu_clint) begin
        if (s2_arready) begin
          clint_busy <= 1'b1;
          clint_src  <= grant_ifu_clint ? 1'b0 : 1'b1;
        end
      end

      if (none_busy) begin
        if (none_rvalid && (none_src ? m1_rready : m0_rready)) begin
          none_busy   <= 1'b0;
          none_rvalid <= 1'b0;
        end
      end else if (grant_ifu_none || grant_lsu_none) begin
        none_busy   <= 1'b1;
        none_rvalid <= 1'b1;
        none_src    <= grant_ifu_none ? 1'b0 : 1'b1;
      end

      if (none_wvalid) begin
        if (m1_bready) none_wvalid <= 1'b0;
      end else if (m1_awvalid && m1_wvalid && (tgtw == TGT_NONE) &&
                   m1_awready && m1_wready) begin
        none_wvalid <= 1'b1;
      end
    end
  end
endmodule

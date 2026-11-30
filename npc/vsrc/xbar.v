module ysyx_23112027_xbar (
  input  clk,
  input  rst,

  input  [31:0] m0_araddr,
  input   [3:0] m0_arid,
  input   [7:0] m0_arlen,
  input   [2:0] m0_arsize,
  input   [1:0] m0_arburst,
  input         m0_arvalid,
  output        m0_arready,
  output [31:0] m0_rdata,
  output        m0_rvalid,
  input         m0_rready,
  output        m0_rlast,
  output  [3:0] m0_rid,
  output  [1:0] m0_rresp,

  input  [31:0] m1_araddr,
  input   [3:0] m1_arid,
  input   [7:0] m1_arlen,
  input   [2:0] m1_arsize,
  input   [1:0] m1_arburst,
  input         m1_arvalid,
  output        m1_arready,
  output [31:0] m1_rdata,
  output        m1_rvalid,
  input         m1_rready,
  output        m1_rlast,
  output  [3:0] m1_rid,
  output  [1:0] m1_rresp,
  input  [31:0] m1_awaddr,
  input   [3:0] m1_awid,
  input   [7:0] m1_awlen,
  input   [2:0] m1_awsize,
  input   [1:0] m1_awburst,
  input         m1_awvalid,
  output        m1_awready,
  input  [31:0] m1_wdata,
  input   [3:0] m1_wstrb,
  input         m1_wlast,
  input         m1_wvalid,
  output        m1_wready,
  output        m1_bvalid,
  input         m1_bready,
  output  [1:0] m1_bresp,
  output  [3:0] m1_bid,

  output [31:0] s0_araddr,
  output  [3:0] s0_arid,
  output  [7:0] s0_arlen,
  output  [2:0] s0_arsize,
  output  [1:0] s0_arburst,
  output        s0_arvalid,
  input         s0_arready,
  input  [31:0] s0_rdata,
  input         s0_rvalid,
  output        s0_rready,
  input         s0_rlast,
  input   [3:0] s0_rid,
  output [31:0] s0_awaddr,
  output  [3:0] s0_awid,
  output  [7:0] s0_awlen,
  output  [2:0] s0_awsize,
  output  [1:0] s0_awburst,
  output        s0_awvalid,
  input         s0_awready,
  output [31:0] s0_wdata,
  output  [3:0] s0_wstrb,
  output        s0_wlast,
  output        s0_wvalid,
  input         s0_wready,
  input         s0_bvalid,
  output        s0_bready,
  input   [1:0] s0_bresp,
  input   [3:0] s0_bid,

  output [31:0] s1_araddr,
  output  [3:0] s1_arid,
  output  [7:0] s1_arlen,
  output  [2:0] s1_arsize,
  output  [1:0] s1_arburst,
  output        s1_arvalid,
  input         s1_arready,
  input  [31:0] s1_rdata,
  input         s1_rvalid,
  output        s1_rready,
  input         s1_rlast,
  input   [3:0] s1_rid,
  input   [1:0] s1_rresp,
  output [31:0] s1_awaddr,
  output  [3:0] s1_awid,
  output  [7:0] s1_awlen,
  output  [2:0] s1_awsize,
  output  [1:0] s1_awburst,
  output        s1_awvalid,
  input         s1_awready,
  output [31:0] s1_wdata,
  output  [3:0] s1_wstrb,
  output        s1_wlast,
  output        s1_wvalid,
  input         s1_wready,
  input         s1_bvalid,
  output        s1_bready,
  input   [1:0] s1_bresp,
  input   [3:0] s1_bid
);
  function is_clint;
    input [31:0] a;
    begin
      is_clint = (a[31:16] == 16'h0200);
    end
  endfunction

  wire tgt0 = is_clint(m0_araddr);
  wire tgt1 = is_clint(m1_araddr);
  wire tgtw = is_clint(m1_awaddr);

  reg clint_busy, clint_src, clint_ar_locked;
  reg ext_busy, ext_src, ext_ar_locked;

  wire ifu_req_clint = m0_arvalid &&  tgt0;
  wire lsu_req_clint = m1_arvalid &&  tgt1;
  wire ifu_req_ext   = m0_arvalid && ~tgt0;
  wire lsu_req_ext   = m1_arvalid && ~tgt1;

  // Prefer the older data access when both request at once. Once offered,
  // keep the selected master until the target accepts AR, then route R
  // from that target back to this master until the final beat.
  wire grant_ifu_clint = !clint_busy && ifu_req_clint &&
                         (clint_ar_locked ? !clint_src : !lsu_req_clint);
  wire grant_lsu_clint = !clint_busy && lsu_req_clint &&
                         (!clint_ar_locked || clint_src);
  wire grant_ifu_ext = !ext_busy && ifu_req_ext &&
                       (ext_ar_locked ? !ext_src : !lsu_req_ext);
  wire grant_lsu_ext = !ext_busy && lsu_req_ext &&
                       (!ext_ar_locked || ext_src);

  assign s0_arvalid   = grant_ifu_clint || grant_lsu_clint;
  assign s0_araddr    = grant_ifu_clint ? m0_araddr : m1_araddr;
  assign s0_arid      = grant_ifu_clint ? m0_arid   : m1_arid;
  assign s0_arlen     = grant_ifu_clint ? m0_arlen  : m1_arlen;
  assign s0_arsize    = grant_ifu_clint ? m0_arsize : m1_arsize;
  assign s0_arburst   = grant_ifu_clint ? m0_arburst : m1_arburst;
  assign s0_rready    = clint_busy ? (clint_src ? m1_rready : m0_rready) : 1'b0;
  assign s0_awvalid   = m1_awvalid && tgtw;
  assign s0_awaddr    = m1_awaddr;
  assign s0_awid      = m1_awid;
  assign s0_awlen     = m1_awlen;
  assign s0_awsize    = m1_awsize;
  assign s0_awburst   = m1_awburst;
  assign s0_wvalid    = m1_wvalid && tgtw;
  assign s0_wlast     = m1_wlast;
  assign s0_wdata     = m1_wdata;
  assign s0_wstrb     = m1_wstrb;
  assign s0_bready    = s0_bvalid ? m1_bready : 1'b0;

  assign s1_arvalid   = grant_ifu_ext || grant_lsu_ext;
  assign s1_araddr    = grant_ifu_ext ? m0_araddr : m1_araddr;
  assign s1_arid      = grant_ifu_ext ? m0_arid   : m1_arid;
  assign s1_arlen     = grant_ifu_ext ? m0_arlen  : m1_arlen;
  assign s1_arsize    = grant_ifu_ext ? m0_arsize : m1_arsize;
  assign s1_arburst   = grant_ifu_ext ? m0_arburst : m1_arburst;
  assign s1_rready    = ext_busy ? (ext_src ? m1_rready : m0_rready) : 1'b0;
  assign s1_awvalid   = m1_awvalid && ~tgtw;
  assign s1_awaddr    = m1_awaddr;
  assign s1_awid      = m1_awid;
  assign s1_awlen     = m1_awlen;
  assign s1_awsize    = m1_awsize;
  assign s1_awburst   = m1_awburst;
  assign s1_wvalid    = m1_wvalid && ~tgtw;
  assign s1_wlast     = m1_wlast;
  assign s1_wdata     = m1_wdata;
  assign s1_wstrb     = m1_wstrb;
  assign s1_bready    = s1_bvalid ? m1_bready : 1'b0;

  assign m0_arready = (grant_ifu_clint && s0_arready) ||
                      (grant_ifu_ext   && s1_arready);
  assign m1_arready = (grant_lsu_clint && s0_arready) ||
                      (grant_lsu_ext   && s1_arready);

  assign m0_rvalid = (clint_busy && ~clint_src && s0_rvalid) ||
                     (ext_busy   && ~ext_src   && s1_rvalid);
  assign m0_rdata  = (clint_busy && ~clint_src) ? s0_rdata :
                     (ext_busy   && ~ext_src)   ? s1_rdata : 32'b0;
  assign m0_rlast  = (clint_busy && ~clint_src) ? s0_rlast :
                     (ext_busy   && ~ext_src)   ? s1_rlast : 1'b0;
  assign m0_rid    = (clint_busy && ~clint_src) ? s0_rid :
                     (ext_busy   && ~ext_src)   ? s1_rid : 4'b0;
  assign m0_rresp  = (clint_busy && ~clint_src) ? 2'b00 :
                     (ext_busy   && ~ext_src)   ? s1_rresp : 2'b00;

  assign m1_rvalid = (clint_busy && clint_src && s0_rvalid) ||
                     (ext_busy   && ext_src   && s1_rvalid);
  assign m1_rdata  = (clint_busy && clint_src) ? s0_rdata :
                     (ext_busy   && ext_src)   ? s1_rdata : 32'b0;
  assign m1_rlast  = (clint_busy && clint_src) ? s0_rlast :
                     (ext_busy   && ext_src)   ? s1_rlast : 1'b0;
  assign m1_rid    = (clint_busy && clint_src) ? s0_rid :
                     (ext_busy   && ext_src)   ? s1_rid : 4'b0;
  assign m1_rresp  = (clint_busy && clint_src) ? 2'b00 :
                     (ext_busy   && ext_src)   ? s1_rresp : 2'b00;

  assign m1_bvalid = s0_bvalid || s1_bvalid;
  assign m1_bresp  = s0_bvalid ? s0_bresp :
                     s1_bvalid ? s1_bresp : 2'b00;
  assign m1_bid    = s0_bvalid ? s0_bid :
                     s1_bvalid ? s1_bid : 4'b0;

  assign m1_awready = tgtw ? s0_awready : s1_awready;
  assign m1_wready  = tgtw ? s0_wready  : s1_wready;

  always @(posedge clk) begin
    if (rst) begin
      clint_busy      <= 1'b0;
      clint_src       <= 1'b0;
      clint_ar_locked <= 1'b0;
      ext_busy        <= 1'b0;
      ext_src         <= 1'b0;
      ext_ar_locked   <= 1'b0;
    end else begin
      if (clint_busy) begin
        if (s0_rvalid && s0_rready && s0_rlast) clint_busy <= 1'b0;
      end else if (s0_arvalid) begin
        clint_src       <= grant_lsu_clint;
        clint_ar_locked <= !s0_arready;
        clint_busy      <= s0_arready;
      end

      if (ext_busy) begin
        if (s1_rvalid && s1_rready && s1_rlast) ext_busy <= 1'b0;
      end else if (s1_arvalid) begin
        ext_src       <= grant_lsu_ext;
        ext_ar_locked <= !s1_arready;
        ext_busy      <= s1_arready;
      end
    end
  end
endmodule

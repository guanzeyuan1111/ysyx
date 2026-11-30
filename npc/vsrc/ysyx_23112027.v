module ysyx_23112027 (
  input  clock,
  input  reset,
  input  io_interrupt,

  input         io_master_awready,
  output        io_master_awvalid,
  output [31:0] io_master_awaddr,
  output  [3:0] io_master_awid,
  output  [7:0] io_master_awlen,
  output  [2:0] io_master_awsize,
  output  [1:0] io_master_awburst,
  input         io_master_wready,
  output        io_master_wvalid,
  output [31:0] io_master_wdata,
  output  [3:0] io_master_wstrb,
  output        io_master_wlast,
  output        io_master_bready,
  input         io_master_bvalid,
  input   [3:0] io_master_bid,
  input   [1:0] io_master_bresp,
  input         io_master_arready,
  output        io_master_arvalid,
  output [31:0] io_master_araddr,
  output  [3:0] io_master_arid,
  output  [7:0] io_master_arlen,
  output  [2:0] io_master_arsize,
  output  [1:0] io_master_arburst,
  output        io_master_rready,
  input         io_master_rvalid,
  input   [1:0] io_master_rresp,
  input  [31:0] io_master_rdata,
  input         io_master_rlast,
  input   [3:0] io_master_rid,

  output        io_slave_awready,
  input         io_slave_awvalid,
  input  [31:0] io_slave_awaddr,
  input   [3:0] io_slave_awid,
  input   [7:0] io_slave_awlen,
  input   [2:0] io_slave_awsize,
  input   [1:0] io_slave_awburst,
  output        io_slave_wready,
  input         io_slave_wvalid,
  input  [31:0] io_slave_wdata,
  input   [3:0] io_slave_wstrb,
  input         io_slave_wlast,
  input         io_slave_bready,
  output        io_slave_bvalid,
  output  [3:0] io_slave_bid,
  output  [1:0] io_slave_bresp,
  output        io_slave_arready,
  input         io_slave_arvalid,
  input  [31:0] io_slave_araddr,
  input   [3:0] io_slave_arid,
  input   [7:0] io_slave_arlen,
  input   [2:0] io_slave_arsize,
  input   [1:0] io_slave_arburst,
  input         io_slave_rready,
  output        io_slave_rvalid,
  output  [3:0] io_slave_rid,
  output [31:0] io_slave_rdata,
  output  [1:0] io_slave_rresp,
  output        io_slave_rlast
);
  wire [31:0] instruction, pc, redirect_pc;
  wire        instr_valid, instr_ready, redirect, fence_i_commit;
  wire [1:0]  fetch_fault;
  wire        mem_read, mem_write, mem_signed;
  wire [1:0]  mem_width;
  wire [31:0] mem_addr, mem_wdata, mem_rdata;
  wire        lsu_done, lsu_error;

  wire [31:0] ifu_araddr;
  wire  [3:0] ifu_arid;
  wire  [7:0] ifu_arlen;
  wire  [2:0] ifu_arsize;
  wire  [1:0] ifu_arburst;
  wire        ifu_arvalid, ifu_arready;
  wire [31:0] ifu_rdata;
  wire        ifu_rvalid, ifu_rready;
  wire        ifu_rlast;
  wire  [3:0] ifu_rid;
  wire  [1:0] ifu_rresp;
`ifdef VERILATOR
  wire        perf_fetched, perf_fetch_pending;
  wire        perf_icache_hit, perf_icache_miss, perf_icache_bypass;
`endif

  wire [31:0] lsu_araddr;
  wire  [3:0] lsu_arid;
  wire  [7:0] lsu_arlen;
  wire  [2:0] lsu_arsize;
  wire  [1:0] lsu_arburst;
  wire        lsu_arvalid, lsu_arready;
  wire [31:0] lsu_rdata;
  wire        lsu_rvalid, lsu_rready;
  wire        lsu_rlast;
  wire  [3:0] lsu_rid;
  wire  [1:0] lsu_rresp;
  wire [31:0] lsu_awaddr;
  wire  [3:0] lsu_awid;
  wire  [7:0] lsu_awlen;
  wire  [2:0] lsu_awsize;
  wire  [1:0] lsu_awburst;
  wire        lsu_awvalid, lsu_awready;
  wire [31:0] lsu_wdata;
  wire  [3:0] lsu_wstrb;
  wire        lsu_wvalid, lsu_wready;
  wire        lsu_wlast;
  wire        lsu_bvalid, lsu_bready;
  wire  [1:0] lsu_bresp;
  wire  [3:0] lsu_bid;

  wire [31:0] c_araddr;
  wire  [3:0] c_arid;
  wire  [7:0] c_arlen;
  wire  [2:0] c_arsize;
  wire  [1:0] c_arburst;
  wire        c_arvalid, c_arready;
  wire [31:0] c_rdata;
  wire        c_rvalid, c_rready;
  wire        c_rlast;
  wire  [3:0] c_rid;
  wire [31:0] c_awaddr;
  wire  [3:0] c_awid;
  wire  [7:0] c_awlen;
  wire  [2:0] c_awsize;
  wire  [1:0] c_awburst;
  wire        c_awvalid, c_awready;
  wire [31:0] c_wdata;
  wire  [3:0] c_wstrb;
  wire        c_wvalid, c_wready;
  wire        c_wlast;
  wire        c_bvalid, c_bready;
  wire  [1:0] c_bresp;
  wire  [3:0] c_bid;

  wire [31:0] ext_araddr;
  wire  [3:0] ext_arid;
  wire  [7:0] ext_arlen;
  wire  [2:0] ext_arsize;
  wire  [1:0] ext_arburst;
  wire        ext_arvalid, ext_arready;
  wire [31:0] ext_rdata;
  wire        ext_rvalid, ext_rready;
  wire        ext_rlast;
  wire  [3:0] ext_rid;
  wire  [1:0] ext_rresp;
  wire [31:0] ext_awaddr;
  wire  [3:0] ext_awid;
  wire  [7:0] ext_awlen;
  wire  [2:0] ext_awsize;
  wire  [1:0] ext_awburst;
  wire        ext_awvalid, ext_awready;
  wire [31:0] ext_wdata;
  wire  [3:0] ext_wstrb;
  wire        ext_wvalid, ext_wready;
  wire        ext_wlast;
  wire        ext_bvalid, ext_bready;
  wire  [1:0] ext_bresp;
  wire  [3:0] ext_bid;

  assign io_master_awaddr  = ext_awaddr;
  assign io_master_awid    = ext_awid;
  assign io_master_awlen   = ext_awlen;
  assign io_master_awsize  = ext_awsize;
  assign io_master_awburst = ext_awburst;
  assign io_master_awvalid = ext_awvalid;
  assign ext_awready       = io_master_awready;
  assign io_master_wdata   = ext_wdata;
  assign io_master_wstrb   = ext_wstrb;
  assign io_master_wlast   = ext_wlast;
  assign io_master_wvalid  = ext_wvalid;
  assign ext_wready        = io_master_wready;
  assign io_master_bready  = ext_bready;
  assign ext_bvalid        = io_master_bvalid;
  assign ext_bid           = io_master_bid;
  assign ext_bresp         = io_master_bresp;
  assign io_master_araddr  = ext_araddr;
  assign io_master_arid    = ext_arid;
  assign io_master_arlen   = ext_arlen;
  assign io_master_arsize  = ext_arsize;
  assign io_master_arburst = ext_arburst;
  assign io_master_arvalid = ext_arvalid;
  assign ext_arready       = io_master_arready;
  assign io_master_rready  = ext_rready;
  assign ext_rvalid        = io_master_rvalid;
  assign ext_rresp         = io_master_rresp;
  assign ext_rdata         = io_master_rdata;
  assign ext_rlast         = io_master_rlast;
  assign ext_rid           = io_master_rid;

  assign io_slave_awready  = 1'b0;
  assign io_slave_wready   = 1'b0;
  assign io_slave_bvalid   = 1'b0;
  assign io_slave_bid      = 4'b0;
  assign io_slave_bresp    = 2'b00;
  assign io_slave_arready  = 1'b0;
  assign io_slave_rvalid   = 1'b0;
  assign io_slave_rid      = 4'b0;
  assign io_slave_rdata    = 32'b0;
  assign io_slave_rresp    = 2'b00;
  assign io_slave_rlast    = 1'b0;

  ysyx_23112027_ifu ifu (
    .clk(clock),
    .rst(reset),
    .instr_ready(instr_ready),
    .redirect(redirect),
    .fence_i_commit(fence_i_commit),
    .redirect_pc(redirect_pc),
    .m_araddr(ifu_araddr),
    .m_arid(ifu_arid),
    .m_arlen(ifu_arlen),
    .m_arsize(ifu_arsize),
    .m_arburst(ifu_arburst),
    .m_arvalid(ifu_arvalid),
    .m_arready(ifu_arready),
    .m_rdata(ifu_rdata),
    .m_rvalid(ifu_rvalid),
    .m_rready(ifu_rready),
    .m_rlast(ifu_rlast),
    .m_rid(ifu_rid),
    .m_rresp(ifu_rresp),
    .pc(pc),
    .instruction(instruction),
    .instr_valid(instr_valid),
    .fetch_fault(fetch_fault)
`ifdef VERILATOR
    , .perf_waiting(perf_fetch_pending)
    , .perf_fetched(perf_fetched)
    , .perf_icache_hit(perf_icache_hit)
    , .perf_icache_miss(perf_icache_miss)
    , .perf_icache_bypass(perf_icache_bypass)
`endif
  );

  ysyx_23112027_xbar u_xbar (
    .clk(clock),
    .rst(reset),
    .m0_araddr(ifu_araddr),
    .m0_arid(ifu_arid),
    .m0_arlen(ifu_arlen),
    .m0_arsize(ifu_arsize),
    .m0_arburst(ifu_arburst),
    .m0_arvalid(ifu_arvalid),
    .m0_arready(ifu_arready),
    .m0_rdata(ifu_rdata),
    .m0_rvalid(ifu_rvalid),
    .m0_rready(ifu_rready),
    .m0_rlast(ifu_rlast),
    .m0_rid(ifu_rid),
    .m1_araddr(lsu_araddr),
    .m1_arid(lsu_arid),
    .m1_arlen(lsu_arlen),
    .m1_arsize(lsu_arsize),
    .m1_arburst(lsu_arburst),
    .m1_arvalid(lsu_arvalid),
    .m1_arready(lsu_arready),
    .m1_rdata(lsu_rdata),
    .m1_rvalid(lsu_rvalid),
    .m1_rready(lsu_rready),
    .m1_rlast(lsu_rlast),
    .m1_rid(lsu_rid),
    .m1_awaddr(lsu_awaddr),
    .m1_awid(lsu_awid),
    .m1_awlen(lsu_awlen),
    .m1_awsize(lsu_awsize),
    .m1_awburst(lsu_awburst),
    .m1_awvalid(lsu_awvalid),
    .m1_awready(lsu_awready),
    .m1_wdata(lsu_wdata),
    .m1_wstrb(lsu_wstrb),
    .m1_wvalid(lsu_wvalid),
    .m1_wready(lsu_wready),
    .m1_wlast(lsu_wlast),
    .m1_bvalid(lsu_bvalid),
    .m1_bready(lsu_bready),
    .m1_bresp(lsu_bresp),
    .m1_bid(lsu_bid),
    .m0_rresp(ifu_rresp),
    .m1_rresp(lsu_rresp),
    .s0_araddr(c_araddr),
    .s0_arid(c_arid),
    .s0_arlen(c_arlen),
    .s0_arsize(c_arsize),
    .s0_arburst(c_arburst),
    .s0_arvalid(c_arvalid),
    .s0_arready(c_arready),
    .s0_rdata(c_rdata),
    .s0_rvalid(c_rvalid),
    .s0_rready(c_rready),
    .s0_rlast(c_rlast),
    .s0_rid(c_rid),
    .s0_awaddr(c_awaddr),
    .s0_awid(c_awid),
    .s0_awlen(c_awlen),
    .s0_awsize(c_awsize),
    .s0_awburst(c_awburst),
    .s0_awvalid(c_awvalid),
    .s0_awready(c_awready),
    .s0_wdata(c_wdata),
    .s0_wstrb(c_wstrb),
    .s0_wvalid(c_wvalid),
    .s0_wready(c_wready),
    .s0_wlast(c_wlast),
    .s0_bvalid(c_bvalid),
    .s0_bready(c_bready),
    .s0_bresp(c_bresp),
    .s0_bid(c_bid),
    .s1_araddr(ext_araddr),
    .s1_arid(ext_arid),
    .s1_arlen(ext_arlen),
    .s1_arsize(ext_arsize),
    .s1_arburst(ext_arburst),
    .s1_arvalid(ext_arvalid),
    .s1_arready(ext_arready),
    .s1_rdata(ext_rdata),
    .s1_rvalid(ext_rvalid),
    .s1_rready(ext_rready),
    .s1_rlast(ext_rlast),
    .s1_rid(ext_rid),
    .s1_rresp(ext_rresp),
    .s1_awaddr(ext_awaddr),
    .s1_awid(ext_awid),
    .s1_awlen(ext_awlen),
    .s1_awsize(ext_awsize),
    .s1_awburst(ext_awburst),
    .s1_awvalid(ext_awvalid),
    .s1_awready(ext_awready),
    .s1_wdata(ext_wdata),
    .s1_wstrb(ext_wstrb),
    .s1_wvalid(ext_wvalid),
    .s1_wready(ext_wready),
    .s1_wlast(ext_wlast),
    .s1_bvalid(ext_bvalid),
    .s1_bready(ext_bready),
    .s1_bresp(ext_bresp),
    .s1_bid(ext_bid)
  );

  ysyx_23112027_clint u_clint (
    .clk(clock),
    .rst(reset),
    .s_araddr(c_araddr),
    .s_arid(c_arid),
    .s_arlen(c_arlen),
    .s_arsize(c_arsize),
    .s_arburst(c_arburst),
    .s_arvalid(c_arvalid),
    .s_arready(c_arready),
    .s_rdata(c_rdata),
    .s_rvalid(c_rvalid),
    .s_rready(c_rready),
    .s_rlast(c_rlast),
    .s_rid(c_rid),
    .s_awaddr(c_awaddr),
    .s_awid(c_awid),
    .s_awlen(c_awlen),
    .s_awsize(c_awsize),
    .s_awburst(c_awburst),
    .s_awvalid(c_awvalid),
    .s_awready(c_awready),
    .s_wdata(c_wdata),
    .s_wstrb(c_wstrb),
    .s_wvalid(c_wvalid),
    .s_wready(c_wready),
    .s_wlast(c_wlast),
    .s_bvalid(c_bvalid),
    .s_bready(c_bready),
    .s_bresp(c_bresp),
    .s_bid(c_bid)
  );

`ifdef VERILATOR
  wire perf_id_issue, perf_ex_issue, perf_commit, perf_trap;
  wire perf_raw_wait, perf_mem_wait, perf_redirect;
  wire [2:0] perf_id_class, perf_wb_class;
`endif

  ysyx_23112027_core core (
    .clk(clock), .reset(reset),
    .if_valid(instr_valid), .if_pc(pc), .if_inst(instruction), .if_fault(fetch_fault),
    .if_ready(instr_ready), .redirect(redirect), .redirect_pc(redirect_pc),
    .fence_i_commit(fence_i_commit),
    .mem_read(mem_read), .mem_write(mem_write), .mem_signed(mem_signed),
    .mem_width(mem_width), .mem_addr(mem_addr), .mem_wdata(mem_wdata),
    .mem_done(lsu_done), .mem_error(lsu_error), .mem_rdata(mem_rdata)
`ifdef VERILATOR
    , .perf_id_issue(perf_id_issue), .perf_ex_issue(perf_ex_issue)
    , .perf_commit(perf_commit), .perf_trap(perf_trap)
    , .perf_raw_wait(perf_raw_wait), .perf_mem_wait(perf_mem_wait)
    , .perf_redirect(perf_redirect)
    , .perf_id_class(perf_id_class), .perf_wb_class(perf_wb_class)
`endif
  );

  ysyx_23112027_lsu lsu (
    .clk(clock),
    .rst(reset),
    .addr(mem_addr),
    .wdata(mem_wdata),
    .mem_read(mem_read),
    .mem_write(mem_write),
    .mem_width(mem_width),
    .mem_signed(mem_signed),
    .instr_valid(mem_read || mem_write),
    .mem_rdata(mem_rdata),
    .lsu_done(lsu_done),
    .m_araddr(lsu_araddr),
    .m_arid(lsu_arid),
    .m_arlen(lsu_arlen),
    .m_arsize(lsu_arsize),
    .m_arburst(lsu_arburst),
    .m_arvalid(lsu_arvalid),
    .m_arready(lsu_arready),
    .m_rdata(lsu_rdata),
    .m_rvalid(lsu_rvalid),
    .m_rready(lsu_rready),
    .m_rlast(lsu_rlast),
    .m_rid(lsu_rid),
    .m_rresp(lsu_rresp),
    .m_awaddr(lsu_awaddr),
    .m_awid(lsu_awid),
    .m_awlen(lsu_awlen),
    .m_awsize(lsu_awsize),
    .m_awburst(lsu_awburst),
    .m_awvalid(lsu_awvalid),
    .m_awready(lsu_awready),
    .m_wdata(lsu_wdata),
    .m_wstrb(lsu_wstrb),
    .m_wvalid(lsu_wvalid),
    .m_wready(lsu_wready),
    .m_wlast(lsu_wlast),
    .m_bready(lsu_bready),
    .m_bvalid(lsu_bvalid),
    .m_bid(lsu_bid),
    .m_bresp(lsu_bresp),
    .access_error(lsu_error)
  );

`ifdef VERILATOR
  import "DPI-C" function void npc_perf_sample(
    input bit fetched, input bit fetch_pending,
    input bit icache_hit, input bit icache_miss, input bit icache_bypass,
    input bit ifu_arvalid, input bit ifu_arready, input int unsigned ifu_ar_beats,
    input bit ifu_r_beat,
    input bit decoded, input int unsigned decode_class, input bit executed,
    input bit committed, input int unsigned commit_class, input bit trap,
    input bit raw_wait, input bit mem_wait, input bit redirected,
    input bit load_data, input bit store_response,
    input bit lsu_request, input bit lsu_response
  );

  wire ifu_ar_fire = ifu_arvalid && ifu_arready;
  always @(posedge clock) begin
    if (!reset)
      npc_perf_sample(perf_fetched, perf_fetch_pending, perf_icache_hit,
                      perf_icache_miss, perf_icache_bypass,
                      ifu_arvalid, ifu_arready, ifu_ar_fire ? {24'b0, ifu_arlen} + 32'd1 : 32'd0,
                      ifu_rvalid && ifu_rready, perf_id_issue, {29'b0, perf_id_class}, perf_ex_issue,
                      perf_commit, {29'b0, perf_wb_class}, perf_trap,
                      perf_raw_wait, perf_mem_wait, perf_redirect,
                      lsu_rvalid && lsu_rready && lsu_rlast, lsu_bvalid && lsu_bready,
                      lsu_arvalid || lsu_awvalid || lsu_wvalid, lsu_rready || lsu_bready);
  end
`endif
endmodule

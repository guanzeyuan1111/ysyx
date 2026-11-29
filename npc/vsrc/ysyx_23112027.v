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
  import "DPI-C" function void ebreak(input int a0, input int pc);
  import "DPI-C" function void trace_inst(input int pc, input int inst, input int seq);
  import "DPI-C" function void axi_decerr(input int pc, input int addr);

  wire [31:0] instruction, pc, next_pc;
  wire  [3:0] rs1_addr, rs2_addr, rd_addr;
  wire [31:0] rs1_data, rs2_data;
  wire [31:0] rs1_val,  rs2_val;
  wire [31:0] imm;
  wire        reg_write, alu_src_imm, alu_src_pc;
  wire  [3:0] alu_op;
  wire        mem_read, mem_write, mem_signed;
  wire  [1:0] mem_width;
  wire  [1:0] wb_sel;
  wire  [2:0] br_type;
  wire        branch, jump, jal, br_taken;
  wire        is_ebreak, is_ecall, is_mret;
  wire        is_fence_i;
  wire [11:0] csr_addr;
  wire        csr_we, csr_rs;
  wire [31:0] alu_result, mem_rdata;
  wire [31:0] csr_rdata;
  wire [31:0] mtvec, mepc;
  wire [31:0] reg_wdata;
  wire  [3:0] reg_waddr;
  wire        reg_wen;
  wire [31:0] a0;

  wire        instr_valid;
  wire        lsu_done;
  wire        lsu_decerr;
  wire        is_mem = mem_read | mem_write;
  wire        commit_ok = instr_valid && (~is_mem || lsu_done);
  wire        rf_wen = reg_wen && commit_ok;
  wire        csr_we_eff = csr_we && instr_valid;
  wire        ecall_eff  = is_ecall && instr_valid;

  /* Sequence number of the dynamic instruction currently in execution;
   * incremented once per committed instruction so that software can tell
   * a re-evaluation/stall of the same instruction from a new execution
   * of the same static instruction (e.g. a self-loop). */
  reg [31:0] instr_seq;
  always @(posedge clock) begin
    if (reset) instr_seq <= 32'b0;
    else if (commit_ok) instr_seq <= instr_seq + 32'd1;
  end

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
  wire        ifu_decerr;
`ifdef VERILATOR
  wire        perf_fetched;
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
    .commit_ok(commit_ok),
    .fence_i_commit(commit_ok && is_fence_i),
    .next_pc(next_pc),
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
    .decerr(ifu_decerr)
`ifdef VERILATOR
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

  ysyx_23112027_regfile #(
    .ADDR_WIDTH(4),
    .DATA_WIDTH(32)
  ) rf (
    .clk(clock),
    .wdata(reg_wdata),
    .waddr(reg_waddr),
    .wen(rf_wen),
    .raddr1(rs1_addr),
    .raddr2(rs2_addr),
    .rdata1(rs1_data),
    .rdata2(rs2_data),
    .a0(a0)
  );

  ysyx_23112027_idu idu (
    .instruction(instruction),
    .rs1_addr(rs1_addr),
    .rs2_addr(rs2_addr),
    .rs1_data(rs1_data),
    .rs2_data(rs2_data),
    .rs1_val(rs1_val),
    .rs2_val(rs2_val),
    .imm(imm),
    .rd_addr(rd_addr),
    .reg_write(reg_write),
    .alu_op(alu_op),
    .alu_src_imm(alu_src_imm),
    .alu_src_pc(alu_src_pc),
    .mem_read(mem_read),
    .mem_write(mem_write),
    .mem_width(mem_width),
    .mem_signed(mem_signed),
    .wb_sel(wb_sel),
    .br_type(br_type),
    .branch(branch),
    .jump(jump),
    .jal(jal),
    .ebreak(is_ebreak),
    .ecall(is_ecall),
    .mret(is_mret),
    .fence_i(is_fence_i),
    .csr_addr(csr_addr),
    .csr_we(csr_we),
    .csr_rs(csr_rs)
`ifdef VERILATOR
    , .perf_decode_class(perf_decode_class)
`endif
  );

  ysyx_23112027_exu exu (
    .rs1_val(rs1_val),
    .rs2_val(rs2_val),
    .imm(imm),
    .pc(pc),
    .alu_op(alu_op),
    .alu_src_imm(alu_src_imm),
    .alu_src_pc(alu_src_pc),
    .branch(branch),
    .br_type(br_type),
    .alu_result(alu_result),
    .br_taken(br_taken)
  );

  ysyx_23112027_lsu lsu (
    .clk(clock),
    .rst(reset),
    .addr(alu_result),
    .wdata(rs2_val),
    .mem_read(mem_read),
    .mem_write(mem_write),
    .mem_width(mem_width),
    .mem_signed(mem_signed),
    .instr_valid(instr_valid),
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
    .decerr(lsu_decerr)
  );

  ysyx_23112027_wbu wbu (
    .alu_result(alu_result),
    .mem_rdata(mem_rdata),
    .csr_rdata(csr_rdata),
    .pc(pc),
    .reg_write(reg_write),
    .wb_sel(wb_sel),
    .br_taken(br_taken),
    .jump(jump),
    .jal(jal),
    .is_ecall(is_ecall),
    .is_mret(is_mret),
    .mtvec(mtvec),
    .mepc(mepc),
    .rd_addr(rd_addr),
    .reg_wdata(reg_wdata),
    .reg_waddr(reg_waddr),
    .reg_wen(reg_wen),
    .next_pc(next_pc)
  );

  ysyx_23112027_csr csr (
    .clk(clock),
    .rst(reset),
    .csr_addr(csr_addr),
    .rs1_val(rs1_val),
    .csr_we(csr_we_eff),
    .csr_rs(csr_rs),
    .pc(pc),
    .is_ecall(ecall_eff),
    .csr_rdata(csr_rdata),
    .mtvec(mtvec),
    .mepc(mepc)
  );

  always @(*) begin
    if (!reset) begin
      if (instr_valid) trace_inst(pc, instruction, instr_seq);
      if (instr_valid && lsu_decerr) axi_decerr(pc, alu_result);
      if (ifu_decerr) axi_decerr(pc, pc);
    end
  end

  // Stop after the terminating instruction's commit edge has been sampled.
  always @(posedge clock) begin
    if (!reset && commit_ok && is_ebreak) ebreak(a0, pc);
  end

`ifdef VERILATOR
  import "DPI-C" function void npc_perf_sample(
    input int unsigned ifu_phase, input bit decoded, input int unsigned decode_class,
    input bit executed, input bit load_data, input bit store_response,
    input bit lsu_request_phase, input bit lsu_response_phase,
    input bit committed, input bit icache_hit, input bit icache_miss,
    input bit icache_bypass, input int unsigned ifu_ar_beats,
    input bit ifu_r_beat
  );

  localparam [1:0] WB_ALU = 2'b00;
  wire [2:0] perf_decode_class;
  reg perf_prev_instr_valid;

  wire perf_decoded = instr_valid && !perf_prev_instr_valid;
  wire perf_load_data = lsu_rvalid && lsu_rready && lsu_rlast;
  wire perf_store_response = lsu_bvalid && lsu_bready;
  wire [31:0] perf_ifu_ar_beats = (ifu_arvalid && ifu_arready) ?
                                  {24'b0, ifu_arlen} + 32'd1 : 32'd0;
  wire perf_ifu_r_beat = ifu_rvalid && ifu_rready;
  // The LSU enters its response phase after AR, or after both AW and W for stores.
  wire perf_lsu_request_phase = lsu_arvalid || lsu_awvalid || lsu_wvalid;
  wire perf_lsu_response_phase = lsu_rready || lsu_bready;

  // Phase IDs match IfuPhase in csrc/perf.cpp. There is one phase per cycle.
  localparam [2:0] PERF_IFU_FETCHED = 3'd0,
                   PERF_IFU_AR_WAIT = 3'd1,
                   PERF_IFU_AR_ACCEPTED = 3'd2,
                   PERF_IFU_R_WAIT = 3'd3,
                   PERF_IFU_LSU_WAIT = 3'd4,
                   PERF_IFU_COMMIT = 3'd5,
                   PERF_IFU_UNCLASSIFIED = 3'd6;
  wire [2:0] perf_ifu_phase =
      perf_fetched ? PERF_IFU_FETCHED :
      ifu_arvalid  ? (ifu_arready ? PERF_IFU_AR_ACCEPTED : PERF_IFU_AR_WAIT) :
      ifu_rready  ? PERF_IFU_R_WAIT :
      commit_ok   ? PERF_IFU_COMMIT :
      (instr_valid && is_mem) ? PERF_IFU_LSU_WAIT :
                    PERF_IFU_UNCLASSIFIED;

  // EXU is combinational. Count its result when the core accepts it:
  // at the address handshake for memory, or at commit for ALU/control flow.
  wire perf_executed = (lsu_arvalid && lsu_arready) ||
                       (lsu_awvalid && lsu_awready) ||
                       (commit_ok && ((reg_write && wb_sel == WB_ALU) ||
                                      branch || jump || jal));

  always @(posedge clock) begin
    if (reset) begin
      perf_prev_instr_valid <= 1'b0;
    end else begin
      perf_prev_instr_valid <= instr_valid;
      npc_perf_sample({29'b0, perf_ifu_phase}, perf_decoded, {29'b0, perf_decode_class},
                      perf_executed, perf_load_data, perf_store_response,
                      perf_lsu_request_phase, perf_lsu_response_phase, commit_ok,
                      perf_icache_hit, perf_icache_miss, perf_icache_bypass,
                      perf_ifu_ar_beats, perf_ifu_r_beat);
    end
  end
`endif
endmodule

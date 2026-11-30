`ifndef NPC_ICACHE_LINES
`define NPC_ICACHE_LINES 16
`endif
`ifndef NPC_ICACHE_ENABLE
`define NPC_ICACHE_ENABLE 1
`endif
`ifndef NPC_ICACHE_BLOCK_BYTES
`define NPC_ICACHE_BLOCK_BYTES 16
`endif
`ifndef NPC_ICACHE_SDRAM_BURST
`define NPC_ICACHE_SDRAM_BURST 1
`endif

module ysyx_23112027_ifu #(
  parameter integer ICACHE_LINES = `NPC_ICACHE_LINES,
  parameter integer ICACHE_BLOCK_BYTES = `NPC_ICACHE_BLOCK_BYTES,
  parameter ICACHE_SDRAM_BURST = (`NPC_ICACHE_SDRAM_BURST != 0),
  parameter ICACHE_ENABLE = (`NPC_ICACHE_ENABLE != 0)
) (
  input  clk,
  input  rst,

  input         instr_ready,
  input         redirect,
  input         fence_i_commit,
  input  [31:0] redirect_pc,

  output [31:0] m_araddr,
  output  [3:0] m_arid,
  output  [7:0] m_arlen,
  output  [2:0] m_arsize,
  output  [1:0] m_arburst,
  output        m_arvalid,
  input         m_arready,
  input  [31:0] m_rdata,
  input         m_rvalid,
  output        m_rready,
  input         m_rlast,
  input   [3:0] m_rid,
  input   [1:0] m_rresp,

  output [31:0] pc,
  output [31:0] instruction,
  output        instr_valid,
  output [1:0]  fetch_fault
`ifdef VERILATOR
  , output      perf_waiting
  , output      perf_fetched
  , output      perf_icache_hit
  , output      perf_icache_miss
  , output      perf_icache_bypass
`endif
);
  localparam [31:0] RESET_PC = 32'h30000000;

  reg [31:0] fetch_pc, pending_pc;
  reg        pending, discard_pending, invalidate_pending;
  reg [31:0] pc_reg, instr_reg;
  reg [1:0]  fault_reg;
  reg        valid;

  assign pc          = pc_reg;
  assign instruction = instr_reg;
  assign instr_valid = valid;
  assign fetch_fault = fault_reg;

  wire consume = valid && instr_ready;
  wire issue = !rst && !redirect && !invalidate_pending && !pending &&
               (!valid || consume);
  wire misaligned = issue && (fetch_pc[1:0] != 2'b00);
  // The SoC maps executable memory separately from MMIO. Speculative fetch
  // must never read a peripheral register or consume its side effects.
  wire executable = fetch_pc[31:28] == 4'h3 ||   // Flash XIP
                    fetch_pc[31:25] == 7'h50 ||  // SDRAM
                    fetch_pc[31:22] == 10'h200 || // PSRAM
                    fetch_pc[31:13] == 19'h07800 || // SRAM
                    fetch_pc[31:12] == 20'h20000;   // MROM
  wire local_fault = misaligned || (issue && !executable);
  wire req_valid = issue && !local_fault;
  wire req_ready;
  wire req_fire = req_valid && req_ready;
  wire resp_valid;
  wire [31:0] resp_data;
  wire [1:0] resp_code;

  // A request reserves the output slot until its response comes back.
  // Redirects leave accepted AXI traffic intact, including cache refills.
  wire fetch_done = !rst && resp_valid;
  wire invalidate = (fence_i_commit || invalidate_pending) && (!pending || fetch_done);
`ifdef VERILATOR
  assign perf_waiting = pending;
  assign perf_fetched = fetch_done;
`endif

  ysyx_23112027_icache #(
    .LINE_COUNT(ICACHE_LINES),
    .BLOCK_BYTES(ICACHE_BLOCK_BYTES),
    .SDRAM_BURST(ICACHE_SDRAM_BURST),
    .ENABLE(ICACHE_ENABLE)
  ) icache (
    .clk(clk),
    .rst(rst),
    .invalidate(invalidate),
    .req_valid(req_valid),
    .req_ready(req_ready),
    .req_addr(fetch_pc),
    .resp_valid(resp_valid),
    .resp_ready(1'b1),
    .resp_data(resp_data),
    .resp_code(resp_code),
    .m_araddr(m_araddr),
    .m_arid(m_arid),
    .m_arlen(m_arlen),
    .m_arsize(m_arsize),
    .m_arburst(m_arburst),
    .m_arvalid(m_arvalid),
    .m_arready(m_arready),
    .m_rdata(m_rdata),
    .m_rvalid(m_rvalid),
    .m_rready(m_rready),
    .m_rlast(m_rlast),
    .m_rresp(m_rresp)
`ifdef VERILATOR
    , .perf_hit(perf_icache_hit)
    , .perf_miss(perf_icache_miss)
    , .perf_bypass(perf_icache_bypass)
`endif
  );

  always @(posedge clk) begin
    if (rst) begin
      fetch_pc <= RESET_PC;
      pending <= 1'b0;
      discard_pending <= 1'b0;
      invalidate_pending <= 1'b0;
      valid <= 1'b0;
    end else begin
      if (consume) valid <= 1'b0;

      if (req_fire || local_fault) fetch_pc <= fetch_pc + 32'd4;
      if (req_fire && !fetch_done) begin
        pending <= 1'b1;
        pending_pc <= fetch_pc;
      end
      if (fetch_done) begin
        pending <= 1'b0;
        discard_pending <= 1'b0;
        if (!discard_pending) begin
          pc_reg <= pending ? pending_pc : fetch_pc;
          instr_reg <= resp_data;
          fault_reg <= resp_code[1] ? 2'd2 : 2'd0;
          valid <= 1'b1;
        end
      end
      if (local_fault) begin
        pc_reg <= fetch_pc;
        instr_reg <= 32'b0;
        fault_reg <= misaligned ? 2'd1 : 2'd2;
        valid <= 1'b1;
      end

      if (invalidate) invalidate_pending <= 1'b0;
      else if (fence_i_commit) invalidate_pending <= 1'b1;

      if (redirect) begin
        fetch_pc <= redirect_pc;
        valid <= 1'b0;
        if (pending && !fetch_done) discard_pending <= 1'b1;
      end
    end
  end
endmodule

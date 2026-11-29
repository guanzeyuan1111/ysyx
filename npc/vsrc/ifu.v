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

  input  commit_ok,
  input  fence_i_commit,
  input  [31:0] next_pc,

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
  output        decerr
`ifdef VERILATOR
  , output      perf_fetched
  , output      perf_icache_hit
  , output      perf_icache_miss
  , output      perf_icache_bypass
`endif
);
  localparam S_FETCH  = 2'd0;
  localparam S_WAIT_R = 2'd1;
  localparam S_EXEC   = 2'd2;
  localparam [31:0] RESET_PC = 32'h30000000;

  reg [1:0]  state;
  reg [31:0] pc_reg;
  reg [31:0] instr_reg;

  assign pc          = pc_reg;
  assign instruction = instr_reg;
  assign instr_valid = (state == S_EXEC);

  wire req_valid = !rst && (state == S_FETCH);
  wire req_ready;
  wire resp_valid;
  wire resp_ready = !rst && ((state == S_FETCH) || (state == S_WAIT_R));
  wire [31:0] resp_data;
  wire [1:0] resp_code;
  wire fetch_done = resp_valid && resp_ready;

  assign decerr = fetch_done && (resp_code == 2'b11);
`ifdef VERILATOR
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
    .invalidate(fence_i_commit),
    .req_valid(req_valid),
    .req_ready(req_ready),
    .req_addr(pc_reg),
    .resp_valid(resp_valid),
    .resp_ready(resp_ready),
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
      state     <= S_FETCH;
      pc_reg    <= RESET_PC;
      instr_reg <= 32'b0;
    end else if (fetch_done) begin
      instr_reg <= resp_data;
      state <= S_EXEC;
    end else begin
      case (state)
        S_FETCH: begin
          if (req_valid && req_ready) state <= S_WAIT_R;
        end
        S_WAIT_R: begin end
        S_EXEC: begin
          if (commit_ok) begin
            pc_reg <= next_pc;
            state  <= S_FETCH;
          end
        end
        default: state <= S_FETCH;
      endcase
    end
  end
endmodule

module ysyx_23112027_icache #(
  parameter integer LINE_COUNT = 16,
  parameter ENABLE = 1'b1
) (
  input         clk,
  input         rst,

  input         req_valid,
  output        req_ready,
  input  [31:0] req_addr,
  output        resp_valid,
  input         resp_ready,
  output [31:0] resp_data,
  output  [1:0] resp_code,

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
  input   [1:0] m_rresp
`ifdef VERILATOR
  , output      perf_hit
  , output      perf_miss
  , output      perf_bypass
`endif
);
  localparam [1:0] S_IDLE = 2'd0, S_SEND_AR = 2'd1, S_WAIT_R = 2'd2;
  localparam integer INDEX_BITS = $clog2(LINE_COUNT);
  localparam integer INDEX_WIDTH = (INDEX_BITS == 0) ? 1 : INDEX_BITS;
  localparam integer TAG_WIDTH = 30 - INDEX_BITS;

  reg [1:0] state;
  reg [31:0] pending_addr;
  reg        pending_cacheable;
  reg [LINE_COUNT-1:0] valid;
  reg [TAG_WIDTH-1:0] tags [0:LINE_COUNT-1];
  reg [31:0] data [0:LINE_COUNT-1];

  // Match the SoC's XIP Flash and SDRAM address windows.
  wire cacheable = ENABLE && (req_addr[1:0] == 2'b00) &&
                   ((req_addr[31:28] == 4'h3) || (req_addr[31:25] == 7'h50));
  wire [31:0] lookup_addr = (state == S_IDLE) ? req_addr : pending_addr;
  wire [INDEX_WIDTH-1:0] index = (INDEX_BITS == 0) ? {INDEX_WIDTH{1'b0}} :
                                                  lookup_addr[2 +: INDEX_WIDTH];
  wire [TAG_WIDTH-1:0] tag = lookup_addr[31:2 + INDEX_BITS];
  wire hit = cacheable && valid[index] && (tags[index] == tag);
  wire idle = !rst && (state == S_IDLE);
  wire wait_r = !rst && (state == S_WAIT_R);
  wire hit_reply = idle && req_valid && hit;

  // A hit is consumed in the same cycle as its request.
  assign req_ready  = idle && (!hit || resp_ready);
  assign resp_valid = hit_reply || (wait_r && m_rvalid && m_rlast);
  assign resp_data  = hit_reply ? data[index] : m_rdata;
  assign resp_code  = hit_reply ? 2'b00 : m_rresp;

  assign m_arid    = 4'd0;
  assign m_arlen   = 8'd0;
  assign m_arsize  = 3'd2;
  assign m_arburst = 2'b01;
  assign m_araddr  = lookup_addr;
  // Start the AXI read on the request cycle if the bus is ready.
  assign m_arvalid = !rst && ((state == S_SEND_AR) || (idle && req_valid && !hit));
  assign m_rready  = wait_r && resp_ready;

  wire req_fire = req_valid && req_ready;
  wire resp_fire = resp_valid && resp_ready;

`ifdef VERILATOR
  assign perf_hit    = req_fire && hit;
  assign perf_miss   = req_fire && cacheable && !hit;
  assign perf_bypass = req_fire && !cacheable;
`endif

  always @(posedge clk) begin
    if (rst) begin
      state <= S_IDLE;
      pending_addr <= 32'b0;
      pending_cacheable <= 1'b0;
      valid <= {LINE_COUNT{1'b0}};
    end else begin
      case (state)
        S_IDLE: begin
          if (req_fire && !hit) begin
            pending_addr <= req_addr;
            pending_cacheable <= cacheable;
            state <= m_arready ? S_WAIT_R : S_SEND_AR;
          end
        end
        S_SEND_AR: begin
          if (m_arready) state <= S_WAIT_R;
        end
        S_WAIT_R: begin
          if (resp_fire) begin
            if (pending_cacheable && (m_rresp == 2'b00)) begin
              valid[index] <= 1'b1;
              tags[index] <= tag;
              data[index] <= m_rdata;
            end
            state <= S_IDLE;
          end
        end
        default: state <= S_IDLE;
      endcase
    end
  end
endmodule

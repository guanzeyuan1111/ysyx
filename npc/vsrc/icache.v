module ysyx_23112027_icache #(
  parameter integer LINE_COUNT = 16,
  parameter integer BLOCK_BYTES = 16,
  parameter SDRAM_BURST = 1'b1,
  parameter ENABLE = 1'b1
) (
  input         clk,
  input         rst,
  input         invalidate,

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
  localparam integer OFFSET_BITS = $clog2(BLOCK_BYTES);
  localparam integer TAG_WIDTH = 32 - OFFSET_BITS - INDEX_BITS;
  localparam integer WORDS = BLOCK_BYTES / 4;
  localparam integer WORD_BITS = OFFSET_BITS - 2;
  localparam integer WORD_INDEX_WIDTH = (WORD_BITS == 0) ? 1 : WORD_BITS;
  localparam [WORD_INDEX_WIDTH-1:0] LAST_WORD =
      (WORDS == 1) ? {WORD_INDEX_WIDTH{1'b0}} : {WORD_INDEX_WIDTH{1'b1}};
  localparam [7:0] BURST_LEN = WORDS[7:0] - 8'd1;

  if (BLOCK_BYTES != 4 && BLOCK_BYTES != 8 && BLOCK_BYTES != 16 && BLOCK_BYTES != 32) begin
    initial $fatal(1, "I-cache block size must be 4, 8, 16, or 32 bytes");
  end

  reg [1:0] state;
  reg [31:0] pending_addr;
  reg        pending_cacheable;
  reg        pending_burst;
  reg [WORD_INDEX_WIDTH-1:0] refill_word;
  reg [1:0] refill_code;
  reg [BLOCK_BYTES*8-1:0] refill_data;
  reg [LINE_COUNT-1:0] valid;
  reg [TAG_WIDTH-1:0] tags [0:LINE_COUNT-1];
  reg [BLOCK_BYTES*8-1:0] data [0:LINE_COUNT-1];

  // Match the SoC's XIP Flash and SDRAM address windows.
  wire req_in_sdram = req_addr[31:25] == 7'h50;
  wire cacheable = ENABLE && (req_addr[1:0] == 2'b00) &&
                   ((req_addr[31:28] == 4'h3) || req_in_sdram);
  wire req_burst = SDRAM_BURST && cacheable && req_in_sdram && (WORDS > 1);
  wire [31:0] lookup_addr = (state == S_IDLE) ? req_addr : pending_addr;
  wire [INDEX_WIDTH-1:0] index = (INDEX_BITS == 0) ? {INDEX_WIDTH{1'b0}} :
                                                  lookup_addr[OFFSET_BITS +: INDEX_WIDTH];
  wire [TAG_WIDTH-1:0] tag = lookup_addr[31:OFFSET_BITS + INDEX_BITS];
  wire [WORD_INDEX_WIDTH-1:0] lookup_word = (WORDS == 1) ? {WORD_INDEX_WIDTH{1'b0}} :
                                                         lookup_addr[2 +: WORD_INDEX_WIDTH];
  wire [31:0] block_base = {lookup_addr[31:OFFSET_BITS], {OFFSET_BITS{1'b0}}};
  wire hit = cacheable && valid[index] && (tags[index] == tag);
  wire idle = !rst && (state == S_IDLE);
  wire wait_r = !rst && (state == S_WAIT_R);
  wire hit_reply = idle && req_valid && hit;
  wire last_word = refill_word == LAST_WORD;
  wire final_reply = wait_r && m_rlast && (!pending_cacheable || pending_burst || last_word);
  // Preserve bus errors from any beat and reject a burst with the wrong length.
  wire bad_burst_length = pending_burst && (last_word != m_rlast);
  wire [1:0] bus_code = (m_rresp > refill_code) ? m_rresp : refill_code;
  wire [1:0] line_code = (bad_burst_length && (bus_code < 2'b10)) ? 2'b10 : bus_code;
  reg [BLOCK_BYTES*8-1:0] filled_line;
  always @(*) begin
    filled_line = refill_data;
    filled_line[refill_word * 32 +: 32] = m_rdata;
  end

  // A hit is consumed in the same cycle as its request.
  assign req_ready  = idle && (!hit || resp_ready);
  assign resp_valid = hit_reply || (final_reply && m_rvalid);
  assign resp_data  = hit_reply ? data[index][lookup_word * 32 +: 32] :
                      pending_cacheable ? filled_line[lookup_word * 32 +: 32] : m_rdata;
  assign resp_code  = hit_reply ? 2'b00 : line_code;

  wire ar_cacheable = (state == S_IDLE) ? cacheable : pending_cacheable;
  wire ar_burst = (state == S_IDLE) ? req_burst : pending_burst;
  wire [31:0] word_offset = {{(30-WORD_INDEX_WIDTH){1'b0}}, refill_word, 2'b00};
  assign m_arid    = 4'd0;
  assign m_arlen   = ar_burst ? BURST_LEN : 8'd0;
  assign m_arsize  = 3'd2;
  assign m_arburst = 2'b01;
  // Flash and optional serial SDRAM refills issue one word request at a time.
  assign m_araddr  = !ar_cacheable ? lookup_addr :
                     block_base | (((state == S_IDLE) || ar_burst) ? 32'b0 : word_offset);
  // Start the AXI read on the request cycle if the bus is ready.
  assign m_arvalid = !rst && ((state == S_SEND_AR) || (idle && req_valid && !hit));
  assign m_rready  = wait_r && (!final_reply || resp_ready);

  wire req_fire = req_valid && req_ready;
  wire read_fire = m_rvalid && m_rready;

`ifdef VERILATOR
  assign perf_hit    = req_fire && hit;
  assign perf_miss   = req_fire && cacheable && !hit;
  assign perf_bypass = req_fire && !cacheable;
`endif

  always @(posedge clk) begin
    // FENCE.I commits while the IFU is executing, with no refill in flight.
    if (rst || invalidate) begin
      state <= S_IDLE;
      pending_addr <= 32'b0;
      pending_cacheable <= 1'b0;
      pending_burst <= 1'b0;
      refill_word <= {WORD_INDEX_WIDTH{1'b0}};
      refill_code <= 2'b00;
      valid <= {LINE_COUNT{1'b0}};
    end else begin
      case (state)
        S_IDLE: begin
          if (req_fire && !hit) begin
            pending_addr <= req_addr;
            pending_cacheable <= cacheable;
            pending_burst <= req_burst;
            refill_word <= {WORD_INDEX_WIDTH{1'b0}};
            refill_code <= 2'b00;
            state <= m_arready ? S_WAIT_R : S_SEND_AR;
          end
        end
        S_SEND_AR: begin
          if (m_arready) state <= S_WAIT_R;
        end
        S_WAIT_R: begin
          if (read_fire) begin
            if (final_reply) begin
              if (pending_cacheable && (line_code == 2'b00)) begin
                valid[index] <= 1'b1;
                tags[index] <= tag;
                data[index] <= filled_line;
              end
              state <= S_IDLE;
            end else begin
              refill_data[refill_word * 32 +: 32] <= m_rdata;
              refill_code <= line_code;
              if (!last_word) refill_word <= refill_word + 1'b1;
              if (m_rlast) state <= S_SEND_AR;
            end
          end
        end
        default: state <= S_IDLE;
      endcase
    end
  end
endmodule

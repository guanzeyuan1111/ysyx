module ysyx_23112027_lsu (
  input  clk,
  input  rst,

  input  [31:0] addr,
  input  [31:0] wdata,
  input         mem_read,
  input         mem_write,
  input   [1:0] mem_width,
  input         mem_signed,
  input         instr_valid,

  output [31:0] mem_rdata,
  output        lsu_done,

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

  output [31:0] m_awaddr,
  output  [3:0] m_awid,
  output  [7:0] m_awlen,
  output  [2:0] m_awsize,
  output  [1:0] m_awburst,
  output        m_awvalid,
  input         m_awready,
  output [31:0] m_wdata,
  output  [3:0] m_wstrb,
  output        m_wvalid,
  input         m_wready,
  output        m_wlast,
  output        m_bready,
  input         m_bvalid,
  input   [3:0] m_bid,
  input   [1:0] m_bresp,

  output        decerr
);
  localparam S_IDLE   = 2'd0;
  localparam S_R_WAIT = 2'd1;
  localparam S_B_WAIT = 2'd2;

  reg [1:0] state;
  reg       aw_done, w_done;

  wire req_active = instr_valid && (mem_read || mem_write);

  assign m_arid    = 4'd1;
  assign m_arlen   = 8'd0;
  assign m_arsize  = {1'b0, mem_width};
  assign m_arburst = 2'b01;
  assign m_arvalid = ~rst && (state == S_IDLE) && req_active && mem_read;
  assign m_araddr  = addr;
  assign m_rready  = (state == S_R_WAIT);

  assign m_awid    = 4'd1;
  assign m_awlen   = 8'd0;
  assign m_awsize  = {1'b0, mem_width};
  assign m_awburst = 2'b01;
  assign m_awvalid = ~rst && (state == S_IDLE) && req_active && mem_write && ~aw_done;
  assign m_awaddr  = addr;
  assign m_wvalid  = ~rst && (state == S_IDLE) && req_active && mem_write && ~w_done;
  assign m_wlast   = m_wvalid;
  assign m_bready  = (state == S_B_WAIT);

  reg [31:0] wdata_lane;
  reg  [3:0] wstrb_lane;
  always @(*) begin
    wdata_lane = 32'b0;
    wstrb_lane = 4'b0000;
    case (mem_width)
      2'b00: begin
        case (addr[1:0])
          2'b00: begin wdata_lane = {24'b0, wdata[7:0]}; wstrb_lane = 4'b0001; end
          2'b01: begin wdata_lane = {16'b0, wdata[7:0], 8'b0}; wstrb_lane = 4'b0010; end
          2'b10: begin wdata_lane = {8'b0, wdata[7:0], 16'b0}; wstrb_lane = 4'b0100; end
          default: begin wdata_lane = {wdata[7:0], 24'b0}; wstrb_lane = 4'b1000; end
        endcase
      end
      2'b01: begin
        if (addr[1]) begin
          wdata_lane = {wdata[15:0], 16'b0};
          wstrb_lane = 4'b1100;
        end else begin
          wdata_lane = {16'b0, wdata[15:0]};
          wstrb_lane = 4'b0011;
        end
      end
      default: begin
        wdata_lane = wdata;
        wstrb_lane = 4'b1111;
      end
    endcase
  end

  assign m_wdata = wdata_lane;
  assign m_wstrb = wstrb_lane;

  reg [31:0] rdata_out;
  always @(*) begin
    rdata_out = 32'b0;
    case (mem_width)
      2'b00: begin
        case (addr[1:0])
          2'b00: rdata_out = {{24{mem_signed & m_rdata[7]}},  m_rdata[7:0]};
          2'b01: rdata_out = {{24{mem_signed & m_rdata[15]}}, m_rdata[15:8]};
          2'b10: rdata_out = {{24{mem_signed & m_rdata[23]}}, m_rdata[23:16]};
          default: rdata_out = {{24{mem_signed & m_rdata[31]}}, m_rdata[31:24]};
        endcase
      end
      2'b01: begin
        if (addr[1])
          rdata_out = {{16{mem_signed & m_rdata[31]}}, m_rdata[31:16]};
        else
          rdata_out = {{16{mem_signed & m_rdata[15]}}, m_rdata[15:0]};
      end
      default: rdata_out = m_rdata;
    endcase
  end

  assign mem_rdata = rdata_out;

  assign lsu_done = ((state == S_R_WAIT) && m_rvalid && m_rlast) ||
                    ((state == S_B_WAIT) && m_bvalid);

  assign decerr = ((state == S_R_WAIT) && m_rvalid && m_rlast && (m_rresp == 2'b11)) ||
                  ((state == S_B_WAIT) && m_bvalid && (m_bresp == 2'b11));

  always @(posedge clk) begin
    if (rst) begin
      state   <= S_IDLE;
      aw_done <= 1'b0;
      w_done  <= 1'b0;
    end else begin
      case (state)
        S_IDLE: begin
          if (req_active && mem_read && m_arready) begin
            state <= S_R_WAIT;
          end else if (req_active && mem_write) begin
            if ((aw_done || (m_awvalid && m_awready)) &&
                (w_done  || (m_wvalid  && m_wready))) begin
              aw_done <= 1'b0;
              w_done  <= 1'b0;
              state   <= S_B_WAIT;
            end else begin
              if (m_awvalid && m_awready) aw_done <= 1'b1;
              if (m_wvalid && m_wready)   w_done  <= 1'b1;
            end
          end
        end
        S_R_WAIT: begin
          if (m_rvalid && m_rlast) state <= S_IDLE;
        end
        S_B_WAIT: begin
          if (m_bvalid && m_bready) state <= S_IDLE;
        end
        default: state <= S_IDLE;
      endcase
    end
  end
endmodule

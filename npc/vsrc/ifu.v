module ysyx_23112027_ifu (
  input  clk,
  input  rst,

  input  commit_ok,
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

  assign m_arid    = 4'd0;
  assign m_arlen   = 8'd0;
  assign m_arsize  = 3'd2;
  assign m_arburst = 2'b01;
  assign m_arvalid = ~rst && (state == S_FETCH);
  assign m_araddr  = pc_reg;
  assign m_rready  = (state == S_WAIT_R);

  assign decerr = (state == S_WAIT_R) && m_rvalid && m_rlast && (m_rresp == 2'b11);

  always @(posedge clk) begin
    if (rst) begin
      state     <= S_FETCH;
      pc_reg    <= RESET_PC;
      instr_reg <= 32'b0;
    end else begin
      case (state)
        S_FETCH: begin
          if (m_arvalid && m_arready) state <= S_WAIT_R;
        end
        S_WAIT_R: begin
          if (m_rvalid && m_rready && m_rlast) begin
            instr_reg <= m_rdata;
            state     <= S_EXEC;
          end
        end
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

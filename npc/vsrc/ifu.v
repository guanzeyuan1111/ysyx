module IFU (
  input  clk,
  input  rst,

  input  commit_ok,
  input  [31:0] next_pc,

  output [31:0] m_araddr,
  output        m_arvalid,
  input         m_arready,
  input  [31:0] m_rdata,
  input         m_rvalid,
  output        m_rready,

  output [31:0] pc,
  output [31:0] instruction,
  output        instr_valid
);
  localparam S_FETCH  = 2'd0;
  localparam S_WAIT_R = 2'd1;
  localparam S_EXEC   = 2'd2;

  reg [1:0]  state;
  reg [31:0] pc_reg;
  reg [31:0] instr_reg;

  assign pc          = pc_reg;
  assign instruction = instr_reg;
  assign instr_valid = (state == S_EXEC);

  assign m_arvalid = (state == S_FETCH);
  assign m_araddr  = pc_reg;
  assign m_rready  = (state == S_WAIT_R);

  always @(posedge clk) begin
    if (rst) begin
      state     <= S_FETCH;
      pc_reg    <= 32'h80000000;
      instr_reg <= 32'b0;
    end else begin
      case (state)
        S_FETCH: begin
          if (m_arvalid && m_arready) state <= S_WAIT_R;
        end
        S_WAIT_R: begin
          if (m_rvalid && m_rready) begin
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

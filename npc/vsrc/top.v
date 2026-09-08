module top (
  input  clk,
  input  rst
);
  import "DPI-C" function void ebreak(input int a0, input int pc);
  import "DPI-C" function void trace_inst(input int pc, input int inst);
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

  wire [31:0] ifu_araddr;
  wire        ifu_arvalid, ifu_arready;
  wire [31:0] ifu_rdata;
  wire        ifu_rvalid, ifu_rready;
  wire  [1:0] ifu_rresp;

  wire [31:0] lsu_araddr;
  wire        lsu_arvalid, lsu_arready;
  wire [31:0] lsu_rdata;
  wire        lsu_rvalid, lsu_rready;
  wire  [1:0] lsu_rresp;
  wire [31:0] lsu_awaddr;
  wire        lsu_awvalid, lsu_awready;
  wire [31:0] lsu_wdata;
  wire  [3:0] lsu_wstrb;
  wire        lsu_wvalid, lsu_wready;
  wire        lsu_bvalid, lsu_bready;
  wire  [1:0] lsu_bresp;

  wire [31:0] bus_araddr;
  wire        bus_arvalid, bus_arready;
  wire [31:0] bus_rdata;
  wire        bus_rvalid, bus_rready;
  wire        bus_ar_ifetch;
  wire [31:0] bus_awaddr;
  wire        bus_awvalid, bus_awready;
  wire [31:0] bus_wdata;
  wire  [3:0] bus_wstrb;
  wire        bus_wvalid, bus_wready;
  wire        bus_bvalid, bus_bready;
  wire  [1:0] bus_bresp;

  wire [31:0] u_araddr;
  wire        u_arvalid, u_arready;
  wire [31:0] u_rdata;
  wire        u_rvalid, u_rready;
  wire [31:0] u_awaddr;
  wire        u_awvalid, u_awready;
  wire [31:0] u_wdata;
  wire  [3:0] u_wstrb;
  wire        u_wvalid, u_wready;
  wire        u_bvalid, u_bready;
  wire  [1:0] u_bresp;

  wire [31:0] c_araddr;
  wire        c_arvalid, c_arready;
  wire [31:0] c_rdata;
  wire        c_rvalid, c_rready;
  wire [31:0] c_awaddr;
  wire        c_awvalid, c_awready;
  wire [31:0] c_wdata;
  wire  [3:0] c_wstrb;
  wire        c_wvalid, c_wready;
  wire        c_bvalid, c_bready;
  wire  [1:0] c_bresp;

  IFU ifu (
    .clk(clk),
    .rst(rst),
    .commit_ok(commit_ok),
    .next_pc(next_pc),
    .m_araddr(ifu_araddr),
    .m_arvalid(ifu_arvalid),
    .m_arready(ifu_arready),
    .m_rdata(ifu_rdata),
    .m_rvalid(ifu_rvalid),
    .m_rready(ifu_rready),
    .pc(pc),
    .instruction(instruction),
    .instr_valid(instr_valid)
  );

  xbar u_xbar (
    .clk(clk),
    .rst(rst),
    .m0_araddr(ifu_araddr),
    .m0_arvalid(ifu_arvalid),
    .m0_arready(ifu_arready),
    .m0_rdata(ifu_rdata),
    .m0_rvalid(ifu_rvalid),
    .m0_rready(ifu_rready),
    .m1_araddr(lsu_araddr),
    .m1_arvalid(lsu_arvalid),
    .m1_arready(lsu_arready),
    .m1_rdata(lsu_rdata),
    .m1_rvalid(lsu_rvalid),
    .m1_rready(lsu_rready),
    .m1_awaddr(lsu_awaddr),
    .m1_awvalid(lsu_awvalid),
    .m1_awready(lsu_awready),
    .m1_wdata(lsu_wdata),
    .m1_wstrb(lsu_wstrb),
    .m1_wvalid(lsu_wvalid),
    .m1_wready(lsu_wready),
    .m1_bvalid(lsu_bvalid),
    .m1_bready(lsu_bready),
    .m1_bresp(lsu_bresp),
    .m0_rresp(ifu_rresp),
    .m1_rresp(lsu_rresp),
    .s0_araddr(bus_araddr),
    .s0_arvalid(bus_arvalid),
    .s0_arready(bus_arready),
    .s0_rdata(bus_rdata),
    .s0_rvalid(bus_rvalid),
    .s0_rready(bus_rready),
    .s0_ar_ifetch(bus_ar_ifetch),
    .s0_awaddr(bus_awaddr),
    .s0_awvalid(bus_awvalid),
    .s0_awready(bus_awready),
    .s0_wdata(bus_wdata),
    .s0_wstrb(bus_wstrb),
    .s0_wvalid(bus_wvalid),
    .s0_wready(bus_wready),
    .s0_bvalid(bus_bvalid),
    .s0_bready(bus_bready),
    .s0_bresp(bus_bresp),
    .s1_araddr(u_araddr),
    .s1_arvalid(u_arvalid),
    .s1_arready(u_arready),
    .s1_rdata(u_rdata),
    .s1_rvalid(u_rvalid),
    .s1_rready(u_rready),
    .s1_awaddr(u_awaddr),
    .s1_awvalid(u_awvalid),
    .s1_awready(u_awready),
    .s1_wdata(u_wdata),
    .s1_wstrb(u_wstrb),
    .s1_wvalid(u_wvalid),
    .s1_wready(u_wready),
    .s1_bvalid(u_bvalid),
    .s1_bready(u_bready),
    .s1_bresp(u_bresp),
    .s2_araddr(c_araddr),
    .s2_arvalid(c_arvalid),
    .s2_arready(c_arready),
    .s2_rdata(c_rdata),
    .s2_rvalid(c_rvalid),
    .s2_rready(c_rready),
    .s2_awaddr(c_awaddr),
    .s2_awvalid(c_awvalid),
    .s2_awready(c_awready),
    .s2_wdata(c_wdata),
    .s2_wstrb(c_wstrb),
    .s2_wvalid(c_wvalid),
    .s2_wready(c_wready),
    .s2_bvalid(c_bvalid),
    .s2_bready(c_bready),
    .s2_bresp(c_bresp)
  );

  mem u_mem (
    .clk(clk),
    .rst(rst),
    .s_araddr(bus_araddr),
    .s_arvalid(bus_arvalid),
    .s_arready(bus_arready),
    .s_rdata(bus_rdata),
    .s_rvalid(bus_rvalid),
    .s_rready(bus_rready),
    .s_ar_ifetch(bus_ar_ifetch),
    .s_awaddr(bus_awaddr),
    .s_awvalid(bus_awvalid),
    .s_awready(bus_awready),
    .s_wdata(bus_wdata),
    .s_wstrb(bus_wstrb),
    .s_wvalid(bus_wvalid),
    .s_wready(bus_wready),
    .s_bvalid(bus_bvalid),
    .s_bready(bus_bready),
    .s_bresp(bus_bresp)
  );

  uart u_uart (
    .clk(clk),
    .rst(rst),
    .s_araddr(u_araddr),
    .s_arvalid(u_arvalid),
    .s_arready(u_arready),
    .s_rdata(u_rdata),
    .s_rvalid(u_rvalid),
    .s_rready(u_rready),
    .s_awaddr(u_awaddr),
    .s_awvalid(u_awvalid),
    .s_awready(u_awready),
    .s_wdata(u_wdata),
    .s_wstrb(u_wstrb),
    .s_wvalid(u_wvalid),
    .s_wready(u_wready),
    .s_bvalid(u_bvalid),
    .s_bready(u_bready),
    .s_bresp(u_bresp)
  );

  clint u_clint (
    .clk(clk),
    .rst(rst),
    .s_araddr(c_araddr),
    .s_arvalid(c_arvalid),
    .s_arready(c_arready),
    .s_rdata(c_rdata),
    .s_rvalid(c_rvalid),
    .s_rready(c_rready),
    .s_awaddr(c_awaddr),
    .s_awvalid(c_awvalid),
    .s_awready(c_awready),
    .s_wdata(c_wdata),
    .s_wstrb(c_wstrb),
    .s_wvalid(c_wvalid),
    .s_wready(c_wready),
    .s_bvalid(c_bvalid),
    .s_bready(c_bready),
    .s_bresp(c_bresp)
  );

  RegisterFile #(
    .ADDR_WIDTH(4),
    .DATA_WIDTH(32)
  ) rf (
    .clk(clk),
    .wdata(reg_wdata),
    .waddr(reg_waddr),
    .wen(rf_wen),
    .raddr1(rs1_addr),
    .raddr2(rs2_addr),
    .rdata1(rs1_data),
    .rdata2(rs2_data),
    .a0(a0)
  );

  IDU idu (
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
    .csr_addr(csr_addr),
    .csr_we(csr_we),
    .csr_rs(csr_rs)
  );

  EXU exu (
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

  LSU lsu (
    .clk(clk),
    .rst(rst),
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
    .m_arvalid(lsu_arvalid),
    .m_arready(lsu_arready),
    .m_rdata(lsu_rdata),
    .m_rvalid(lsu_rvalid),
    .m_rready(lsu_rready),
    .m_awaddr(lsu_awaddr),
    .m_awvalid(lsu_awvalid),
    .m_awready(lsu_awready),
    .m_wdata(lsu_wdata),
    .m_wstrb(lsu_wstrb),
    .m_wvalid(lsu_wvalid),
    .m_wready(lsu_wready),
    .m_bready(lsu_bready),
    .m_bvalid(lsu_bvalid),
    .m_rresp(lsu_rresp),
    .m_bresp(lsu_bresp),
    .decerr(lsu_decerr)
  );

  WBU wbu (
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

  CSR csr (
    .clk(clk),
    .rst(rst),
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
    if (!rst) begin
      if (instr_valid) begin
        trace_inst(pc, instruction);
        if (is_ebreak) ebreak(a0, pc);
      end
      if (instr_valid && lsu_decerr) axi_decerr(pc, alu_result);
    end
  end
endmodule

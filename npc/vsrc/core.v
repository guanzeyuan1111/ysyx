// Five-stage jyd pipeline adapted from commit 0f3ba32.
// The SoC wrapper supplies the variable-latency instruction and data ports.
`ifndef NPC_FORWARD
`define NPC_FORWARD 1
`endif

module ysyx_23112027_core #(
  parameter FORWARD = (`NPC_FORWARD != 0)
) (
  input         clk, reset,
  input         if_valid,
  input  [31:0] if_pc, if_inst,
  input  [1:0]  if_fault,
  output        if_ready,
  output        redirect, fence_i_commit,
  output [31:0] redirect_pc,

  output        mem_read, mem_write, mem_signed,
  output [1:0]  mem_width,
  output [31:0] mem_addr, mem_wdata,
  input         mem_done, mem_error,
  input  [31:0] mem_rdata
`ifdef VERILATOR
  , output       perf_id_issue, perf_ex_issue, perf_commit, perf_trap
  , output       perf_raw_wait, perf_mem_wait, perf_redirect
  , output [2:0] perf_id_class, perf_wb_class
`endif
);
  // ID holds the fetch packet. EX, MEM and WB each hold a valid bit and
  // update their payload only on a transfer from the preceding stage.
  reg id_valid, ex_valid, mem_valid, wb_valid;
  reg [31:0] id_pc, id_inst;
  reg [1:0] id_fetch_fault;

  reg [31:0] ex_pc, ex_inst, ex_next_pc, ex_alu_a, ex_alu_b, ex_store_data, ex_csr_operand;
  reg [10:0] ex_alu_op;
  reg [1:0] ex_width;
  reg [2:0] ex_class;
  reg [3:0] ex_cause;
  reg ex_rd_write, ex_load, ex_store, ex_signed, ex_serial;
  reg ex_csr, ex_csr_write, ex_mret, ex_ebreak, ex_fence_i, ex_fault;

  reg [31:0] mem_pc, mem_inst, mem_next_pc, mem_result, mem_store_data, mem_csr_operand;
  reg [1:0] mem_size;
  reg [2:0] mem_class;
  reg [3:0] mem_cause;
  reg mem_rd_write, mem_load, mem_store, mem_sign, mem_serial;
  reg mem_csr, mem_csr_write, mem_mret, mem_ebreak, mem_fence_i, mem_fault;

  reg [31:0] wb_pc, wb_inst, wb_next_pc, wb_result, wb_addr, wb_csr_operand;
  reg [2:0] wb_class;
  reg [3:0] wb_cause;
  reg wb_rd_write, wb_serial, wb_csr, wb_csr_write, wb_mret, wb_ebreak, wb_fence_i, wb_fault;

  wire [3:0] id_rs1 = id_inst[18:15];
  wire [3:0] id_rs2 = id_inst[23:20];
  wire [3:0] ex_rd = ex_inst[10:7];
  wire [3:0] mem_rd = mem_inst[10:7];
  wire [3:0] wb_rd = wb_inst[10:7];
  wire [31:0] rf_rs1, rf_rs2, a0;
  wire [31:0] ex_result, csr_value, mtvec, mepc;
  wire [31:0] mem_value = mem_load ? mem_rdata : mem_result;
  wire [31:0] wb_value = wb_csr ? csr_value : wb_result;
  wire wb_commit = wb_valid && !reset;
  wire wb_write = wb_commit && wb_rd_write && !wb_fault && (wb_rd != 4'd0);
  wire wb_redirect = wb_commit && (wb_fault || wb_mret || wb_fence_i);
  wire wb_flush = wb_redirect || (wb_commit && wb_ebreak);
  wire [31:0] trap_target = {mtvec[31:2], 2'b00};
  wire [31:0] wb_actual_next = wb_fault ? trap_target : wb_mret ? mepc : wb_next_pc;

  wire mem_access = (mem_load || mem_store) && !mem_fault;
  wire mem_ready_go = !mem_access || mem_done;
  wire mem_allowin = !mem_valid || mem_ready_go;
  wire ex_allowin = !ex_valid || mem_allowin;
  wire ex_issue = ex_valid && mem_allowin && !wb_flush;
  wire mem_issue = mem_valid && mem_ready_go && !wb_flush;
  wire mem_access_fault = mem_access && mem_done && mem_error;

  assign mem_addr = mem_result;
  assign mem_wdata = mem_store_data;
  assign mem_width = mem_size;
  assign mem_signed = mem_sign;
  assign mem_read = !reset && !wb_flush && mem_valid && !mem_fault && mem_load;
  assign mem_write = !reset && !wb_flush && mem_valid && !mem_fault && mem_store;

  wire id_use_rs1, id_use_rs2, id_rd_write, id_taken, id_illegal;
  wire id_load, id_store, id_signed;
  wire id_csr, id_csr_write, id_ecall, id_mret, id_ebreak, id_fence_i;
  wire [1:0] id_mem_width;
  wire [2:0] id_class;
  wire [10:0] id_alu_op;
  wire [31:0] id_alu_a, id_alu_b, id_next_pc, id_csr_operand;

  // Select the youngest matching producer before testing data availability.
  // In particular, a pending MEM load masks any older WB value.
  function [32:0] operand;
    input used;
    input [3:0] rs;
    input [31:0] rf_data;
    begin
      if (used && rs != 4'd0 && ex_valid && ex_rd_write && ex_rd == rs)
        operand = {FORWARD && !ex_load && !ex_csr && !ex_fault, ex_result};
      else if (used && rs != 4'd0 && mem_valid && mem_rd_write && mem_rd == rs)
        operand = {FORWARD && !mem_csr && !mem_fault && (!mem_load || (mem_done && !mem_error)), mem_value};
      else if (used && rs != 4'd0 && wb_valid && wb_rd_write && wb_rd == rs)
        operand = {FORWARD && !wb_fault, wb_value};
      else
        operand = {1'b1, rf_data};
    end
  endfunction

  wire rs1_ready, rs2_ready;
  wire [31:0] rs1_data, rs2_data;
  assign {rs1_ready, rs1_data} = operand(id_use_rs1, id_rs1, rf_rs1);
  assign {rs2_ready, rs2_data} = operand(id_use_rs2, id_rs2, rf_rs2);

  wire bad_target = id_taken && (id_next_pc[1:0] != 2'b00);
  wire id_fault = (id_fetch_fault != 2'd0) || id_illegal || bad_target || id_ecall;
  wire [3:0] id_cause = (id_fetch_fault == 2'd1) ? 4'd0 :
                        (id_fetch_fault == 2'd2) ? 4'd1 :
                        id_illegal ? 4'd2 : bad_target ? 4'd0 : 4'd11;
  wire id_serial = id_fault || id_csr || id_mret || id_ebreak || id_fence_i;
  wire serial_busy = (ex_valid && ex_serial) || (mem_valid && mem_serial) ||
                     (wb_valid && wb_serial);
  wire raw_wait = (!rs1_ready || !rs2_ready) && (id_fetch_fault == 2'd0) && !id_illegal;
  wire branch_redirect = id_taken && (id_next_pc != id_pc + 32'd4);
  // The Flash bootstrap copies the SRAM entry point before jumping to it.
  // Wait for older stores before requesting a taken target.
  wire older_store = (ex_valid && ex_store) || (mem_valid && mem_store);
  wire id_ready_go = !serial_busy && !raw_wait &&
                     !(id_serial && (ex_valid || mem_valid || wb_valid)) &&
                     !(branch_redirect && older_store);
  wire id_issue = id_valid && id_ready_go && ex_allowin && !wb_flush;
  wire id_redirect = id_issue && branch_redirect && !id_fault;

  assign if_ready = (!id_valid || id_issue) && !wb_flush;
  assign redirect = wb_redirect || id_redirect || (wb_commit && wb_ebreak);
  assign redirect_pc = wb_flush ? wb_actual_next : id_next_pc;
  assign fence_i_commit = wb_commit && wb_fence_i && !wb_fault;

  ysyx_23112027_decode decode (
    .inst(id_inst), .pc(id_pc), .rs1_data(rs1_data), .rs2_data(rs2_data),
    .alu_op(id_alu_op), .alu_a(id_alu_a), .alu_b(id_alu_b), .next_pc(id_next_pc),
    .csr_operand(id_csr_operand), .use_rs1(id_use_rs1), .use_rs2(id_use_rs2),
    .writes_rd(id_rd_write), .taken(id_taken), .illegal(id_illegal),
    .load(id_load), .store(id_store), .mem_signed(id_signed), .mem_width(id_mem_width),
    .csr(id_csr), .csr_write(id_csr_write), .ecall(id_ecall), .mret(id_mret),
    .ebreak(id_ebreak), .fence_i(id_fence_i), .instr_class(id_class)
  );

  ysyx_23112027_regfile rf (
    .clk(clk), .wdata(wb_value), .waddr(wb_rd), .wen(wb_write),
    .raddr1(id_rs1), .raddr2(id_rs2), .rdata1(rf_rs1), .rdata2(rf_rs2), .a0(a0)
  );

  ysyx_23112027_alu alu (
    .alu_op(ex_alu_op), .alu_src1(ex_alu_a), .alu_src2(ex_alu_b), .alu_result(ex_result)
  );

  wire [31:0] csr_wdata = (wb_inst[13:12] == 2'd1) ? wb_csr_operand :
                         (wb_inst[13:12] == 2'd2) ? (csr_value | wb_csr_operand) :
                                                    (csr_value & ~wb_csr_operand);
  ysyx_23112027_csr csr_file (
    .clk(clk), .rst(reset), .csr_addr(wb_inst[31:20]), .csr_wdata(csr_wdata),
    .csr_we(wb_commit && wb_csr_write && !wb_fault),
    .trap(wb_commit && wb_fault), .trap_pc(wb_pc), .trap_cause(wb_cause),
    .csr_rdata(csr_value), .mtvec(mtvec), .mepc(mepc)
  );

  wire ex_misaligned = (ex_load || ex_store) &&
                       ((ex_width == 2'd2 && ex_result[1:0] != 2'b00) ||
                        (ex_width == 2'd1 && ex_result[0]));

  always @(posedge clk) begin
    if (reset || redirect) id_valid <= 1'b0;
    else if (if_ready) id_valid <= if_valid;
    if (if_valid && if_ready && !redirect) begin
      id_pc <= if_pc;
      id_inst <= if_inst;
      id_fetch_fault <= if_fault;
    end

    if (reset || wb_flush) ex_valid <= 1'b0;
    else if (ex_allowin) ex_valid <= id_issue;
    if (id_issue) begin
      ex_pc <= id_pc;
      ex_inst <= id_inst;
      ex_next_pc <= id_next_pc;
      ex_alu_a <= id_alu_a;
      ex_alu_b <= id_alu_b;
      ex_alu_op <= id_alu_op;
      ex_store_data <= rs2_data;
      ex_width <= id_mem_width;
      ex_signed <= id_signed;
      ex_rd_write <= id_rd_write && !id_fault;
      ex_load <= id_load && !id_fault;
      ex_store <= id_store && !id_fault;
      ex_csr <= id_csr && !id_fault;
      ex_csr_write <= id_csr_write && !id_fault;
      ex_csr_operand <= id_csr_operand;
      ex_mret <= id_mret && !id_fault;
      ex_ebreak <= id_ebreak && !id_fault;
      ex_fence_i <= id_fence_i && !id_fault;
      ex_serial <= id_serial;
      ex_fault <= id_fault;
      ex_cause <= id_cause;
      ex_class <= id_class;
    end

    if (reset || wb_flush) mem_valid <= 1'b0;
    else if (mem_allowin) mem_valid <= ex_valid;
    if (ex_issue) begin
      mem_pc <= ex_pc;
      mem_inst <= ex_inst;
      mem_next_pc <= ex_next_pc;
      mem_result <= ex_result;
      mem_store_data <= ex_store_data;
      mem_size <= ex_width;
      mem_sign <= ex_signed;
      mem_rd_write <= ex_rd_write;
      mem_load <= ex_load;
      mem_store <= ex_store;
      mem_csr <= ex_csr;
      mem_csr_write <= ex_csr_write;
      mem_csr_operand <= ex_csr_operand;
      mem_mret <= ex_mret;
      mem_ebreak <= ex_ebreak;
      mem_fence_i <= ex_fence_i;
      mem_serial <= ex_serial;
      mem_fault <= ex_fault || ex_misaligned;
      mem_cause <= ex_misaligned ? (ex_store ? 4'd6 : 4'd4) : ex_cause;
      mem_class <= ex_class;
    end

    if (reset) wb_valid <= 1'b0;
    else wb_valid <= mem_issue;
    if (mem_issue) begin
      wb_pc <= mem_pc;
      wb_inst <= mem_inst;
      wb_next_pc <= mem_next_pc;
      wb_addr <= mem_result;
      wb_result <= mem_value;
      wb_rd_write <= mem_rd_write;
      wb_csr <= mem_csr;
      wb_csr_write <= mem_csr_write;
      wb_csr_operand <= mem_csr_operand;
      wb_mret <= mem_mret;
      wb_ebreak <= mem_ebreak;
      wb_fence_i <= mem_fence_i;
      wb_serial <= mem_serial;
      wb_fault <= mem_fault || mem_access_fault;
      wb_cause <= mem_access_fault ? (mem_store ? 4'd7 : 4'd5) : mem_cause;
      wb_class <= mem_class;
    end
  end

`ifdef VERILATOR
  import "DPI-C" function void npc_commit(
    input int pc, input int inst, input int next_pc, input int addr,
    input int rd, input int value, input int cause
  );
  import "DPI-C" function void ebreak(input int a0, input int pc);
  import "DPI-C" function void npc_unhandled_trap(input int pc, input int cause, input int addr);

  always @(posedge clk) begin
    if (wb_commit) begin
      npc_commit(wb_pc, wb_inst, wb_actual_next, wb_addr,
                 wb_write ? {28'b0, wb_rd} : 32'd0, wb_value,
                 wb_fault ? {28'b0, wb_cause} : -1);
      if (wb_ebreak) ebreak(a0, wb_pc);
      if (wb_fault && trap_target == 32'd0)
        npc_unhandled_trap(wb_pc, {28'b0, wb_cause}, wb_addr);
    end
  end

  assign perf_id_issue = id_issue;
  assign perf_ex_issue = ex_issue;
  assign perf_commit = wb_commit && !wb_fault;
  assign perf_trap = wb_commit && wb_fault;
  assign perf_raw_wait = id_valid && raw_wait;
  assign perf_mem_wait = (mem_read || mem_write) && !mem_done;
  assign perf_redirect = wb_redirect || id_redirect;
  assign perf_id_class = id_class;
  assign perf_wb_class = wb_class;
`endif
endmodule

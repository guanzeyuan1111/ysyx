#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <dlfcn.h>

#include "difftest.h"

#define MROM_BASE 0x20000000u
#define MROM_SIZE 0x1000u
#define SRAM_BASE 0x0f000000u
#define SRAM_SIZE 0x2000u

extern uint32_t gpr[16];
extern bool ebreak_flag;

static void (*ref_difftest_memcpy)(uint32_t addr, void *buf, size_t n, bool direction);
static void (*ref_difftest_regcpy)(void *dut, bool direction);
static void (*ref_difftest_exec)(uint64_t n);
static void (*ref_difftest_raise_intr)(uint64_t NO);
static void (*ref_difftest_init)(int port);

static bool difftest_on = false;
static bool fail = false;
static uint32_t fail_pc = 0;
static bool first_step = true;
static uint32_t prev_inst = 0;

static const char *reg_names[32] = {
  "x0", "ra", "sp", "gp", "tp", "t0", "t1", "t2",
  "s0", "s1", "a0", "a1", "a2", "a3", "a4", "a5",
  "x16", "x17", "x18", "x19", "x20", "x21", "x22", "x23",
  "x24", "x25", "x26", "x27", "x28", "x29", "x30", "x31"
};

bool difftest_failed(void) { return fail; }
uint32_t difftest_fail_pc(void) { return fail_pc; }

static void difftest_skip(uint32_t pc) {
  diff_cpu_state dut = {};
  for (int i = 0; i < 16; i++) dut.gpr[i] = gpr[i];
  dut.pc = pc;
  ref_difftest_regcpy(&dut, DIFFTEST_TO_REF);
}

/* Addresses the reference design also models as memory: accesses to these
 * are executed by REF; anything else (UART, CLINT, ...) is MMIO and skipped. */
static inline bool in_mrom(uint32_t addr) { return addr - MROM_BASE < MROM_SIZE; }
static inline bool in_sram(uint32_t addr) { return addr - SRAM_BASE < SRAM_SIZE; }

/* Decode a load/store's effective address from the raw instruction.
 * All RV32E loads/stores use rs1 + imm addressing. */
static bool inst_data_addr(uint32_t inst, uint32_t *addr_out) {
  uint32_t opcode = inst & 0x7f;
  uint32_t rs1 = (inst >> 15) & 0x1f;
  uint32_t rs1_val = (rs1 < 16) ? gpr[rs1] : 0;
  if (opcode == 0x03) {  /* load: I-type */
    int32_t imm = (int32_t)(inst >> 20);
    if (imm & 0x800) imm |= ~0xfff;
    *addr_out = rs1_val + (uint32_t)imm;
    return true;
  }
  if (opcode == 0x23) {  /* store: S-type */
    int32_t imm = (int32_t)(((inst >> 7) & 0x1f) | ((inst >> 25) << 5));
    if (imm & 0x800) imm |= ~0xfff;
    *addr_out = rs1_val + (uint32_t)imm;
    return true;
  }
  return false;
}

/* An access to mcycle/mcycleh: the DUT's cycle counter never matches the
 * reference's (and the reference does not even implement these CSRs), so
 * such instructions are skipped and REF is resynced, like MMIO accesses. */
static bool inst_cycle_csr(uint32_t inst) {
  if ((inst & 0x7f) != 0x73) return false;        /* system opcode */
  uint32_t funct3 = (inst >> 12) & 0x7;
  if (funct3 != 0x1 && funct3 != 0x2) return false; /* csrrw/csrrs */
  uint32_t csr = (inst >> 20) & 0xfff;
  return csr == 0xb00 || csr == 0xb80;            /* mcycle/mcycleh */
}

/* An access outside the memory regions modeled by REF (UART, CLINT, ...) */
static bool inst_mmio(uint32_t inst) {
  uint32_t addr;
  return inst_data_addr(inst, &addr) && !in_mrom(addr) && !in_sram(addr);
}

static bool inst_ebreak(uint32_t inst) {
  return (inst & 0x7f) == 0x73 && ((inst >> 7) & 0x1f) == 0 &&
         ((inst >> 20) & 0xfff) == 1;
}

bool difftest_init(uint8_t *img, long img_size, bool enable) {
  if (!enable) {
    printf("difftest: disabled\n");
    return false;
  }
  const char *nemu_home = getenv("NEMU_HOME");
  if (nemu_home == NULL) {
    fprintf(stderr, "difftest: NEMU_HOME is not set, difftest disabled\n");
    return false;
  }
  char path[512];
  snprintf(path, sizeof(path), "%s/build/riscv32-nemu-interpreter-so", nemu_home);
  void *handle = dlopen(path, RTLD_LAZY);
  if (handle == NULL) {
    fprintf(stderr, "difftest: cannot open %s (%s), difftest disabled\n", path, dlerror());
    return false;
  }

  ref_difftest_memcpy = (void (*)(uint32_t, void *, size_t, bool))dlsym(handle, "difftest_memcpy");
  ref_difftest_regcpy = (void (*)(void *, bool))dlsym(handle, "difftest_regcpy");
  ref_difftest_exec   = (void (*)(uint64_t))dlsym(handle, "difftest_exec");
  ref_difftest_raise_intr = (void (*)(uint64_t))dlsym(handle, "difftest_raise_intr");
  ref_difftest_init   = (void (*)(int))dlsym(handle, "difftest_init");
  if (ref_difftest_memcpy == NULL || ref_difftest_regcpy == NULL ||
      ref_difftest_exec == NULL || ref_difftest_raise_intr == NULL ||
      ref_difftest_init == NULL) {
    fprintf(stderr, "difftest: cannot find API in %s, difftest disabled\n", path);
    return false;
  }

  ref_difftest_init(0);
  ref_difftest_memcpy(MROM_BASE, img, img_size, DIFFTEST_TO_REF);

  diff_cpu_state init = {};
  init.pc = MROM_BASE;
  ref_difftest_regcpy(&init, DIFFTEST_TO_REF);

  difftest_on = true;
  printf("difftest: REF = %s\n", path);
  return true;
}

/* Fired once per fetched instruction, exactly when the DUT begins to
 * execute it (multi-cycle NPC: an instruction only enters the execution
 * phase after the previous one has committed, so the DUT register mirror
 * always reflects the state after every earlier instruction retired).
 *
 * The REF model is kept one instruction behind: each call executes the
 * instruction REF currently points at (the one the DUT retired most
 * recently, whose encoding is prev_inst) and checks that REF lands
 * exactly on the pc reported here. */
void difftest_step(uint32_t pc, uint32_t inst, uint32_t seq) {
  if (!difftest_on) return;

  /* Dedup guard: the RTL-level trigger is level-based, so the same
   * dynamic instruction is reported several times (multiple cycles in
   * execution while an AXI access is in flight, plus re-evaluations of
   * the combinational block within one cycle). seq is assigned by the
   * RTL per dynamic instruction, so a repeat of the same seq means the
   * same execution and must be ignored, while a new seq is a genuinely
   * new instruction -- even if it has the same pc/encoding (self-loop). */
  static uint32_t last_seq = 0xffffffffu;
  if (seq == last_seq) return;
  last_seq = seq;

  /* The first callback fires when the first instruction (at the reset
   * vector) is fetched and about to execute; the DUT is still in its
   * reset state and REF was already initialized to the same state, just
   * resync it. */
  if (first_step) {
    first_step = false;
    difftest_skip(pc);
    prev_inst = inst;
    return;
  }

  /* REF is one instruction behind: at this callback it points at the DUT
   * instruction that just retired (prev_inst). Decide whether REF may
   * execute it based on that instruction itself, so the skip decision and
   * the skipped instruction always match. */
  if (inst_mmio(prev_inst) || inst_cycle_csr(prev_inst) || inst_ebreak(prev_inst)) {
    /* Device/CSR/halt: do not execute it in REF, just absorb the DUT state
     * (which already includes its register effects). */
    difftest_skip(pc);
    prev_inst = inst;
    return;
  }

  ref_difftest_exec(1);

  static diff_cpu_state ref_state;
  ref_difftest_regcpy(&ref_state, DIFFTEST_TO_DUT);

  bool mismatch = false;
  for (int i = 0; i < 16; i++) {
    if (ref_state.gpr[i] != gpr[i]) {
      printf("difftest: %s is different after instruction at pc = 0x%08x\n",
          reg_names[i], pc);
      printf("  REF  = 0x%08x\n  DUT  = 0x%08x\n",
          ref_state.gpr[i], gpr[i]);
      mismatch = true;
      break;
    }
  }
  if (!mismatch) {
    for (int i = 16; i < 32; i++) {
      if (ref_state.gpr[i] != 0) {
        printf("difftest: %s is different after instruction at pc = 0x%08x\n",
            reg_names[i], pc);
        printf("  REF  = 0x%08x\n  DUT  = 0x00000000\n", ref_state.gpr[i]);
        mismatch = true;
        break;
      }
    }
  }
  if (!mismatch && ref_state.pc != pc) {
    printf("difftest: pc is different after instruction at pc = 0x%08x\n", pc);
    printf("  REF  = 0x%08x\n  DUT  = 0x%08x\n", ref_state.pc, pc);
    mismatch = true;
  }

  if (mismatch) {
    fail = true;
    fail_pc = pc;
    ebreak_flag = true;
  }

  prev_inst = inst;
}

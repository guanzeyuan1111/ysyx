#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <dlfcn.h>

#include "difftest.h"

#define PMEM_BASE 0x80000000u
#define PMEM_SIZE (16 * 1024 * 1024u)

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
static bool pending_skip = false;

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

/* Decode a load/store's effective address from the raw instruction.
 * All RV32E loads/stores use rs1 + imm addressing. */
static bool inst_data_addr(uint32_t inst, uint32_t *addr_out) {
  uint32_t opcode = inst & 0x7f;
  uint32_t rs1 = (inst >> 15) & 0x1f;
  uint32_t rs1_val = (rs1 < 16) ? gpr[rs1] : 0;
  if (opcode == 0x03) {  /* load: I-type */
    int32_t imm = (int32_t)(inst & 0xfff);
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
  ref_difftest_memcpy(PMEM_BASE, img, img_size, DIFFTEST_TO_REF);

  diff_cpu_state init = {};
  init.pc = PMEM_BASE;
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
 * recently) and checks that REF lands exactly on the pc reported here. */
void difftest_step(uint32_t pc, uint32_t inst) {
  if (!difftest_on) return;

  /* Dedup guard: RTL-level events may be re-evaluated several times
   * within the cycle an instruction enters execution (and the DUT may
   * hold an instruction across several cycles while an AXI access is in
   * flight). Only the first fire for a given (pc, inst) is meaningful:
   * replaying it would make REF execute the same instruction twice. */
  static uint32_t last_pc = 0, last_inst = 0;
  if (pc == last_pc && inst == last_inst) return;
  last_pc = pc;
  last_inst = inst;

  /* The first callback fires when the first instruction (at the reset
   * vector) is fetched and about to execute; the DUT is still in its
   * reset state and REF was already initialized to the same state, just
   * resync it. */
  if (first_step) {
    first_step = false;
    difftest_skip(pc);
    return;
  }

  uint32_t maddr;
  bool mmio = inst_data_addr(inst, &maddr) &&
              (maddr < PMEM_BASE || maddr >= PMEM_BASE + PMEM_SIZE);
  bool cycle_csr = inst_cycle_csr(inst);

  /* The previous instruction was skipped (MMIO/out-of-bounds access):
   * the DUT has committed it since (its effects are fully visible in the
   * register mirror now), so resync REF to the DUT state here. */
  if (pending_skip) {
    pending_skip = false;
    difftest_skip(pc);
    /* If the current instruction is also an MMIO/out-of-bounds access,
     * REF must not execute it either; keep the skip pending. */
    if (mmio || cycle_csr) pending_skip = true;
    return;
  }

  /* ebreak: DUT halts here, REF must not execute it. */
  if ((inst & 0x7f) == 0x73 && ((inst >> 7) & 0x1f) == 0 &&
      ((inst >> 20) & 0xfff) == 1) {
    return;
  }

  /* This instruction accesses data outside pmem (MMIO or out-of-bounds):
   * REF would assert on it, defer a resync to the next callback. */
  if (mmio || cycle_csr) {
    pending_skip = true;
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
}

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
#define FLASH_BASE 0x30000000u
#define FLASH_WINDOW_SIZE 0x10000000u
#define PSRAM_BASE 0x80000000u
#define PSRAM_SIZE 0x00400000u
#define SDRAM_BASE 0xa0000000u
#define SDRAM_SIZE 0x02000000u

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

static const char *reg_names[32] = {
  "x0", "ra", "sp", "gp", "tp", "t0", "t1", "t2",
  "s0", "s1", "a0", "a1", "a2", "a3", "a4", "a5",
  "x16", "x17", "x18", "x19", "x20", "x21", "x22", "x23",
  "x24", "x25", "x26", "x27", "x28", "x29", "x30", "x31"
};

bool difftest_failed(void) { return fail; }
uint32_t difftest_fail_pc(void) { return fail_pc; }

static diff_cpu_state dut_state(uint32_t pc) {
  diff_cpu_state dut = {};
  for (int i = 0; i < 16; i++) dut.gpr[i] = gpr[i];
  dut.pc = pc;
  return dut;
}

static bool inst_mmio(uint32_t inst, uint32_t addr) {
  const uint32_t opcode = inst & 0x7f;
  if (opcode != 0x03 && opcode != 0x23) return false;
  const bool memory = addr - MROM_BASE < MROM_SIZE ||
                      addr - SRAM_BASE < SRAM_SIZE ||
                      addr - PSRAM_BASE < PSRAM_SIZE ||
                      addr - SDRAM_BASE < SDRAM_SIZE ||
                      (addr - FLASH_BASE < FLASH_WINDOW_SIZE && opcode == 0x03);
  return !memory;
}

static bool inst_cycle_csr(uint32_t inst) {
  const uint32_t csr = inst >> 20;
  return (inst & 0x7f) == 0x73 && (inst & 0x3000) != 0 &&
         (csr == 0xb00 || csr == 0xb80);
}

bool difftest_init(uint8_t *flash, size_t flash_size, uint8_t *psram, size_t psram_size) {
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
  ref_difftest_memcpy(FLASH_BASE, flash, flash_size, DIFFTEST_TO_REF);
  ref_difftest_memcpy(PSRAM_BASE, psram, psram_size, DIFFTEST_TO_REF);

  diff_cpu_state init = {};
  init.pc = FLASH_BASE;
  ref_difftest_regcpy(&init, DIFFTEST_TO_REF);

  difftest_on = true;
  printf("difftest: REF = %s\n", path);
  return true;
}

// The commit callback has already applied the retiring instruction's writeback.
void difftest_step(uint32_t pc, uint32_t inst, uint32_t next_pc, uint32_t addr, int cause) {
  if (!difftest_on) return;

  diff_cpu_state ref = {};
  ref_difftest_regcpy(&ref, DIFFTEST_TO_DUT);
  if (ref.pc != pc) {
    fprintf(stderr, "difftest: expected commit PC 0x%08x, got 0x%08x\n", ref.pc, pc);
  } else {
    diff_cpu_state dut = dut_state(next_pc);
    if (cause >= 0) {
      if (cause == 11) ref_difftest_exec(1);
      else ref_difftest_raise_intr(static_cast<uint32_t>(cause));
    } else if (inst_mmio(inst, addr) || inst_cycle_csr(inst) || inst == 0x00100073u) {
      ref_difftest_regcpy(&dut, DIFFTEST_TO_REF);
      return;
    } else {
      ref_difftest_exec(1);
    }

    ref_difftest_regcpy(&ref, DIFFTEST_TO_DUT);
    int reg = 0;
    while (reg < 32 && ref.gpr[reg] == dut.gpr[reg]) ++reg;
    if (reg == 32 && ref.pc == dut.pc) return;
    if (reg != 32)
      fprintf(stderr, "difftest: PC 0x%08x, %s REF = 0x%08x DUT = 0x%08x\n",
              pc, reg_names[reg], ref.gpr[reg], dut.gpr[reg]);
    if (ref.pc != dut.pc)
      fprintf(stderr, "difftest: PC 0x%08x, next PC REF = 0x%08x DUT = 0x%08x\n",
              pc, ref.pc, dut.pc);
  }

  fail = true;
  fail_pc = pc;
  ebreak_flag = true;
}

#ifndef DIFFTEST_H__
#define DIFFTEST_H__

#include <cstdint>
#include <cstddef>

enum { DIFFTEST_TO_DUT, DIFFTEST_TO_REF };

/* Mirror of NEMU's riscv32 CPU_state layout: 32 GPRs + pc */
struct diff_cpu_state {
  uint32_t gpr[32];
  uint32_t pc;
};

bool difftest_init(uint8_t *flash, size_t flash_size, uint8_t *psram, size_t psram_size);
void difftest_step(uint32_t pc, uint32_t inst, uint32_t next_pc, uint32_t addr, int cause);
bool difftest_failed(void);
uint32_t difftest_fail_pc(void);

#endif

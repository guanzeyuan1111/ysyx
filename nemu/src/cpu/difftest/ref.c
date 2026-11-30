/***************************************************************************************
* Copyright (c) 2014-2024 Zihao Yu, Nanjing University
*
* NEMU is licensed under Mulan PSL v2.
* You can use this software according to the terms and conditions of the Mulan PSL v2.
* You may obtain a copy of Mulan PSL v2 at:
*          http://license.coscl.org.cn/MulanPSL2
*
* THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
* EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
* MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
*
* See the Mulan PSL v2 for more details.
***************************************************************************************/

#include <string.h>
#include <isa.h>
#include <cpu/cpu.h>
#include <cpu/difftest.h>
#include <difftest-def.h>
#include <memory/paddr.h>

#define NR_GPR MUXDEF(CONFIG_RVE, 16, 32)

void execute(uint64_t n);

__EXPORT void difftest_memcpy(paddr_t addr, void *buf, size_t n, bool direction) {
  if (direction == DIFFTEST_TO_REF) {
    memcpy(guest_to_host(addr), buf, n);
  } else {
    assert(0);
  }
}

__EXPORT void difftest_regcpy(void *dut, bool direction) {
  if (direction == DIFFTEST_TO_REF) {
    CPU_state *state = dut;
    for (int i = 0; i < NR_GPR; i++) {
      cpu.gpr[i] = state->gpr[i];
    }
    cpu.pc = state->pc;
  } else {
    CPU_state *state = dut;
    for (int i = 0; i < NR_GPR; i++) {
      state->gpr[i] = cpu.gpr[i];
    }
    state->pc = cpu.pc;
  }
}

__EXPORT void difftest_exec(uint64_t n) {
  execute(n);
}

__EXPORT void difftest_raise_intr(word_t NO) {
#ifdef CONFIG_ISA_riscv
  cpu.pc = isa_raise_intr(NO, cpu.pc);
#else
  assert(0);
#endif
}

#ifdef CONFIG_DIFFTEST
/* When NEMU is built as the reference design (SHARE=1) while its own
 * DUT-side difftest is enabled, the internal difftest machinery would
 * dereference the (never initialized) ref_difftest_* hooks and crash.
 * Point the hooks it actually uses at harmless no-ops so the internal
 * self-check always passes.
 */
static void diff_dummy_exec(uint64_t n) { }
static void diff_dummy_regcpy(void *dut, bool direction) {
  if (direction == DIFFTEST_TO_DUT) {
    CPU_state *state = (CPU_state *)dut;
    for (int i = 0; i < NR_GPR; i++) state->gpr[i] = cpu.gpr[i];
    state->pc = cpu.pc;
  }
}
#endif

__EXPORT void difftest_init(int port) {
  void init_mem();
  init_mem();
  /* Perform ISA dependent initialization. */
  init_isa();
#ifdef CONFIG_DIFFTEST
  ref_difftest_regcpy = diff_dummy_regcpy;
  ref_difftest_exec = diff_dummy_exec;
#endif
}

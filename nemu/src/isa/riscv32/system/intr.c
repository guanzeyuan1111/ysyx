/***************************************************************************************
 * Copyright (c) 2014-2024 Zihao Yu, Nanjing University
 *
 * NEMU is licensed under Mulan PSL v2.
 * You can use this software according to the terms and conditions of the Mulan
 * PSL v2. You may obtain a copy of Mulan PSL v2 at:
 *          http://license.coscl.org.cn/MulanPSL2
 *
 * THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY
 * KIND, EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO
 * NON-INFRINGEMENT, MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 *
 * See the Mulan PSL v2 for more details.
 ***************************************************************************************/

#include <isa.h>

word_t isa_raise_intr(word_t NO, vaddr_t epc) {
  /* TODO: Trigger an interrupt/exception with ``NO''.
   * Then return the address of the interrupt/exception vector.
   */
  cpu.mepc = epc;
  cpu.mcause = NO;
  cpu.mstatus = 0x1800;
  IFDEF(CONFIG_ETRACE, Log("ETRACE: exception %d at " FMT_WORD ", trap to " FMT_WORD "\n", NO, epc, cpu.mtvec));
  word_t base = cpu.mtvec & ~(word_t)3;
  bool interrupt = (NO >> (sizeof(word_t) * 8 - 1)) != 0;
  if (interrupt && (cpu.mtvec & 3) == 1) {
    word_t cause = NO & (~(word_t)0 >> 1);
    return base + cause * 4;
  }
  return base;
}

word_t isa_query_intr() { return INTR_EMPTY; }

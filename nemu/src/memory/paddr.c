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

#include <memory/host.h>
#include <memory/paddr.h>
#include <device/mmio.h>
#include <isa.h>

#if   defined(CONFIG_PMEM_MALLOC)
static uint8_t *pmem = NULL;
#else // CONFIG_PMEM_GARRAY
static uint8_t pmem[CONFIG_MSIZE] PG_ALIGN = {};
#endif

/* ysyxSoC memory regions */
#define MROM_BASE 0x20000000u
#define MROM_SIZE 0x1000u
#define SRAM_BASE 0x0f000000u
#define SRAM_SIZE 0x2000u
#define FLASH_BASE 0x30000000u
#define FLASH_WINDOW_SIZE 0x10000000u
#define FLASH_SIZE 0x01000000u

static uint8_t mrom[MROM_SIZE] PG_ALIGN = {};
static uint8_t sram[SRAM_SIZE] PG_ALIGN = {};
static uint8_t flash[FLASH_SIZE] PG_ALIGN = {};

#if defined(CONFIG_ISA_riscv) && defined(CONFIG_TARGET_SHARE)
#define SDRAM_BASE 0xa0000000u
#define SDRAM_SIZE 0x02000000u
static uint8_t sdram[SDRAM_SIZE] PG_ALIGN = {};
#endif

static inline bool in_mrom(paddr_t addr) { return addr - MROM_BASE < MROM_SIZE; }
static inline bool in_sram(paddr_t addr) { return addr - SRAM_BASE < SRAM_SIZE; }
static inline bool in_flash(paddr_t addr) { return addr - FLASH_BASE < FLASH_WINDOW_SIZE; }

uint8_t* guest_to_host(paddr_t paddr) {
  if (in_pmem(paddr)) return pmem + paddr - CONFIG_MBASE;
  if (in_mrom(paddr)) return mrom + paddr - MROM_BASE;
  if (in_sram(paddr)) return sram + paddr - SRAM_BASE;
#if defined(CONFIG_ISA_riscv) && defined(CONFIG_TARGET_SHARE)
  if (paddr - SDRAM_BASE < SDRAM_SIZE) return sdram + paddr - SDRAM_BASE;
#endif
  // XIP uses a 24-bit chip address within the larger SoC window.
  if (in_flash(paddr)) return flash + ((paddr - FLASH_BASE) & (FLASH_SIZE - 1));
  return NULL;
}
paddr_t host_to_guest(uint8_t *haddr) { return haddr - pmem + CONFIG_MBASE; }

static void out_of_bound(paddr_t addr) {
  panic("address = " FMT_PADDR " is out of bound of pmem [" FMT_PADDR ", " FMT_PADDR "] at pc = " FMT_WORD,
      addr, PMEM_LEFT, PMEM_RIGHT, cpu.pc);
}

void init_mem() {
#if   defined(CONFIG_PMEM_MALLOC)
  pmem = malloc(CONFIG_MSIZE);
  assert(pmem);
#endif
  IFDEF(CONFIG_MEM_RANDOM, memset(pmem, rand(), CONFIG_MSIZE));
  Log("physical memory area [" FMT_PADDR ", " FMT_PADDR "]", PMEM_LEFT, PMEM_RIGHT);
  Log("MROM area [" FMT_PADDR ", " FMT_PADDR "]", (paddr_t)MROM_BASE, (paddr_t)(MROM_BASE + MROM_SIZE - 1));
  Log("SRAM area [" FMT_PADDR ", " FMT_PADDR "]", (paddr_t)SRAM_BASE, (paddr_t)(SRAM_BASE + SRAM_SIZE - 1));
  Log("Flash window [" FMT_PADDR ", " FMT_PADDR "]", (paddr_t)FLASH_BASE, (paddr_t)(FLASH_BASE + FLASH_WINDOW_SIZE - 1));
}

word_t paddr_read(paddr_t addr, int len) {
  uint8_t *haddr = guest_to_host(addr);
  if (likely(haddr != NULL)) {
#ifdef CONFIG_MTRACE_COND
    if (MTRACE_COND) {
      printf("R " FMT_WORD " " FMT_PADDR " %d\n", cpu.pc, addr, len);
    }
#endif
    return host_read(haddr, len);
  }
  IFDEF(CONFIG_DEVICE, return mmio_read(addr, len));
  out_of_bound(addr);
  return 0;
}

void paddr_write(paddr_t addr, int len, word_t data) {
  if (unlikely(in_mrom(addr))) {
    panic("write MROM at " FMT_PADDR " with pc = " FMT_WORD, addr, cpu.pc);
  }
  if (unlikely(in_flash(addr))) {
    panic("write Flash at " FMT_PADDR " with pc = " FMT_WORD, addr, cpu.pc);
  }
  uint8_t *haddr = guest_to_host(addr);
  if (likely(haddr != NULL)) {
#ifdef CONFIG_MTRACE_COND
    if (MTRACE_COND) {
      printf("W " FMT_WORD " " FMT_PADDR " %d " FMT_WORD "\n", cpu.pc, addr, len, data);
    }
#endif
    host_write(haddr, len, data);
    return;
  }
  IFDEF(CONFIG_DEVICE, mmio_write(addr, len, data); return);
  out_of_bound(addr);
}

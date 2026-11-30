#include <verilated.h>
#include <verilated_fst_c.h>
#include <VysyxSoCFull.h>

#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <cassert>

#ifdef NPC_USE_NVBOARD
#include <nvboard.h>
void nvboard_bind_all_pins(VysyxSoCFull *top);
#endif

#include "sdb.h"
#include "trace.h"
#include "ftrace.h"
#include "difftest.h"
#include "perf.h"

#define PSRAM_BASE 0x80000000u
#define PSRAM_SIZE (4 * 1024 * 1024)
#define MROM_BASE 0x20000000u
#define MROM_SIZE (4 * 1024)
#define FLASH_SIZE (16 * 1024 * 1024)

static uint8_t psram[PSRAM_SIZE];
static uint8_t mrom[MROM_SIZE];
static uint8_t flash[FLASH_SIZE];
bool ebreak_flag = false;
static bool unhandled_trap = false;
static uint32_t halt_a0 = 0;
static uint32_t halt_pc = 0;
uint32_t gpr[16] = {0};

extern "C" void ebreak(int a0, int pc) {
  halt_a0 = (uint32_t)a0;
  halt_pc = (uint32_t)pc;
  ebreak_flag = true;
}

extern "C" void npc_unhandled_trap(int pc, int cause, int addr) {
  if (unhandled_trap) return;
  printf("\033[1;31mnpc: unhandled exception %d at pc = 0x%08x", cause, (uint32_t)pc);
  if (cause == 4 || cause == 5 || cause == 6 || cause == 7)
    printf(" (data address 0x%08x)", (uint32_t)addr);
  printf("\033[0m\n");
  fflush(stdout);
  unhandled_trap = true;
  ebreak_flag = true;
}

extern "C" uint8_t psram_read(uint32_t addr) {
  return psram[addr & (PSRAM_SIZE - 1)];
}

extern "C" void psram_write(uint32_t addr, uint8_t data) {
  psram[addr & (PSRAM_SIZE - 1)] = data;
}

extern "C" void flash_read(int32_t addr, int32_t *data) {
  uint32_t off = (uint32_t)addr & ~0x3u;
  if (off + 4 <= FLASH_SIZE) {
    uint32_t word;
    memcpy(&word, flash + off, 4);
    *data = (int32_t)word;
  } else {
    *data = 0;
  }
}
extern "C" void mrom_read(int32_t addr, int32_t *data) {
  uint32_t off = ((uint32_t)addr - MROM_BASE) & ~0x3u;
  if (off + 4 <= MROM_SIZE) {
    uint32_t word;
    memcpy(&word, mrom + off, 4);
    *data = (int32_t)word;
  } else {
    *data = 0x00100073;
  }
}

static uint32_t pmem_word(uint32_t addr) {
  addr = (addr - PSRAM_BASE) & ~0x3u;
  if (addr >= PSRAM_SIZE) return 0;
  uint32_t data;
  memcpy(&data, psram + addr, 4);
  return data;
}

uint32_t pmem_word_read(uint32_t addr) {
  return pmem_word(addr);
}

uint32_t get_halt_a0(void) { return halt_a0; }
uint32_t get_halt_pc(void) { return halt_pc; }

void isa_reg_display(void) {
  static const char *name[16] = {
    "x0", "ra", "sp", "gp", "tp", "t0", "t1", "t2",
    "s0", "s1", "a0", "a1", "a2", "a3", "a4", "a5"
  };
  for (int i = 0; i < 16; i++) {
    printf("%-4s = 0x%08x    ", name[i], gpr[i]);
    if (i % 4 == 3) printf("\n");
  }
}

static size_t load_inst(const char *filename) {
  FILE *f = fopen(filename, "rb");
  if (!f) {
    fprintf(stderr, "Warning: cannot open %s\n", filename);
    return 0;
  }
  size_t n = fread(psram, 1, sizeof(psram), f);
  fclose(f);
  printf("Loaded %zu bytes from %s\n", n, filename);
  return n;
}

static void init_flash(void) {
  for (uint32_t i = 0; i < FLASH_SIZE / 4; i++) {
    uint32_t word = 0xA5A50000u + i;
    memcpy(flash + 4 * i, &word, 4);
  }
  printf("Initialized %d bytes of flash\n", FLASH_SIZE);
}

static bool load_flash_image(const char *filename) {
  FILE *f = fopen(filename, "rb");
  if (!f) {
    perror(filename);
    return false;
  }
  size_t n = fread(flash, 1, sizeof(flash), f);
  bool valid = n > 0 && fgetc(f) == EOF && !ferror(f);
  fclose(f);
  if (!valid) {
    fprintf(stderr, "Invalid Flash image %s (expected 1 to %zu readable bytes)\n",
        filename, sizeof(flash));
    return false;
  }
  printf("Loaded %zu bytes into Flash from %s\n", n, filename);
  return true;
}

int main(int argc, char **argv) {
  const char *prog_path = NULL;
  const char *elf_path = NULL;
  const char *flash_path = NULL;
  bool interactive = false;
  bool itrace_on = false;
  bool ftrace_on = false;
  bool difftest_on = false;
  bool wave_on = true;
  for (int i = 1; i < argc; i++) {
    if (argv[i][0] == '-') {
      if (strcmp(argv[i], "-i") == 0) interactive = true;
      else if (strcmp(argv[i], "-t") == 0) itrace_on = true;
      else if (strcmp(argv[i], "-f") == 0) ftrace_on = true;
      else if (strcmp(argv[i], "-d") == 0) difftest_on = true;
      else if (strcmp(argv[i], "-w") == 0) wave_on = true;
      else if (strcmp(argv[i], "-W") == 0) wave_on = false;
      else if (strcmp(argv[i], "--flash") == 0) {
        if (i + 1 == argc) {
          fprintf(stderr, "--flash requires an image path\n");
          return 1;
        }
        flash_path = argv[++i];
      }
      continue;
    }
    if (argv[i][0] != '+') {
      if (prog_path == NULL) prog_path = argv[i];
      else if (elf_path == NULL) elf_path = argv[i];
    }
  }

  if (flash_path == NULL) {
    fprintf(stderr, "A Flash boot image is required: --flash <flash.bin>\n");
    return 1;
  }

  if (prog_path != NULL) load_inst(prog_path);
  init_flash();
  if (!load_flash_image(flash_path)) return 1;

  if (difftest_on) {
    if (!difftest_init(flash, sizeof(flash), psram, sizeof(psram))) return 1;
  } else {
    printf("difftest: disabled\n");
  }

  Verilated::commandArgs(argc, argv);
  VerilatedContext *contextp = new VerilatedContext;
  contextp->commandArgs(argc, argv);

  set_trace_on(itrace_on);
  set_ftrace_on(ftrace_on);
  if (itrace_on) init_disasm();
  if (ftrace_on && elf_path != NULL) init_ftrace(elf_path);

  VysyxSoCFull *top = new VysyxSoCFull{contextp};

  VerilatedFstC *tfp = NULL;
  if (wave_on) {
    contextp->traceEverOn(true);
    tfp = new VerilatedFstC;
    top->trace(tfp, 99);
    tfp->open("sim.fst");
  }
  sdb_set_wave(wave_on);

  top->reset = 1;
  top->clock = 0;
  top->externalPins_gpio_in  = 0;
  top->externalPins_ps2_clk  = 0;
  top->externalPins_ps2_data = 0;
  top->externalPins_uart_rx  = 1;
  for (int i = 0; i < 10; i++) {
    contextp->timeInc(1);
    top->clock = 0; top->eval(); if (tfp != NULL) tfp->dump(contextp->time());
    contextp->timeInc(1);
    top->clock = 1; top->eval(); if (tfp != NULL) tfp->dump(contextp->time());
  }
  top->reset = 0;

#ifdef NPC_USE_NVBOARD
  nvboard_bind_all_pins(top);
  nvboard_init();
#endif
  sdb_init(top, contextp, tfp);
  if (interactive) sdb_mainloop();
  else cpu_exec(-1);
#ifdef NPC_USE_NVBOARD
  nvboard_quit();
#endif

  perf_report(ebreak_flag && !unhandled_trap && !difftest_failed());

  if (unhandled_trap) {
    if (tfp != NULL) tfp->close();
    delete tfp;
    delete top;
    delete contextp;
    return 1;
  }

  if (difftest_failed()) {
    printf("\033[31mnpc: DIFFTEST FAILED at pc = 0x%08x\033[0m\n", difftest_fail_pc());
    if (tfp != NULL) tfp->close();
    delete tfp;
    delete top;
    delete contextp;
    return 1;
  }

  if (ebreak_flag) {
    printf("\033[33mnpc: %s\033[0m at pc = 0x%08x\n",
      get_halt_a0() == 0 ? "\033[32mHIT GOOD TRAP\033[0m" : "\033[31mHIT BAD TRAP\033[0m",
      get_halt_pc());
  }

  if (tfp != NULL) tfp->close();
  delete tfp;
  delete top;
  delete contextp;
  return ebreak_flag && get_halt_a0() != 0 ? 1 : 0;
}

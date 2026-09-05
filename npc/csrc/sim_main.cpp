#include <verilated.h>
#include <verilated_fst_c.h>
#include <Vtop.h>

#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <sys/time.h>

#include "sdb.h"
#include "trace.h"
#include "ftrace.h"
#include "difftest.h"

#define PMEM_SIZE (128 * 1024 * 1024)
#define BASE_ADDR 0x80000000u
#define SERIAL_ADDR 0x10000000u
#define RTC_ADDR    0x10000010u

static uint8_t pmem[PMEM_SIZE];
bool ebreak_flag = false;
static uint32_t halt_a0 = 0;
static uint32_t halt_pc = 0;
uint32_t gpr[16] = {0};
static uint64_t boot_time = 0;
static bool mtrace_on = false;

static void serial_putc(char ch) {
  fputc(ch, stderr);
  fflush(stderr);
}

static uint64_t get_time() {
  struct timeval now;
  gettimeofday(&now, NULL);
  return (uint64_t)now.tv_sec * 1000000 + now.tv_usec - boot_time;
}

extern "C" void ebreak(int a0, int pc) {
  halt_a0 = (uint32_t)a0;
  halt_pc = (uint32_t)pc;
  ebreak_flag = true;
}

extern "C" void set_gpr(int index, int value) {
  if (index > 0 && index < 16) gpr[index] = (uint32_t)value;
}

static uint32_t pmem_word(uint32_t addr) {
  addr = (addr - BASE_ADDR) & ~0x3u;
  if (addr + 3 >= PMEM_SIZE) return 0;
  uint32_t data;
  memcpy(&data, pmem + addr, 4);
  return data;
}

extern "C" int pmem_ifetch(int raddr) {
  return (int)pmem_word((uint32_t)raddr);
}

extern "C" int pmem_read(int raddr, int pc) {
  uint32_t addr = (uint32_t)raddr;
  if (mtrace_on) printf("R 0x%08x 0x%08x 4\n", (uint32_t)pc, addr);
  if (addr == RTC_ADDR)     return (int)(uint32_t)get_time();
  if (addr == RTC_ADDR + 4) return (int)(uint32_t)(get_time() >> 32);
  if (addr == SERIAL_ADDR)  return 0;
  return (int)pmem_word(addr);
}

extern "C" void pmem_write(int waddr, int wdata, char wmask, int pc) {
  uint32_t addr = (uint32_t)waddr;
  if (mtrace_on) printf("W 0x%08x 0x%08x 0x%02x 0x%08x\n",
      (uint32_t)pc, addr, (uint8_t)wmask, (uint32_t)wdata);
  if (addr == SERIAL_ADDR) {
    serial_putc((char)wdata);
    return;
  }
  addr = (addr - BASE_ADDR) & ~0x3u;
  if (addr + 3 >= PMEM_SIZE) return;
  for (int i = 0; i < 4; i++) {
    if (wmask & (1 << i)) {
      pmem[addr + i] = (uint8_t)((wdata >> (8 * i)) & 0xff);
    }
  }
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
  size_t n = fread(pmem, 1, PMEM_SIZE, f);
  fclose(f);
  printf("Loaded %zu bytes from %s\n", n, filename);
  return n;
}

int main(int argc, char **argv) {
  VerilatedContext *contextp = new VerilatedContext;
  contextp->commandArgs(argc, argv);

  const char *prog_path = NULL;
  const char *elf_path = NULL;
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
      else if (strcmp(argv[i], "-m") == 0) mtrace_on = true;
      else if (strcmp(argv[i], "-w") == 0) wave_on = true;
      else if (strcmp(argv[i], "-W") == 0) wave_on = false;
      continue;
    }
    if (argv[i][0] != '+') {
      if (prog_path == NULL) prog_path = argv[i];
      else if (elf_path == NULL) elf_path = argv[i];
    }
  }
  if (!prog_path) {
    fprintf(stderr, "Usage: %s [-i] [-t] [-f] [-d] [-m] [-w|-W] <program.bin> [program.elf]\n", argv[0]);
    return 1;
  }

  set_trace_on(itrace_on);
  set_ftrace_on(ftrace_on);
  if (itrace_on) init_disasm();
  if (ftrace_on && elf_path != NULL) init_ftrace(elf_path);

  Vtop *top = new Vtop{contextp};

  VerilatedFstC *tfp = NULL;
  if (wave_on) {
    contextp->traceEverOn(true);
    tfp = new VerilatedFstC;
    top->trace(tfp, 99);
    tfp->open("sim.fst");
  }
  sdb_set_wave(wave_on);

  size_t img_size = load_inst(prog_path);
  difftest_init(pmem, (long)img_size, difftest_on);

  struct timeval now;
  gettimeofday(&now, NULL);
  boot_time = (uint64_t)now.tv_sec * 1000000 + now.tv_usec;

  top->rst = 1;
  top->clk = 0;
  for (int i = 0; i < 10; i++) {
    contextp->timeInc(1);
    top->clk = 0; top->eval(); if (tfp != NULL) tfp->dump(contextp->time());
    contextp->timeInc(1);
    top->clk = 1; top->eval(); if (tfp != NULL) tfp->dump(contextp->time());
  }
  top->rst = 0;

  sdb_init(top, contextp, tfp);
  if (interactive) sdb_mainloop();
  else cpu_exec(-1);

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
  return 0;
}

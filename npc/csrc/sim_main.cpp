#include <verilated.h>
#include <verilated_fst_c.h>
#include <Vtop.h>

#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <sys/time.h>

#include "sdb.h"

#define PMEM_SIZE (512 * 1024)
#define BASE_ADDR 0x80000000u
#define SERIAL_ADDR 0x10000000u
#define RTC_ADDR    0x10000010u

static uint8_t pmem[PMEM_SIZE];
bool ebreak_flag = false;
static uint32_t halt_a0 = 0;
static uint32_t halt_pc = 0;
static uint32_t gpr[16] = {0};
static uint64_t boot_time = 0;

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

extern "C" int pmem_read(int raddr) {
  uint32_t addr = (uint32_t)raddr;
  if (addr == RTC_ADDR)     return (int)(uint32_t)get_time();
  if (addr == RTC_ADDR + 4) return (int)(uint32_t)(get_time() >> 32);
  addr = (addr - BASE_ADDR) & ~0x3u;
  if (addr + 3 >= PMEM_SIZE) return 0;
  uint32_t data;
  memcpy(&data, pmem + addr, 4);
  return (int)data;
}

extern "C" void pmem_write(int waddr, int wdata, char wmask) {
  uint32_t addr = (uint32_t)waddr;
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
  uint32_t pa = (addr - BASE_ADDR) & ~0x3u;
  if (pa + 3 >= PMEM_SIZE) return 0;
  uint32_t data;
  memcpy(&data, pmem + pa, 4);
  return data;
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

static void load_inst(const char *filename) {
  FILE *f = fopen(filename, "rb");
  if (!f) {
    fprintf(stderr, "Warning: cannot open %s\n", filename);
    return;
  }
  size_t n = fread(pmem, 1, PMEM_SIZE, f);
  fclose(f);
  printf("Loaded %zu bytes from %s\n", n, filename);
}

int main(int argc, char **argv) {
  VerilatedContext *contextp = new VerilatedContext;
  contextp->commandArgs(argc, argv);

  const char *prog_path = NULL;
  bool interactive = false;
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "-i") == 0) { interactive = true; continue; }
    if (argv[i][0] != '+') {
      prog_path = argv[i];
      break;
    }
  }
  if (!prog_path) {
    fprintf(stderr, "Usage: %s [-i] <program.bin>\n", argv[0]);
    return 1;
  }

  Vtop *top = new Vtop{contextp};

  VerilatedFstC *tfp = new VerilatedFstC;
  contextp->traceEverOn(true);
  top->trace(tfp, 99);
  tfp->open("sim.fst");

  load_inst(prog_path);

  struct timeval now;
  gettimeofday(&now, NULL);
  boot_time = (uint64_t)now.tv_sec * 1000000 + now.tv_usec;

  top->rst = 1;
  top->clk = 0;
  for (int i = 0; i < 10; i++) {
    contextp->timeInc(1);
    top->clk = 0; top->eval(); tfp->dump(contextp->time());
    contextp->timeInc(1);
    top->clk = 1; top->eval(); tfp->dump(contextp->time());
  }
  top->rst = 0;

  sdb_init(top, contextp, tfp);
  if (interactive) sdb_mainloop();
  else cpu_exec(-1);

  if (ebreak_flag) {
    printf("\033[33mnpc: %s\033[0m at pc = 0x%08x\n",
      get_halt_a0() == 0 ? "\033[32mHIT GOOD TRAP\033[0m" : "\033[31mHIT BAD TRAP\033[0m",
      get_halt_pc());
  }

  tfp->close();
  delete tfp;
  delete top;
  delete contextp;
  return 0;
}

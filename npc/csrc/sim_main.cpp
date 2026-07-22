#include <verilated.h>
#include <verilated_fst_c.h>
#include <Vtop.h>

#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>

#define PMEM_SIZE (512 * 1024)

static uint8_t pmem[PMEM_SIZE];
static bool ebreak_flag = false;

extern "C" void ebreak() {
  ebreak_flag = true;
}

extern "C" int pmem_read(int raddr) {
  uint32_t addr = (uint32_t)raddr & ~0x3u;
  if (addr + 3 >= PMEM_SIZE) return 0;
  uint32_t data;
  memcpy(&data, pmem + addr, 4);
  return (int)data;
}

extern "C" void pmem_write(int waddr, int wdata, char wmask) {
  uint32_t addr = (uint32_t)waddr & ~0x3u;
  if (addr + 3 >= PMEM_SIZE) return;
  for (int i = 0; i < 4; i++) {
    if (wmask & (1 << i)) {
      pmem[addr + i] = (uint8_t)((wdata >> (8 * i)) & 0xff);
    }
  }
}

static void load_inst(const char *filename) {
  FILE *f = fopen(filename, "r");
  if (!f) {
    fprintf(stderr, "Warning: cannot open %s\n", filename);
    return;
  }
  uint32_t addr = 0;
  uint32_t instr;
  while (fscanf(f, "%x", &instr) == 1) {
    if (addr + 3 >= PMEM_SIZE) break;
    memcpy(pmem + addr, &instr, 4);
    addr += 4;
  }
  fclose(f);
  printf("Loaded instructions from %s (%u bytes)\n", filename, addr);
}

int main(int argc, char **argv) {
  VerilatedContext *contextp = new VerilatedContext;
  contextp->commandArgs(argc, argv);

  const char *prog_path = NULL;
  for (int i = 1; i < argc; i++) {
    if (argv[i][0] != '+') {
      prog_path = argv[i];
      break;
    }
  }
  if (!prog_path) {
    fprintf(stderr, "Usage: %s <program.hex>\n", argv[0]);
    return 1;
  }

  Vtop *top = new Vtop{contextp};

  VerilatedFstC *tfp = new VerilatedFstC;
  contextp->traceEverOn(true);
  top->trace(tfp, 99);
  tfp->open("sim.fst");

  load_inst(prog_path);

  top->rst = 1;
  top->clk = 0;
  for (int i = 0; i < 10; i++) {
    contextp->timeInc(1);
    top->clk = 0; top->eval(); tfp->dump(contextp->time());
    contextp->timeInc(1);
    top->clk = 1; top->eval(); tfp->dump(contextp->time());
  }
  top->rst = 0;

  uint64_t cycle = 0;
  while (!ebreak_flag && cycle < 2000) {
    contextp->timeInc(1);
    top->clk = 0; top->eval(); tfp->dump(contextp->time());
    contextp->timeInc(1);
    top->clk = 1; top->eval(); tfp->dump(contextp->time());
    cycle++;
  }

  printf("Simulation finished at cycle %lu. Waveform saved to sim.fst\n", cycle);

  tfp->close();
  delete tfp;
  delete top;
  delete contextp;
  return 0;
}

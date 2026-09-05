#ifndef ARCH_H__
#define ARCH_H__

#ifdef __riscv_e
#define NR_REGS 16
#else
#define NR_REGS 32
#endif

struct Context {
  // TODO: fix the order of these members to match trap.S
  void *pdir;
  uintptr_t gpr[NR_REGS - 1], mcause, mstatus, mepc;
};

#ifdef __riscv_e
#define GPR1 gpr[14] // a5
#else
#define GPR1 gpr[16] // a7
#endif

#define GPR2 gpr[9] // a0
#define GPR3 gpr[0] // ra
#define GPR4 gpr[0]
#define GPRx gpr[0]

#endif

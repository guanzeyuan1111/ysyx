#pragma once
#include <cstdint>

class VysyxSoCFull;
class VerilatedContext;
class VerilatedFstC;

void sdb_init(VysyxSoCFull *top, VerilatedContext *ctx, VerilatedFstC *tfp);
void sdb_set_wave(bool on);
void sdb_mainloop(void);
void cpu_exec(uint64_t n);

uint32_t pmem_word_read(uint32_t addr);
void isa_reg_display(void);
uint32_t get_halt_a0(void);
uint32_t get_halt_pc(void);

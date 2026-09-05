#include <am.h>
#include <klib.h>
#include <klib-macros.h>
#include <riscv/riscv.h>

#define SERIAL_ADDR 0x10000000

extern char _heap_start;
int main(const char *args);

extern char _pmem_start;
#define PMEM_SIZE (128 * 1024 * 1024)
#define PMEM_END  ((uintptr_t)&_pmem_start + PMEM_SIZE)

Area heap = RANGE(&_heap_start, PMEM_END);
static const char mainargs[MAINARGS_MAX_LEN] = TOSTRING(MAINARGS_PLACEHOLDER); // defined in CFLAGS

void putch(char ch) {
  outb(SERIAL_ADDR, ch);
}

void halt(int code) {
  asm volatile("ebreak");
  while (1);
}

void _trm_init() {
  uint32_t mvendorid_val, marchid_val;

  asm volatile("csrr %0, mvendorid" : "=r"(mvendorid_val));
  printf("%c%c%c%c\n",
      (mvendorid_val >> 24) & 0xff,
      (mvendorid_val >> 16) & 0xff,
      (mvendorid_val >> 8)  & 0xff,
      mvendorid_val & 0xff);

  asm volatile("csrr %0, marchid" : "=r"(marchid_val));
  printf("ysyx_%d\n", marchid_val);

  int ret = main(mainargs);
  halt(ret);
}

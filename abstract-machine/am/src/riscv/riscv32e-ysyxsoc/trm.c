#include <am.h>
#include <klib.h>
#include <klib-macros.h>
#include <riscv/riscv.h>

#define UART_BASE 0x10000000

extern char _heap_start;
extern char _heap_end;
int main(const char *args);

Area heap = RANGE(&_heap_start, &_heap_end);
static const char mainargs[MAINARGS_MAX_LEN] = TOSTRING(MAINARGS_PLACEHOLDER); // defined in CFLAGS

static void uart_init() {
  outb(UART_BASE + 1, 0x00); // disable interrupts
  outb(UART_BASE + 3, 0x80); // DLAB = 1
  outb(UART_BASE + 0, 0x01); // DLL = 1
  outb(UART_BASE + 1, 0x00); // DLM = 0
  outb(UART_BASE + 3, 0x03); // 8n1, DLAB = 0
}

void putch(char ch) {
  while ((inb(UART_BASE + 5) & 0x20) == 0); // wait until THR is empty
  outb(UART_BASE, ch);
}

void halt(int code) {
  asm volatile("ebreak");
  while (1);
}

void _trm_init() {
  uart_init();
  int ret = main(mainargs);
  halt(ret);
}

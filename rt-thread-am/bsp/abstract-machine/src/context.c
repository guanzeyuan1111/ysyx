#include <am.h>
#include <klib.h>
#include <rtthread.h>

static Context* ev_handler(Event e, Context *c) {
  switch (e.event) {
    case EVENT_YIELD:
      if (c->gpr[8]) {
        *((Context **)(c->gpr[8])) = c; 
      }  
      return *((Context **)(c->gpr[7]));
      
    default: printf("Unhandled event ID = %d\n", e.event); assert(0);
  }
  return c;
}

void __am_cte_init() {
  cte_init(ev_handler);
}

void rt_hw_context_switch_to(rt_ubase_t to) {
  asm volatile("mv s0, %0" : : "r"(to));
  asm volatile("li s1, 0");
#ifdef __riscv_e
  asm volatile("li a5, -1; ecall");
#else
  asm volatile("li a7, -1; ecall");
#endif
}

void rt_hw_context_switch(rt_ubase_t from, rt_ubase_t to) {
  asm volatile("mv s0, %0" : : "r"(to));
  asm volatile("mv s1, %0" : : "r"(from));
#ifdef __riscv_e
  asm volatile("li a5, -1; ecall");
#else
  asm volatile("li a7, -1; ecall");
#endif
}

void rt_hw_context_switch_interrupt(void *context, rt_ubase_t from, rt_ubase_t to, struct rt_thread *to_thread) {
  assert(0);
}

static void __am_thread_wrapper(void *tentry, void *parameter, void *texit) {
    ((void (*)(void *))tentry)(parameter);
    ((void (*)(void)) texit)();
}

rt_uint8_t *rt_hw_stack_init(void *tentry, void *parameter, rt_uint8_t *stack_addr, void *texit) {
  stack_addr = (rt_uint8_t *)RT_ALIGN_DOWN((rt_ubase_t)stack_addr, sizeof(uintptr_t));

  Context *cp = (Context *)(stack_addr - sizeof(Context));
  cp->mepc = (uintptr_t)__am_thread_wrapper - 4;
  cp->mstatus = 0x1800;
  cp->gpr[9] = (uintptr_t)tentry;
  cp->gpr[10] = (uintptr_t)parameter;
  cp->gpr[11] = (uintptr_t)texit;
  return (rt_uint8_t *)cp;
}

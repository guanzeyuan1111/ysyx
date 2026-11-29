.section entry, "ax"
.globl _start
.type _start, @function

_start:
  /* Copy the loadable sections that the linker placed in RAM. */
  la a0, _boot_copy_lma
  la a1, _boot_copy_start
  la a2, _boot_copy_end
1:
  bgeu a1, a2, 2f
  lw t0, 0(a0)
  sw t0, 0(a1)
  addi a0, a0, 4
  addi a1, a1, 4
  j 1b
2:
  /* clear .bss */
  la a0, _bss_start
  la a1, _bss_end
3:
  bgeu a0, a1, 4f
  sw zero, 0(a0)
  addi a0, a0, 4
  j 3b
4:
  mv s0, zero
  la sp, _stack_pointer
  fence.i
  call _trm_init

.size _start, . - _start

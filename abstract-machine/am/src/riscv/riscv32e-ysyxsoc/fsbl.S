.section .fsbl, "ax"
.globl _fsbl_start
.type _fsbl_start, @function

_fsbl_start:
  /* Only the Flash image and the SSBL destination are needed at reset. */
  la a0, _ssbl_lma
  la a1, _ssbl_start
  la a2, _ssbl_end
1:
  bgeu a1, a2, 2f
  lw t0, 0(a0)
  sw t0, 0(a1)
  addi a0, a0, 4
  addi a1, a1, 4
  j 1b
2:
  tail _start

.size _fsbl_start, . - _fsbl_start

    .section .text
    .globl _start
    .option norvc
    .option norelax

_start:
    li s0, 0xa0000000
    li a0, 1
    li t0, 3
    addi t0, t0, 4
    addi t1, t0, 1
    li t2, 8
    bne t1, t2, fail

    // The most recent write to t0 is a load that waits on SDRAM.
    sw t1, 0(s0)
    li t0, 2
    lw t0, 0(s0)
    beq t0, t2, load_ok
    sw zero, 0(s0)
    j fail
load_ok:
    lw t1, 0(s0)
    bne t1, t2, fail

    // Check AXI byte lanes and sign extension.
    li a0, 2
    li t0, 0x80
    sb t0, 1(s0)
    lb t1, 1(s0)
    lbu t2, 1(s0)
    li t0, -128
    bne t1, t0, fail
    li t0, 128
    bne t2, t0, fail
    li t0, 0x9000
    sh t0, 2(s0)
    lhu t1, 2(s0)
    bne t1, t0, fail
    lh t1, 2(s0)
    li t0, -28672
    bne t1, t0, fail

    // Check the cause, faulting PC and MRET for each trap. The instruction
    // immediately after the fault must never execute before the handler.
    li a0, 3
    lla t0, handler
    ori t0, t0, 1       // synchronous exceptions use BASE in vectored mode
    csrw mtvec, t0
    csrrwi zero, mepc, 8
    csrrsi t0, mepc, 4
    li t1, 8
    bne t0, t1, fail
    csrrci t0, mepc, 4
    li t1, 12
    bne t0, t1, fail
    li a4, 0
    li a5, 11
    lla s1, call_fault
    lla a3, after_call
call_fault:
    ecall
    j fail
after_call:
    li a5, 4
    lla s1, load_fault
    lla a3, after_fault
load_fault:
    lw t0, 1(s0)
    sw zero, 0(s0)
after_fault:
    li a5, 2
    lla s1, illegal_reg
    lla a3, after_illegal
illegal_reg:
    .word 0x00100813  // addi x16, x0, 1 (reserved in RV32E)
    j fail
after_illegal:
    // Executing from the UART address should fault without reading it.
    li a5, 1
    li s1, 0x10000000
    lla a3, after_fetch_fault
    jr s1
after_fetch_fault:
    li t0, 4
    bne a4, t0, fail
    lw t0, 0(s0)
    li t1, 0x90008008
    bne t0, t1, fail

    // Warm the I-cache at the SDRAM target, then rewrite the instruction
    // immediately following FENCE.I. It may already be in IF or ID.
    lla t0, payload
    lla t1, payload_end
    addi a3, s0, 64
    mv t2, a3
copy:
    lw a2, 0(t0)
    sw a2, 0(t2)
    addi t0, t0, 4
    addi t2, t2, 4
    bne t0, t1, copy
    fence.i
    li a1, 0
    jalr ra, 0(a3)
    li t0, 1
    bne a0, t0, fence_fail
    li a1, 1
    li a2, 0x00000513  // addi a0, x0, 0
    jalr ra, 0(a3)
    bnez a0, fence_fail
    ebreak

handler:
    csrr t0, mcause
    bne t0, a5, fail
    csrr t0, mepc
    bne t0, s1, fail
    addi a4, a4, 1
    csrw mepc, a3
    mret

fence_fail:
    li a0, 4
fail:
    ebreak
1:
    j 1b

    .balign 4
payload:
    beqz a1, patch_target
    sw a2, 12(a3)
    fence.i
patch_target:
    li a0, 1
    ret
payload_end:

// Return from each exception by skipping its faulting instruction.
.section .text
.globl _start
_start:
    la t0, handler
    csrw mtvec, t0
    li s0, 0
    csrr s1, mcycle
    csrr s2, minstret
    ecall
    ebreak
    .word 0xffffffff
    lw t1, 1(zero)
    sw t1, 2(zero)
    li t2, 0x40000000
    lw t1, 0(t2)
    sw t1, 0(t2)
    csrr t1, mcycle
    csrr t2, minstret
    addi s0, s0, -7
    li t0, 0x007ffffc
    sw s0, 0(t0)
1:  j 1b

.balign 4
handler:
    csrr t3, mcause
    csrr t4, mepc
    addi t4, t4, 4
    csrw mepc, t4
    addi s0, s0, 1
    mret

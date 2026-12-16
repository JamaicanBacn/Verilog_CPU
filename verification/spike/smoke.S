// One ELF for Spike and MD32. Both start at zero with 8 MiB of RAM.
.section .text
.globl _start
_start:
    li t0, 6
    li t1, 7
    mul t2, t0, t1
    csrw mscratch, t2
    csrr t3, mscratch
    fence.i
    li t4, 42
    sub t3, t3, t4
    snez a0, t3

    // Spike polls tohost for (status << 1) | 1. MD32 sees plain RAM here.
    la t0, tohost
    slli t1, a0, 1
    ori t1, t1, 1
    sw t1, 0(t0)

    // The MD32 simulator watches this word for the raw exit status.
    li t0, 0x007ffffc
    sw a0, 0(t0)
1:  j 1b

.section .data
.balign 8
.globl tohost, fromhost
tohost:   .dword 0
fromhost: .dword 0

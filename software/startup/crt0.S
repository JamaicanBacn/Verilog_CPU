    .section .text.start, "ax", @progbits
    .globl _start
    .type _start, @function
_start:
    # The linker places the stack below the reserved exit mailbox.
    la sp, _stack_top

    # The upload already populated .data. Clear .bss even on warm boots.
    la t0, _bss_start
    la t1, _bss_end
.Lclear:
    bgeu t0, t1, .Lmain
    sw zero, 0(t0)
    addi t0, t0, 4
    j .Lclear

.Lmain:
    call main

    # Drain TX before the simulator observes the return code on SDRAM.
    mv s0, a0
    call uart_flush
    la t0, _exit_status
    sw s0, 0(t0)
.Lhalt:
    j .Lhalt
    .size _start, . - _start

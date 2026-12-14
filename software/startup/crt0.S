    .section .text.start, "ax", @progbits
    .globl _start
    .type _start, @function
_start:
    # The linker places the stack just above the last SDRAM word.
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

    # No OS to return to. Leave the return code in a0 for a debugger.
.Lhalt:
    j .Lhalt
    .size _start, . - _start

OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 8M
}

/* Keep executable code and writable globals in separate ELF segments. */
PHDRS
{
    code PT_LOAD FLAGS(5); /* read, execute */
    globals PT_LOAD FLAGS(6); /* read, write */
}

SECTIONS
{
    /* The host boot loader starts fetching at the first uploaded word. */
    .text ORIGIN(RAM) :
    {
        KEEP(*(.text.start))
        *(.text .text.*)
    } > RAM :code

    .rodata :
    {
        *(.rodata .rodata.* .srodata .srodata.*)
        . = ALIGN(4);
    } > RAM :code

    /* Load and execution addresses coincide in SDRAM. The boot upload
       initializes .data in place. Pad the image to a whole bus word. */
    .data :
    {
        *(.data .data.* .sdata .sdata.*)
        . = ALIGN(4);
    } > RAM :globals

    .bss (NOLOAD) :
    {
        . = ALIGN(4);
        _bss_start = .;
        *(.bss .bss.* .sbss .sbss.*)
        *(COMMON)
        . = ALIGN(4);
        _bss_end = .;
    } > RAM :globals

    /* Leave at least 16 KiB for the downward-growing, ABI-aligned stack. */
    _exit_status = ORIGIN(RAM) + LENGTH(RAM) - 4;
    _stack_top = ORIGIN(RAM) + LENGTH(RAM) - 16;
    ASSERT(_start == ORIGIN(RAM), "Reset must enter _start")
    ASSERT(_bss_end <= _stack_top - 16K, "Image overlaps reserved stack")
}

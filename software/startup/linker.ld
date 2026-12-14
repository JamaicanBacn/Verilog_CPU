OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 8M
}

SECTIONS
{
    /* The host boot loader starts fetching at the first uploaded word. */
    .text ORIGIN(RAM) :
    {
        KEEP(*(.text.start))
        *(.text .text.*)
    } > RAM

    .rodata :
    {
        *(.rodata .rodata.* .srodata .srodata.*)
    } > RAM

    /* Load and execution addresses coincide in SDRAM. The boot upload
       initializes .data in place. Pad the image to a whole bus word. */
    .data :
    {
        *(.data .data.* .sdata .sdata.*)
        . = ALIGN(4);
    } > RAM

    .bss (NOLOAD) :
    {
        . = ALIGN(4);
        _bss_start = .;
        *(.bss .bss.* .sbss .sbss.*)
        *(COMMON)
        . = ALIGN(4);
        _bss_end = .;
    } > RAM

    /* Leave at least 16 KiB for the downward-growing, ABI-aligned stack. */
    _stack_top = ORIGIN(RAM) + LENGTH(RAM);
    ASSERT(_start == ORIGIN(RAM), "Reset must enter _start")
    ASSERT(_bss_end <= _stack_top - 16K, "Image overlaps reserved stack")
}

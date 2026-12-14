`ifndef CPU_BOOT_SDRAM_SMOKE_PROGRAM_VH
`define CPU_BOOT_SDRAM_SMOKE_PROGRAM_VH

// Program words used by BootRom to verify SDRAM before publishing the signature.
`define SDRAM_SMOKE_WORD_COUNT    4'd8
`define SDRAM_SMOKE_SET_ADDRESS   32'h10000093 // addi x1, x0, 0x100
`define SDRAM_SMOKE_SET_VALUE     32'h02a00113 // addi x2, x0, 42
`define SDRAM_SMOKE_STORE_VALUE   32'h0020a023 // sw   x2, 0(x1)
`define SDRAM_SMOKE_LOAD_VALUE    32'h0000a183 // lw   x3, 0(x1)
`define SDRAM_SMOKE_CHECK_VALUE   32'h00219663 // bne  x3, x2, fail
`define SDRAM_SMOKE_STORE_RESULT  32'h0030a223 // sw   x3, 4(x1)
`define SDRAM_SMOKE_STOP          32'h0000006f // jal  x0, .

`endif

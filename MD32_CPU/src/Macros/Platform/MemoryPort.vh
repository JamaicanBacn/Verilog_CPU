`ifndef CPU_PLATFORM_MEMORY_PORT_VH
`define CPU_PLATFORM_MEMORY_PORT_VH

// Project-local CPU-to-SDRAM port. See ../../CPU/Pipeline/Memory/MemoryAccess.v for
// byte selection and ../../SoC/SDRAM.sv for the request and response.
// RISC-V Volume I, section 2.6, defines byte addressing and load/store sizes.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=50
`define MEM_BYTE_OFFSET_BITS   2  // The low two address bits select one of four byte lanes.
`define MEM_WORD_BYTES         (32'd1 << `MEM_BYTE_OFFSET_BITS)  // Four bytes per 32-bit port word.
`define MEM_BITS_PER_BYTE_LOG2 3  // Shift a byte offset left by three to obtain a bit offset.

// MemoryAccess shifts these masks left by the byte offset before a store.
// Here 1 enables a write. SDRAM.sv inverts the mask for the chip's DQM pins.
// EM638325, command 17: https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=17
`define MEM_BYTE_STROBES 4'b0001  // SB enables one byte, starting at lane zero before shifting.
`define MEM_HALF_STROBES 4'b0011  // SH enables two neighboring bytes before shifting.
`define MEM_WORD_STROBES 4'b1111  // SW and the boot loader enable all four bytes.

`endif

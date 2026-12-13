`ifndef CPU_PLATFORM_MEMORY_PORT_VH
`define CPU_PLATFORM_MEMORY_PORT_VH

// The SDRAM request port addresses bytes in a four-lane, 32-bit word.
`define MEM_BYTE_OFFSET_BITS 2
`define MEM_WORD_BYTES       (32'd1 << `MEM_BYTE_OFFSET_BITS)
`define MEM_BITS_PER_BYTE_LOG2 3
`define MEM_BYTE_STROBES     4'b0001
`define MEM_HALF_STROBES     4'b0011
`define MEM_WORD_STROBES     4'b1111

`endif

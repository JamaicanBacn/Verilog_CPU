`ifndef CPU_ISA_MACHINE_MODE_VH
`define CPU_ISA_MACHINE_MODE_VH

// RISC-V machine-mode encodings consumed by MachineTrap.

// Machine CSR addresses and the optional performance-monitor ranges.
`define RV_CSR_MSTATUS                     12'h300
`define RV_CSR_MISA                        12'h301
`define RV_CSR_MIE                         12'h304
`define RV_CSR_MTVEC                       12'h305
`define RV_CSR_MSTATUSH                    12'h310
`define RV_CSR_MCOUNTINHIBIT               12'h320
`define RV_CSR_MSCRATCH                    12'h340
`define RV_CSR_MEPC                        12'h341
`define RV_CSR_MCAUSE                      12'h342
`define RV_CSR_MTVAL                       12'h343
`define RV_CSR_MIP                         12'h344
`define RV_CSR_MCYCLE                      12'hb00
`define RV_CSR_MINSTRET                    12'hb02
`define RV_CSR_MCYCLEH                     12'hb80
`define RV_CSR_MINSTRETH                   12'hb82
`define RV_CSR_MVENDORID                   12'hf11
`define RV_CSR_MARCHID                     12'hf12
`define RV_CSR_MIMPID                      12'hf13
`define RV_CSR_MHARTID                     12'hf14
`define RV_CSR_MCONFIGPTR                  12'hf15
`define RV_CSR_MHPMCOUNTER3                12'hb03
`define RV_CSR_MHPMCOUNTER31               12'hb1f
`define RV_CSR_MHPMCOUNTER3H               12'hb83
`define RV_CSR_MHPMCOUNTER31H              12'hb9f
`define RV_CSR_MHPMEVENT3                  12'h323
`define RV_CSR_MHPMEVENT31                 12'h33f

// SYSTEM instruction encodings and CSR function bits.
`define RV_ECALL_INSTRUCTION               32'h0000_0073
`define RV_EBREAK_INSTRUCTION              32'h0010_0073
`define RV_MRET_INSTRUCTION                32'h3020_0073
`define RV_WFI_INSTRUCTION                 32'h1050_0073
`define RV_CSR_NO_OPERATION                2'b00
`define RV_CSR_REPLACE                     2'b01
`define RV_CSR_SET_BITS                    2'b10
`define RV_CSR_CLEAR_BITS                  2'b11
`define RV_CSR_ACCESS_MSB                  11
`define RV_CSR_ACCESS_LSB                  10
`define RV_CSR_READ_ONLY                   2'b11

// CSR layout and fixed RV32IM capabilities.
`define RV_MSTATUS_MIE_BIT                 3
`define RV_MSTATUS_MPIE_BIT                7
`define RV_MSTATUS_MPP_MSB                 12
`define RV_MSTATUS_MPP_LSB                 11
`define RV_MACHINE_MODE                    2'b11
`define RV_MCOUNTINHIBIT_CY_BIT            0
`define RV_MCOUNTINHIBIT_IR_BIT            2
`define RV_MISA_RV32                       32'h4000_0000
`define RV_MISA_EXT_I                      32'h0000_0100
`define RV_MISA_EXT_M                      32'h0000_1000

// Synchronous exception codes written to mcause.
`define RV_CAUSE_INSTRUCTION_MISALIGNED    32'd0
`define RV_CAUSE_INSTRUCTION_ACCESS_FAULT  32'd1
`define RV_CAUSE_ILLEGAL_INSTRUCTION       32'd2
`define RV_CAUSE_BREAKPOINT                32'd3
`define RV_CAUSE_LOAD_MISALIGNED           32'd4
`define RV_CAUSE_LOAD_ACCESS_FAULT         32'd5
`define RV_CAUSE_STORE_MISALIGNED          32'd6
`define RV_CAUSE_STORE_ACCESS_FAULT        32'd7
`define RV_CAUSE_MACHINE_ECALL             32'd11

`endif

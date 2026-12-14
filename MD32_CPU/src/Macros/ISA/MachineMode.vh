`ifndef CPU_ISA_MACHINE_MODE_VH
`define CPU_ISA_MACHINE_MODE_VH

// RISC-V machine-mode encodings consumed by MachineTrap.
// Offline copies: ../../../../docs/datasheets/RISC-V/

// Volume II, section 2.2 is the CSR address listing. Chapter 3 defines the registers.
// https://docs.riscv.org/reference/isa/v20240411/priv/priv-csrs.html
// https://docs.riscv.org/reference/isa/v20240411/priv/machine.html
`define RV_CSR_MSTATUS       12'h300  // Machine status, including global interrupt enable and saved trap state.
`define RV_CSR_MISA          12'h301  // Reports the base ISA width and supported single-letter extensions.
`define RV_CSR_MIE           12'h304  // Enable bits for individual machine interrupt sources.
`define RV_CSR_MTVEC         12'h305  // Trap-handler base address and vector mode.
`define RV_CSR_MSTATUSH      12'h310  // Additional machine status fields used on RV32.
`define RV_CSR_MCOUNTINHIBIT 12'h320  // Lets software freeze selected hardware counters.
`define RV_CSR_MSCRATCH      12'h340  // Scratch word for the machine-mode trap handler.
`define RV_CSR_MEPC          12'h341  // Saved instruction PC and MRET destination.
`define RV_CSR_MCAUSE        12'h342  // Identifies the interrupt or exception that caused entry.
`define RV_CSR_MTVAL         12'h343  // Carries details such as a faulting address or instruction bits.
`define RV_CSR_MIP           12'h344  // Pending bits for individual machine interrupt sources.
`define RV_CSR_MVENDORID     12'hf11  // Identifies the core vendor.
`define RV_CSR_MARCHID       12'hf12  // Identifies the core microarchitecture.
`define RV_CSR_MIMPID        12'hf13  // Identifies the implementation version.
`define RV_CSR_MHARTID       12'hf14  // Identifies this hardware thread, or hart.
`define RV_CSR_MCONFIGPTR    12'hf15  // Points to machine configuration data when provided.

// Volume II, section 3.1.10 covers machine counters and optional events.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-privileged.pdf#page=45
`define RV_CSR_MCYCLE        12'hb00  // Low 32 bits of the machine cycle counter on RV32.
`define RV_CSR_MINSTRET      12'hb02  // Low 32 bits of the retired-instruction counter on RV32.
`define RV_CSR_MCYCLEH       12'hb80  // High 32 bits of the machine cycle counter.
`define RV_CSR_MINSTRETH     12'hb82  // High 32 bits of the retired-instruction counter.
`define RV_CSR_MHPMCOUNTER3  12'hb03  // First low-half CSR for an optional performance counter.
`define RV_CSR_MHPMCOUNTER31 12'hb1f  // Last low-half CSR for an optional performance counter.
`define RV_CSR_MHPMCOUNTER3H 12'hb83  // First high-half CSR for an optional performance counter.
`define RV_CSR_MHPMCOUNTER31H 12'hb9f // Last high-half CSR for an optional performance counter.
`define RV_CSR_MHPMEVENT3    12'h323  // First CSR that selects which optional event a counter tracks.
`define RV_CSR_MHPMEVENT31   12'h33f  // Last CSR in the optional event selector range.

// SYSTEM instructions. Volume II, section 3.3 explains their behavior.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-privileged.pdf#page=56
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=574
// https://github.com/riscv/riscv-opcodes/blob/master/extensions/rv_system
`define RV_ECALL_INSTRUCTION  32'h0000_0073  // Request a service by entering the trap handler.
`define RV_EBREAK_INSTRUCTION 32'h0010_0073  // Enter the breakpoint trap handler on this core.
`define RV_MRET_INSTRUCTION   32'h3020_0073  // Return from a machine trap using mepc and mstatus.
`define RV_WFI_INSTRUCTION    32'h1050_0073  // Hint that the hart can wait for an interrupt.

// Zicsr uses the low two funct3 bits for the operation in this decoder.
// https://docs.riscv.org/reference/isa/v20240411/unpriv/zicsr.html
`define RV_CSR_NO_OPERATION 2'b00  // These funct3 bits do not select one of the six CSR operations.
`define RV_CSR_REPLACE      2'b01  // CSRRW/CSRRWI replace the selected CSR with the operand.
`define RV_CSR_SET_BITS     2'b10  // CSRRS/CSRRSI set the bits selected by the operand.
`define RV_CSR_CLEAR_BITS   2'b11  // CSRRC/CSRRCI clear the bits selected by the operand.

// Volume II, section 2.1 maps access permissions to CSR address bits.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-privileged.pdf#page=17
`define RV_CSR_ACCESS_MSB 11     // High bit of the address field used to determine read-only access.
`define RV_CSR_ACCESS_LSB 10     // Low bit of that same two-bit field.
`define RV_CSR_READ_ONLY  2'b11  // Writes to addresses with this field raise an illegal-instruction trap.

// Volume II, sections 3.1.6 and 3.1.6.1 describe the status fields and trap entry.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-privileged.pdf#page=31
`define RV_MSTATUS_MIE_BIT  3      // Global enable for machine interrupts.
`define RV_MSTATUS_MPIE_BIT 7      // Preserves MIE across trap entry and MRET.
`define RV_MSTATUS_MPP_MSB  12     // High bit of the saved privilege mode field.
`define RV_MSTATUS_MPP_LSB  11     // Low bit of the saved privilege mode field.
`define RV_MACHINE_MODE     2'b11  // MPP encoding for machine mode.

// Volume II, section 3.1.12 defines the counter-inhibit bits.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-privileged.pdf#page=46
`define RV_MCOUNTINHIBIT_CY_BIT 0  // When set, stops mcycle from incrementing.
`define RV_MCOUNTINHIBIT_IR_BIT 2  // When set, stops minstret from incrementing.

// Volume II, section 3.1.1 defines MXL and the extension bitmap in misa.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-privileged.pdf#page=27
`define RV_MISA_RV32  32'h4000_0000  // MXL=1 in bits [31:30] advertises a 32-bit base ISA.
`define RV_MISA_EXT_I 32'h0000_0100  // Bit 8 advertises the base integer instruction set.
`define RV_MISA_EXT_M 32'h0000_1000  // Bit 12 advertises integer multiply and divide.

// Volume II, Table 14 lists the synchronous exception codes saved in mcause.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-privileged.pdf#page=49
`define RV_CAUSE_INSTRUCTION_MISALIGNED   32'd0   // A taken branch or jump had a misaligned target.
`define RV_CAUSE_INSTRUCTION_ACCESS_FAULT 32'd1   // The memory system rejected the instruction fetch.
`define RV_CAUSE_ILLEGAL_INSTRUCTION      32'd2   // The instruction encoding or CSR access was illegal.
`define RV_CAUSE_BREAKPOINT               32'd3   // EBREAK reached the trap handler.
`define RV_CAUSE_LOAD_MISALIGNED          32'd4   // A load address failed the access-width alignment check.
`define RV_CAUSE_LOAD_ACCESS_FAULT        32'd5   // The memory system rejected a load.
`define RV_CAUSE_STORE_MISALIGNED         32'd6   // A store address failed the access-width alignment check.
`define RV_CAUSE_STORE_ACCESS_FAULT       32'd7   // The memory system rejected a store.
`define RV_CAUSE_MACHINE_ECALL            32'd11  // ECALL executed in machine mode.

`endif

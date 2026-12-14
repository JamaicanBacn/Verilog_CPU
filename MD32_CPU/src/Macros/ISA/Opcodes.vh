`ifndef CPU_ISA_OPCODES_VH
`define CPU_ISA_OPCODES_VH

// RISC-V major opcodes shared by decode, immediate generation, and control flow.
`define R_opcode        7'b0110011
`define I_opcode        7'b0010011
`define L_opcode        7'b0000011
`define S_opcode        7'b0100011
`define B_opcode        7'b1100011
`define JAL_opcode      7'b1101111
`define JALR_opcode     7'b1100111
`define LUI_opcode      7'b0110111
`define AUIPC_opcode    7'b0010111
`define SYSTEM_opcode   7'b1110011
`define MISC_MEM_opcode 7'b0001111

// Operand use for the standalone forwarding and load-use hazard units.
`define USES_RS1(op) (((op) == `R_opcode) || ((op) == `I_opcode) || ((op) == `L_opcode) || \
                      ((op) == `S_opcode) || ((op) == `B_opcode) || ((op) == `JALR_opcode))
`define USES_RS2(op) (((op) == `R_opcode) || ((op) == `S_opcode) || ((op) == `B_opcode))

`endif

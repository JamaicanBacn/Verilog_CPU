`ifndef CPU_ISA_INSTRUCTION_FIELDS_VH
`define CPU_ISA_INSTRUCTION_FIELDS_VH

// RV32 instruction fields. Pass a 32-bit instruction signal from any stage.
`define RV_OPCODE(inst) inst[6:0]
`define RV_RD(inst)     inst[11:7]
`define RV_FUNCT3(inst) inst[14:12]
`define RV_RS1(inst)    inst[19:15]
`define RV_RS2(inst)    inst[24:20]
`define RV_FUNCT7(inst) inst[31:25]

// RISC-V Volume I, sections 2.1–2.2, describes x0 and four-byte alignment
// for a core using only 32-bit instructions. Section 2.5.1 describes JALR.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=40
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=47
// Offline copy: ../../../../docs/datasheets/RISC-V/RISC-V-Unprivileged-20240411.pdf
`define RV_X0                     5'd0  // Register index for the hardwired zero register.
`define RV_INSTRUCTION_BYTES      32'd4 // Sequential PC step and JAL/JALR link offset.
`define RV_INSTRUCTION_ALIGN_BITS 2     // A taken branch or jump must have both low PC bits clear.
`define RV_INSTRUCTION_ALIGN_MASK (~(`RV_INSTRUCTION_BYTES - 32'd1)) // Clears both low bits for word-aligned PC CSRs.
`define RV_JALR_TARGET_MASK       32'hffff_fffe // Clears target bit zero before the alignment check.

// Volume I, Chapter 34 lists the encodings for RV32I and the M extension.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=573
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=575
`define RV_FUNCT7_BASE    7'h00  // Base register ALU operations and logical shift-immediate encodings.
`define RV_FUNCT7_M       7'h01  // Selects multiply/divide when the major opcode is OP.
`define RV_FUNCT7_SUB_SRA 7'h20  // Selects SUB or arithmetic right shift for the matching funct3.

`define RV_FUNCT3_ADD_SUB 3'd0  // ADD or SUB for OP, ADDI for OP-IMM.
`define RV_FUNCT3_SLL     3'd1  // Shift left and fill the empty bits with zeros.
`define RV_FUNCT3_SLT     3'd2  // Return 1 when the first signed operand is smaller.
`define RV_FUNCT3_SLTU    3'd3  // Return 1 when the first unsigned operand is smaller.
`define RV_FUNCT3_XOR     3'd4  // Bitwise exclusive OR.
`define RV_FUNCT3_SRL_SRA 3'd5  // Shift right. The upper encoding selects zero fill or sign fill.
`define RV_FUNCT3_OR      3'd6  // Bitwise inclusive OR.
`define RV_FUNCT3_AND     3'd7  // Bitwise AND.

`define RV_FUNCT3_MUL    3'd0  // Low 32 bits of the product.
`define RV_FUNCT3_MULH   3'd1  // High 32 bits of signed rs1 times signed rs2.
`define RV_FUNCT3_MULHSU 3'd2  // High 32 bits of signed rs1 times unsigned rs2.
`define RV_FUNCT3_MULHU  3'd3  // High 32 bits of unsigned rs1 times unsigned rs2.
`define RV_FUNCT3_DIV    3'd4  // Signed quotient, rounded toward zero.
`define RV_FUNCT3_DIVU   3'd5  // Unsigned quotient.
`define RV_FUNCT3_REM    3'd6  // Signed remainder.
`define RV_FUNCT3_REMU   3'd7  // Unsigned remainder.

// Branch and jump encodings are listed in Volume I, Chapter 34.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=573
`define RV_FUNCT3_BEQ  3'd0  // Take the branch when rs1 equals rs2.
`define RV_FUNCT3_BNE  3'd1  // Take the branch when rs1 differs from rs2.
`define RV_FUNCT3_BLT  3'd4  // Take the branch when signed rs1 is smaller than signed rs2.
`define RV_FUNCT3_BGE  3'd5  // Take the branch when signed rs1 is at least signed rs2.
`define RV_FUNCT3_BLTU 3'd6  // Take the branch when unsigned rs1 is smaller than unsigned rs2.
`define RV_FUNCT3_BGEU 3'd7  // Take the branch when unsigned rs1 is at least unsigned rs2.
`define RV_FUNCT3_JALR 3'd0  // Valid funct3 for an indirect jump with the JALR major opcode.

// Volume I, section 2.6 and the Chapter 34 load/store listings.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=50
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=573
`define RV_FUNCT3_MEM_BYTE          3'd0  // LB sign-extends one byte. SB stores the low byte.
`define RV_FUNCT3_MEM_HALF          3'd1  // LH sign-extends two bytes. SH stores the low halfword.
`define RV_FUNCT3_MEM_WORD          3'd2  // LW or SW transfers all 32 bits of the word.
`define RV_FUNCT3_MEM_BYTE_UNSIGNED 3'd4  // LBU zero-extends one byte.
`define RV_FUNCT3_MEM_HALF_UNSIGNED 3'd5  // LHU zero-extends two bytes.

// Volume I, section 2.7 describes FENCE. Chapter 6 specifies FENCE.I.
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=52
// https://docs.riscv.org/reference/isa/v20240411/_attachments/riscv-unprivileged.pdf#page=63
`define RV_FUNCT3_FENCE   3'd0  // Orders earlier memory operations before later ones as requested.
`define RV_FUNCT3_FENCE_I 3'd1  // Makes earlier stores visible to subsequent instruction fetches on this hart.

`endif

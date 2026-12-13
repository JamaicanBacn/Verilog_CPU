`ifndef CPU_ISA_INSTRUCTION_FIELDS_VH
`define CPU_ISA_INSTRUCTION_FIELDS_VH

// Fixed RV32 instruction and register properties used across the CPU stages.
`define RV_X0                     5'd0
`define RV_INSTRUCTION_BYTES      32'd4
`define RV_INSTRUCTION_ALIGN_BITS 2
`define RV_INSTRUCTION_ALIGN_MASK (~(`RV_INSTRUCTION_BYTES - 32'd1))
`define RV_JALR_TARGET_MASK       32'hffff_fffe

// Integer and M-extension function fields used by InstructionDecoder.
`define RV_FUNCT7_BASE   7'h00
`define RV_FUNCT7_M     7'h01
`define RV_FUNCT7_SUB_SRA 7'h20

`define RV_FUNCT3_ADD_SUB 3'd0
`define RV_FUNCT3_SLL     3'd1
`define RV_FUNCT3_SLT     3'd2
`define RV_FUNCT3_SLTU    3'd3
`define RV_FUNCT3_XOR     3'd4
`define RV_FUNCT3_SRL_SRA 3'd5
`define RV_FUNCT3_OR      3'd6
`define RV_FUNCT3_AND     3'd7

`define RV_FUNCT3_MUL    3'd0
`define RV_FUNCT3_MULH   3'd1
`define RV_FUNCT3_MULHSU 3'd2
`define RV_FUNCT3_MULHU  3'd3
`define RV_FUNCT3_DIV    3'd4
`define RV_FUNCT3_DIVU   3'd5
`define RV_FUNCT3_REM    3'd6
`define RV_FUNCT3_REMU   3'd7

// Branch comparisons and JALR validation are shared by decode and execute.
`define RV_FUNCT3_BEQ  3'd0
`define RV_FUNCT3_BNE  3'd1
`define RV_FUNCT3_BLT  3'd4
`define RV_FUNCT3_BGE  3'd5
`define RV_FUNCT3_BLTU 3'd6
`define RV_FUNCT3_BGEU 3'd7
`define RV_FUNCT3_JALR 3'd0

// Both loads and stores encode the access width. Unsigned forms apply to loads.
`define RV_FUNCT3_MEM_BYTE          3'd0
`define RV_FUNCT3_MEM_HALF          3'd1
`define RV_FUNCT3_MEM_WORD          3'd2
`define RV_FUNCT3_MEM_BYTE_UNSIGNED 3'd4
`define RV_FUNCT3_MEM_HALF_UNSIGNED 3'd5

`define RV_FUNCT3_FENCE   3'd0
`define RV_FUNCT3_FENCE_I 3'd1

`endif

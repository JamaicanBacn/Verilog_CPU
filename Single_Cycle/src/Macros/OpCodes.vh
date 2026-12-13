`ifndef CPU_OPCODES_VH
`define CPU_OPCODES_VH

`define R_opcode     7'b0110011
`define I_opcode     7'b0010011
`define L_opcode     7'b0000011
`define S_opcode     7'b0100011
`define B_opcode     7'b1100011
`define JAL_opcode   7'b1101111
`define JALR_opcode  7'b1100111
`define LUI_opcode   7'b0110111
`define AUIPC_opcode 7'b0010111
`define ECALL_opcode 7'b1110011
`define MISC_MEM_opcode 7'b0001111

`define HIGH 1'b1
`define LOW  1'b0

`define INVALID_OP 5'd0
`define NoOP       5'd0
`define ADD_OP     5'd1
`define SUB_OP     5'd2
`define MUL_OP     5'd3
`define SLL_OP     5'd4
`define MULH_OP    5'd5
`define SLT_OP     5'd6
`define MULHSU_OP  5'd7
`define SLTU_OP    5'd8
`define MULHU_OP   5'd9
`define XOR_OP     5'd10
`define DIV_OP     5'd11
`define SRL_OP     5'd12
`define SRA_OP     5'd13
`define DIVU_OP    5'd14
`define OR_OP      5'd15
`define REM_OP     5'd16
`define AND_OP     5'd17
`define REMU_OP    5'd18
`define PASS_B_OP  5'd19

`define ALUSRC_RS2    2'b00
`define ALUSRC_IMM    2'b01
`define ALUSRC_PC_IMM 2'b10
`define ALUSRC_LINK   2'b11

`define USES_RS1(op) (((op) == `R_opcode) || ((op) == `I_opcode) || ((op) == `L_opcode) || ((op) == `S_opcode) || ((op) == `B_opcode) || ((op) == `JALR_opcode))
`define USES_RS2(op) (((op) == `R_opcode) || ((op) == `S_opcode) || ((op) == `B_opcode))

`endif

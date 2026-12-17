`ifndef CPU_DATAPATH_EXECUTION_CONTROLS_VH
`define CPU_DATAPATH_EXECUTION_CONTROLS_VH

// Internal ALU operation selectors passed from decode to execute.
`define INVALID_OP 5'd0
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

// Operand mux selections shared by InstructionDecoder and ExecuteStage.
`define ALUSRC_RS2    2'b00
`define ALUSRC_IMM    2'b01
`define ALUSRC_PC_IMM 2'b10
`define ALUSRC_LINK   2'b11

// Forwarding selectors shared by the control logic and its data mux.
`define FWD_NONE      2'b00
`define FWD_EXMEM_ALU 2'b01
`define FWD_MEMWB_ALU 2'b10
`define FWD_MEMWB_LOAD 2'b11

// The multiply and divide units process one bit per cycle, starting at zero.
`define MULDIV_LAST_STEP 5'd31

`endif

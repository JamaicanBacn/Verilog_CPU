`ifndef CPU_PLATFORM_EM638325_VH
`define CPU_PLATFORM_EM638325_VH

// EM638325 SDRAM geometry. Columns count 32-bit words.
`define EM638325_BANK_BITS   2
`define EM638325_ROW_BITS    11
`define EM638325_COLUMN_BITS 8

// Command encodings in RAS#, CAS#, WE# order while the chip is selected.
`define EM638325_CMD_NOP     3'b111
`define EM638325_CMD_ACT     3'b011
`define EM638325_CMD_READ    3'b101
`define EM638325_CMD_WRITE   3'b100
`define EM638325_CMD_PRE     3'b010
`define EM638325_CMD_REFRESH 3'b001
`define EM638325_CMD_MODE    3'b000

// Minimum times in nanoseconds used by the controller. Refresh is the deadline.
`define EM638325_POWERUP_NS 200000
`define EM638325_TRCD_NS    21
`define EM638325_TRP_NS     21
`define EM638325_TRFC_NS    63
`define EM638325_TRAS_NS    42
`define EM638325_TREFI_NS   15625

// The mode word selects sequential single-word bursts and CAS latency two.
`define EM638325_MODE_SINGLE_WORD_CAS2 11'h020
`define EM638325_CAS_CYCLES           2
`define EM638325_MODE_RECOVERY_CYCLES 2
`define EM638325_WRITE_RECOVERY_CYCLES 2
`define EM638325_PRECHARGE_ALL_BANKS  11'b10000000000
`define EM638325_DQM_MASK_ALL         4'b1111
`define EM638325_DQM_UNMASKED         4'b0000

`endif

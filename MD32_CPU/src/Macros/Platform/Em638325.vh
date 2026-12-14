`ifndef CPU_PLATFORM_EM638325_VH
`define CPU_PLATFORM_EM638325_VH

// Etron EM638325 Rev. 3.2, device overview.
// https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=1
// Offline copy: ../../../../docs/datasheets/SDRAM/EM638325-rev3.2.pdf
`define EM638325_BANK_BITS    2  // Selects one of four independent banks.
`define EM638325_ROW_BITS    11  // Selects one of 2048 rows within a bank.
`define EM638325_COLUMN_BITS  8  // Selects one of 256 32-bit words within the open row.

// Table 4 lists the active-low RAS#, CAS#, WE# pin levels with CS# low.
// https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=6
`define EM638325_CMD_NOP     3'b111  // Idle command used while waiting between operations.
`define EM638325_CMD_ACT     3'b011  // Open the addressed row in the selected bank.
`define EM638325_CMD_READ    3'b101  // Read from the addressed column of the open row.
`define EM638325_CMD_WRITE   3'b100  // Write enabled byte lanes to the addressed column.
`define EM638325_CMD_PRE     3'b010  // Close the open row and precharge the bank.
`define EM638325_CMD_REFRESH 3'b001  // Refresh using the chip's internal row counter.
`define EM638325_CMD_MODE    3'b000  // Load the mode register from the address pins.
`define EM638325_PRECHARGE_ALL_BANKS 11'b10000000000  // A10 high applies PRECHARGE to every bank.

// Power-up sequence, note 11.
// https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=21
`define EM638325_POWERUP_NS 200000  // Wait 200 us with the clock stable before enabling the chip.

// Table 16 gives the AC timings. The controller uses the -7 timing column.
// https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=20
`define EM638325_TRCD_NS    21  // Minimum time from ACTIVATE to READ or WRITE in the same bank.
`define EM638325_TRP_NS     21  // Minimum time from PRECHARGE to ACTIVATE or REFRESH.
`define EM638325_TRAS_NS    42  // Minimum time a row stays open before PRECHARGE.
`define EM638325_WRITE_RECOVERY_CYCLES 2  // Wait at least two clocks from the last write data to PRECHARGE.

// AutoRefresh uses tRC as its recovery time and requires 4096 refreshes per 64 ms.
// https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=16
`define EM638325_TRFC_NS    63     // Minimum time from AUTO REFRESH to the next active command, using -7 tRC.
`define EM638325_TREFI_NS   15625  // Evenly spaced refresh interval, 64 ms divided by 4096.

// Table 5 explains the mode bits and Figure 16 shows the recovery time.
// https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=13
`define EM638325_MODE_SINGLE_WORD_CAS2 11'h020  // A[6:4]=010 sets CAS 2, A3=0 selects sequential bursts, and A[2:0]=000 sets length one.
`define EM638325_CAS_CYCLES            2        // Clock intervals from READ to the first data word.
`define EM638325_MODE_RECOVERY_CYCLES  2        // Wait two clocks after programming the mode register (tMRD).

// Command 17 describes the data mask bits, one per byte lane.
// https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf#page=17
`define EM638325_DQM_MASK_ALL 4'b1111  // Mask all four bytes during initialization.
`define EM638325_DQM_UNMASKED 4'b0000  // Leave all four bytes unmasked for a normal read.

`endif

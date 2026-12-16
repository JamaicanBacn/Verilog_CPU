
// One RVFI channel for the single-retirement MD32 core.
module RVFI_Monitor #(
    parameter XLEN = 32,
    parameter ILEN = 32
)(
    // Clock and reset
    input wire clk,                      // Sample events on the core clock.
    input wire rst_n,                    // Active low. CPU_Core.reset is active high.

    // Fetch stage
    input wire [XLEN-1:0] pc,            // Current instruction or failed fetch address.
    input wire i_rsp_valid,              // Instruction memory presents a response.
    input wire i_rsp_ready,              // Core can accept the response.
    input wire i_rsp_error,              // Accepted fetch response indicates a fault.
    input wire fetched,                  // Successful fetch loads IF/ID on this edge.
    input wire [ILEN-1:0] instruction,   // IF/ID instruction available after that edge.

    // Decode stage
    input wire [XLEN-1:0] decode_a,      // Original rs1 value before writeback.
    input wire [XLEN-1:0] decode_b,      // Original rs2 value before writeback.
    input wire [4:0] decode_rd,          // Destination used by CSR writeback.

    // Execute stage and control flow
    input wire [XLEN-1:0] branch_target, // Computed branch or jump destination.
    input wire mem_redirect,             // Selects branch_target at normal retirement.

    // Memory stage request. Sample when valid and ready are both high.
    input wire d_req_valid,              // Core presents a load or store.
    input wire d_req_ready,              // Bus can accept the request.
    input wire d_req_write,              // High for stores, low for loads.
    input wire [XLEN-1:0] d_req_addr,    // Effective byte address.
    input wire [XLEN-1:0] d_req_wdata,   // Store data shifted into the selected lanes.
    input wire [XLEN/8-1:0] d_req_wstrb, // MD32 computes byte lanes for loads and stores.

    // Memory stage response
    input wire d_rsp_valid,              // Bus presents a transaction result.
    input wire d_rsp_ready,              // Core can accept the result.
    input wire d_rsp_error,              // Accepted response indicates an access fault.
    input wire [XLEN-1:0] d_rsp_rdata,   // Raw load word before extraction and extension.

    // Writeback stage
    input wire retire,                   // Normal instruction commits in WRITEBACK.
    input wire wb_write,                 // Instruction requests a register write.
    input wire [4:0] wb_rd,              // Destination register number, possibly x0.
    input wire wb_load,                  // Selects wb_load_data instead of wb_result.
    input wire [XLEN-1:0] wb_load_data,  // Load result after extraction and extension.
    input wire [XLEN-1:0] wb_result,     // Register result for a non-load instruction.

    // System instructions, traps and retirement
    input wire system_writeback,         // CSR instruction writes csr_rdata to decode_rd.
    input wire [XLEN-1:0] csr_rdata,     // CSR value before the instruction updates it.
    input wire system_redirect,          // Trap entry or MRET redirects the PC.
    input wire [XLEN-1:0] system_pc,     // Trap handler or saved return address.
    input wire trap,                     // Exception entry only, excluding MRET.
    input wire retired,                  // Normal or system instruction completed successfully.

    // Instruction and execution status
    output wire rvfi_valid,
    output wire [63:0] rvfi_order,
    output wire [ILEN-1:0] rvfi_insn,
    output wire rvfi_trap,
    output wire rvfi_halt,
    output wire rvfi_intr,
    output wire [1:0] rvfi_mode,
    output wire [1:0] rvfi_ixl,

    // Register numbers select one of 32 integer registers.
    output wire [4:0] rvfi_rs1_addr,
    output wire [4:0] rvfi_rs2_addr,
    output wire [4:0] rvfi_rd_addr,
    output wire [XLEN-1:0] rvfi_rs1_rdata,
    output wire [XLEN-1:0] rvfi_rs2_rdata,
    output wire [XLEN-1:0] rvfi_rd_wdata,
    output wire [XLEN-1:0] rvfi_pc_rdata,
    output wire [XLEN-1:0] rvfi_pc_wdata,

    // Each mask bit selects one byte of the memory data.
    output wire [XLEN-1:0] rvfi_mem_addr,
    output wire [XLEN/8-1:0] rvfi_mem_rmask,
    output wire [XLEN/8-1:0] rvfi_mem_wmask,
    output wire [XLEN-1:0] rvfi_mem_wdata,
    output wire [XLEN-1:0] rvfi_mem_rdata
);



endmodule

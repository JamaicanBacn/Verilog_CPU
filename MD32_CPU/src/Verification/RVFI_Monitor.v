`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/ISA/Opcodes.vh"

// One RVFI channel for the single-retirement MD32 core.
module RVFI_Monitor #(
    parameter XLEN = 32,
    parameter ILEN = 32
)(
    // Clock and reset
    input wire clk,                      // Sample events on the core clock.
    input wire rst_n,                    // Active low. CPUCore.reset is active high.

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
    input wire data_response_available,              // Bus presents a transaction result.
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
    output wire rvfi_valid,                   // High when this cycle carries a complete instruction record.
    output wire [63:0] rvfi_order,            // Sequential record number, starting at zero.
    output wire [ILEN-1:0] rvfi_insn,         // Machine code of the reported instruction.
    output wire rvfi_trap,                    // High if the instruction raised an exception.
    output wire rvfi_halt,                    // Marks the last instruction before the core halts.
    output wire rvfi_intr,                    // Marks the first instruction in a trap handler.
    output wire [1:0] rvfi_mode,              // Privilege mode during execution (11 for machine mode).
    output wire [1:0] rvfi_ixl,               // Integer register width encoding (01 for RV32).

    // Register numbers select one of 32 integer registers.
    output wire [4:0] rvfi_rs1_addr,          // Number of the first source register.
    output wire [4:0] rvfi_rs2_addr,          // Number of the second source register.
    output wire [4:0] rvfi_rd_addr,           // Destination register number, or zero if there is no write.
    output wire [XLEN-1:0] rvfi_rs1_rdata,    // Value of rs1 before the instruction executes.
    output wire [XLEN-1:0] rvfi_rs2_rdata,    // Value of rs2 before the instruction executes.
    output wire [XLEN-1:0] rvfi_rd_wdata,     // Value written to rd, or zero for x0.
    output wire [XLEN-1:0] rvfi_pc_rdata,     // Address of the reported instruction.
    output wire [XLEN-1:0] rvfi_pc_wdata,     // Next PC after the instruction executes.

    // Each mask bit selects one byte of the memory data.
    output wire [XLEN-1:0] rvfi_mem_addr,     // Base address for the reported memory byte lanes.
    output wire [XLEN/8-1:0] rvfi_mem_rmask,  // One bit per byte read from memory.
    output wire [XLEN/8-1:0] rvfi_mem_wmask,  // One bit per byte written to memory.
    output wire [XLEN-1:0] rvfi_mem_wdata,    // Store data in the lanes selected by rvfi_mem_wmask.
    output wire [XLEN-1:0] rvfi_mem_rdata     // Load data in the lanes selected by rvfi_mem_rmask.
);

// Instruction tracking. MD32 has one instruction in flight at a time.
reg [63:0] order_counter;          // Number to give the next record, including traps.
reg capture_decode;                // Decode inputs are due one cycle after a successful fetch.
reg trap_pending;                  // The next record belongs to the first handler instruction.
reg [XLEN-1:0] saved_pc;           // Address at which the current instruction was fetched.
reg [ILEN-1:0] saved_instruction;  // Instruction bits, including the encoded source registers.
reg [XLEN-1:0] saved_rs1_data;     // Original rs1 value before writeback can change it.
reg [XLEN-1:0] saved_rs2_data;     // Original rs2 value before writeback can change it.

// Memory request and response can arrive several cycles apart.
reg memory_pending;                // An accepted request is waiting for its response.
reg memory_complete;               // A successful response is ready to report at retirement.
reg [XLEN-1:0] saved_mem_addr;     // Effective byte address captured with the request.
reg [XLEN/8-1:0] saved_mem_rmask;  // Requested load lanes, zero for a store.
reg [XLEN/8-1:0] saved_mem_wmask;  // Requested store lanes, zero for a load.
reg [XLEN-1:0] saved_mem_wdata;    // Store data held after the request leaves the bus.
reg [XLEN-1:0] saved_mem_rdata;    // Raw load response before extraction and extension.

// Completed record. Keep these fields together while the next fetch begins.
reg record_valid;                  // The record is available for the testbench to sample.
reg [63:0] record_order;           // Sequence number assigned before order_counter advances.
reg [ILEN-1:0] record_insn;        // Instruction bits associated with this record.
reg record_trap;                   // This instruction raised an exception.
reg record_halt;                   // This is the final instruction before a halt.
reg record_intr;                   // This instruction starts a trap handler.
reg [1:0] record_mode;             // Privilege mode in which this instruction executed.
reg [1:0] record_ixl;              // Encoded integer register width for this instruction.

// Register file and program counter effects
reg [4:0] record_rs1_addr;         // First source register number, zero when unused.
reg [4:0] record_rs2_addr;         // Second source register number, zero when unused.
reg [4:0] record_rd_addr;          // Actual destination register, zero when no write occurs.
reg [XLEN-1:0] record_rs1_rdata;   // First source value before the instruction executed.
reg [XLEN-1:0] record_rs2_rdata;   // Second source value before the instruction executed.
reg [XLEN-1:0] record_rd_wdata;    // Final writeback value, zero for x0.
reg [XLEN-1:0] record_pc_rdata;    // PC of the reported instruction.
reg [XLEN-1:0] record_pc_wdata;    // Next PC after sequential execution or a redirect.

// Memory effects using the aligned RVFI byte-lane convention
reg [XLEN-1:0] record_mem_addr;    // Word-aligned base address for the reported lanes.
reg [XLEN/8-1:0] record_mem_rmask; // Bytes read by this instruction, zero without a load.
reg [XLEN/8-1:0] record_mem_wmask; // Bytes written by this instruction, zero without a store.
reg [XLEN-1:0] record_mem_wdata;   // Store bytes in the lanes selected by record_mem_wmask.
reg [XLEN-1:0] record_mem_rdata;   // Load bytes in the lanes selected by record_mem_rmask.



// Reset all state on the active-low reset signal. The testbench will sample the RVFI outputs

// IF/ID changes just after the fetch edge. Wait one clock to sample the
// decoded instruction and operands, before writeback can overwrite a source.
always @(posedge clk) begin
    if (!rst_n) begin
        capture_decode <= 0;
        saved_pc <= 0;
        saved_instruction <= 0;
        saved_rs1_data <= 0;
        saved_rs2_data <= 0;
    end else begin
        capture_decode <= fetched;
        if (fetched)
            saved_pc <= pc;
        if (capture_decode) begin
            saved_instruction <= instruction;
            saved_rs1_data <= decode_a;
            saved_rs2_data <= decode_b;
        end
    end
end

// A trap produces a trace entry even though it does not increment minstret.
wire report_event = retired || trap;
wire fetch_fault = i_rsp_valid && i_rsp_ready && i_rsp_error;

// The bus returns at most one outstanding response, strictly after its
// request. Keep the raw word for RVFI even when writeback sign-extends a byte.
always @(posedge clk) begin
    if (!rst_n || report_event) begin
        memory_pending <= 0;
        memory_complete <= 0;
        saved_mem_addr <= 0;
        saved_mem_rmask <= 0;
        saved_mem_wmask <= 0;
        saved_mem_wdata <= 0;
        saved_mem_rdata <= 0;
    end else if (d_req_valid && d_req_ready) begin
        memory_pending <= 1;
        saved_mem_addr <= d_req_addr;
        saved_mem_rmask <= d_req_write ? 0 : d_req_wstrb;
        saved_mem_wmask <= d_req_write ? d_req_wstrb : 0;
        saved_mem_wdata <= d_req_write ? d_req_wdata : 0;
    end else if (memory_pending && data_response_available && d_rsp_ready) begin
        memory_pending <= 0;
        memory_complete <= !d_rsp_error;
        if (|saved_mem_rmask)
            saved_mem_rdata <= d_rsp_rdata;
    end
end

// An illegal instruction traps on the decode edge itself. Bypass the saved
// registers in that case. On a fetch fault IF/ID still holds an older word.
wire [ILEN-1:0] insn = fetch_fault ? 0 :
                       capture_decode ? instruction : saved_instruction;
wire [XLEN-1:0] operand_a = capture_decode ? decode_a : saved_rs1_data;
wire [XLEN-1:0] operand_b = capture_decode ? decode_b : saved_rs2_data;
wire [6:0] opcode = `RV_OPCODE(insn);
// CSR register forms use rs1. Immediate forms encode a constant there.
wire csr_rs1 = opcode == `SYSTEM_opcode && !insn[14] && (|insn[13:12]);
wire [4:0] rs1 = (`USES_RS1(opcode) || csr_rs1) ? `RV_RS1(insn) : 0;
wire [4:0] rs2 = `USES_RS2(opcode) ? `RV_RS2(insn) : 0;

// Follow the same write port and PC priorities as CPUCore. Ignore writes
// to x0 and suppress side effects for instructions that raise exceptions.
wire [4:0] dest = trap ? 0 : system_writeback ? decode_rd :
                  (retire && wb_write) ? wb_rd : 0;
wire [XLEN-1:0] result = system_writeback ? csr_rdata :
                         wb_load ? wb_load_data : wb_result;
wire [XLEN-1:0] next_pc = system_redirect ? system_pc :
                          (retire && mem_redirect) ? branch_target : pc + 4;
wire report_memory = memory_complete && !trap;

// Publish one coherent snapshot after the commit edge. Nonblocking writes
// let us copy the old transaction on the same edge that clears its storage.
always @(posedge clk) begin
    if (!rst_n) begin
        order_counter <= 0;
        trap_pending <= 0;
        record_valid <= 0;
        record_order <= 0;
        record_insn <= 0;
        record_trap <= 0;
        record_halt <= 0;
        record_intr <= 0;
        record_mode <= 0;
        record_ixl <= 0;
        record_rs1_addr <= 0;
        record_rs2_addr <= 0;
        record_rd_addr <= 0;
        record_rs1_rdata <= 0;
        record_rs2_rdata <= 0;
        record_rd_wdata <= 0;
        record_pc_rdata <= 0;
        record_pc_wdata <= 0;
        record_mem_addr <= 0;
        record_mem_rmask <= 0;
        record_mem_wmask <= 0;
        record_mem_wdata <= 0;
        record_mem_rdata <= 0;
    end else begin
        record_valid <= report_event;
        if (report_event) begin
            record_order <= order_counter;
            order_counter <= order_counter + 1'b1;
            record_insn <= insn;
            record_trap <= trap;
            // A trap marks this record and the next handler's first record.
            record_intr <= trap_pending;
            trap_pending <= trap;
            record_halt <= 0;       // WFI currently completes without halting.
            record_mode <= 2'b11;   // Machine mode only.
            record_ixl <= 2'b01;    // RV32.

            record_rs1_addr <= rs1;
            record_rs2_addr <= rs2;
            record_rs1_rdata <= rs1 == 0 ? 0 : operand_a;
            record_rs2_rdata <= rs2 == 0 ? 0 : operand_b;
            record_rd_addr <= dest;
            record_rd_wdata <= dest == 0 ? 0 : result;
            record_pc_rdata <= fetch_fault ? pc : saved_pc;
            record_pc_wdata <= next_pc;

            // RISCV_FORMAL_ALIGNED_MEM uses the word base and shifted lanes.
            record_mem_addr <= report_memory ? {saved_mem_addr[XLEN-1:2], 2'b00} : 0;
            record_mem_rmask <= report_memory ? saved_mem_rmask : 0;
            record_mem_wmask <= report_memory ? saved_mem_wmask : 0;
            record_mem_rdata <= report_memory ? saved_mem_rdata : 0;
            record_mem_wdata <= report_memory ? saved_mem_wdata : 0;
        end
    end
end

// Consumers sample the registered fields only while rvfi_valid is high.
assign rvfi_valid = record_valid;
assign rvfi_order = record_order;
assign rvfi_insn = record_insn;
assign rvfi_trap = record_trap;
assign rvfi_halt = record_halt;
assign rvfi_intr = record_intr;
assign rvfi_mode = record_mode;
assign rvfi_ixl = record_ixl;
assign rvfi_rs1_addr = record_rs1_addr;
assign rvfi_rs2_addr = record_rs2_addr;
assign rvfi_rd_addr = record_rd_addr;
assign rvfi_rs1_rdata = record_rs1_rdata;
assign rvfi_rs2_rdata = record_rs2_rdata;
assign rvfi_rd_wdata = record_rd_wdata;
assign rvfi_pc_rdata = record_pc_rdata;
assign rvfi_pc_wdata = record_pc_wdata;
assign rvfi_mem_addr = record_mem_addr;
assign rvfi_mem_rmask = record_mem_rmask;
assign rvfi_mem_wmask = record_mem_wmask;
assign rvfi_mem_wdata = record_mem_wdata;
assign rvfi_mem_rdata = record_mem_rdata;

endmodule

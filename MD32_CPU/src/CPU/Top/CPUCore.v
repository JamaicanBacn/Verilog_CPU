// Each port holds valid and its payload until ready. The target returns
// one response per request, no earlier than the following cycle.
module CPUCore #(
    parameter [31:0] RESET_VECTOR = 0
) (
    input wire sys_clk,
    /* verilator lint_off SYNCASYNCNET */
    input wire reset,
    /* verilator lint_on SYNCASYNCNET */
    output wire fault, retired,
`ifdef MD32_RVFI
    // Only the verification build exposes the single retirement channel.
    output wire rvfi_valid,
    output wire [63:0] rvfi_order,
    output wire [31:0] rvfi_insn,
    output wire rvfi_trap,
    output wire rvfi_halt,
    output wire rvfi_intr,
    output wire [1:0] rvfi_mode,
    output wire [1:0] rvfi_ixl,
    output wire [4:0] rvfi_rs1_addr,
    output wire [4:0] rvfi_rs2_addr,
    output wire [4:0] rvfi_rd_addr,
    output wire [31:0] rvfi_rs1_rdata,
    output wire [31:0] rvfi_rs2_rdata,
    output wire [31:0] rvfi_rd_wdata,
    output wire [31:0] rvfi_pc_rdata,
    output wire [31:0] rvfi_pc_wdata,
    output wire [31:0] rvfi_mem_addr,
    output wire [3:0] rvfi_mem_rmask,
    output wire [3:0] rvfi_mem_wmask,
    output wire [31:0] rvfi_mem_wdata,
    output wire [31:0] rvfi_mem_rdata,
`endif

    output wire i_req_valid,
    output wire [31:0] i_req_addr,
    input wire i_req_ready, instruction_response_available, i_rsp_error,
    input wire [31:0] i_rsp_rdata,
    output wire i_rsp_ready,

    output wire d_req_valid, d_req_write,
    output wire [31:0] d_req_addr, d_req_wdata,
    output wire [3:0] d_req_wstrb,
    input wire d_req_ready, data_response_available, d_rsp_error,
    input wire [31:0] d_rsp_rdata,
    output wire d_rsp_ready
);

wire system_valid, system_writeback, system_redirect;
wire [31:0] system_pc, csr_rdata;
wire execute_system, retire, mem_store;
wire fetch_error, decode_error, target_misaligned, data_misaligned, data_error;
wire [31:0] trap_pc, instruction, decode_a, branch_target, mem_address;
wire wb_redirect, wb_write, wb_load;
wire [31:0] trace_pc, trace_instruction, trace_a, trace_b, wb_target;
wire [31:0] wb_load_data, wb_result;
wire [4:0] decode_rd, wb_rd;

Pipeline #(.RESET_VECTOR(RESET_VECTOR)) pipeline (
    .sys_clk(sys_clk), .reset(reset), .fault(fault),
    .i_req_valid(i_req_valid), .i_req_addr(i_req_addr), .i_req_ready(i_req_ready),
    .instruction_response_available(instruction_response_available), .i_rsp_error(i_rsp_error), .i_rsp_rdata(i_rsp_rdata),
    .i_rsp_ready(i_rsp_ready), .d_req_valid(d_req_valid), .d_req_write(d_req_write),
    .d_req_addr(d_req_addr), .d_req_wdata(d_req_wdata), .d_req_wstrb(d_req_wstrb),
    .d_req_ready(d_req_ready), .data_response_available(data_response_available), .d_rsp_error(d_rsp_error),
    .d_rsp_rdata(d_rsp_rdata), .d_rsp_ready(d_rsp_ready), .system_valid(system_valid),
    .system_writeback(system_writeback), .system_redirect(system_redirect), .system_pc(system_pc),
    .csr_rdata(csr_rdata), .execute_system(execute_system), .retire(retire),
    .mem_store(mem_store), .fetch_error(fetch_error), .decode_error(decode_error),
    .target_misaligned(target_misaligned), .data_misaligned(data_misaligned), .data_error(data_error),
    .trap_pc(trap_pc), .instruction(instruction), .decode_a(decode_a),
    .branch_target(branch_target), .mem_address(mem_address),
    .trace_pc(trace_pc), .trace_instruction(trace_instruction),
    .trace_a(trace_a), .trace_b(trace_b), .wb_target(wb_target),
    .wb_redirect(wb_redirect), .wb_write(wb_write), .wb_load(wb_load),
    .wb_load_data(wb_load_data), .wb_result(wb_result),
    .decode_rd(decode_rd), .wb_rd(wb_rd)
);

MachineTrap machine (
    .clk(sys_clk), .reset(reset), .execute(execute_system), .retire(retire), .retired(retired),
    .instruction(instruction), .instruction_pc(trap_pc), .rs1_value(decode_a),
    .fetch_error(fetch_error), .decode_error(decode_error), .target_misaligned(target_misaligned),
    .data_misaligned(data_misaligned), .data_error(data_error), .branch_target(branch_target),
    .data_address(mem_address), .data_store(mem_store),
    .valid(system_valid), .writeback(system_writeback), .redirect(system_redirect),
    .redirect_pc(system_pc), .csr_rdata(csr_rdata)
);

`ifdef MD32_RVFI
// The only system redirects are trap entry and MRET. MRET retires, so
// excluding retired redirects isolates the trap without changing MachineTrap.
// None of the monitor outputs feed the CPU datapath or control signals.
RVFI_Monitor monitor (
    .clk(sys_clk),
    .rst_n(!reset),
    .pc(trace_pc),
    .fetch_error(fetch_error),
    .instruction(trace_instruction),
    .operand_a(trace_a),
    .operand_b(trace_b),
    .decode_rd(decode_rd),
    .branch_target(wb_target),
    .wb_redirect(wb_redirect),
    .d_req_valid(d_req_valid),
    .d_req_ready(d_req_ready),
    .d_req_write(d_req_write),
    .d_req_addr(d_req_addr),
    .d_req_wdata(d_req_wdata),
    .d_req_wstrb(d_req_wstrb),
    .data_response_available(data_response_available),
    .d_rsp_ready(d_rsp_ready),
    .d_rsp_error(d_rsp_error),
    .d_rsp_rdata(d_rsp_rdata),
    .retire(retire),
    .wb_write(wb_write),
    .wb_rd(wb_rd),
    .wb_load(wb_load),
    .wb_load_data(wb_load_data),
    .wb_result(wb_result),
    .system_writeback(system_writeback),
    .csr_rdata(csr_rdata),
    .system_redirect(system_redirect),
    .system_pc(system_pc),
    .trap(system_redirect && !retired),
    .retired(retired),
    .rvfi_valid(rvfi_valid),
    .rvfi_order(rvfi_order),
    .rvfi_insn(rvfi_insn),
    .rvfi_trap(rvfi_trap),
    .rvfi_halt(rvfi_halt),
    .rvfi_intr(rvfi_intr),
    .rvfi_mode(rvfi_mode),
    .rvfi_ixl(rvfi_ixl),
    .rvfi_rs1_addr(rvfi_rs1_addr),
    .rvfi_rs2_addr(rvfi_rs2_addr),
    .rvfi_rd_addr(rvfi_rd_addr),
    .rvfi_rs1_rdata(rvfi_rs1_rdata),
    .rvfi_rs2_rdata(rvfi_rs2_rdata),
    .rvfi_rd_wdata(rvfi_rd_wdata),
    .rvfi_pc_rdata(rvfi_pc_rdata),
    .rvfi_pc_wdata(rvfi_pc_wdata),
    .rvfi_mem_addr(rvfi_mem_addr),
    .rvfi_mem_rmask(rvfi_mem_rmask),
    .rvfi_mem_wmask(rvfi_mem_wmask),
    .rvfi_mem_wdata(rvfi_mem_wdata),
    .rvfi_mem_rdata(rvfi_mem_rdata)
);
`endif

endmodule

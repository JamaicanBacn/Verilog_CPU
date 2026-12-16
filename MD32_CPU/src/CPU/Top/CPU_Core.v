`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"
`include "./Macros/Platform/MemoryPort.vh"

// Each port holds valid and its payload until ready. The target returns
// one response per request, no earlier than the following cycle.
module CPU_Core #(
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
    input wire i_req_ready, i_rsp_valid, i_rsp_error,
    input wire [31:0] i_rsp_rdata,
    output wire i_rsp_ready,

    output wire d_req_valid, d_req_write,
    output wire [31:0] d_req_addr, d_req_wdata,
    output wire [3:0] d_req_wstrb,
    input wire d_req_ready, d_rsp_valid, d_rsp_error,
    input wire [31:0] d_rsp_rdata,
    output wire d_rsp_ready
);

localparam [3:0] FETCH_REQUEST = 0, FETCH_RESPONSE = 1, DECODE = 2,
                 EXECUTE = 3, EXECUTE_WAIT = 4, MEMORY = 5,
                 DATA_RESPONSE = 6, WRITEBACK = 7, FAULT = 8,
                 SYSTEM_EXECUTE = 9;

reg [3:0] state;

wire [31:0] pc, instruction, instruction_pc;
wire [31:0] decode_a, decode_b, decode_imm;
wire [4:0] decode_rd, decode_op;
wire [1:0] decode_src;
wire decode_load, decode_store, decode_write, decode_branch, decode_bubble;

wire [31:0] ex_instruction, ex_pc, ex_a, ex_b, ex_imm;
wire [4:0] ex_rd, ex_op;
wire [1:0] ex_src;
wire ex_load, ex_store, ex_write, ex_branch;
wire [31:0] alu_result, store_data, branch_target;
wire alu_busy, branch_taken;

wire [31:0] mem_instruction, mem_address, mem_store_data;
wire [4:0] mem_rd;
wire mem_load, mem_store, mem_write, mem_redirect;
wire [31:0] wb_result, wb_load_data;
wire [4:0] wb_rd;
wire wb_load, wb_write;

wire memory_access = mem_load || mem_store;
wire misaligned;
wire [31:0] store_word, load_value;
wire [3:0] store_strobes;
wire system_valid, system_writeback, system_redirect;
wire [31:0] system_pc, csr_rdata;

// One instruction owns the stage registers and at most one memory port
// until retirement. Its PC and IF/ID payload stay stable through memory
// waits and multicycle arithmetic. Register writes happen only at retirement.
wire fetched = state == FETCH_RESPONSE && i_rsp_valid && !i_rsp_error;
wire complete = (state == MEMORY && !memory_access) ||
                (state == DATA_RESPONSE && d_rsp_valid && !d_rsp_error);
wire retire = state == WRITEBACK && !reset;
// System instructions commit here while the fetched instruction is still latched.
wire execute_system = state == SYSTEM_EXECUTE && !reset;

ProgramCounter #(.RESET_VECTOR(RESET_VECTOR)) fetch_pc (
    .clk(sys_clk), .reset(reset), .halt(!(retire || execute_system)),
    .PcWrite(system_redirect || (retire && mem_redirect)),
    .Src1(system_redirect ? system_pc : branch_target), .PC_output(pc)
);

IFID_reg fetch_stage (
    .clk(sys_clk), .reset(reset), .ifid_write(fetched),
    .instruction_in(i_rsp_rdata), .instruction_addr_in(pc),
    .instruction_out(instruction), .instruction_addr_out(instruction_pc),
    .bubble(), .opcode()
);

DecodeTop decode_stage (
    .clk(sys_clk), .reset(reset), .instruction_in(instruction),
    .write_en(system_writeback || (retire && wb_write)),
    .writeAddr(system_writeback ? decode_rd : wb_rd),
    .writeData(system_writeback ? csr_rdata : wb_load ? wb_load_data : wb_result),
    .memread_out(decode_load), .memwrite_out(decode_store),
    .regwrite_out(decode_write), .bubble_out(decode_bubble), .branch_out(decode_branch),
    .instruction_out(), .rs1_addr_out(), .rs2_addr_out(), .rd_addr_out(decode_rd),
    .aluop(decode_op), .alusrc(decode_src), .Imm_out(decode_imm),
    .rs1_data_out(decode_a), .rs2_data_out(decode_b)
);

MachineTrap machine (
    .clk(sys_clk), .reset(reset), .execute(execute_system), .retire(retire), .retired(retired),
    // The PC stays on this instruction from fetch through retirement.
    .instruction(instruction), .instruction_pc(pc), .rs1_value(decode_a),
    .fetch_error(state == FETCH_RESPONSE && i_rsp_valid && i_rsp_error),
    .decode_error(state == DECODE && decode_bubble),
    .target_misaligned(state == EXECUTE_WAIT && !alu_busy && branch_taken &&
                       (|branch_target[`RV_INSTRUCTION_ALIGN_BITS - 1:0])),
    .branch_target(branch_target),
    .data_misaligned(state == MEMORY && memory_access && misaligned),
    .data_error(state == DATA_RESPONSE && d_rsp_valid && d_rsp_error),
    .data_address(mem_address), .data_store(mem_store),
    .valid(system_valid), .writeback(system_writeback), .redirect(system_redirect),
    .redirect_pc(system_pc), .csr_rdata(csr_rdata)
);

IDEX_reg decode_to_execute (
    .clk(sys_clk), .reset(reset),
    .rs1_data_in(decode_a), .rs2_data_in(decode_b), .imm(decode_imm),
    .instruction_in(instruction), .instruction_addr(instruction_pc),
    .rs1_addr_in(instruction[19:15]), .rs2_addr_in(instruction[24:20]),
    .rd_addr_in(decode_rd), .aluop_in(decode_op), .alusrc_in(decode_src),
    .RegisterWrite_in(decode_write), .MemRead_in(decode_load),
    .MemWrite_in(decode_store), .Branch_in(decode_branch), .bubble_in(decode_bubble),
    .instruction_out(ex_instruction), .instruction_addr_out(ex_pc), .opcode_out(),
    .rs1_data_out(ex_a), .rs2_data_out(ex_b), .imm_out(ex_imm),
    .rs1_addr_out(), .rs2_addr_out(), .rd_addr_out(ex_rd),
    .aluop_out(ex_op), .alusrc_out(ex_src), .RegisterWrite_out(ex_write),
    .MemRead_out(ex_load), .MemWrite_out(ex_store), .Branch_out(ex_branch), .bubble_out()
);

ALU_top execute_stage (
    .clk(sys_clk), .reset(reset), .start(state == EXECUTE),
    .aluop(ex_op), .alusrc(ex_src), .pc(ex_pc), .rs1(ex_a), .rs2(ex_b), .imm(ex_imm),
    .fwdMux1(`FWD_NONE), .fwdMux2(`FWD_NONE), .rs1_fwd_data(32'b0), .rs2_fwd_data(32'b0),
    .ALU_output(alu_result), .store_data(store_data), .zero(), .busy(alu_busy)
);

Branch_decision_Unit branch_unit (
    .instruction_in(ex_instruction), .instruction_addr(ex_pc),
    .input1(ex_a), .input2(ex_b), .branch_in(ex_branch),
    .branch_out(branch_taken), .branch_destination(branch_target)
);

EXMEM_reg execute_to_memory (
    .clk(sys_clk), .reset(reset), .instruction_in(ex_instruction),
    .Alu_output_in(alu_result), .Alu_input2_in(store_data), .rd_addr_in(ex_rd),
    .RegisterWrite_in(ex_write), .MemRead_in(ex_load),
    .MemWrite_in(ex_store), .Branch_in(branch_taken), .bubble_in(1'b0),
    .instruction_out(mem_instruction), .Alu_output_out(mem_address),
    .Alu_input2_out(mem_store_data), .rd_addr_out(mem_rd),
    .RegisterWrite_out(mem_write), .MemRead_out(mem_load), .MemWrite_out(mem_store),
    .Branch_out(mem_redirect), .bubble_out()
);

MEMWB_reg memory_to_writeback (
    .clk(sys_clk), .reset(reset), .Alu_output_in(mem_address), .Memory_output_in(load_value),
    .rd_addr_in(mem_rd), .RegisterWrite_in(mem_write), .MemRead_in(mem_load),
    .bubble_in(!complete),
    .Alu_output_out(wb_result), .Memory_output_out(wb_load_data), .rd_addr_out(wb_rd),
    .RegisterWrite_out(wb_write), .MemRead_out(wb_load), .bubble_out()
);

MemoryAccess lanes (
    .funct3(mem_instruction[14:12]), .byte_offset(mem_address[`MEM_BYTE_OFFSET_BITS - 1:0]),
    .store_data(mem_store_data), .read_data(d_rsp_rdata), .misaligned(misaligned),
    .write_data(store_word), .write_strobes(store_strobes), .load_value(load_value)
);

assign fault = state == FAULT;
assign i_req_valid = !reset && state == FETCH_REQUEST;
assign i_req_addr = pc;
assign i_rsp_ready = state == FETCH_RESPONSE;

assign d_req_valid = !reset && state == MEMORY && memory_access && !misaligned;
assign d_req_write = mem_store;
assign d_req_addr = mem_address;
assign d_req_wdata = store_word;
assign d_req_wstrb = store_strobes;
assign d_rsp_ready = state == DATA_RESPONSE;

`ifdef MD32_RVFI
// The only system redirects are trap entry and MRET. MRET retires, so
// excluding retired redirects isolates the trap without changing MachineTrap.
// None of the monitor outputs feed the CPU datapath or control signals.
RVFI_Monitor monitor (
    .clk(sys_clk),
    .rst_n(!reset),
    .pc(pc),
    .i_rsp_valid(i_rsp_valid),
    .i_rsp_ready(i_rsp_ready),
    .i_rsp_error(i_rsp_error),
    .fetched(fetched),
    .instruction(instruction),
    .decode_a(decode_a),
    .decode_b(decode_b),
    .decode_rd(decode_rd),
    .branch_target(branch_target),
    .mem_redirect(mem_redirect),
    .d_req_valid(d_req_valid),
    .d_req_ready(d_req_ready),
    .d_req_write(d_req_write),
    .d_req_addr(d_req_addr),
    .d_req_wdata(d_req_wdata),
    .d_req_wstrb(d_req_wstrb),
    .d_rsp_valid(d_rsp_valid),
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

always @(posedge sys_clk) begin
    if (reset) begin
        state <= FETCH_REQUEST;
    end else if (system_redirect) begin
        // Trap entry and MRET redirect the PC on this same clock edge.
        state <= FETCH_REQUEST;
    end else begin
        case (state)
            FETCH_REQUEST: if (i_req_ready)
                state <= FETCH_RESPONSE;
            FETCH_RESPONSE: if (i_rsp_valid)
                state <= DECODE;
            DECODE:
                state <= system_valid ? SYSTEM_EXECUTE : EXECUTE;
            SYSTEM_EXECUTE:
                state <= FETCH_REQUEST;
            EXECUTE:
                state <= EXECUTE_WAIT;
            EXECUTE_WAIT: if (!alu_busy)
                state <= MEMORY;
            MEMORY: begin
                if (!memory_access)
                    state <= WRITEBACK;
                else if (d_req_ready)
                    state <= DATA_RESPONSE;
            end
            DATA_RESPONSE: if (d_rsp_valid)
                state <= WRITEBACK;
            WRITEBACK:
                state <= FETCH_REQUEST;
            FAULT:
                state <= FAULT;
            default:
                state <= FAULT;
        endcase
    end
end

endmodule

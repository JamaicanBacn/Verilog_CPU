`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"
`include "./Macros/Platform/MemoryPort.vh"
`include "./Macros/Platform/TangNano20K.vh"

module CPU_top #(
    parameter integer FREQ_HZ = `TANG_NANO_20K_CLOCK_HZ
) (
    input wire sys_clk,
    // The PC has asynchronous reset. The other stages sample reset on sys_clk.
    /* verilator lint_off SYNCASYNCNET */
    input wire reset,
    /* verilator lint_on SYNCASYNCNET */

    // Send aligned words starting at SDRAM byte address zero. Assert
    // boot_start with boot_ready after the final SDRAM write completes.
    input wire boot_valid, boot_start,
    input wire [31:0] boot_data,
    output wire boot_ready,
    output wire fault,

    output wire O_sdram_clk, O_sdram_cke, O_sdram_cs_n,
    output wire O_sdram_cas_n, O_sdram_ras_n, O_sdram_wen_n,
    inout wire [31:0] IO_sdram_dq,
    output wire [10:0] O_sdram_addr,
    output wire [1:0] O_sdram_ba,
    output wire [3:0] O_sdram_dqm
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

wire req_ready, rsp_valid, rsp_error;
wire [31:0] rsp_data;
wire memory_access = mem_load || mem_store;
wire misaligned;
wire [31:0] store_word, load_value;
wire [3:0] store_strobes;
wire system_valid, system_writeback, system_redirect;
wire [31:0] system_pc, csr_rdata;

// One instruction owns the stage registers and the single SDRAM request port
// until retirement. Its PC and IF/ID payload stay stable through memory
// waits and multicycle arithmetic. Register writes happen only at retirement.
wire fetched = state == FETCH_RESPONSE && rsp_valid && !rsp_error;
wire complete = (state == MEMORY && !memory_access) ||
                (state == DATA_RESPONSE && rsp_valid && !rsp_error);
wire retire = state == WRITEBACK && !reset;
// System instructions commit here while the fetched instruction is still latched.
wire execute_system = state == SYSTEM_EXECUTE && !reset;

ProgramCounter fetch_pc (
    .clk(sys_clk), .reset(reset), .halt(!(retire || execute_system)),
    .PcWrite(system_redirect || (retire && mem_redirect)),
    .Src1(system_redirect ? system_pc : branch_target), .PC_output(pc)
);

IFID_reg fetch_stage (
    .clk(sys_clk), .reset(reset), .ifid_write(fetched),
    .instruction_in(rsp_data), .instruction_addr_in(pc),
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
    .clk(sys_clk), .reset(reset), .execute(execute_system), .retire(retire),
    // The PC stays on this instruction from fetch through retirement.
    .instruction(instruction), .instruction_pc(pc), .rs1_value(decode_a),
    .fetch_error(state == FETCH_RESPONSE && rsp_valid && rsp_error),
    .decode_error(state == DECODE && decode_bubble),
    .target_misaligned(state == EXECUTE_WAIT && !alu_busy && branch_taken &&
                       (|branch_target[`RV_INSTRUCTION_ALIGN_BITS - 1:0])),
    .branch_target(branch_target),
    .data_misaligned(state == MEMORY && memory_access && misaligned),
    .data_error(state == DATA_RESPONSE && rsp_valid && rsp_error),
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
    .store_data(mem_store_data), .read_data(rsp_data), .misaligned(misaligned),
    .write_data(store_word), .write_strobes(store_strobes), .load_value(load_value)
);

// Instruction fetch and data requests share the CPU side of the memory port.
wire fetch_request = state == FETCH_REQUEST;
wire data_request = state == MEMORY && memory_access && !misaligned;
wire boot_fault;
wire sdram_req_valid, sdram_req_write, sdram_req_ready;
wire [31:0] sdram_req_addr, sdram_req_wdata;
wire [3:0] sdram_req_wstrb;
wire sdram_rsp_valid, sdram_rsp_ready;

assign fault = boot_fault || state == FAULT;

BootLoader boot_loader (
    .clk(sys_clk), .reset(reset),
    .boot_valid(boot_valid), .boot_start(boot_start), .boot_data(boot_data),
    .boot_ready(boot_ready), .boot_fault(boot_fault),
    .cpu_req_valid(fetch_request || data_request), .cpu_req_write(data_request && mem_store),
    .cpu_req_addr(fetch_request ? pc : mem_address),
    .cpu_req_wdata(store_word), .cpu_req_wstrb(store_strobes), .cpu_req_ready(req_ready),
    .cpu_rsp_valid(rsp_valid),
    .cpu_rsp_ready(state == FETCH_RESPONSE || state == DATA_RESPONSE),
    .sdram_req_valid(sdram_req_valid), .sdram_req_write(sdram_req_write),
    .sdram_req_addr(sdram_req_addr), .sdram_req_wdata(sdram_req_wdata),
    .sdram_req_wstrb(sdram_req_wstrb), .sdram_req_ready(sdram_req_ready),
    .sdram_rsp_valid(sdram_rsp_valid), .sdram_rsp_ready(sdram_rsp_ready),
    .sdram_rsp_error(rsp_error)
);

Memory_Controller #(.FREQ_HZ(FREQ_HZ)) dram (
    .sys_clk(sys_clk), .reset(reset),
    .req_valid(sdram_req_valid), .req_write(sdram_req_write),
    .req_addr(sdram_req_addr), .req_wdata(sdram_req_wdata),
    .req_wstrb(sdram_req_wstrb), .req_ready(sdram_req_ready),
    .rsp_valid(sdram_rsp_valid), .rsp_ready(sdram_rsp_ready),
    .rsp_error(rsp_error), .rsp_rdata(rsp_data),
    .O_sdram_clk(O_sdram_clk), .O_sdram_cke(O_sdram_cke), .O_sdram_cs_n(O_sdram_cs_n),
    .O_sdram_cas_n(O_sdram_cas_n), .O_sdram_ras_n(O_sdram_ras_n), .O_sdram_wen_n(O_sdram_wen_n),
    .IO_sdram_dq(IO_sdram_dq), .O_sdram_addr(O_sdram_addr), .O_sdram_ba(O_sdram_ba),
    .O_sdram_dqm(O_sdram_dqm)
);

always @(posedge sys_clk) begin
    if (reset) begin
        // The boot loader holds off this fetch until it releases SDRAM.
        state <= FETCH_REQUEST;
    end else if (system_redirect) begin
        // Trap entry and MRET redirect the PC on this same clock edge.
        state <= FETCH_REQUEST;
    end else begin
        case (state)
            FETCH_REQUEST: if (req_ready)
                state <= FETCH_RESPONSE;
            FETCH_RESPONSE: if (rsp_valid)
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
                else if (req_ready)
                    state <= DATA_RESPONSE;
            end
            DATA_RESPONSE: if (rsp_valid)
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

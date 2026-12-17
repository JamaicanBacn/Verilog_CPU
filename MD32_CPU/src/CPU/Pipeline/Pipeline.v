`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"
`include "./Macros/Platform/MemoryPort.vh"

module Pipeline #(parameter [31:0] RESET_VECTOR = 0) (
    input wire sys_clk, reset,
    output wire fault,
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
    output wire d_rsp_ready,
    input wire system_valid, system_writeback, system_redirect,
    input wire [31:0] system_pc, csr_rdata,
    output wire execute_system, retire, mem_store,
    output wire fetch_error, decode_error, target_misaligned, data_misaligned, data_error,
    output wire [31:0] pc, instruction, decode_a, branch_target, mem_address,
    // Observation signals for the optional retirement monitor.
    output wire fetched, mem_redirect, wb_write, wb_load,
    output wire [31:0] decode_b, wb_load_data, wb_result,
    output wire [4:0] decode_rd, wb_rd
);

wire [31:0] instruction_pc;
wire [31:0] decode_imm;
wire [4:0] decode_op;
wire [1:0] decode_src;
wire decode_load, decode_store, decode_write, decode_branch, decode_bubble;

wire [4:0] ex_rs1_addr, ex_rs2_addr;
wire ifid_bubble, ex_bubble, mem_bubble, wb_bubble;

// Current multi-cycle defaults. PC redirects take priority over sequential stepping.
wire pc_enable = retire || execute_system;
wire ifid_enable = fetched;
wire idex_enable = 1'b1;
wire exmem_enable = 1'b1;
wire memwb_enable = 1'b1;

// Reserved for per-register flush controls. A flush inserts a bubble.
wire ifid_flush = 1'b0;
wire idex_flush = 1'b0;
wire exmem_flush = 1'b0;
wire memwb_flush = 1'b0;

wire [31:0] ex_instruction, ex_pc, ex_a, ex_b, ex_imm;
wire [4:0] ex_rd, ex_op;
wire [1:0] ex_src;
wire ex_load, ex_store, ex_write, ex_branch;
wire [31:0] alu_result, store_data;
wire alu_busy, branch_taken;

wire [31:0]alu_input1 , alu_input2;

wire [31:0] mem_instruction, mem_store_data;
wire [4:0] mem_rd;
wire mem_load, mem_write, mem_branch_taken;
wire [31:0] redirect_target;

wire memory_access = mem_load || mem_store;
wire misaligned;
wire [31:0] load_value;
wire complete, start, write_en;
wire [4:0] write_addr;
wire [31:0] write_data;
wire target_unaligned = |branch_target[`RV_INSTRUCTION_ALIGN_BITS - 1:0];

assign i_req_addr = pc;


// HAZARD DETECTION UNIT

wire load_use;

always(*) begin

    if( branch_taken && !mem_bubble ) begin
        ifid_enable = 1'b0;
        ifid_flush = 1'b1;
    end else if( load_use ) begin

        /*        
        Load use is caught in the id stage.
        By pausing the if/id stage, the instruction in the id stage will be re-executed on the next clock cycle.
        The pipeline will stall until the load instruction has completed and can be forwarded to the dependent instruction.
        By also pausing the program counter the same instruction will be feteched again but now there is a gap so the load can forward the value to the dependent instruction.
        */

        // Pauing the if/id stage will cause the instruction in the id stage to be re-executed on the next clock cycle. 
        ifid_enable = 1'b0;

        // Flush the idex stage because the instruction will a bubble and the next instruction will be re-executed on the next clock cycle.
        idex_flush = 1'b1;

        // Pause the program counter so the same instruction will be fetched again but now there is a gap so the load can forward the value to the dependent instruction.
        Pc_enable = 1'b0;



    end else begin
        ifid_enable = fetched;
    end

end

FetchStage #(.RESET_VECTOR(RESET_VECTOR)) fetch_stage (
    .sys_clk(sys_clk), .reset(reset), .retire(retire),
    .execute_system(execute_system), .system_redirect(system_redirect), .mem_redirect(mem_redirect),
    .fetched(ifid_enable), .system_pc(system_pc), .redirect_target(redirect_target),
    .i_rsp_rdata(i_rsp_rdata), .ifid_bubble(ifid_bubble), .pc(pc),
    .instruction(instruction), .instruction_pc(instruction_pc)
);

DecodeStage decode_stage (
    .clk(sys_clk), .reset(reset), .instruction_in(instruction),
    .write_en(write_en), .writeAddr(write_addr), .writeData(write_data),
    .memread_out(decode_load), .memwrite_out(decode_store),
    .regwrite_out(decode_write), .bubble_out(decode_bubble), .branch_out(decode_branch),
    .instruction_out(), .rs1_addr_out(), .rs2_addr_out(), .rd_addr_out(decode_rd),
    .aluop(decode_op), .alusrc(decode_src), .Imm_out(decode_imm),
    .rs1_data_out(decode_a), .rs2_data_out(decode_b)
);

IDEXReg decode_to_execute (
    .clk(sys_clk), .reset(reset),
    .rs1_data_in(decode_a), .rs2_data_in(decode_b), .imm(decode_imm),
    .instruction_in(instruction), .instruction_addr(instruction_pc),
    .rs1_addr_in(`RV_RS1(instruction)), .rs2_addr_in(`RV_RS2(instruction)),
    .rd_addr_in(decode_rd), .aluop_in(decode_op), .alusrc_in(decode_src),
    .RegisterWrite_in(decode_write), .MemRead_in(decode_load),
    .MemWrite_in(decode_store), .Branch_in(decode_branch), .bubble_in(decode_bubble),
    .instruction_out(ex_instruction), .instruction_addr_out(ex_pc), .opcode_out(),
    .rs1_data_out(ex_a), .rs2_data_out(ex_b), .imm_out(ex_imm),
    .rs1_addr_out(ex_rs1_addr), .rs2_addr_out(ex_rs2_addr), .rd_addr_out(ex_rd),
    .aluop_out(ex_op), .alusrc_out(ex_src), .RegisterWrite_out(ex_write),
    .MemRead_out(ex_load), .MemWrite_out(ex_store), .Branch_out(ex_branch), .bubble_out(ex_bubble)
);

ExecuteStage execute_stage (
    .clk(sys_clk), .reset(reset), .start(start),
    .aluop(ex_op), .alusrc(ex_src), .pc(ex_pc), .rs1(ex_a), .rs2(ex_b), .imm(ex_imm),
    .alu_input1_select(`FWD_NONE), .alu_input2_select(`FWD_NONE), .alu_input1(32'b0), .alu_input2(32'b0),
    .ALU_output(alu_result), .store_data(store_data), .zero(), .busy(alu_busy)
);

BranchDecisionUnit branch_unit (
    .instruction_in(ex_instruction), .instruction_addr(ex_pc),
    .input1(ex_a), .input2(ex_b), .branch_in(ex_branch),
    .branch_out(branch_taken), .branch_destination(branch_target)
);

EXMEMReg execute_to_memory (
    .clk(sys_clk), .reset(reset), .instruction_in(ex_instruction),
    .Alu_output_in(alu_result), .Alu_input2_in(store_data), .rd_addr_in(ex_rd),
    .RegisterWrite_in(ex_write), .MemRead_in(ex_load),
    .MemWrite_in(ex_store), .Branch_in(branch_taken), .bubble_in(1'b0),
    .instruction_out(mem_instruction), .Alu_output_out(mem_address),
    .Alu_input2_out(mem_store_data), .rd_addr_out(mem_rd),
    .RegisterWrite_out(mem_write), .MemRead_out(mem_load), .MemWrite_out(mem_store),
    .Branch_out(mem_branch_taken), .bubble_out(mem_bubble)
);

MemoryStage memory_stage (
    .mem_store(mem_store), .mem_instruction(mem_instruction), .mem_address(mem_address),
    .mem_store_data(mem_store_data), .d_rsp_rdata(d_rsp_rdata), .misaligned(misaligned),
    .d_req_write(d_req_write), .load_value(load_value), .d_req_addr(d_req_addr),
    .d_req_wdata(d_req_wdata), .d_req_wstrb(d_req_wstrb)
);

MEMWBReg memory_to_writeback (
    .clk(sys_clk), .reset(reset), .Alu_output_in(mem_address), .Memory_output_in(load_value),
    .rd_addr_in(mem_rd), .RegisterWrite_in(mem_write), .MemRead_in(mem_load),
    .bubble_in(!complete),
    .Alu_output_out(wb_result), .Memory_output_out(wb_load_data), .rd_addr_out(wb_rd),
    .RegisterWrite_out(wb_write), .MemRead_out(wb_load), .bubble_out(wb_bubble)
);

WritebackStage writeback_stage (
    .system_writeback(system_writeback), .retire(retire), .wb_write(wb_write),
    .wb_load(wb_load), .csr_rdata(csr_rdata), .wb_load_data(wb_load_data),
    .wb_result(wb_result), .decode_rd(decode_rd), .wb_rd(wb_rd),
    .write_en(write_en), .write_data(write_data), .write_addr(write_addr)
);

PipelineController controller (
    .sys_clk(sys_clk), .reset(reset), .system_redirect(system_redirect),
    .system_valid(system_valid), .i_req_ready(i_req_ready), .i_rsp_valid(i_rsp_valid),
    .i_rsp_error(i_rsp_error), .d_req_ready(d_req_ready), .d_rsp_valid(d_rsp_valid),
    .d_rsp_error(d_rsp_error), .memory_access(memory_access), .misaligned(misaligned),
    .alu_busy(alu_busy), .decode_bubble(decode_bubble), .branch_taken(branch_taken),
    .target_unaligned(target_unaligned), .fault(fault), .i_req_valid(i_req_valid),
    .i_rsp_ready(i_rsp_ready), .d_req_valid(d_req_valid), .d_rsp_ready(d_rsp_ready),
    .fetched(fetched), .complete(complete), .retire(retire),
    .execute_system(execute_system), .start(start), .fetch_error(fetch_error),
    .decode_error(decode_error), .target_misaligned(target_misaligned), .data_misaligned(data_misaligned),
    .data_error(data_error)
);

// IF/ID holds the same instruction through retirement. Only use redirects
// until younger instructions can occupy IF/ID and need stalls or flushes.
HazardDetectionUnit hazard_unit (
    .exmem_opcode(`RV_OPCODE(mem_instruction)), .ifid_opcode(`RV_OPCODE(instruction)),
    .idex_rd(ex_rd), .ifid_rs1(`RV_RS1(instruction)), .ifid_rs2(`RV_RS2(instruction)),
    .MemRead(ex_load && !ex_bubble), .ifid_bubble(ifid_bubble),
    .branch_taken(mem_branch_taken && !mem_bubble), .JmpDestination(branch_target),
    .PCwrite(mem_redirect), .PCSrc1(redirect_target),
    .ifid_reset(), .idex_reset(), .ifid_write(), .load_use(load_use), .halt()
);

// Forwarding outputs remain disconnected while the FSM serializes instructions.
ForwardingUnit forward_unit (
    .idex_rs1(ex_rs1_addr), .idex_rs2(ex_rs2_addr), .opcode(`RV_OPCODE(ex_instruction)),
    .exmem_rd(mem_rd), .memwb_rd(wb_rd),
    .exmem_WriteToRegister(mem_write), .memwb_WriteToRegister(wb_write),
    .idex_bubble(ex_bubble), .exmem_bubble(mem_bubble), .memwb_bubble(wb_bubble),
    .MemRead(wb_load), .exmem_MemRead(mem_load),
    .exmem_alu_out(mem_address), .exmem_rs2(mem_store_data),
    .memwb_alu_out(wb_result), .memwb_memory_out(wb_load_data),
    .alu_input1_select(), .alu_input2_select(), .alu_input1(), .alu_input2()
);

endmodule

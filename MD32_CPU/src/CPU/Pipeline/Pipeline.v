`include "./Macros/ISA/InstructionFields.vh"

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
    input wire d_req_ready, data_response_available, d_rsp_error,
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

wire pc_enable, idex_enable, exmem_enable, memwb_enable;
wire ifid_flush, idex_flush, exmem_flush, memwb_flush;

wire [31:0] ex_instruction, ex_pc, ex_rs1_data, ex_rs2_data, ex_imm;
wire [4:0] ex_rd, ex_op;
wire [1:0] ex_src;
wire ex_load, ex_store, ex_write, ex_branch;
wire [31:0] alu_result, store_data;
wire alu_busy, branch_taken;

wire [31:0] alu_input1, alu_input2, selected_input1;
wire [1:0] alu_input1_select, alu_input2_select;

wire [31:0] mem_instruction, mem_store_data;
wire [4:0] mem_rd;
wire mem_load, mem_write, mem_branch_taken;
wire [31:0] redirect_target;

wire memory_access = mem_load || mem_store;
wire misaligned;
wire [31:0] load_value;
wire start, write_en;
wire [4:0] write_addr;
wire [31:0] write_data;
wire [31:0] ex_target;
wire target_unaligned = |ex_target[`RV_INSTRUCTION_ALIGN_BITS - 1:0];

assign i_req_addr = pc;

wire load_use;

FetchStage #(.RESET_VECTOR(RESET_VECTOR)) fetch_stage (
    .sys_clk(sys_clk), .reset(reset), .retire(retire),
    .pc_enable(pc_enable), .system_redirect(system_redirect), .mem_redirect(mem_redirect),
    .ifid_enable(fetched), .ifid_flush(ifid_flush), .system_pc(system_pc), .redirect_target(redirect_target),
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
    .enable(idex_enable), .flush(idex_flush),
    .rs1_data_in(decode_a), .rs2_data_in(decode_b), .imm(decode_imm),
    .instruction_in(instruction), .instruction_addr(instruction_pc),
    .rs1_addr_in(`RV_RS1(instruction)), .rs2_addr_in(`RV_RS2(instruction)),
    .rd_addr_in(decode_rd), .aluop_in(decode_op), .alusrc_in(decode_src),
    .RegisterWrite_in(decode_write), .MemRead_in(decode_load),
    .MemWrite_in(decode_store), .Branch_in(decode_branch), .bubble_in(decode_bubble),
    .instruction_out(ex_instruction), .instruction_addr_out(ex_pc), .opcode_out(),
    .rs1_data_out(ex_rs1_data), .rs2_data_out(ex_rs2_data), .imm_out(ex_imm),
    .rs1_addr_out(ex_rs1_addr), .rs2_addr_out(ex_rs2_addr), .rd_addr_out(ex_rd),
    .aluop_out(ex_op), .alusrc_out(ex_src), .RegisterWrite_out(ex_write),
    .MemRead_out(ex_load), .MemWrite_out(ex_store), .Branch_out(ex_branch), .bubble_out(ex_bubble)
);

ForwardingUnit forwarding_unit (
    .memwb_rd(wb_rd), .exmem_rd(mem_rd), .opcode(`RV_OPCODE(ex_instruction)),
    .exmem_WriteToRegister(mem_write), .memwb_WriteToRegister(wb_write),
    .exmem_bubble(mem_bubble), .memwb_bubble(wb_bubble), .idex_bubble(ex_bubble),
    .MemRead(wb_load), .exmem_MemRead(mem_load),
    .exmem_alu_out(mem_address), .exmem_rs2(mem_store_data),
    .memwb_alu_out(wb_result), .memwb_memory_out(wb_load_data),
    .idex_rs1(ex_rs1_addr), .idex_rs2(ex_rs2_addr),
    .alu_input1_select(alu_input1_select), .alu_input2_select(alu_input2_select),
    .alu_input1(alu_input1), .alu_input2(alu_input2)
);

ExecuteStage execute_stage (
    .clk(sys_clk), .reset(reset), .start(start),
    .aluop(ex_op), .alusrc(ex_src), .pc(ex_pc), .imm(ex_imm),
    .alu_input1_base(ex_rs1_data), .alu_input2_base(ex_rs2_data),
    .alu_input1_select(alu_input1_select),
    .alu_input2_select(alu_input2_select),
    .alu_input1(alu_input1), .alu_input2(alu_input2),
    .selected_input1(selected_input1), .store_data(store_data),
    .ALU_output(alu_result), .zero(), .busy(alu_busy)
);

BranchDecisionUnit branch_unit (
    .instruction_in(ex_instruction), .instruction_addr(ex_pc),
    .input1(selected_input1), .input2(store_data), .branch_in(ex_branch),
    .branch_out(branch_taken), .branch_destination(ex_target)
);

EXMEMReg execute_to_memory (
    .clk(sys_clk), .reset(reset),
    .enable(exmem_enable), .flush(exmem_flush),
    .instruction_in(ex_instruction),
    .Alu_output_in(alu_result), .Alu_input2_in(store_data), .rd_addr_in(ex_rd),
    .RegisterWrite_in(ex_write), .MemRead_in(ex_load),
    .MemWrite_in(ex_store), .Branch_in(branch_taken), .bubble_in(ex_bubble),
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
    .clk(sys_clk), .reset(reset),
    .enable(memwb_enable), .flush(memwb_flush),
    .Alu_output_in(mem_address), .Memory_output_in(load_value),
    .rd_addr_in(mem_rd), .RegisterWrite_in(mem_write), .MemRead_in(mem_load),
    .bubble_in(mem_bubble),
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
    .i_rsp_error(i_rsp_error), .d_req_ready(d_req_ready), .data_response_available(data_response_available),
    .d_rsp_error(d_rsp_error), .memory_access(memory_access), .misaligned(misaligned),
    .alu_busy(alu_busy), .decode_bubble(decode_bubble), .branch_taken(branch_taken),
    .target_unaligned(target_unaligned), .fault(fault), .i_req_valid(i_req_valid),
    .i_rsp_ready(i_rsp_ready), .d_req_valid(d_req_valid), .d_rsp_ready(d_rsp_ready),
    .ifid_bubble(ifid_bubble), .ex_bubble(ex_bubble), .mem_bubble(mem_bubble),
    .wb_bubble(wb_bubble), .load_use(load_use), .pc_enable(pc_enable),
    .idex_enable(idex_enable), .exmem_enable(exmem_enable), .memwb_enable(memwb_enable),
    .ifid_flush(ifid_flush), .idex_flush(idex_flush),
    .exmem_flush(exmem_flush), .memwb_flush(memwb_flush),
    .fetched(fetched), .retire(retire),
    .execute_system(execute_system), .start(start), .fetch_error(fetch_error),
    .decode_error(decode_error), .target_misaligned(target_misaligned), .data_misaligned(data_misaligned),
    .data_error(data_error)
);

// Keep the redirect paired with its instruction after EX and MEM drain.
// Trap entry needs the live EX target on a misaligned jump.
reg [31:0] saved_target;
reg wb_redirect;
wire redirect_in_mem;
always @(posedge sys_clk) begin
    if (reset || system_redirect) begin
        saved_target <= 0;
        wb_redirect <= 0;
    end else begin
        if (exmem_enable)
            saved_target <= ex_target;
        wb_redirect <= memwb_enable && redirect_in_mem;
    end
end
assign branch_target = ex_bubble ? saved_target : ex_target;
assign mem_redirect = wb_redirect;

HazardDetectionUnit hazard_unit (
    .exmem_opcode(`RV_OPCODE(mem_instruction)), .ifid_opcode(`RV_OPCODE(instruction)),
    .idex_rd(ex_rd), .ifid_rs1(`RV_RS1(instruction)), .ifid_rs2(`RV_RS2(instruction)),
    .MemRead(ex_load && !ex_bubble), .ifid_bubble(ifid_bubble),
    .branch_taken(mem_branch_taken && !mem_bubble), .JmpDestination(branch_target),
    .PCwrite(redirect_in_mem), .PCSrc1(redirect_target),
    .ifid_reset(), .idex_reset(), .ifid_write(), .load_use(load_use), .halt()
);

endmodule

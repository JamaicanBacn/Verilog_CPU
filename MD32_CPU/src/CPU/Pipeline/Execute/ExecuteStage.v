`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"

module ALUControl (
    input wire [31:0] instruction_in,
    output wire [4:0] ALU_OP
);

InstructionDecoder decoder (
    .instruction_in(instruction_in),
    .rs1(), .rs2(), .rd(),
    .memread(), .memwrite(), .regwrite(), .branch(), .bubble(),
    .alusrc(), .aluop(ALU_OP)
);

endmodule

module ImmediateGenerator (
    input wire [31:0] instruction_in,
    output wire [31:0] Imm_out
);

ImmGen immediate_gen (.instruction_in(instruction_in), .Imm_out(Imm_out));

endmodule

module ExecuteStage (
    input wire clk, reset, start,
    input wire [4:0] aluop,
    input wire [1:0] alusrc,
    input wire [31:0] pc, alu_input1_base, alu_input2_base, imm,
    input wire [1:0] alu_input1_select, alu_input2_select,
    input wire [31:0] alu_input1, alu_input2,
    output wire [31:0] ALU_output, selected_input1, store_data,
    output wire zero, busy, multicycle
);

assign selected_input1 = alu_input1_select == `FWD_NONE ? alu_input1_base : alu_input1;
assign store_data = alu_input2_select == `FWD_NONE ? alu_input2_base : alu_input2;

wire use_pc = alusrc == `ALUSRC_LINK || alusrc == `ALUSRC_PC_IMM;
// Select the correct data for the ALU's first operand based on the ALU source.
wire [31:0] operand_a = use_pc ? pc : selected_input1;
// Select the correct data for the ALU's second operand based on the ALU source.

wire [31:0] operand_b = alusrc == `ALUSRC_LINK ? `RV_INSTRUCTION_BYTES :
                        alusrc == `ALUSRC_RS2 ? store_data : imm;

wire mul = aluop == `MUL_OP || aluop == `MULH_OP ||
           aluop == `MULHSU_OP || aluop == `MULHU_OP;
wire div = aluop == `DIV_OP || aluop == `DIVU_OP ||
           aluop == `REM_OP || aluop == `REMU_OP;
wire mul_busy, div_busy;
wire [31:0] basic_result, mul_result, div_result;

assign multicycle = mul || div;
assign busy = mul_busy || div_busy;
// A multicycle instruction keeps its operation selected until its result is consumed.
assign ALU_output = mul_busy ? mul_result : div_busy ? div_result :
                    mul ? mul_result : div ? div_result : basic_result;
assign zero = ALU_output == 32'b0;

BasicALU basic (
    .clk(clk), .OpCode(aluop), .data1(operand_a), .data2(operand_b),
    .ALU_output(basic_result)
);

MultiplicationUnit mul_unit (
    .clk(clk), .reset(reset), .start(start && !busy && mul),
    .Mulh(aluop != `MUL_OP),
    .rs1_signed(aluop == `MULH_OP || aluop == `MULHSU_OP),
    .rs2_signed(aluop == `MULH_OP),
    .Multiplicand(operand_a), .Multiplier(operand_b),
    .Product_out(mul_result), .busy(mul_busy)
);

DivisionUnit div_unit (
    .clk(clk), .reset(reset), .start(start && !busy && div),
    ._signed(aluop == `DIV_OP || aluop == `REM_OP),
    .Div(aluop == `DIV_OP || aluop == `DIVU_OP),
    .rs1(operand_a), .rs2(operand_b), .result(div_result), .busy(div_busy)
);

endmodule

`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"

module ALU_control (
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

module Imm_gen (
    input wire [31:0] instruction_in,
    output wire [31:0] Imm_out
);

ImmGen immediate_gen (.instruction_in(instruction_in), .Imm_out(Imm_out));

endmodule

module ALU_top (
    input wire clk, reset, start,
    input wire [4:0] aluop,
    input wire [1:0] alusrc,
    input wire [31:0] pc, rs1, rs2, imm,
    input wire [1:0] fwdMux1, fwdMux2,
    input wire [31:0] rs1_fwd_data, rs2_fwd_data,
    output wire [31:0] ALU_output, store_data,
    output wire zero, busy
);

wire [31:0] operand_rs1 = fwdMux1 == `FWD_NONE ? rs1 : rs1_fwd_data; // Select the correct data for rs1 based on forwarding
assign store_data = fwdMux2 == `FWD_NONE ? rs2 : rs2_fwd_data; // Select the correct data for rs2 based on forwarding

wire use_pc = alusrc == `ALUSRC_LINK || alusrc == `ALUSRC_PC_IMM;
// Select the correct data for the ALU's first operand based on the ALU source.
wire [31:0] operand_a = use_pc ? pc : operand_rs1;
// Select the correct data for the ALU's second operand based on the ALU source.

wire [31:0] operand_b = alusrc == `ALUSRC_LINK ? `RV_INSTRUCTION_BYTES :
                        alusrc == `ALUSRC_RS2 ? store_data : imm;

wire mul = aluop == `MUL_OP || aluop == `MULH_OP ||
           aluop == `MULHSU_OP || aluop == `MULHU_OP;
wire div = aluop == `DIV_OP || aluop == `DIVU_OP ||
           aluop == `REM_OP || aluop == `REMU_OP;
wire mul_busy, div_busy;
wire [31:0] basic_result, mul_result, div_result;

assign busy = mul_busy || div_busy;
// A multicycle instruction keeps its operation selected until its result is consumed.
assign ALU_output = mul_busy ? mul_result : div_busy ? div_result :
                    mul ? mul_result : div ? div_result : basic_result;
assign zero = ALU_output == 32'b0;

Basic_ALU basic (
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

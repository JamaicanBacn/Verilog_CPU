`include "./Macros/ISA/InstructionFields.vh"

module ProgramCounter #(
    parameter [31:0] RESET_VECTOR = 0
) (
    input wire clk,
    input wire [31:0] Src1,
    input wire PcWrite, halt, reset,
    output reg [31:0] PC_output
);

always @(posedge clk or posedge reset) begin
    if (reset)
        PC_output <= RESET_VECTOR;
    else if (PcWrite)
        PC_output <= Src1;
    else if (!halt)
        PC_output <= PC_output + `RV_INSTRUCTION_BYTES;
end

endmodule

`include "./Macros/ISA/InstructionFields.vh"

module ProgramCounter (
    input wire clk,
    input wire [31:0] Src1,
    input wire PcWrite, halt, reset,
    output reg [31:0] PC_output
);

always @(posedge clk or posedge reset) begin
    if (reset)
        PC_output <= 32'b0;
    else if (PcWrite)
        PC_output <= Src1;
    else if (!halt)
        PC_output <= PC_output + `RV_INSTRUCTION_BYTES;
end

endmodule

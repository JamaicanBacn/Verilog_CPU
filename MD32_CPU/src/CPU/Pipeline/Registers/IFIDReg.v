`include "./Macros/ISA/InstructionFields.vh"

module IFIDReg (
    input wire clk, reset, enable, flush,
    input wire [31:0] instruction_in, instruction_addr_in,
    output reg [31:0] instruction_out,
    output reg [31:0] instruction_addr_out,
    output reg bubble,
    output reg [6:0] opcode
);

always @(posedge clk) begin
    if (reset || flush) begin
        instruction_out <= 32'b0;
        instruction_addr_out <= 32'b0;
        bubble <= 1'b1;
        opcode <= 7'b0;
    end else if (enable) begin
        instruction_out <= instruction_in;
        instruction_addr_out <= instruction_addr_in;
        bubble <= 1'b0;
        opcode <= `RV_OPCODE(instruction_in);
    end
end

endmodule

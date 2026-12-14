`include "./Macros/Datapath/ExecutionControls.vh"

module Basic_ALU (
    input wire clk,
    input wire [4:0] OpCode,
    input wire [31:0] data1, data2,
    output reg [31:0] ALU_output
);

always @* begin
    case (OpCode)
        `ADD_OP:    ALU_output = data1 + data2;
        `SUB_OP:    ALU_output = data1 - data2;
        `SLL_OP:    ALU_output = data1 << data2[4:0];
        `SLT_OP:    ALU_output = {31'b0, $signed(data1) < $signed(data2)};
        `SLTU_OP:   ALU_output = {31'b0, data1 < data2};
        `XOR_OP:    ALU_output = data1 ^ data2;
        `SRL_OP:    ALU_output = data1 >> data2[4:0];
        `SRA_OP:    ALU_output = $signed(data1) >>> data2[4:0];
        `OR_OP:     ALU_output = data1 | data2;
        `AND_OP:    ALU_output = data1 & data2;
        `PASS_B_OP: ALU_output = data2;
        default:    ALU_output = 32'b0;
    endcase
end

endmodule

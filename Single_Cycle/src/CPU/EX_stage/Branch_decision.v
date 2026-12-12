`include "./Macros/OpCodes.vh"

module Branch_decision_Unit (
    input wire [31:0] instruction_in, instruction_addr, input1, input2,
    input wire branch_in,
    output reg branch_out,
    output reg [31:0] branch_destination
);

wire [6:0] opcode = instruction_in[6:0];
wire [2:0] funct3 = instruction_in[14:12];
wire [31:0] immediate;
ImmGen immediate_gen (.instruction_in(instruction_in), .Imm_out(immediate));

always @* begin
    branch_out = 1'b0;
    branch_destination = instruction_addr;
    case (opcode)
        `B_opcode: begin
            branch_destination = instruction_addr + immediate;
            if (branch_in) begin
                case (funct3)
                    3'd0: branch_out = input1 == input2;
                    3'd1: branch_out = input1 != input2;
                    3'd4: branch_out = $signed(input1) < $signed(input2);
                    3'd5: branch_out = $signed(input1) >= $signed(input2);
                    3'd6: branch_out = input1 < input2;
                    3'd7: branch_out = input1 >= input2;
                    default: ;
                endcase
            end
        end
        `JAL_opcode: begin
            branch_destination = instruction_addr + immediate;
            branch_out = branch_in;
        end
        `JALR_opcode: begin
            if (funct3 == 3'b0) begin
                branch_destination = (input1 + immediate) & 32'hffff_fffe;
                branch_out = branch_in;
            end
        end
        default: ;
    endcase
end

endmodule

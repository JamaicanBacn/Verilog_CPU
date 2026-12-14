`include "./Macros/ISA/Opcodes.vh"
`include "./Macros/ISA/InstructionFields.vh"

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
                    `RV_FUNCT3_BEQ:  branch_out = input1 == input2;
                    `RV_FUNCT3_BNE:  branch_out = input1 != input2;
                    `RV_FUNCT3_BLT:  branch_out = $signed(input1) < $signed(input2);
                    `RV_FUNCT3_BGE:  branch_out = $signed(input1) >= $signed(input2);
                    `RV_FUNCT3_BLTU: branch_out = input1 < input2;
                    `RV_FUNCT3_BGEU: branch_out = input1 >= input2;
                    default: ;
                endcase
            end
        end
        `JAL_opcode: begin
            branch_destination = instruction_addr + immediate;
            branch_out = branch_in;
        end
        `JALR_opcode: begin
            if (funct3 == `RV_FUNCT3_JALR) begin
                branch_destination = (input1 + immediate) & `RV_JALR_TARGET_MASK;
                branch_out = branch_in;
            end
        end
        default: ;
    endcase
end

endmodule

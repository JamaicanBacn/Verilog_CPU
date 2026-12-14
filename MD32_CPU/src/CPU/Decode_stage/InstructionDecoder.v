`include "./Macros/ISA/Opcodes.vh"
`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"

module InstructionDecoder (
    input wire [31:0] instruction_in,
    output wire [4:0] rs1, rs2, rd,
    output reg memread, memwrite, regwrite, branch, bubble,
    output reg [1:0] alusrc,
    output reg [4:0] aluop
);

wire [6:0] opcode = instruction_in[6:0];
wire [6:0] funct7 = instruction_in[31:25];
wire [2:0] funct3 = instruction_in[14:12];

assign rs1 = instruction_in[19:15];
assign rs2 = instruction_in[24:20];
assign rd = instruction_in[11:7];

function [4:0] integer_op;
    input [2:0] funct;
    begin
        case (funct)
            `RV_FUNCT3_ADD_SUB: integer_op = `ADD_OP;
            `RV_FUNCT3_SLL:     integer_op = `SLL_OP;
            `RV_FUNCT3_SLT:     integer_op = `SLT_OP;
            `RV_FUNCT3_SLTU:    integer_op = `SLTU_OP;
            `RV_FUNCT3_XOR:     integer_op = `XOR_OP;
            `RV_FUNCT3_SRL_SRA: integer_op = `SRL_OP;
            `RV_FUNCT3_OR:      integer_op = `OR_OP;
            `RV_FUNCT3_AND:     integer_op = `AND_OP;
            default: integer_op = `INVALID_OP;
        endcase
    end
endfunction

function [4:0] multiply_divide_op;
    input [2:0] funct;
    begin
        case (funct)
            `RV_FUNCT3_MUL:    multiply_divide_op = `MUL_OP;
            `RV_FUNCT3_MULH:   multiply_divide_op = `MULH_OP;
            `RV_FUNCT3_MULHSU: multiply_divide_op = `MULHSU_OP;
            `RV_FUNCT3_MULHU:  multiply_divide_op = `MULHU_OP;
            `RV_FUNCT3_DIV:    multiply_divide_op = `DIV_OP;
            `RV_FUNCT3_DIVU:   multiply_divide_op = `DIVU_OP;
            `RV_FUNCT3_REM:    multiply_divide_op = `REM_OP;
            `RV_FUNCT3_REMU:   multiply_divide_op = `REMU_OP;
            default: multiply_divide_op = `INVALID_OP;
        endcase
    end
endfunction

always @* begin
    memread = 1'b0;
    memwrite = 1'b0;
    regwrite = 1'b0;
    branch = 1'b0;
    bubble = 1'b1;
    alusrc = `ALUSRC_RS2;
    aluop = `INVALID_OP;

    case (opcode)
        `R_opcode: begin
            case (funct7)
                `RV_FUNCT7_BASE: aluop = integer_op(funct3);
                `RV_FUNCT7_M:    aluop = multiply_divide_op(funct3);
                `RV_FUNCT7_SUB_SRA: begin
                    if (funct3 == `RV_FUNCT3_ADD_SUB) aluop = `SUB_OP;
                    if (funct3 == `RV_FUNCT3_SRL_SRA) aluop = `SRA_OP;
                end
                default: ;
            endcase
            regwrite = aluop != `INVALID_OP;
            bubble = !regwrite;
        end
        `I_opcode: begin
            case (funct3)
                `RV_FUNCT3_SLL: if (funct7 == `RV_FUNCT7_BASE) aluop = `SLL_OP;
                `RV_FUNCT3_SRL_SRA: begin
                    if (funct7 == `RV_FUNCT7_BASE) aluop = `SRL_OP;
                    if (funct7 == `RV_FUNCT7_SUB_SRA) aluop = `SRA_OP;
                end
                default: aluop = integer_op(funct3);
            endcase
            regwrite = aluop != `INVALID_OP;
            bubble = !regwrite;
            if (regwrite) alusrc = `ALUSRC_IMM;
        end
        `L_opcode: begin
            if (funct3 <= `RV_FUNCT3_MEM_WORD ||
                funct3 == `RV_FUNCT3_MEM_BYTE_UNSIGNED || funct3 == `RV_FUNCT3_MEM_HALF_UNSIGNED) begin
                memread = 1'b1;
                regwrite = 1'b1;
                bubble = 1'b0;
                alusrc = `ALUSRC_IMM;
                aluop = `ADD_OP;
            end
        end
        `S_opcode: begin
            if (funct3 <= `RV_FUNCT3_MEM_WORD) begin
                memwrite = 1'b1;
                bubble = 1'b0;
                alusrc = `ALUSRC_IMM;
                aluop = `ADD_OP;
            end
        end
        `B_opcode: begin
            branch = funct3 == `RV_FUNCT3_BEQ || funct3 == `RV_FUNCT3_BNE || funct3 >= `RV_FUNCT3_BLT;
            bubble = !branch;
        end
        `JAL_opcode, `JALR_opcode: begin
            if (opcode == `JAL_opcode || funct3 == `RV_FUNCT3_JALR) begin
                regwrite = 1'b1;
                branch = 1'b1;
                bubble = 1'b0;
                alusrc = `ALUSRC_LINK;
                aluop = `ADD_OP;
            end
        end
        `LUI_opcode: begin
            regwrite = 1'b1;
            bubble = 1'b0;
            alusrc = `ALUSRC_IMM;
            aluop = `PASS_B_OP;
        end
        `AUIPC_opcode: begin
            regwrite = 1'b1;
            bubble = 1'b0;
            alusrc = `ALUSRC_PC_IMM;
            aluop = `ADD_OP;
        end
        `MISC_MEM_opcode: begin
            // Every access completes before the next fetch. FENCE and
            // FENCE.I can therefore retire without any additional work.
            bubble = funct3 != `RV_FUNCT3_FENCE && funct3 != `RV_FUNCT3_FENCE_I;
        end
        // Leave unsupported instructions without side effects for trap entry.
        default: ;
    endcase
end

endmodule

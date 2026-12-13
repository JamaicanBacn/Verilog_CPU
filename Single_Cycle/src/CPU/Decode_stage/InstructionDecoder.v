`include "./Macros/OpCodes.vh"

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
            3'd0: integer_op = `ADD_OP;
            3'd1: integer_op = `SLL_OP;
            3'd2: integer_op = `SLT_OP;
            3'd3: integer_op = `SLTU_OP;
            3'd4: integer_op = `XOR_OP;
            3'd5: integer_op = `SRL_OP;
            3'd6: integer_op = `OR_OP;
            3'd7: integer_op = `AND_OP;
            default: integer_op = `INVALID_OP;
        endcase
    end
endfunction

function [4:0] multiply_divide_op;
    input [2:0] funct;
    begin
        case (funct)
            3'd0: multiply_divide_op = `MUL_OP;
            3'd1: multiply_divide_op = `MULH_OP;
            3'd2: multiply_divide_op = `MULHSU_OP;
            3'd3: multiply_divide_op = `MULHU_OP;
            3'd4: multiply_divide_op = `DIV_OP;
            3'd5: multiply_divide_op = `DIVU_OP;
            3'd6: multiply_divide_op = `REM_OP;
            3'd7: multiply_divide_op = `REMU_OP;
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
                7'h00: aluop = integer_op(funct3);
                7'h01: aluop = multiply_divide_op(funct3);
                7'h20: begin
                    if (funct3 == 3'd0) aluop = `SUB_OP;
                    if (funct3 == 3'd5) aluop = `SRA_OP;
                end
                default: ;
            endcase
            regwrite = aluop != `INVALID_OP;
            bubble = !regwrite;
        end
        `I_opcode: begin
            case (funct3)
                3'd1: if (funct7 == 7'h00) aluop = `SLL_OP;
                3'd5: begin
                    if (funct7 == 7'h00) aluop = `SRL_OP;
                    if (funct7 == 7'h20) aluop = `SRA_OP;
                end
                default: aluop = integer_op(funct3);
            endcase
            regwrite = aluop != `INVALID_OP;
            bubble = !regwrite;
            if (regwrite) alusrc = `ALUSRC_IMM;
        end
        `L_opcode: begin
            if (funct3 <= 3'd2 || funct3 == 3'd4 || funct3 == 3'd5) begin
                memread = 1'b1;
                regwrite = 1'b1;
                bubble = 1'b0;
                alusrc = `ALUSRC_IMM;
                aluop = `ADD_OP;
            end
        end
        `S_opcode: begin
            if (funct3 <= 3'd2) begin
                memwrite = 1'b1;
                bubble = 1'b0;
                alusrc = `ALUSRC_IMM;
                aluop = `ADD_OP;
            end
        end
        `B_opcode: begin
            branch = funct3 == 3'd0 || funct3 == 3'd1 || funct3 >= 3'd4;
            bubble = !branch;
        end
        `JAL_opcode, `JALR_opcode: begin
            if (opcode == `JAL_opcode || funct3 == 3'd0) begin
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
            bubble = funct3 != 3'd0 && funct3 != 3'd1;
        end
        // Leave unsupported instructions without side effects for trap entry.
        default: ;
    endcase
end

endmodule

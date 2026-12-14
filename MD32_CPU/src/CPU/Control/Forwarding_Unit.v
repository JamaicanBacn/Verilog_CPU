`include "./Macros/ISA/Opcodes.vh"
`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"

module ForwardingControl (
    input wire [4:0] memwb_rd, exmem_rd,
    input wire [6:0] opcode,
    input wire exmem_WriteToRegister, memwb_WriteToRegister,
    input wire MemRead, exmem_MemRead,
    input wire exmem_bubble, memwb_bubble, idex_bubble,
    input wire [4:0] idex_rs1, idex_rs2,
    output wire [1:0] rs1_fwd, rs2_fwd
);

wire writes_exmem = exmem_WriteToRegister && !exmem_bubble;
wire writes_memwb = memwb_WriteToRegister && !memwb_bubble;
wire [1:0] memwb_source = MemRead ? `FWD_MEMWB_LOAD : `FWD_MEMWB_ALU;

function [1:0] select_forwarding;
    input [4:0] source;
    input used_operand, exmem_match, memwb_match, exmem_load;
    input [1:0] writeback_source;
    begin
        select_forwarding = `FWD_NONE;
        if (used_operand && source != `RV_X0) begin
            // A newer load shadows an older write. The hazard unit stalls the consumer.
            if (exmem_match)
                select_forwarding = exmem_load ? `FWD_NONE : `FWD_EXMEM_ALU;
            else if (memwb_match)
                select_forwarding = writeback_source;
        end
    end
endfunction

assign rs1_fwd = select_forwarding(idex_rs1, `USES_RS1(opcode) && !idex_bubble,
    writes_exmem && exmem_rd == idex_rs1, writes_memwb && memwb_rd == idex_rs1,
    exmem_MemRead, memwb_source);
assign rs2_fwd = select_forwarding(idex_rs2, `USES_RS2(opcode) && !idex_bubble,
    writes_exmem && exmem_rd == idex_rs2, writes_memwb && memwb_rd == idex_rs2,
    exmem_MemRead, memwb_source);

endmodule

module ForwardingMux (
    input wire [1:0] rs1_fwd, rs2_fwd,
    input wire [31:0] exmem_alu_out, memwb_alu_out, memwb_memory_out,
    output wire [31:0] rs1_fwd_data, rs2_fwd_data
);

function [31:0] select_data;
    input [1:0] source;
    input [31:0] exmem_value, memwb_value, memory_value;
    begin
        case (source)
            `FWD_EXMEM_ALU:  select_data = exmem_value;
            `FWD_MEMWB_ALU:  select_data = memwb_value;
            `FWD_MEMWB_LOAD: select_data = memory_value;
            default: select_data = 32'b0;
        endcase
    end
endfunction

assign rs1_fwd_data = select_data(rs1_fwd, exmem_alu_out, memwb_alu_out, memwb_memory_out);
assign rs2_fwd_data = select_data(rs2_fwd, exmem_alu_out, memwb_alu_out, memwb_memory_out);

endmodule

module ForwardingUnit (
    input wire [4:0] memwb_rd, exmem_rd,
    input wire [6:0] opcode,
    input wire exmem_WriteToRegister, memwb_WriteToRegister,
    input wire exmem_bubble, memwb_bubble, idex_bubble,
    input wire MemRead, exmem_MemRead,
    input wire [31:0] exmem_alu_out, exmem_rs2, memwb_alu_out, memwb_memory_out,
    input wire [4:0] idex_rs1, idex_rs2,
    output wire [1:0] rs1_fwd, rs2_fwd,
    output wire [31:0] rs1_fwd_data, rs2_fwd_data
);

ForwardingControl control (
    .memwb_rd(memwb_rd), .exmem_rd(exmem_rd), .opcode(opcode),
    .exmem_WriteToRegister(exmem_WriteToRegister),
    .memwb_WriteToRegister(memwb_WriteToRegister),
    .MemRead(MemRead), .exmem_MemRead(exmem_MemRead),
    .exmem_bubble(exmem_bubble), .memwb_bubble(memwb_bubble), .idex_bubble(idex_bubble),
    .idex_rs1(idex_rs1), .idex_rs2(idex_rs2), .rs1_fwd(rs1_fwd), .rs2_fwd(rs2_fwd)
);

ForwardingMux mux (
    .rs1_fwd(rs1_fwd), .rs2_fwd(rs2_fwd),
    .exmem_alu_out(exmem_alu_out), .memwb_alu_out(memwb_alu_out),
    .memwb_memory_out(memwb_memory_out),
    .rs1_fwd_data(rs1_fwd_data), .rs2_fwd_data(rs2_fwd_data)
);

endmodule

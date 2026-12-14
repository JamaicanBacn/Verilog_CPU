`include "./Macros/ISA/Opcodes.vh"
`include "./Macros/ISA/InstructionFields.vh"

module HarzardDetection_Control (
    input wire [6:0] exmem_opcode, ifid_opcode,
    input wire [4:0] idex_rd, ifid_rs1, ifid_rs2,
    input wire [31:0] JmpDestination,
    input wire MemRead, branch_taken, ifid_bubble,
    output wire ifid_reset, idex_reset, PCwrite, ifid_write,
    output wire [31:0] PCSrc1,
    output wire halt
);

wire redirect = branch_taken && (exmem_opcode == `B_opcode ||
                                 exmem_opcode == `JAL_opcode ||
                                 exmem_opcode == `JALR_opcode);
wire load_use = MemRead && !ifid_bubble && idex_rd != `RV_X0 &&
                ((`USES_RS1(ifid_opcode) && idex_rd == ifid_rs1) ||
                 (`USES_RS2(ifid_opcode) && idex_rd == ifid_rs2));

assign ifid_reset = redirect;
assign idex_reset = redirect || load_use;
assign PCwrite = redirect;
assign PCSrc1 = JmpDestination;
assign halt = load_use && !redirect;
assign ifid_write = !halt;

endmodule

module DecodeTop (
    input wire clk, reset, write_en,    // Control signals
    input wire [4:0] writeAddr, // Address of the register to write to
    input wire [31:0] instruction_in, writeData, // Input instruction and data to write
    output wire memread_out, memwrite_out, regwrite_out, bubble_out, branch_out, // Control signals
    output wire [31:0] instruction_out, // Output instruction
    output wire [4:0] rs1_addr_out, rs2_addr_out, rd_addr_out, aluop, // Register addresses and ALU operation code
    output wire [1:0] alusrc, // ALU source selection
    output wire [31:0] Imm_out, rs1_data_out, rs2_data_out // Immediate value and register data outputs
);

assign instruction_out = instruction_in;

InstructionDecoder decoder (
    .instruction_in(instruction_in), .rs1(rs1_addr_out), .rs2(rs2_addr_out),
    .rd(rd_addr_out), .memread(memread_out), .memwrite(memwrite_out),
    .regwrite(regwrite_out), .branch(branch_out), .bubble(bubble_out),
    .alusrc(alusrc), .aluop(aluop)
);

ImmGen immediate_gen (.instruction_in(instruction_in), .Imm_out(Imm_out));

RegFile registers (
    .clk(clk), .reset(reset), .write_en(write_en), .write_addr(writeAddr),
    .data_in(writeData), .rs1_addr(rs1_addr_out), .rs2_addr(rs2_addr_out),
    .rs1_out(rs1_data_out), .rs2_out(rs2_data_out)
);

endmodule

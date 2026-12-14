module IFID_reg (
    input wire clk, reset, ifid_write,
    input wire [31:0] instruction_in, instruction_addr_in,
    output reg [31:0] instruction_out,
    output reg [31:0] instruction_addr_out,
    output reg bubble,
    output reg [6:0] opcode
);

always @(posedge clk) begin
    if (reset) begin
        instruction_out <= 32'b0;
        instruction_addr_out <= 32'b0;
        bubble <= 1'b1;
        opcode <= 7'b0;
    end else if (ifid_write) begin
        instruction_out <= instruction_in;
        instruction_addr_out <= instruction_addr_in;
        bubble <= 1'b0;
        opcode <= instruction_in[6:0];
    end
end

endmodule

module IDEX_reg (
    input wire clk, reset,
    input wire [31:0] rs1_data_in, rs2_data_in, imm,
    input wire [31:0] instruction_in, instruction_addr,
    input wire [4:0] rs1_addr_in, rs2_addr_in, rd_addr_in, aluop_in,
    input wire [1:0] alusrc_in,
    input wire RegisterWrite_in, MemRead_in, MemWrite_in, Branch_in, bubble_in,
    output reg [31:0] instruction_out,
    output reg [31:0] instruction_addr_out,
    output reg [6:0] opcode_out,
    output reg [31:0] rs1_data_out,
    output reg [31:0] rs2_data_out,
    output reg [31:0] imm_out,
    output reg [4:0] rs1_addr_out,
    output reg [4:0] rs2_addr_out,
    output reg [4:0] rd_addr_out,
    output reg [4:0] aluop_out,
    output reg [1:0] alusrc_out,
    output reg RegisterWrite_out,
    output reg MemRead_out,
    output reg MemWrite_out,
    output reg Branch_out,
    output reg bubble_out
);

always @(posedge clk) begin
    if (reset) begin
        instruction_out <= 32'b0;
        instruction_addr_out <= 32'b0;
        opcode_out <= 7'b0;
        rs1_data_out <= 32'b0;
        rs2_data_out <= 32'b0;
        imm_out <= 32'b0;
        rs1_addr_out <= 5'b0;
        rs2_addr_out <= 5'b0;
        rd_addr_out <= 5'b0;
        aluop_out <= 5'b0;
        alusrc_out <= 2'b0;
        RegisterWrite_out <= 1'b0;
        MemRead_out <= 1'b0;
        MemWrite_out <= 1'b0;
        Branch_out <= 1'b0;
        bubble_out <= 1'b1;
    end else begin
        instruction_out <= instruction_in;
        instruction_addr_out <= instruction_addr;
        opcode_out <= instruction_in[6:0];
        rs1_data_out <= rs1_data_in;
        rs2_data_out <= rs2_data_in;
        imm_out <= imm;
        rs1_addr_out <= rs1_addr_in;
        rs2_addr_out <= rs2_addr_in;
        rd_addr_out <= rd_addr_in;
        aluop_out <= aluop_in;
        alusrc_out <= alusrc_in;
        RegisterWrite_out <= RegisterWrite_in && !bubble_in;
        MemRead_out <= MemRead_in && !bubble_in;
        MemWrite_out <= MemWrite_in && !bubble_in;
        Branch_out <= Branch_in && !bubble_in;
        bubble_out <= bubble_in;
    end
end

endmodule

module EXMEM_reg (
    input wire clk, reset,
    input wire [31:0] instruction_in, Alu_output_in, Alu_input2_in,
    input wire [4:0] rd_addr_in,
    input wire RegisterWrite_in, MemRead_in, MemWrite_in, Branch_in, bubble_in,
    output reg [31:0] instruction_out,
    output reg [31:0] Alu_output_out,
    output reg [31:0] Alu_input2_out,
    output reg [4:0] rd_addr_out,
    output reg RegisterWrite_out,
    output reg MemRead_out,
    output reg MemWrite_out,
    output reg Branch_out,
    output reg bubble_out
);

always @(posedge clk) begin
    if (reset) begin
        instruction_out <= 32'b0;
        Alu_output_out <= 32'b0;
        Alu_input2_out <= 32'b0;
        rd_addr_out <= 5'b0;
        RegisterWrite_out <= 1'b0;
        MemRead_out <= 1'b0;
        MemWrite_out <= 1'b0;
        Branch_out <= 1'b0;
        bubble_out <= 1'b1;
    end else begin
        instruction_out <= instruction_in;
        Alu_output_out <= Alu_output_in;
        Alu_input2_out <= Alu_input2_in;
        rd_addr_out <= rd_addr_in;
        RegisterWrite_out <= RegisterWrite_in && !bubble_in;
        MemRead_out <= MemRead_in && !bubble_in;
        MemWrite_out <= MemWrite_in && !bubble_in;
        Branch_out <= Branch_in && !bubble_in;
        bubble_out <= bubble_in;
    end
end

endmodule

module MEMWB_reg (
    input wire clk, reset,
    input wire [31:0] Alu_output_in, Memory_output_in,
    input wire [4:0] rd_addr_in,
    input wire RegisterWrite_in, MemRead_in, bubble_in,
    output reg [31:0] Alu_output_out,
    output reg [31:0] Memory_output_out,
    output reg [4:0] rd_addr_out,
    output reg RegisterWrite_out,
    output reg MemRead_out,
    output reg bubble_out
);

always @(posedge clk) begin
    if (reset) begin
        Alu_output_out <= 32'b0;
        Memory_output_out <= 32'b0;
        rd_addr_out <= 5'b0;
        RegisterWrite_out <= 1'b0;
        MemRead_out <= 1'b0;
        bubble_out <= 1'b1;
    end else begin
        Alu_output_out <= Alu_output_in;
        Memory_output_out <= Memory_output_in;
        rd_addr_out <= rd_addr_in;
        RegisterWrite_out <= RegisterWrite_in && !bubble_in;
        MemRead_out <= MemRead_in && !bubble_in;
        bubble_out <= bubble_in;
    end
end

endmodule

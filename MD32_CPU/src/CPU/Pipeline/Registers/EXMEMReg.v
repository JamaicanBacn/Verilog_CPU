module EXMEMReg (
    input wire clk, reset, enable, flush,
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
    if (reset || flush) begin
        instruction_out <= 32'b0;
        Alu_output_out <= 32'b0;
        Alu_input2_out <= 32'b0;
        rd_addr_out <= 5'b0;
        RegisterWrite_out <= 1'b0;
        MemRead_out <= 1'b0;
        MemWrite_out <= 1'b0;
        Branch_out <= 1'b0;
        bubble_out <= 1'b1;
    end else if (enable) begin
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

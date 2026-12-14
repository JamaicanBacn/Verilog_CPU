`include "./Macros/ISA/InstructionFields.vh"

module RegFile (
    input wire clk, write_en, reset,
    input wire [4:0] rs1_addr, rs2_addr, write_addr,
    input wire [31:0] data_in,
    output wire [31:0] rs1_out, rs2_out
);

reg [31:0] regs [31:1];
integer i;

always @(posedge clk) begin
    if (reset) begin
        for (i = 1; i < 32; i = i + 1)
            regs[i] <= 32'b0;
    end else if (write_en && write_addr != `RV_X0) begin
        regs[write_addr] <= data_in;
    end
end

assign rs1_out = rs1_addr == `RV_X0 ? 32'b0 : regs[rs1_addr];
assign rs2_out = rs2_addr == `RV_X0 ? 32'b0 : regs[rs2_addr];

endmodule

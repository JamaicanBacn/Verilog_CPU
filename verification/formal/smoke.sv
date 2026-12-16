`include "./Macros/Datapath/ExecutionControls.vh"

// Check the installed instruction model and both MD32 modules together.
// Inputs are free symbolic values, including on the first clock.
module md32_formal_smoke (
    input wire clk, reset, write_en,
    input wire [4:0] write_addr, read_a, read_b,
    input wire [31:0] a, b
);
    wire [31:0] sum, expected, rs1, rs2;
    wire valid, trap;

    Basic_ALU alu (
        .clk(clk), .OpCode(`ADD_OP), .data1(a), .data2(b), .ALU_output(sum)
    );

    // ADD x3,x1,x2 has a nonzero destination so spec_rd_wdata is the sum.
    rvfi_insn_add reference (
        .rvfi_valid(1'b1), .rvfi_insn(32'h002081b3), .rvfi_pc_rdata(32'b0),
        .rvfi_rs1_rdata(a), .rvfi_rs2_rdata(b), .rvfi_mem_rdata(32'b0),
        .spec_valid(valid), .spec_trap(trap), .spec_rd_wdata(expected)
    );

    RegFile registers (
        .clk(clk), .reset(reset), .write_en(write_en), .write_addr(write_addr),
        .data_in(a), .rs1_addr(read_a), .rs2_addr(read_b),
        .rs1_out(rs1), .rs2_out(rs2)
    );

    always @* begin
        assert(valid && !trap);
        assert(sum == expected);
        if (read_a == 0) assert(rs1 == 0);
        if (read_b == 0) assert(rs2 == 0);
    end

    // Check both ports after reset and after a write to a nonzero register.
    reg past_valid = 0;
    always @(posedge clk) begin
        past_valid <= 1;
        if (past_valid && $past(reset)) begin
            assert(rs1 == 0);
            assert(rs2 == 0);
        end
        if (past_valid && !$past(reset) && $past(write_en) && $past(write_addr) != 0) begin
            if (read_a == $past(write_addr)) assert(rs1 == $past(a));
            if (read_b == $past(write_addr)) assert(rs2 == $past(a));
        end
    end
endmodule

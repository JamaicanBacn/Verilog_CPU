`include "./Macros/Datapath/ExecutionControls.vh"

module MulSignHandler (
    input wire [31:0] rs1,
    input wire rs1_signed,
    output wire [32:0] signed_rs1
);
assign signed_rs1 = {rs1_signed && rs1[31], rs1};
endmodule

module MultiplicationUnit (
    input wire clk, start, Mulh, reset,
    input wire rs1_signed, rs2_signed,
    input wire [31:0] Multiplicand, Multiplier,
    output reg [31:0] Product_out,
    output reg busy
);

wire [32:0] extended_rs1;
wire [32:0] extended_rs2;
MulSignHandler sign_a (Multiplicand, rs1_signed, extended_rs1);
MulSignHandler sign_b (Multiplier, rs2_signed, extended_rs2);

reg [63:0] multiplicand, accumulator;
reg [31:0] multiplier;
reg [4:0] step;
reg negate, high_word;

wire [63:0] sum = accumulator + (multiplier[0] ? multiplicand : 64'b0);
wire [63:0] product = negate ? -sum : sum;

// Sample the request when idle. The result changes on completion.
always @(posedge clk) begin
    if (reset) begin
        Product_out <= 32'b0;
        busy <= 1'b0;
    end else if (busy) begin
        if (step == `MULDIV_LAST_STEP) begin
            Product_out <= high_word ? product[63:32] : product[31:0];
            busy <= 1'b0;
        end else begin
            accumulator <= sum;
            multiplicand <= multiplicand << 1;
            multiplier <= multiplier >> 1;
            step <= step + 5'd1;
        end
    end else if (start) begin
        multiplicand <= {32'b0, extended_rs1[32] ? -Multiplicand : Multiplicand};
        multiplier <= extended_rs2[32] ? -Multiplier : Multiplier;
        negate <= extended_rs1[32] ^ extended_rs2[32];
        high_word <= Mulh;
        accumulator <= 64'b0;
        step <= 5'b0;
        busy <= 1'b1;
    end
end

endmodule

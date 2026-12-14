`include "./Macros/Datapath/ExecutionControls.vh"

module DivisionUnit (
    input wire clk, start, reset,
    input wire [31:0] rs1, rs2,
    input wire _signed, Div,
    output reg [31:0] result,
    output reg busy
);

reg [31:0] divisor, quotient, remainder;
reg [4:0] step;
reg negate_quotient, negate_remainder, select_quotient;

wire negative_a = _signed && rs1[31];
wire negative_b = _signed && rs2[31];
wire [32:0] shifted_remainder = {remainder, quotient[31]};
wire [32:0] difference = shifted_remainder - {1'b0, divisor};
wire [31:0] next_remainder = difference[32] ? shifted_remainder[31:0] : difference[31:0];
wire [31:0] next_quotient = {quotient[30:0], !difference[32]};

// Restoring division consumes one bit per cycle, including a zero divisor.
always @(posedge clk) begin
    if (reset) begin
        result <= 32'b0;
        busy <= 1'b0;
    end else if (busy) begin
        if (step == `MULDIV_LAST_STEP) begin
            if (select_quotient)
                result <= negate_quotient ? -next_quotient : next_quotient;
            else
                result <= negate_remainder ? -next_remainder : next_remainder;
            busy <= 1'b0;
        end else begin
            remainder <= next_remainder;
            quotient <= next_quotient;
            step <= step + 5'd1;
        end
    end else if (start) begin
        divisor <= negative_b ? -rs2 : rs2;
        quotient <= negative_a ? -rs1 : rs1;
        remainder <= 32'b0;
        step <= 5'b0;
        negate_quotient <= (negative_a ^ negative_b) && rs2 != 32'b0;
        negate_remainder <= negative_a;
        select_quotient <= Div;
        busy <= 1'b1;
    end
end

endmodule

// Synchronous read for block RAM inference. A bubble after acceptance
// fetches the next word. The output stays stable throughout SDRAM stalls.
module ImageRom #(
    parameter integer WORDS = 1,
    parameter FILE = "boot.hex"
) (
    input wire clk, reset, ready,
    output wire valid, start,
    output reg [31:0] data
);
localparam integer AW = WORDS > 1 ? $clog2(WORDS) : 1;
localparam [AW-1:0] LAST = AW'(WORDS - 1);
reg [31:0] rom [0:WORDS-1];
initial $readmemh(FILE, rom);
reg [AW-1:0] index;
reg loaded, done;

always @(posedge clk)
    data <= rom[index];

assign valid = !reset && loaded && !done;
assign start = !reset && done;
always @(posedge clk) begin
    if (reset) begin
        index <= 0;
        loaded <= 0;
        done <= 0;
    end else if (valid && ready) begin
        loaded <= 0;
        if (index == LAST)
            done <= 1;
        else
            index <= index + 1'b1;
    end else begin
        loaded <= 1;
    end
end
endmodule

module BootRom (
    input  wire        clk,
    input  wire        reset,
    input  wire        boot_ready, // Signal from SDRAM controller indicating it's ready to accept the next word
    output wire        boot_valid, // Signal to SDRAM controller indicating that boot_data is valid
    output reg  [31:0] boot_data, // The current word of the boot sequence
    output wire        boot_start // Signal to SDRAM controller indicating that the boot sequence is complete and the CPU can start executing
);

localparam [3:0] WORD_COUNT = 4'd8;
reg [3:0] word_index;

assign boot_valid = !reset && word_index < WORD_COUNT;
assign boot_start = !reset && word_index == WORD_COUNT;

// Keep the word stable while SDRAM is busy. After the last word, hold
// boot_start until the CPU is ready again and accepts the start command.
always @(posedge clk) begin
    if (reset)
        word_index <= 4'd0;
    else if (boot_ready && (boot_valid || boot_start))
        word_index <= word_index + 4'd1;
end

// SDRAM smoke test. Read back 42 at 0x100 before publishing it at 0x104.
always @* begin
    case (word_index)
        4'd0: boot_data = 32'h10000093; // addi x1, x0, 0x100
        4'd1: boot_data = 32'h02a00113; // addi x2, x0, 42
        4'd2: boot_data = 32'h0020a023; // sw   x2, 0(x1)
        4'd3: boot_data = 32'h0000a183; // lw   x3, 0(x1)
        4'd4: boot_data = 32'h00219663; // bne  x3, x2, fail
        4'd5: boot_data = 32'h0030a223; // sw   x3, 4(x1)
        4'd6: boot_data = 32'h0000006f; // done: jal x0, done
        4'd7: boot_data = 32'h00000000; // fail: illegal instruction
        default: boot_data = 32'b0;
    endcase
end

endmodule

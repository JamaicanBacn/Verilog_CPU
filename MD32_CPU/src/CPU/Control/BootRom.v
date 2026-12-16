`include "./Macros/Boot/SdramSmokeProgram.vh"

// Supplies a fixed program over the same boot port a host would use.
module BootRom (
    input  wire        clk,
    input  wire        reset,
    input  wire        boot_ready,
    output wire        boot_valid,
    output reg  [31:0] boot_data,
    output wire        boot_start
);

reg [3:0] word_index;

assign boot_valid = !reset && word_index < `SDRAM_SMOKE_WORD_COUNT;
assign boot_start = !reset && word_index == `SDRAM_SMOKE_WORD_COUNT;

// Keep the word stable while SDRAM is busy. After the last word, hold
// boot_start until the CPU is ready again and accepts the start command.
always @(posedge clk) begin
    if (reset)
        word_index <= 4'd0;
    else if (boot_ready && (boot_valid || boot_start))
        word_index <= word_index + 4'd1;
end


// SDRAM smoke test. Read back 42 at 0x100 before publishing it at 0x104.
// Just takes the first 8 words of the program, which is enough to verify that the SDRAM is working.
always @* begin
    case (word_index)
        4'd0: boot_data = `SDRAM_SMOKE_SET_ADDRESS;
        4'd1: boot_data = `SDRAM_SMOKE_SET_VALUE;
        4'd2: boot_data = `SDRAM_SMOKE_STORE_VALUE;
        4'd3: boot_data = `SDRAM_SMOKE_LOAD_VALUE;
        4'd4: boot_data = `SDRAM_SMOKE_CHECK_VALUE;
        4'd5: boot_data = `SDRAM_SMOKE_STORE_RESULT;
        4'd6, 4'd7: boot_data = `SDRAM_SMOKE_STOP;
        default: boot_data = 32'b0;
    endcase
end

endmodule

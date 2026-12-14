`include "./Macros/Platform/MemoryPort.vh"

// Loads an image into SDRAM before handing the memory port to the CPU.
module BootLoader (
    input wire clk, reset,
    input wire boot_valid, boot_start,
    input wire [31:0] boot_data,
    output wire boot_ready, boot_fault,

    input wire cpu_req_valid, cpu_req_write,
    input wire [31:0] cpu_req_addr, cpu_req_wdata,
    input wire [3:0] cpu_req_wstrb,
    output wire cpu_req_ready, cpu_rsp_valid,
    input wire cpu_rsp_ready,

    output wire sdram_req_valid, sdram_req_write,
    output wire [31:0] sdram_req_addr, sdram_req_wdata,
    output wire [3:0] sdram_req_wstrb,
    input wire sdram_req_ready, sdram_rsp_valid, sdram_rsp_error,
    output wire sdram_rsp_ready
);

localparam [1:0] LOAD_WORD = 0, WAIT_FOR_WRITE = 1, RUN = 2, FAILED = 3;
reg [1:0] state;
reg [31:0] boot_address;
wire running = state == RUN;

assign boot_ready = state == LOAD_WORD && sdram_req_ready;
assign boot_fault = state == FAILED;

// Only the active owner sees handshakes. The CPU's first fetch can wait
// here while the loader consumes its final SDRAM write response.
assign cpu_req_ready = running && sdram_req_ready;
assign cpu_rsp_valid = running && sdram_rsp_valid;
assign sdram_rsp_ready = running ? cpu_rsp_ready : state == WAIT_FOR_WRITE;

assign sdram_req_valid = running ? cpu_req_valid : state == LOAD_WORD && boot_valid;
assign sdram_req_write = running ? cpu_req_write : 1'b1;
assign sdram_req_addr = running ? cpu_req_addr : boot_address;
assign sdram_req_wdata = running ? cpu_req_wdata : boot_data;
assign sdram_req_wstrb = running ? cpu_req_wstrb : `MEM_WORD_STROBES;

always @(posedge clk) begin
    if (reset) begin
        state <= LOAD_WORD;
        boot_address <= 32'b0;
    end else begin
        case (state)
            LOAD_WORD: if (boot_ready) begin
                // An image word takes priority over a simultaneous start.
                if (boot_valid)
                    state <= WAIT_FOR_WRITE;
                else if (boot_start)
                    state <= RUN;
            end
            WAIT_FOR_WRITE: if (sdram_rsp_valid) begin
                if (sdram_rsp_error) begin
                    state <= FAILED;
                end else begin
                    boot_address <= boot_address + `MEM_WORD_BYTES;
                    state <= LOAD_WORD;
                end
            end
            // Port ownership stays with the CPU after start, or with the
            // halted loader after an error, until reset.
            RUN, FAILED: begin end
        endcase
    end
end

endmodule

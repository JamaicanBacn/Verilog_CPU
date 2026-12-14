`include "./Macros/Platform/TangNano20K.vh"

module Memory_Controller #(
    parameter integer FREQ_HZ = `TANG_NANO_20K_CLOCK_HZ
) (
    input wire sys_clk, reset,
    input wire req_valid, req_write,
    input wire [31:0] req_addr, req_wdata,
    input wire [3:0] req_wstrb,
    output wire req_ready,
    output wire rsp_valid,
    input wire rsp_ready,
    output wire rsp_error,
    output wire [31:0] rsp_rdata,
    output wire O_sdram_clk, O_sdram_cke, O_sdram_cs_n,
    output wire O_sdram_cas_n, O_sdram_ras_n, O_sdram_wen_n,
    inout wire [31:0] IO_sdram_dq,
    output wire [10:0] O_sdram_addr,
    output wire [1:0] O_sdram_ba,
    output wire [3:0] O_sdram_dqm
);

wire [31:0] dq_out;
wire dq_oe;

assign O_sdram_clk = ~sys_clk;
assign IO_sdram_dq = dq_oe ? dq_out : 32'bz;

// req_addr is a byte offset into the 8 MiB SDRAM window. The low two
// bits select the position within the word via the caller's byte strobes.
SDRAM #(.FREQ_HZ(FREQ_HZ)) controller (
    .clk(sys_clk), .reset(reset),
    .req_valid(req_valid), .req_write(req_write), .req_ready(req_ready),
    .req_addr(req_addr), .req_wdata(req_wdata), .req_wstrb(req_wstrb),
    .rsp_valid(rsp_valid), .rsp_ready(rsp_ready), .rsp_error(rsp_error), .rsp_rdata(rsp_rdata),
    .sdram_cke(O_sdram_cke), .sdram_cs_n(O_sdram_cs_n),
    .sdram_cas_n(O_sdram_cas_n), .sdram_ras_n(O_sdram_ras_n), .sdram_we_n(O_sdram_wen_n),
    .sdram_addr(O_sdram_addr), .sdram_ba(O_sdram_ba), .sdram_dqm(O_sdram_dqm),
    .dq_in(IO_sdram_dq), .dq_out(dq_out), .dq_oe(dq_oe)
);

endmodule

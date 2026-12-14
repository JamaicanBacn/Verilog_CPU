`include "./Macros/Platform/TangNano20K.vh"

module CPU_top #(
    parameter integer FREQ_HZ = `TANG_NANO_20K_CLOCK_HZ
) (
    input wire sys_clk,
    // The PC has asynchronous reset. The other stages sample reset on sys_clk.
    /* verilator lint_off SYNCASYNCNET */
    input wire reset,
    /* verilator lint_on SYNCASYNCNET */

    // Send aligned words starting at SDRAM byte address zero. Assert
    // boot_start with boot_ready after the final SDRAM write completes.
    input wire boot_valid, boot_start,
    input wire [31:0] boot_data,
    output wire boot_ready,
    output wire fault,

    output wire O_sdram_clk, O_sdram_cke, O_sdram_cs_n,
    output wire O_sdram_cas_n, O_sdram_ras_n, O_sdram_wen_n,
    inout wire [31:0] IO_sdram_dq,
    output wire [10:0] O_sdram_addr,
    output wire [1:0] O_sdram_ba,
    output wire [3:0] O_sdram_dqm
);

wire i_req_valid;
wire [31:0] i_req_addr;
wire i_req_ready, i_rsp_valid, i_rsp_error;
wire [31:0] i_rsp_rdata;
wire i_rsp_ready;

wire d_req_valid, d_req_write;
wire [31:0] d_req_addr, d_req_wdata;
wire [3:0] d_req_wstrb;
wire d_req_ready, d_rsp_valid, d_rsp_error;
wire [31:0] d_rsp_rdata;
wire d_rsp_ready;
wire core_fault;
CPU_Core core (
    .sys_clk(sys_clk), .reset(reset), .fault(core_fault),
    .i_req_valid(i_req_valid),
    .i_req_addr(i_req_addr),
    .i_req_ready(i_req_ready), .i_rsp_valid(i_rsp_valid), .i_rsp_error(i_rsp_error),
    .i_rsp_rdata(i_rsp_rdata),
    .i_rsp_ready(i_rsp_ready),
    .d_req_valid(d_req_valid), .d_req_write(d_req_write),
    .d_req_addr(d_req_addr), .d_req_wdata(d_req_wdata),
    .d_req_wstrb(d_req_wstrb),
    .d_req_ready(d_req_ready), .d_rsp_valid(d_rsp_valid), .d_rsp_error(d_rsp_error),
    .d_rsp_rdata(d_rsp_rdata),
    .d_rsp_ready(d_rsp_ready)
);

// This core issues only one request at a time. The response state selects
// which port consumes the shared controller's reply.
wire req_ready, rsp_valid, rsp_error;
wire [31:0] rsp_data;
assign i_req_ready = req_ready;
assign d_req_ready = req_ready;
assign i_rsp_valid = rsp_valid && i_rsp_ready;
assign d_rsp_valid = rsp_valid && d_rsp_ready;
assign i_rsp_rdata = rsp_data;
assign d_rsp_rdata = rsp_data;
assign i_rsp_error = rsp_error;
assign d_rsp_error = rsp_error;

wire boot_fault;
wire sdram_req_valid, sdram_req_write, sdram_req_ready;
wire [31:0] sdram_req_addr, sdram_req_wdata;
wire [3:0] sdram_req_wstrb;
wire sdram_rsp_valid, sdram_rsp_ready;

assign fault = boot_fault || core_fault;

BootLoader boot_loader (
    .clk(sys_clk), .reset(reset),
    .boot_valid(boot_valid), .boot_start(boot_start), .boot_data(boot_data),
    .boot_ready(boot_ready), .boot_fault(boot_fault),
    .cpu_req_valid(i_req_valid || d_req_valid), .cpu_req_write(d_req_valid && d_req_write),
    .cpu_req_addr(i_req_valid ? i_req_addr : d_req_addr),
    .cpu_req_wdata(d_req_wdata), .cpu_req_wstrb(d_req_wstrb), .cpu_req_ready(req_ready),
    .cpu_rsp_valid(rsp_valid),
    .cpu_rsp_ready(i_rsp_ready || d_rsp_ready),
    .sdram_req_valid(sdram_req_valid), .sdram_req_write(sdram_req_write),
    .sdram_req_addr(sdram_req_addr), .sdram_req_wdata(sdram_req_wdata),
    .sdram_req_wstrb(sdram_req_wstrb), .sdram_req_ready(sdram_req_ready),
    .sdram_rsp_valid(sdram_rsp_valid), .sdram_rsp_ready(sdram_rsp_ready),
    .sdram_rsp_error(rsp_error)
);

Memory_Controller #(.FREQ_HZ(FREQ_HZ)) dram (
    .sys_clk(sys_clk), .reset(reset),
    .req_valid(sdram_req_valid), .req_write(sdram_req_write),
    .req_addr(sdram_req_addr), .req_wdata(sdram_req_wdata),
    .req_wstrb(sdram_req_wstrb), .req_ready(sdram_req_ready),
    .rsp_valid(sdram_rsp_valid), .rsp_ready(sdram_rsp_ready),
    .rsp_error(rsp_error), .rsp_rdata(rsp_data),
    .O_sdram_clk(O_sdram_clk), .O_sdram_cke(O_sdram_cke), .O_sdram_cs_n(O_sdram_cs_n),
    .O_sdram_cas_n(O_sdram_cas_n), .O_sdram_ras_n(O_sdram_ras_n), .O_sdram_wen_n(O_sdram_wen_n),
    .IO_sdram_dq(IO_sdram_dq), .O_sdram_addr(O_sdram_addr), .O_sdram_ba(O_sdram_ba),
    .O_sdram_dqm(O_sdram_dqm)
);

endmodule

`include "./Macros/Platform/TangNano20K.vh"

module CPUTop #(
    parameter integer FREQ_HZ = `TANG_NANO_20K_CLOCK_HZ,
    parameter [31:0] RAM_BASE = 32'b0,
    parameter [31:0] UART_BASE = 32'h1000_0000,
    parameter integer UART_BAUD = 115200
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
    output wire [3:0] O_sdram_dqm,
    input wire uart_rx,
    output wire uart_tx, retired,
    input wire [5:0] gpio_in,
    output wire [5:0] gpio_out, gpio_dir
);

wire i_req_valid;
wire [31:0] i_req_addr;
wire i_req_ready, instruction_response_available, i_rsp_error;
wire [31:0] i_rsp_rdata;
wire i_rsp_ready;

wire d_req_valid, d_req_write;
wire [31:0] d_req_addr, d_req_wdata;
wire [3:0] d_req_wstrb;
wire d_req_ready, data_response_available, d_rsp_error;
wire [31:0] d_rsp_rdata;
wire d_rsp_ready;
wire core_fault;
CPUCore #(.RESET_VECTOR(RAM_BASE)) core (
    .sys_clk(sys_clk), .reset(reset), .fault(core_fault), .retired(retired),
    .i_req_valid(i_req_valid),
    .i_req_addr(i_req_addr),
    .i_req_ready(i_req_ready), .instruction_response_available(instruction_response_available), .i_rsp_error(i_rsp_error),
    .i_rsp_rdata(i_rsp_rdata),
    .i_rsp_ready(i_rsp_ready),
    .d_req_valid(d_req_valid), .d_req_write(d_req_write),
    .d_req_addr(d_req_addr), .d_req_wdata(d_req_wdata),
    .d_req_wstrb(d_req_wstrb),
    .d_req_ready(d_req_ready), .data_response_available(data_response_available), .d_rsp_error(d_rsp_error),
    .d_rsp_rdata(d_rsp_rdata),
    .d_rsp_ready(d_rsp_ready)
);

wire ram_req_valid, ram_req_write;
wire [31:0] ram_req_addr, ram_req_wdata;
wire [3:0] ram_req_wstrb;
wire ram_req_ready, ram_rsp_valid, ram_rsp_error;
wire [31:0] ram_rsp_rdata;
wire ram_rsp_ready;
wire io_req_valid, io_req_write;
wire [31:0] io_req_addr, io_req_wdata;
wire [3:0] io_req_wstrb;
wire io_req_ready, io_rsp_valid, io_rsp_error;
wire [31:0] io_rsp_rdata;
wire io_rsp_ready;

// The host uploads at SDRAM offset zero. The first CPU fetch at RAM_BASE
// maps to that same word and waits for the loader to release the RAM port.
SystemBus #(.RAM_BASE(RAM_BASE), .IO_BASE(UART_BASE), .IO_BYTES(32'h100c)) bus (
    .clk(sys_clk), .reset(reset),
    .i_req_valid(i_req_valid),
    .i_req_addr(i_req_addr),
    .i_req_ready(i_req_ready), .instruction_response_available(instruction_response_available), .i_rsp_error(i_rsp_error),
    .i_rsp_rdata(i_rsp_rdata),
    .i_rsp_ready(i_rsp_ready),
    .d_req_valid(d_req_valid), .d_req_write(d_req_write),
    .d_req_addr(d_req_addr), .d_req_wdata(d_req_wdata),
    .d_req_wstrb(d_req_wstrb),
    .d_req_ready(d_req_ready), .data_response_available(data_response_available), .d_rsp_error(d_rsp_error),
    .d_rsp_rdata(d_rsp_rdata),
    .d_rsp_ready(d_rsp_ready),
    .ram_req_valid(ram_req_valid),
    .ram_req_write(ram_req_write),
    .ram_req_addr(ram_req_addr),
    .ram_req_wdata(ram_req_wdata),
    .ram_req_wstrb(ram_req_wstrb),
    .ram_req_ready(ram_req_ready),
    .ram_rsp_valid(ram_rsp_valid),
    .ram_rsp_error(ram_rsp_error),
    .ram_rsp_rdata(ram_rsp_rdata),
    .ram_rsp_ready(ram_rsp_ready),
    .io_req_valid(io_req_valid),
    .io_req_write(io_req_write),
    .io_req_addr(io_req_addr),
    .io_req_wdata(io_req_wdata),
    .io_req_wstrb(io_req_wstrb),
    .io_req_ready(io_req_ready),
    .io_rsp_valid(io_rsp_valid),
    .io_rsp_error(io_rsp_error),
    .io_rsp_rdata(io_rsp_rdata),
    .io_rsp_ready(io_rsp_ready)
);

// Only one target can hold a response. Select by response valid, since
// the request address may already have changed. UART rejects gap offsets.
wire gpio_select = io_req_addr >= 32'h1000;
wire uart_ready, uart_valid, uart_error, gpio_ready, gpio_valid, gpio_error;
wire [31:0] uart_data, gpio_data;
assign io_req_ready = gpio_select ? gpio_ready : uart_ready;
assign io_rsp_valid = uart_valid || gpio_valid;
assign io_rsp_error = gpio_valid ? gpio_error : uart_error;
assign io_rsp_rdata = gpio_valid ? gpio_data : uart_data;

Gpio gpio (
    .clk(sys_clk), .reset(reset), .pins(gpio_in), .value(gpio_out), .direction(gpio_dir),
    .req_valid(io_req_valid && gpio_select), .req_write(io_req_write), .req_ready(gpio_ready),
    .req_addr(io_req_addr - 32'h1000), .req_wdata(io_req_wdata), .req_wstrb(io_req_wstrb),
    .rsp_valid(gpio_valid), .rsp_ready(io_rsp_ready),
    .rsp_error(gpio_error), .rsp_rdata(gpio_data)
);

Uart #(.FREQ_HZ(FREQ_HZ), .BAUD(UART_BAUD)) serial (
    .clk(sys_clk), .reset(reset), .rx(uart_rx), .tx(uart_tx),
    .req_valid(io_req_valid && !gpio_select), .req_write(io_req_write), .req_ready(uart_ready),
    .req_addr(io_req_addr), .req_wdata(io_req_wdata), .req_wstrb(io_req_wstrb),
    .rsp_valid(uart_valid), .rsp_ready(io_rsp_ready),
    .rsp_error(uart_error), .rsp_rdata(uart_data)
);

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
    .cpu_req_valid(ram_req_valid), .cpu_req_write(ram_req_write),
    .cpu_req_addr(ram_req_addr), .cpu_req_wdata(ram_req_wdata),
    .cpu_req_wstrb(ram_req_wstrb), .cpu_req_ready(ram_req_ready),
    .cpu_rsp_valid(ram_rsp_valid), .cpu_rsp_ready(ram_rsp_ready),
    .sdram_req_valid(sdram_req_valid), .sdram_req_write(sdram_req_write),
    .sdram_req_addr(sdram_req_addr), .sdram_req_wdata(sdram_req_wdata),
    .sdram_req_wstrb(sdram_req_wstrb), .sdram_req_ready(sdram_req_ready),
    .sdram_rsp_valid(sdram_rsp_valid), .sdram_rsp_ready(sdram_rsp_ready),
    .sdram_rsp_error(ram_rsp_error)
);

MemoryController #(.FREQ_HZ(FREQ_HZ)) dram (
    .sys_clk(sys_clk), .reset(reset),
    .req_valid(sdram_req_valid), .req_write(sdram_req_write),
    .req_addr(sdram_req_addr), .req_wdata(sdram_req_wdata),
    .req_wstrb(sdram_req_wstrb), .req_ready(sdram_req_ready),
    .rsp_valid(sdram_rsp_valid), .rsp_ready(sdram_rsp_ready),
    .rsp_error(ram_rsp_error), .rsp_rdata(ram_rsp_rdata),
    .O_sdram_clk(O_sdram_clk), .O_sdram_cke(O_sdram_cke), .O_sdram_cs_n(O_sdram_cs_n),
    .O_sdram_cas_n(O_sdram_cas_n), .O_sdram_ras_n(O_sdram_ras_n), .O_sdram_wen_n(O_sdram_wen_n),
    .IO_sdram_dq(IO_sdram_dq), .O_sdram_addr(O_sdram_addr), .O_sdram_ba(O_sdram_ba),
    .O_sdram_dqm(O_sdram_dqm)
);

endmodule

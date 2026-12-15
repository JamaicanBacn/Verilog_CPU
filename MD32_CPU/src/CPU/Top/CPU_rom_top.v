`include "./Macros/Platform/TangNano20K.vh"

module CPU_rom_top #(
    parameter integer FREQ_HZ = `TANG_NANO_20K_CLOCK_HZ
) (
    input wire sys_clk, reset,
    output wire fault,
    output wire O_sdram_clk, O_sdram_cke, O_sdram_cs_n,
    output wire O_sdram_cas_n, O_sdram_ras_n, O_sdram_wen_n,
    inout wire [31:0] IO_sdram_dq,
    output wire [10:0] O_sdram_addr,
    output wire [1:0] O_sdram_ba,
    output wire [3:0] O_sdram_dqm,
    input wire uart_rx,
    output wire uart_tx
);

wire boot_valid, boot_ready, boot_start;
wire [31:0] boot_data;

BootRom loader (
    .clk(sys_clk), .reset(reset),
    .boot_valid(boot_valid), .boot_data(boot_data),
    .boot_ready(boot_ready), .boot_start(boot_start)
);

CPU_top #(.FREQ_HZ(FREQ_HZ)) cpu (
    .sys_clk(sys_clk), .reset(reset), .fault(fault),
    .retired(), .gpio_in(6'b0), .gpio_out(), .gpio_dir(),
    .uart_rx(uart_rx), .uart_tx(uart_tx),
    .boot_valid(boot_valid), .boot_data(boot_data),
    .boot_ready(boot_ready), .boot_start(boot_start),
    .O_sdram_clk(O_sdram_clk), .O_sdram_cke(O_sdram_cke), .O_sdram_cs_n(O_sdram_cs_n),
    .O_sdram_cas_n(O_sdram_cas_n), .O_sdram_ras_n(O_sdram_ras_n), .O_sdram_wen_n(O_sdram_wen_n),
    .IO_sdram_dq(IO_sdram_dq), .O_sdram_addr(O_sdram_addr), .O_sdram_ba(O_sdram_ba),
    .O_sdram_dqm(O_sdram_dqm)
);

endmodule

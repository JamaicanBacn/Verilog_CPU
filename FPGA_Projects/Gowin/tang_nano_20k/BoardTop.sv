`include "image.vh"

// KEY1 is active high. Start in reset even with the button released.
// The synchronizer and shift register keep release on a clock edge.
module ResetController (
    input wire clk, button_pressed,
    output wire reset
);
reg [1:0] sync = 0;
reg [7:0] release_pipe = 0;
always @(posedge clk) begin
    sync <= {sync[0], !button_pressed};
    release_pipe <= sync[1] ? {release_pipe[6:0], 1'b1} : 0;
end
assign reset = !release_pipe[7];
endmodule

module BoardTop (
    input wire sys_clk, reset_btn, key_btn,
    output wire [5:0] led,
    input wire uart_rx,
    output wire uart_tx,
    output wire O_sdram_clk, O_sdram_cke, O_sdram_cs_n,
    output wire O_sdram_cas_n, O_sdram_ras_n, O_sdram_wen_n,
    inout wire [31:0] IO_sdram_dq,
    output wire [10:0] O_sdram_addr,
    output wire [1:0] O_sdram_ba,
    output wire [3:0] O_sdram_dqm
);
wire reset, fault, retired, boot_valid, boot_ready, boot_start;
wire [31:0] boot_data;
wire [5:0] gpio_out, gpio_dir;

ResetController startup_reset (.clk(sys_clk), .button_pressed(reset_btn), .reset(reset));
ImageRom #(.WORDS(`IMAGE_WORDS)) image (
    .clk(sys_clk), .reset(reset), .ready(boot_ready),
    .valid(boot_valid), .start(boot_start), .data(boot_data)
);

CPU_top cpu (
    .sys_clk(sys_clk), .reset(reset), .fault(fault), .retired(retired),
    .gpio_in({5'b0, key_btn}), .gpio_out(gpio_out), .gpio_dir(gpio_dir),
    .uart_rx(uart_rx), .uart_tx(uart_tx),
    .boot_valid(boot_valid), .boot_data(boot_data),
    .boot_ready(boot_ready), .boot_start(boot_start),
    .O_sdram_clk(O_sdram_clk), .O_sdram_cke(O_sdram_cke), .O_sdram_cs_n(O_sdram_cs_n),
    .O_sdram_cas_n(O_sdram_cas_n), .O_sdram_ras_n(O_sdram_ras_n), .O_sdram_wen_n(O_sdram_wen_n),
    .IO_sdram_dq(IO_sdram_dq), .O_sdram_addr(O_sdram_addr), .O_sdram_ba(O_sdram_ba),
    .O_sdram_dqm(O_sdram_dqm)
);

// Stretch activity for about 155 ms so even short bursts are visible.
reg [23:0] heartbeat;
reg [21:0] tx_hold, retire_hold;
reg initialized, running;
always @(posedge sys_clk) begin
    if (reset) begin
        heartbeat <= 0;
        tx_hold <= 0;
        retire_hold <= 0;
        initialized <= 0;
        running <= 0;
    end else begin
        heartbeat <= heartbeat + 1'b1;
        if (boot_ready) initialized <= 1;
        if (boot_ready && boot_start) running <= 1;
        if (!uart_tx) tx_hold <= '1;
        else if (|tx_hold) tx_hold <= tx_hold - 1'b1;
        if (retired) retire_hold <= '1;
        else if (|retire_hold) retire_hold <= retire_hold - 1'b1;
    end
end
wire [5:0] status = {fault, |tx_hold, |retire_hold, running, initialized, heartbeat[23]};
// The LEDs are active low. A hardware fault always lights the last LED.
assign led = ~((status & ~gpio_dir) | (gpio_out & gpio_dir) | {fault, 5'b0});
endmodule

// Polled 8N1 UART. DATA at +0, read-only STATUS at +4.
// A busy transmitter stalls DATA writes. Reads never block.
module Uart #(
    parameter integer FREQ_HZ = 27000000,
    parameter integer BAUD = 115200
) (
    input wire clk, reset,
    input wire rx,
    output wire tx,

    input wire req_valid, req_write,
    input wire [31:0] req_addr, req_wdata,
    input wire [3:0] req_wstrb,
    output wire req_ready,
    output reg rsp_valid, rsp_error,
    output reg [31:0] rsp_rdata,
    input wire rsp_ready
);

localparam integer DIV = (FREQ_HZ + BAUD/2) / BAUD;
localparam integer WIDTH = $clog2(DIV);
localparam [WIDTH-1:0] RELOAD = WIDTH'(DIV - 1);
initial if (DIV < 4) $fatal(1, "UART needs at least four clocks per bit");

reg [9:0] tx_frame;
reg [3:0] tx_left;
reg [WIDTH-1:0] tx_timer;
wire tx_ready = tx_left == 0;
assign tx = tx_frame[0];

reg [7:0] rx_data;
reg rx_valid, overrun, framing;
wire data_reg = req_addr == 0;
wire status_reg = req_addr == 4;
wire write_data = req_write && data_reg && req_wstrb[0];
assign req_ready = !reset && !rsp_valid && (!write_data || tx_ready);
wire accept = req_valid && req_ready;
wire pop = accept && !req_write && data_reg;

// Snapshot reads at acceptance. Holding a response cannot repeat a side effect.
always @(posedge clk) begin
    if (reset) begin
        rsp_valid <= 0;
        rsp_error <= 0;
        rsp_rdata <= 0;
    end else if (accept) begin
        rsp_valid <= 1;
        rsp_error <= req_write ? !write_data : !(data_reg || status_reg);
        rsp_rdata <= status_reg ? {28'b0, framing, overrun, rx_valid, tx_ready} :
                     rx_valid ? {24'b0, rx_data} : 0;
    end else if (rsp_ready) begin
        rsp_valid <= 0;
    end
end

// Shift the start bit first, then eight data bits LSB first and a stop bit.
always @(posedge clk) begin
    if (reset) begin
        tx_frame <= '1;
        tx_left <= 0;
        tx_timer <= 0;
    end else if (accept && write_data) begin
        tx_frame <= {1'b1, req_wdata[7:0], 1'b0};
        tx_left <= 10;
        tx_timer <= RELOAD;
    end else if (!tx_ready) begin
        if (tx_timer == 0) begin
            tx_frame <= {1'b1, tx_frame[9:1]};
            tx_left <= tx_left - 1'b1;
            tx_timer <= RELOAD;
        end else begin
            tx_timer <= tx_timer - 1'b1;
        end
    end
end

// Synchronize the external pin before validating the middle of a start bit.
reg rx_meta, rx_sync;
always @(posedge clk) begin
    rx_meta <= reset || rx;
    rx_sync <= reset || rx_meta;
end

reg [WIDTH-1:0] rx_timer;
reg [3:0] rx_left;
reg [7:0] rx_shift;
always @(posedge clk) begin
    if (reset) begin
        rx_left <= 0;
        rx_timer <= 0;
        rx_shift <= 0;
        rx_data <= 0;
        rx_valid <= 0;
        overrun <= 0;
        framing <= 0;
    end else begin
        if (pop) begin
            rx_valid <= 0;
            overrun <= 0;
            framing <= 0;
        end

        if (rx_left == 0) begin
            if (!rx_sync) begin
                rx_left <= 10;
                rx_timer <= WIDTH'(DIV/2 - 1);
            end
        end else if (rx_timer != 0) begin
            rx_timer <= rx_timer - 1'b1;
        end else begin
            rx_timer <= RELOAD;
            rx_left <= rx_left - 1'b1;
            case (rx_left)
                10: if (rx_sync) rx_left <= 0; // False start.
                1: begin
                    // Preserve unread data unless software consumes it now.
                    if (!rx_sync)
                        framing <= 1;
                    else if (rx_valid && !pop)
                        overrun <= 1;
                    else begin
                        rx_data <= rx_shift;
                        rx_valid <= 1;
                    end
                end
                default: rx_shift <= {rx_sync, rx_shift[7:1]};
            endcase
        end
    end
end

endmodule

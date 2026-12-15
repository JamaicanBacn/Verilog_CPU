// Six data bits share the LEDs with board diagnostics. A set direction
// bit gives software control of that LED. Reads of INPUT sample the pins.
module Gpio (
    input wire clk, reset,
    input wire [5:0] pins,
    output reg [5:0] value, direction,
    input wire req_valid, req_write,
    input wire [31:0] req_addr, req_wdata,
    input wire [3:0] req_wstrb,
    output wire req_ready,
    output reg rsp_valid, rsp_error,
    output reg [31:0] rsp_rdata,
    input wire rsp_ready
);
reg [5:0] meta, sampled;
assign req_ready = !reset && !rsp_valid;

always @(posedge clk) begin
    if (reset) begin
        meta <= 0;
        sampled <= 0;
        value <= 0;
        direction <= 0;
        rsp_valid <= 0;
        rsp_error <= 0;
        rsp_rdata <= 0;
    end else begin
        meta <= pins;
        sampled <= meta;
        if (req_valid && req_ready) begin
            rsp_valid <= 1;
            rsp_error <= req_write && !req_wstrb[0];
            case (req_addr)
                0: begin
                    rsp_rdata <= {26'b0, value};
                    if (req_write && req_wstrb[0]) value <= req_wdata[5:0];
                end
                4: begin
                    rsp_rdata <= {26'b0, sampled};
                    rsp_error <= req_write;
                end
                8: begin
                    rsp_rdata <= {26'b0, direction};
                    if (req_write && req_wstrb[0]) direction <= req_wdata[5:0];
                end
                default: rsp_error <= 1;
            endcase
        end else if (rsp_ready) begin
            rsp_valid <= 0;
        end
    end
end
endmodule

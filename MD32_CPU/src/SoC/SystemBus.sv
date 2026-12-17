// Two initiators, one outstanding transaction. Targets receive byte offsets
// relative to their own window and must hold responses until acknowledged.
module SystemBus #(
    parameter [31:0] RAM_BASE = 32'b0,
    parameter [31:0] RAM_BYTES = 32'h0080_0000,
    parameter [31:0] IO_BASE = 32'h1000_0000,
    parameter [31:0] IO_BYTES = 32'd8
) (
    input wire clk, reset,

    input wire i_req_valid,
    input wire [31:0] i_req_addr,
    output wire i_req_ready, instruction_response_available, i_rsp_error,
    output wire [31:0] i_rsp_rdata,
    input wire i_rsp_ready,

    input wire d_req_valid, d_req_write,
    input wire [31:0] d_req_addr, d_req_wdata,
    input wire [3:0] d_req_wstrb,
    output wire d_req_ready, data_response_available, d_rsp_error,
    output wire [31:0] d_rsp_rdata,
    input wire d_rsp_ready,

    output wire ram_req_valid, ram_req_write,
    output wire [31:0] ram_req_addr, ram_req_wdata,
    output wire [3:0] ram_req_wstrb,
    input wire ram_req_ready, ram_rsp_valid, ram_rsp_error,
    input wire [31:0] ram_rsp_rdata,
    output wire ram_rsp_ready,

    output wire io_req_valid, io_req_write,
    output wire [31:0] io_req_addr, io_req_wdata,
    output wire [3:0] io_req_wstrb,
    input wire io_req_ready, io_rsp_valid, io_rsp_error,
    input wire [31:0] io_rsp_rdata,
    output wire io_rsp_ready
);

// Compute exclusive upper bounds with a carry bit so a window can end at 4 GiB.
localparam [32:0] RAM_END = {1'b0, RAM_BASE} + RAM_BYTES;
localparam [32:0] IO_END = {1'b0, IO_BASE} + IO_BYTES;
initial begin
    if (RAM_BYTES == 0 || IO_BYTES == 0 || |{RAM_BASE[1:0], RAM_BYTES[1:0],
                                             IO_BASE[1:0], IO_BYTES[1:0]})
        $fatal(1, "Bus windows must contain whole aligned words");
    if (RAM_END > 33'h1_0000_0000 || IO_END > 33'h1_0000_0000 ||
        (RAM_END > {1'b0, IO_BASE} && IO_END > {1'b0, RAM_BASE}))
        $fatal(1, "Bus windows overlap or wrap");
end

typedef enum logic [1:0] {IDLE, RAM, IO, MISS} route_t;
route_t route;
logic owner_data, prefer_data, stalled;

// Alternate on contention. Once a target sees valid, a late arrival on
// the other port must not change the payload while ready is low.
wire select_data = stalled ? owner_data :
                   d_req_valid && (!i_req_valid || prefer_data);
wire [31:0] addr = select_data ? d_req_addr : i_req_addr;
// Return to the saved owner while arbitrating the next transaction.
wire response, consume;
wire request = !reset && (route == IDLE || (response && consume)) && (i_req_valid || d_req_valid);
assign ram_req_addr = addr - RAM_BASE;
assign io_req_addr = addr - IO_BASE;
wire hit_ram = ram_req_addr < RAM_BYTES;
// Instruction fetch must never consume a peripheral register.
wire hit_io = select_data && io_req_addr < IO_BYTES;
wire ready = hit_ram ? ram_req_ready : hit_io ? io_req_ready : 1'b1;

assign i_req_ready = request && !select_data && ready;
assign d_req_ready = request && select_data && ready;
assign ram_req_valid = request && hit_ram;
assign ram_req_write = select_data && d_req_write;
assign ram_req_wdata = d_req_wdata;
assign ram_req_wstrb = ram_req_write ? d_req_wstrb : 4'b0;
assign io_req_valid = request && hit_io;
assign io_req_write = d_req_write;
assign io_req_wdata = d_req_wdata;
assign io_req_wstrb = d_req_write ? d_req_wstrb : 4'b0;

// Only the saved route and owner matter after acceptance. A decode miss
// behaves like a target returning an error on the next cycle.
assign response = !reset && (route == RAM ? ram_rsp_valid :
                           route == IO ? io_rsp_valid : route == MISS);
assign consume = !reset && (owner_data ? d_rsp_ready : i_rsp_ready);
assign ram_rsp_ready = route == RAM && consume;
assign io_rsp_ready = route == IO && consume;
assign instruction_response_available = response && !owner_data;
assign data_response_available = response && owner_data;
assign i_rsp_rdata = ram_rsp_rdata;
assign d_rsp_rdata = route == IO ? io_rsp_rdata : ram_rsp_rdata;
assign i_rsp_error = route == MISS || ram_rsp_error;
assign d_rsp_error = route == IO ? io_rsp_error : i_rsp_error;

always @(posedge clk) begin
    if (reset) begin
        route <= IDLE;
        stalled <= 0;
        owner_data <= 0;
        prefer_data <= 0;
    end else if (request) begin
        owner_data <= select_data;
        stalled <= !ready;
        if (!ready)
            route <= IDLE; // Previous response consumed, replacement still stalled.
        else begin
            prefer_data <= !select_data;
            route <= hit_ram ? RAM : hit_io ? IO : MISS;
        end
    end else if (response && consume) begin
        route <= IDLE;
    end
end

endmodule




module Cache
(
    input wire clk, reset,
    input wire read_enable, write_enable,

    input wire [31:0] address,
    input wire [31:0] write_data,

    output wire [31:0] read_data,
    output wire hit,
)

wire tag;
wire block_offset;



end module;
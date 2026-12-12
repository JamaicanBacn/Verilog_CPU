// Converts byte-addressed CPU loads and stores to the controller's word lanes.
module MemoryAccess (
    input wire [2:0] funct3,
    input wire [1:0] byte_offset,
    input wire [31:0] store_data, read_data,
    output wire misaligned,
    output wire [31:0] write_data,
    output wire [3:0] write_strobes,
    output reg [31:0] load_value
);

wire [1:0] size = funct3[1:0];
wire [4:0] lane_shift = {byte_offset, 3'b000};
wire [3:0] access_mask = size == 2'd0 ? 4'b0001 :
                         size == 2'd1 ? 4'b0011 : 4'b1111;
wire [31:0] read_lanes = read_data >> lane_shift;

assign misaligned = (size == 2'd1 && byte_offset[0]) ||
                    (size == 2'd2 && byte_offset != 2'b00);
assign write_data = store_data << lane_shift;
assign write_strobes = access_mask << byte_offset;

always @* begin
    case (funct3)
        3'b000: load_value = {{24{read_lanes[7]}}, read_lanes[7:0]};   // LB
        3'b001: load_value = {{16{read_lanes[15]}}, read_lanes[15:0]}; // LH
        3'b100: load_value = {24'b0, read_lanes[7:0]};                // LBU
        3'b101: load_value = {16'b0, read_lanes[15:0]};              // LHU
        default: load_value = read_lanes;                           // LW
    endcase
end

endmodule

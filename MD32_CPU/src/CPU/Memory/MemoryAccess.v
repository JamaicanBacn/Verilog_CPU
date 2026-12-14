`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Platform/MemoryPort.vh"

// Converts byte-addressed CPU loads and stores to the controller's word lanes.
module MemoryAccess (
    input wire [2:0] funct3,
    input wire [`MEM_BYTE_OFFSET_BITS - 1:0] byte_offset,
    input wire [31:0] store_data, read_data,
    output wire misaligned,
    output wire [31:0] write_data,
    output wire [3:0] write_strobes,
    output reg [31:0] load_value
);

// Drop the signed/unsigned bit to get the same width code for either load form.
wire [2:0] access_width = {1'b0, funct3[1:0]};
wire [`MEM_BYTE_OFFSET_BITS + `MEM_BITS_PER_BYTE_LOG2 - 1:0] lane_shift =
    {byte_offset, {`MEM_BITS_PER_BYTE_LOG2{1'b0}}};
wire [3:0] access_mask = access_width == `RV_FUNCT3_MEM_BYTE ? `MEM_BYTE_STROBES :
                         access_width == `RV_FUNCT3_MEM_HALF ? `MEM_HALF_STROBES : `MEM_WORD_STROBES;
wire [31:0] read_lanes = read_data >> lane_shift;

assign misaligned = (access_width == `RV_FUNCT3_MEM_HALF && byte_offset[0]) ||
                    (access_width == `RV_FUNCT3_MEM_WORD && (|byte_offset));
assign write_data = store_data << lane_shift;
assign write_strobes = access_mask << byte_offset;

always @* begin
    case (funct3)
        `RV_FUNCT3_MEM_BYTE:          load_value = {{24{read_lanes[7]}}, read_lanes[7:0]};
        `RV_FUNCT3_MEM_HALF:          load_value = {{16{read_lanes[15]}}, read_lanes[15:0]};
        `RV_FUNCT3_MEM_BYTE_UNSIGNED: load_value = {24'b0, read_lanes[7:0]};
        `RV_FUNCT3_MEM_HALF_UNSIGNED: load_value = {16'b0, read_lanes[15:0]};
        default:                     load_value = read_lanes; // LW
    endcase
end

endmodule

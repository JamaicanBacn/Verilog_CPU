`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/Datapath/ExecutionControls.vh"
`include "./Macros/Platform/MemoryPort.vh"

module MemoryStage (
    input wire mem_store,
    input wire [31:0] mem_instruction, mem_address, mem_store_data, d_rsp_rdata,
    output wire misaligned, d_req_write,
    output wire [31:0] load_value, d_req_addr, d_req_wdata,
    output wire [3:0] d_req_wstrb
);

MemoryAccess lanes (
    .funct3(`RV_FUNCT3(mem_instruction)), .byte_offset(mem_address[`MEM_BYTE_OFFSET_BITS - 1:0]),
    .store_data(mem_store_data), .read_data(d_rsp_rdata), .misaligned(misaligned),
    .write_data(d_req_wdata), .write_strobes(d_req_wstrb), .load_value(load_value)
);

assign d_req_addr = mem_address;
assign d_req_write = mem_store;

endmodule

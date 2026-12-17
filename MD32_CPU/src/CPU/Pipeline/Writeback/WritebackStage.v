module WritebackStage (
    input wire system_writeback, retire, wb_write, wb_load,
    input wire [31:0] csr_rdata, wb_load_data, wb_result,
    input wire [4:0] decode_rd, wb_rd,
    output wire write_en,
    output wire [31:0] write_data,
    output wire [4:0] write_addr
);

assign write_en = system_writeback || (retire && wb_write);
assign write_addr = system_writeback ? decode_rd : wb_rd;
assign write_data = system_writeback ? csr_rdata : wb_load ? wb_load_data : wb_result;

endmodule

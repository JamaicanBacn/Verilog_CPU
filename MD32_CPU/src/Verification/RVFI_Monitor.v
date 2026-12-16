


module RVFI_Monitor #(
    parameter XLEN = 32
)(
    output wire clk,
    output wire rst_n,
    output wire RVFI signals
    output wire rvfi_valid,
    output wire [XLEN-1:0] rvfi_order,
    output wire [XLEN-1:0] rvfi_insn,
    output wire [XLEN-1:0] rvfi_trap,
    output wire [XLEN-1:0] rvfi_halt,
    output wire [XLEN-1:0] rvfi_intr,
    output wire [XLEN-1:0] rvfi_mode,
    output wire [XLEN-1:0] rvfi_ixl,
    output wire [XLEN-1:0] rvfi_rs1_addr,
    output wire [XLEN-1:0] rvfi_rs2_addr,
    output wire [XLEN-1:0] rvfi_rd_addr,
    output wire [XLEN-1:0] rvfi_rs1_rdata,
    output wire [XLEN-1:0] rvfi_rs2_rdata,
    output wire [XLEN-1:0] rvfi_rd_wdata,
    output wire [XLEN-1:0] rvfi_pc_rdata,
    output wire [XLEN-1:0] rvfi_pc_wdata,
    output wire [XLEN-1:0] rvfi_mem_addr,
    output wire [XLEN-1:0] rvfi_mem_rmask,
    output wire [XLEN-1:0] rvfi_mem_wdata,
    output wire [XLEN-1:0] rvfi_mem_wmask,
    output wire [XLEN-1:0] rvfi_mem_rdata
)




endmodule
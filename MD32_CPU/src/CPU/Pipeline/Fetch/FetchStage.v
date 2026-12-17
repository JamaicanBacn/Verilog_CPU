module FetchStage #(parameter [31:0] RESET_VECTOR = 0) (
    input wire sys_clk, reset, retire, pc_enable, system_redirect, mem_redirect,
    input wire ifid_enable, ifid_flush,
    input wire [31:0] system_pc, redirect_target, i_rsp_rdata,
    output wire ifid_bubble,
    output wire [31:0] pc, instruction, instruction_pc
);

ProgramCounter #(.RESET_VECTOR(RESET_VECTOR)) fetch_pc (
    .clk(sys_clk), .reset(reset), .halt(!pc_enable),
    .PcWrite(system_redirect || (retire && mem_redirect)),
    .Src1(system_redirect ? system_pc : redirect_target), .PC_output(pc)
);

IFIDReg fetch_stage (
    .clk(sys_clk), .reset(reset), .enable(ifid_enable), .flush(ifid_flush),
    .instruction_in(i_rsp_rdata), .instruction_addr_in(pc),
    .instruction_out(instruction), .instruction_addr_out(instruction_pc),
    .bubble(ifid_bubble), .opcode()
);

endmodule

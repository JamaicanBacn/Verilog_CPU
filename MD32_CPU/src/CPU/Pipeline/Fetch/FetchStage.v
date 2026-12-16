module FetchStage #(parameter [31:0] RESET_VECTOR = 0) (
    input wire sys_clk, reset, retire, execute_system, system_redirect, mem_redirect, fetched,
    input wire [31:0] system_pc, redirect_target, i_rsp_rdata,
    output wire ifid_bubble,
    output wire [31:0] pc, instruction, instruction_pc
);

ProgramCounter #(.RESET_VECTOR(RESET_VECTOR)) fetch_pc (
    .clk(sys_clk), .reset(reset), .halt(!(retire || execute_system)),
    .PcWrite(system_redirect || (retire && mem_redirect)),
    .Src1(system_redirect ? system_pc : redirect_target), .PC_output(pc)
);

IFIDReg fetch_stage (
    .clk(sys_clk), .reset(reset), .ifid_write(fetched),
    .instruction_in(i_rsp_rdata), .instruction_addr_in(pc),
    .instruction_out(instruction), .instruction_addr_out(instruction_pc),
    .bubble(ifid_bubble), .opcode()
);

endmodule

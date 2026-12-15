`include "./Macros/ISA/Opcodes.vh"
`include "./Macros/ISA/InstructionFields.vh"
`include "./Macros/ISA/MachineMode.vh"

// Machine-mode CSRs and synchronous trap entry for a single-mode hart.
module MachineTrap (
    input wire clk, reset, execute, retire,
    input wire [31:0] instruction, instruction_pc, rs1_value,
    input wire fetch_error, decode_error, target_misaligned,
    input wire [31:0] branch_target,
    input wire data_misaligned, data_error, data_store,
    input wire [31:0] data_address,
    output wire valid, writeback, redirect, retired,
    output wire [31:0] redirect_pc,
    output reg [31:0] csr_rdata
);

reg [31:0] mtvec, mscratch, mepc, mcause, mtval;
reg [63:0] mcycle, minstret;
reg inhibit_cycle, inhibit_instret;
reg interrupt_enable, saved_interrupt_enable;
wire [31:0] cycle_high, cycle_low, instret_high, instret_low;
assign {cycle_high, cycle_low} = mcycle;
assign {instret_high, instret_low} = minstret;

wire ecall = instruction == `RV_ECALL_INSTRUCTION;
wire ebreak = instruction == `RV_EBREAK_INSTRUCTION;
wire mret = instruction == `RV_MRET_INSTRUCTION;
wire wfi = instruction == `RV_WFI_INSTRUCTION;

// CSR instructions use the I-type layout. In funct3, the top bit selects
// the immediate form and the other two bits select the operation.
wire [11:0] csr_addr;
wire [4:0] source_field, rd;
wire [2:0] funct3;
wire [6:0] opcode;
assign {csr_addr, source_field, funct3, rd, opcode} = instruction;

wire csr_immediate;
wire [1:0] csr_op;
assign {csr_immediate, csr_op} = funct3;
wire [31:0] operand = csr_immediate ? {27'b0, source_field} : rs1_value;
reg csr_implemented;
reg [31:0] csr_wdata;

// Set and clear with an encoded zero source read the CSR without writing it.
wire csr_write = csr_op == `RV_CSR_REPLACE || source_field != 5'b0;
wire csr_read_only = csr_addr[`RV_CSR_ACCESS_MSB:`RV_CSR_ACCESS_LSB] == `RV_CSR_READ_ONLY;
wire csr_access = opcode == `SYSTEM_opcode && csr_op != `RV_CSR_NO_OPERATION &&
                  csr_implemented && !(csr_write && csr_read_only);

// With no interrupt source yet, WFI can complete without sleeping.
assign valid = ecall || ebreak || mret || wfi || csr_access;
assign writeback = execute && csr_access && rd != `RV_X0;
wire return_from_trap = execute && mret;
reg trap;
reg [31:0] cause;
reg [31:0] trap_value;
assign redirect = trap || return_from_trap;
assign redirect_pc = trap ? mtvec : mepc;

// The core reports errors before committing side effects. The fetch PC is
// also the current instruction PC, even if the instruction read failed.
always @* begin
    trap = 1'b1;
    trap_value = 32'b0;
    if (fetch_error) begin
        cause = `RV_CAUSE_INSTRUCTION_ACCESS_FAULT;
        trap_value = instruction_pc;
    end else if (decode_error && !valid) begin
        cause = `RV_CAUSE_ILLEGAL_INSTRUCTION;
        trap_value = instruction;
    end else if (target_misaligned) begin
        cause = `RV_CAUSE_INSTRUCTION_MISALIGNED;
        trap_value = branch_target;
    end else if (data_misaligned) begin
        cause = data_store ? `RV_CAUSE_STORE_MISALIGNED : `RV_CAUSE_LOAD_MISALIGNED;
        trap_value = data_address;
    end else if (data_error) begin
        cause = data_store ? `RV_CAUSE_STORE_ACCESS_FAULT : `RV_CAUSE_LOAD_ACCESS_FAULT;
        trap_value = data_address;
    end else if (execute && ecall) begin
        cause = `RV_CAUSE_MACHINE_ECALL;
    end else if (execute && ebreak) begin
        cause = `RV_CAUSE_BREAKPOINT;
        trap_value = instruction_pc;
    end else begin
        trap = 1'b0;
        cause = 32'b0;
    end
end

always @* begin
    csr_rdata = 32'b0;
    csr_implemented = 1'b1;
    case (csr_addr)
        `RV_CSR_MSTATUS: begin
            // This core implements one privilege mode, so MPP is fixed.
            csr_rdata[`RV_MSTATUS_MPP_MSB:`RV_MSTATUS_MPP_LSB] = `RV_MACHINE_MODE;
            csr_rdata[`RV_MSTATUS_MIE_BIT] = interrupt_enable;
            csr_rdata[`RV_MSTATUS_MPIE_BIT] = saved_interrupt_enable;
        end
        `RV_CSR_MCOUNTINHIBIT: begin
            csr_rdata[`RV_MCOUNTINHIBIT_CY_BIT] = inhibit_cycle;
            csr_rdata[`RV_MCOUNTINHIBIT_IR_BIT] = inhibit_instret;
        end
        `RV_CSR_MISA:      csr_rdata = `RV_MISA_RV32 | `RV_MISA_EXT_I | `RV_MISA_EXT_M;
        `RV_CSR_MTVEC:     csr_rdata = mtvec;
        `RV_CSR_MSCRATCH:  csr_rdata = mscratch;
        `RV_CSR_MEPC:      csr_rdata = mepc;
        `RV_CSR_MCAUSE:    csr_rdata = mcause;
        `RV_CSR_MTVAL:     csr_rdata = mtval;
        `RV_CSR_MCYCLE:    csr_rdata = cycle_low;
        `RV_CSR_MCYCLEH:   csr_rdata = cycle_high;
        `RV_CSR_MINSTRET:  csr_rdata = instret_low;
        `RV_CSR_MINSTRETH: csr_rdata = instret_high;
        // These CSRs read zero on this single little-endian hart.
        `RV_CSR_MSTATUSH, `RV_CSR_MIE, `RV_CSR_MIP, `RV_CSR_MVENDORID, `RV_CSR_MARCHID, `RV_CSR_MIMPID, `RV_CSR_MHARTID, `RV_CSR_MCONFIGPTR: begin end
        default: begin
            // Unimplemented performance counters and event selectors read zero.
            csr_implemented = (csr_addr >= `RV_CSR_MHPMCOUNTER3 && csr_addr <= `RV_CSR_MHPMCOUNTER31) ||
                              (csr_addr >= `RV_CSR_MHPMCOUNTER3H && csr_addr <= `RV_CSR_MHPMCOUNTER31H) ||
                              (csr_addr >= `RV_CSR_MHPMEVENT3 && csr_addr <= `RV_CSR_MHPMEVENT31);
        end
    endcase

    case (csr_op)
        `RV_CSR_REPLACE:    csr_wdata = operand;
        `RV_CSR_SET_BITS:   csr_wdata = csr_rdata | operand;
        `RV_CSR_CLEAR_BITS: csr_wdata = csr_rdata & ~operand;
        default:       csr_wdata = csr_rdata;
    endcase
end

always @(posedge clk) begin
    if (reset) begin
        mtvec <= 32'b0;
        mscratch <= 32'b0;
        mepc <= 32'b0;
        mcause <= 32'b0;
        mtval <= 32'b0;
        interrupt_enable <= 1'b0;
        saved_interrupt_enable <= 1'b0;
        mcycle <= 64'b0;
        minstret <= 64'b0;
        inhibit_cycle <= 1'b0;
        inhibit_instret <= 1'b0;
    end else begin
        if (!inhibit_cycle)
            mcycle <= mcycle + 64'd1;
        if (!inhibit_instret && retired)
            minstret <= minstret + 64'd1;

        if (trap) begin
            mepc <= instruction_pc;
            mcause <= cause;
            mtval <= trap_value;
            saved_interrupt_enable <= interrupt_enable;
            interrupt_enable <= 1'b0;
        end else if (return_from_trap) begin
            interrupt_enable <= saved_interrupt_enable;
            saved_interrupt_enable <= 1'b1;
        end else if (execute && csr_access && csr_write) begin
            case (csr_addr)
                `RV_CSR_MSTATUS: begin
                    interrupt_enable <= csr_wdata[`RV_MSTATUS_MIE_BIT];
                    saved_interrupt_enable <= csr_wdata[`RV_MSTATUS_MPIE_BIT];
                end
                `RV_CSR_MTVEC:     mtvec <= csr_wdata & `RV_INSTRUCTION_ALIGN_MASK; // Direct mode.
                `RV_CSR_MEPC:      mepc <= csr_wdata & `RV_INSTRUCTION_ALIGN_MASK;  // Four-byte instructions.
                `RV_CSR_MSCRATCH:  mscratch <= csr_wdata;
                `RV_CSR_MCAUSE:    mcause <= csr_wdata;
                `RV_CSR_MTVAL:     mtval <= csr_wdata;
                `RV_CSR_MCOUNTINHIBIT: begin
                    inhibit_cycle <= csr_wdata[`RV_MCOUNTINHIBIT_CY_BIT];
                    inhibit_instret <= csr_wdata[`RV_MCOUNTINHIBIT_IR_BIT];
                end
                // Explicit counter writes take priority over incrementing.
                `RV_CSR_MCYCLE:    mcycle <= {cycle_high, csr_wdata};
                `RV_CSR_MCYCLEH:   mcycle <= {csr_wdata, cycle_low};
                `RV_CSR_MINSTRET:  minstret <= {instret_high, csr_wdata};
                `RV_CSR_MINSTRETH: minstret <= {csr_wdata, instret_low};
                default: ;
            endcase
        end
    end
end

// The activity indicator follows retirement even when the counter is inhibited.
assign retired = retire || (execute && !trap);

endmodule

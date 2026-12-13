// Machine-mode CSRs and synchronous trap entry for a single-mode hart.
module MachineTrap (
    input wire clk, reset, execute, retire,
    input wire [31:0] instruction, instruction_pc, rs1_value,
    input wire fetch_error, decode_error, target_misaligned,
    input wire [31:0] branch_target,
    input wire data_misaligned, data_error, data_store,
    input wire [31:0] data_address,
    output wire valid, writeback, redirect,
    output wire [31:0] redirect_pc,
    output reg [31:0] csr_rdata
);

localparam [11:0] MSTATUS = 12'h300, MISA = 12'h301, MIE = 12'h304,
                  MTVEC = 12'h305, MSTATUSH = 12'h310, MCOUNTINHIBIT = 12'h320,
                  MSCRATCH = 12'h340, MEPC = 12'h341, MCAUSE = 12'h342,
                  MTVAL = 12'h343, MIP = 12'h344,
                  MCYCLE = 12'hb00, MINSTRET = 12'hb02,
                  MCYCLEH = 12'hb80, MINSTRETH = 12'hb82,
                  MVENDORID = 12'hf11, MARCHID = 12'hf12, MIMPID = 12'hf13,
                  MHARTID = 12'hf14, MCONFIGPTR = 12'hf15;

localparam [3:0] INSTRUCTION_MISALIGNED = 0, INSTRUCTION_ACCESS_FAULT = 1,
                 ILLEGAL_INSTRUCTION = 2, BREAKPOINT = 3,
                 LOAD_MISALIGNED = 4, LOAD_ACCESS_FAULT = 5,
                 STORE_MISALIGNED = 6, STORE_ACCESS_FAULT = 7, MACHINE_ECALL = 11;

reg [31:0] mtvec, mscratch, mepc, mcause, mtval;
reg [63:0] mcycle, minstret;
reg inhibit_cycle, inhibit_instret;
reg interrupt_enable, saved_interrupt_enable;
// MPP always reads as M-mode. MIE and MPIE form the trap enable stack.
wire [31:0] mstatus = {19'b0, 2'b11, 3'b0, saved_interrupt_enable,
                       3'b0, interrupt_enable, 3'b0};

wire ecall = instruction == 32'h0000_0073;
wire ebreak = instruction == 32'h0010_0073;
wire mret = instruction == 32'h3020_0073;
wire wfi = instruction == 32'h1050_0073;
wire [11:0] csr_addr = instruction[31:20];
wire [4:0] source_field = instruction[19:15];
wire [2:0] funct3 = instruction[14:12];
wire [1:0] csr_op = funct3[1:0];
wire [31:0] operand = funct3[2] ? {27'b0, source_field} : rs1_value;
reg csr_implemented;
reg [31:0] csr_wdata;

// Set and clear with an encoded zero source read the CSR without writing it.
wire csr_write = csr_op == 2'b01 || source_field != 5'b0;
wire csr_access = instruction[6:0] == 7'h73 && csr_op != 2'b00 && csr_implemented &&
                  !(csr_write && csr_addr[11:10] == 2'b11);

// With no interrupt source yet, WFI can complete without sleeping.
assign valid = ecall || ebreak || mret || wfi || csr_access;
assign writeback = execute && csr_access && instruction[11:7] != 5'b0;
wire return_from_trap = execute && mret;
reg trap;
reg [3:0] cause;
reg [31:0] trap_value;
assign redirect = trap || return_from_trap;
assign redirect_pc = trap ? mtvec : mepc;

// The core reports errors before committing side effects. The fetch PC is
// also the current instruction PC, even if the instruction read failed.
always @* begin
    trap = 1'b1;
    trap_value = 32'b0;
    if (fetch_error) begin
        cause = INSTRUCTION_ACCESS_FAULT;
        trap_value = instruction_pc;
    end else if (decode_error && !valid) begin
        cause = ILLEGAL_INSTRUCTION;
        trap_value = instruction;
    end else if (target_misaligned) begin
        cause = INSTRUCTION_MISALIGNED;
        trap_value = branch_target;
    end else if (data_misaligned) begin
        cause = data_store ? STORE_MISALIGNED : LOAD_MISALIGNED;
        trap_value = data_address;
    end else if (data_error) begin
        cause = data_store ? STORE_ACCESS_FAULT : LOAD_ACCESS_FAULT;
        trap_value = data_address;
    end else if (execute && ecall) begin
        cause = MACHINE_ECALL;
    end else if (execute && ebreak) begin
        cause = BREAKPOINT;
        trap_value = instruction_pc;
    end else begin
        trap = 1'b0;
        cause = 4'b0;
    end
end

always @* begin
    csr_implemented = 1'b1;
    case (csr_addr)
        MSTATUS:       csr_rdata = mstatus;
        MISA:          csr_rdata = 32'h4000_1100; // RV32IM with fixed extensions.
        MTVEC:         csr_rdata = mtvec;
        MCOUNTINHIBIT: csr_rdata = {29'b0, inhibit_instret, 1'b0, inhibit_cycle};
        MSCRATCH:      csr_rdata = mscratch;
        MEPC:          csr_rdata = mepc;
        MCAUSE:        csr_rdata = mcause;
        MTVAL:         csr_rdata = mtval;
        MCYCLE:        csr_rdata = mcycle[31:0];
        MCYCLEH:       csr_rdata = mcycle[63:32];
        MINSTRET:      csr_rdata = minstret[31:0];
        MINSTRETH:     csr_rdata = minstret[63:32];
        // One little-endian hart, with no additional interrupt sources or IDs.
        MSTATUSH, MIE, MIP, MVENDORID, MARCHID, MIMPID, MHARTID, MCONFIGPTR:
            csr_rdata = 32'b0;
        default: begin
            // Unimplemented performance counters and event selectors read zero.
            csr_rdata = 32'b0;
            csr_implemented = (csr_addr >= 12'hb03 && csr_addr <= 12'hb1f) ||
                              (csr_addr >= 12'hb83 && csr_addr <= 12'hb9f) ||
                              (csr_addr >= 12'h323 && csr_addr <= 12'h33f);
        end
    endcase

    case (csr_op)
        2'b01:   csr_wdata = operand;
        2'b10:   csr_wdata = csr_rdata | operand;
        default: csr_wdata = csr_rdata & ~operand;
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
        if (!inhibit_instret && (retire || (execute && !trap)))
            minstret <= minstret + 64'd1;

        if (trap) begin
            mepc <= instruction_pc;
            mcause <= {28'b0, cause};
            mtval <= trap_value;
            saved_interrupt_enable <= interrupt_enable;
            interrupt_enable <= 1'b0;
        end else if (return_from_trap) begin
            interrupt_enable <= saved_interrupt_enable;
            saved_interrupt_enable <= 1'b1;
        end else if (execute && csr_access && csr_write) begin
            case (csr_addr)
                MSTATUS: begin
                    interrupt_enable <= csr_wdata[3];
                    saved_interrupt_enable <= csr_wdata[7];
                end
                MTVEC:     mtvec <= {csr_wdata[31:2], 2'b00}; // Direct mode.
                MEPC:      mepc <= {csr_wdata[31:2], 2'b00};  // Four-byte instructions.
                MSCRATCH:  mscratch <= csr_wdata;
                MCAUSE:    mcause <= csr_wdata;
                MTVAL:     mtval <= csr_wdata;
                MCOUNTINHIBIT: begin
                    inhibit_cycle <= csr_wdata[0];
                    inhibit_instret <= csr_wdata[2];
                end
                // Explicit counter writes take priority over incrementing.
                MCYCLE:    mcycle <= {mcycle[63:32], csr_wdata};
                MCYCLEH:   mcycle <= {csr_wdata, mcycle[31:0]};
                MINSTRET:  minstret <= {minstret[63:32], csr_wdata};
                MINSTRETH: minstret <= {csr_wdata, minstret[31:0]};
                default: ;
            endcase
        end
    end
end

endmodule

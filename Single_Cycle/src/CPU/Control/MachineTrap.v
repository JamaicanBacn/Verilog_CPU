// Machine-mode ECALL, MRET, and CSR access for a single-mode hart.
module MachineTrap (
    input wire clk, reset, execute,
    input wire [31:0] instruction, instruction_pc, rs1_value,
    output wire valid, writeback, redirect,
    output wire [31:0] redirect_pc,
    output reg [31:0] csr_rdata
);

localparam [11:0] MSTATUS = 12'h300, MTVEC = 12'h305,
                  MEPC = 12'h341, MCAUSE = 12'h342;

reg [31:0] mtvec, mepc, mcause;
reg mie, mpie;
// MPP always reads as M-mode. MIE and MPIE form the trap enable stack.
wire [31:0] mstatus = {19'b0, 2'b11, 3'b0, mpie, 3'b0, mie, 3'b0};

wire ecall = instruction == 32'h0000_0073;
wire mret = instruction == 32'h3020_0073;
wire [11:0] csr_addr = instruction[31:20];
wire [4:0] source_field = instruction[19:15];
wire [2:0] funct3 = instruction[14:12];
wire [1:0] csr_op = funct3[1:0];
wire [31:0] operand = funct3[2] ? {27'b0, source_field} : rs1_value;
reg csr_implemented;
reg [31:0] csr_wdata;

wire csr_access = instruction[6:0] == 7'h73 && csr_op != 2'b00 && csr_implemented;
// Set and clear with an encoded zero source read the CSR without writing it.
wire csr_write = csr_access && (csr_op == 2'b01 || source_field != 5'b0);

assign valid = ecall || mret || csr_access;
assign writeback = execute && csr_access && instruction[11:7] != 5'b0;
assign redirect = execute && (ecall || mret);
assign redirect_pc = mret ? mepc : mtvec;

always @* begin
    csr_implemented = 1'b1;
    case (csr_addr)
        MSTATUS: csr_rdata = mstatus;
        MTVEC:   csr_rdata = mtvec;
        MEPC:    csr_rdata = mepc;
        MCAUSE:  csr_rdata = mcause;
        default: begin
            csr_rdata = 32'b0;
            csr_implemented = 1'b0;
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
        mepc <= 32'b0;
        mcause <= 32'b0;
        mie <= 1'b0;
        mpie <= 1'b0;
    end else if (execute) begin
        if (ecall) begin
            // Save the ECALL itself. Software advances mepc when it wants to skip it.
            mepc <= instruction_pc;
            mcause <= 32'd11;
            mpie <= mie;
            mie <= 1'b0;
        end else if (mret) begin
            mie <= mpie;
            mpie <= 1'b1;
        end else if (csr_write) begin
            case (csr_addr)
                MSTATUS: begin
                    mie <= csr_wdata[3];
                    mpie <= csr_wdata[7];
                end
                MTVEC:   mtvec <= {csr_wdata[31:2], 2'b00}; // Direct mode.
                MEPC:    mepc <= {csr_wdata[31:2], 2'b00};  // Four-byte instructions.
                MCAUSE:  mcause <= csr_wdata;
                default: ;
            endcase
        end
    end
end

endmodule

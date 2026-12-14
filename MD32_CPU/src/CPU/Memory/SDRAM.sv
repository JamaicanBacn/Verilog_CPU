`include "./Macros/Platform/Em638325.vh"
`include "./Macros/Platform/MemoryPort.vh"
`include "./Macros/Platform/TangNano20K.vh"

module SDRAM #(
    parameter integer FREQ_HZ = `TANG_NANO_20K_CLOCK_HZ
) (
    input wire clk, reset,
    input wire req_valid, req_write,
    input wire [31:0] req_addr, req_wdata,
    input wire [3:0] req_wstrb,
    output wire req_ready,
    output reg rsp_valid,
    input wire rsp_ready,
    output reg rsp_error,
    output reg [31:0] rsp_rdata,

    output wire sdram_cke, sdram_cs_n,
    output wire sdram_ras_n, sdram_cas_n, sdram_we_n,
    output reg [10:0] sdram_addr,
    output reg [1:0] sdram_ba,
    output reg [3:0] sdram_dqm,
    input wire [31:0] dq_in,
    output wire [31:0] dq_out,
    output wire dq_oe
);

// EM638325, four banks of 2048 rows by 256 32-bit words.
// Pins are sampled by SDRAM on the falling edge of clk. The pad wrapper
// supplies the inverted SDRAM clock. The host uses the rising edge of clk.
localparam [63:0] NANOSECONDS_PER_SECOND = 64'd1_000_000_000;
function integer clocks_for_ns;
    input integer ns;
    input round_up;
    reg [63:0] clocks;
    begin
        clocks = (64'd1 * FREQ_HZ * ns + (round_up ? NANOSECONDS_PER_SECOND - 64'd1 : 64'd0))
                 / NANOSECONDS_PER_SECOND;
        clocks_for_ns = clocks[31:0];
    end
endfunction

localparam integer T_POWERUP = clocks_for_ns(`EM638325_POWERUP_NS, 1'b1);
localparam integer T_RCD = clocks_for_ns(`EM638325_TRCD_NS, 1'b1);
localparam integer T_RP = clocks_for_ns(`EM638325_TRP_NS, 1'b1);
localparam integer T_RFC = clocks_for_ns(`EM638325_TRFC_NS, 1'b1);
localparam integer T_RAS = clocks_for_ns(`EM638325_TRAS_NS, 1'b1);
localparam integer CAS_LATENCY = `EM638325_CAS_CYCLES;
localparam integer READ_TO_PRE = T_RAS > T_RCD + CAS_LATENCY ?
                                 T_RAS - T_RCD - CAS_LATENCY : 1;
localparam integer WRITE_TO_PRE = T_RAS - T_RCD > `EM638325_WRITE_RECOVERY_CYCLES ?
                                  T_RAS - T_RCD : `EM638325_WRITE_RECOVERY_CYCLES;
localparam integer REFRESH_INTERVAL = clocks_for_ns(`EM638325_TREFI_NS, 1'b0);
// Reserve time for controller state transitions as well as SDRAM timing.
localparam integer REFRESH_GUARD_CYCLES = 8;
localparam integer MAX_ACCESS = T_RCD + CAS_LATENCY + READ_TO_PRE + WRITE_TO_PRE + T_RP + REFRESH_GUARD_CYCLES;
localparam integer REFRESH_TRIGGER = REFRESH_INTERVAL - MAX_ACCESS;

// Host byte address layout, from most significant to least significant.
// Bank, row, column, then the byte offset within a word.
localparam integer SDRAM_WORD_ADDR_BITS = `EM638325_BANK_BITS + `EM638325_ROW_BITS + `EM638325_COLUMN_BITS;
localparam integer SDRAM_BYTE_ADDR_BITS = SDRAM_WORD_ADDR_BITS + `MEM_BYTE_OFFSET_BITS;

localparam [3:0] POWERUP = 0, ENABLE = 1, INIT_PRE = 2, INIT_REF1 = 3,
                 INIT_REF2 = 4, MODE_SET = 5, IDLE = 6, ACTIVATE = 7,
                 READ_CMD = 8, WRITE_CMD = 9, CAPTURE = 10, PRECHARGE = 11,
                 FINISH = 12, REFRESH = 13, GAP = 14;

reg [3:0] state, resume_state;
integer gap_count, refresh_count;
reg initialized;
reg writing;
reg [SDRAM_WORD_ADDR_BITS - 1:0] word_addr;
wire [`EM638325_BANK_BITS - 1:0] address_bank;
wire [`EM638325_ROW_BITS - 1:0] address_row;
wire [`EM638325_COLUMN_BITS - 1:0] address_column;
assign {address_bank, address_row, address_column} = word_addr;
reg [31:0] write_data, read_data;
reg [3:0] write_mask;
reg [2:0] command;

wire refresh_due = refresh_count >= REFRESH_TRIGGER;
assign req_ready = !reset && initialized && state == IDLE && !refresh_due && !rsp_valid;
assign sdram_cke = !reset && state != POWERUP;
assign sdram_cs_n = !sdram_cke;
assign {sdram_ras_n, sdram_cas_n, sdram_we_n} = command;
assign dq_out = write_data;
assign dq_oe = !reset && state == WRITE_CMD;

always @* begin
    command = `EM638325_CMD_NOP;
    sdram_addr = 11'b0;
    sdram_ba = 2'b0;
    sdram_dqm = initialized && !reset ? `EM638325_DQM_UNMASKED : `EM638325_DQM_MASK_ALL;
    if (!reset) begin
        case (state)
            INIT_PRE: begin
                command = `EM638325_CMD_PRE;
                sdram_addr = `EM638325_PRECHARGE_ALL_BANKS;
            end
            INIT_REF1, INIT_REF2, REFRESH: command = `EM638325_CMD_REFRESH;
            MODE_SET: begin
                command = `EM638325_CMD_MODE;
                sdram_addr = `EM638325_MODE_SINGLE_WORD_CAS2;
            end
            ACTIVATE: begin
                command = `EM638325_CMD_ACT;
                sdram_addr = address_row;
                sdram_ba = address_bank;
            end
            READ_CMD, WRITE_CMD: begin
                command = state == WRITE_CMD ? `EM638325_CMD_WRITE : `EM638325_CMD_READ;
                sdram_addr = {{(`EM638325_ROW_BITS - `EM638325_COLUMN_BITS){1'b0}}, address_column};
                sdram_ba = address_bank;
                if (state == WRITE_CMD)
                    sdram_dqm = write_mask;
            end
            PRECHARGE: begin
                command = `EM638325_CMD_PRE;
                sdram_ba = address_bank;
            end
            default: ;
        endcase
    end
end

// Wait exactly the requested number of SDRAM command edges before next_state.
task automatic after_cycles;
    input integer cycles;
    input [3:0] next_state;
    begin
        if (cycles <= 1) begin
            state <= next_state;
        end else begin
            gap_count <= cycles - 1;
            resume_state <= next_state;
            state <= GAP;
        end
    end
endtask

always @(posedge clk) begin
    if (reset) begin
        state <= POWERUP;
        gap_count <= 0;
        refresh_count <= 0;
        initialized <= 1'b0;
        rsp_valid <= 1'b0;
        rsp_error <= 1'b0;
        rsp_rdata <= 32'b0;
    end else begin
        if (rsp_valid && rsp_ready)
            rsp_valid <= 1'b0;

        if (state == REFRESH)
            refresh_count <= 0;
        else if (initialized)
            refresh_count <= refresh_count + 1;

        case (state)
            POWERUP: begin
                if (gap_count == T_POWERUP - 1)
                    state <= ENABLE;
                else
                    gap_count <= gap_count + 1;
            end
            ENABLE: state <= INIT_PRE;
            INIT_PRE:  after_cycles(T_RP, INIT_REF1);
            INIT_REF1: after_cycles(T_RFC, INIT_REF2);
            INIT_REF2: after_cycles(T_RFC, MODE_SET);
            MODE_SET:  after_cycles(`EM638325_MODE_RECOVERY_CYCLES, IDLE);
            IDLE: begin
                initialized <= 1'b1;
                if (refresh_due)
                    state <= REFRESH;
                else if (req_valid && req_ready) begin
                    if (|req_addr[31:SDRAM_BYTE_ADDR_BITS]) begin
                        rsp_valid <= 1'b1;
                        rsp_error <= 1'b1;
                        rsp_rdata <= 32'b0;
                    end else begin
                        writing <= req_write;
                        word_addr <= req_addr[SDRAM_BYTE_ADDR_BITS - 1:`MEM_BYTE_OFFSET_BITS];
                        write_data <= req_wdata;
                        write_mask <= ~req_wstrb;
                        state <= ACTIVATE;
                    end
                end
            end
            ACTIVATE:  after_cycles(T_RCD, writing ? WRITE_CMD : READ_CMD);
            READ_CMD:  after_cycles(CAS_LATENCY, CAPTURE);
            WRITE_CMD: after_cycles(WRITE_TO_PRE, PRECHARGE);
            CAPTURE: begin
                read_data <= dq_in;
                after_cycles(READ_TO_PRE, PRECHARGE);
            end
            PRECHARGE: after_cycles(T_RP, FINISH);
            FINISH: begin
                rsp_valid <= 1'b1;
                rsp_error <= 1'b0;
                rsp_rdata <= writing ? 32'b0 : read_data;
                state <= IDLE;
            end
            REFRESH: after_cycles(T_RFC, IDLE);
            GAP: begin
                if (gap_count == 1)
                    state <= resume_state;
                else
                    gap_count <= gap_count - 1;
            end
            default: begin
                state <= POWERUP;
                initialized <= 1'b0;
                gap_count <= 0;
                refresh_count <= 0;
            end
        endcase
    end
end

endmodule

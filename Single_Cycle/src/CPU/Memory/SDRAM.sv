module SDRAM #(
    parameter integer FREQ_HZ = 27000000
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
function integer clocks_for_ns;
    input integer ns;
    input round_up;
    reg [63:0] clocks;
    begin
        clocks = (64'd1 * FREQ_HZ * ns + (round_up ? 64'd999999999 : 64'd0))
                 / 64'd1000000000;
        clocks_for_ns = clocks[31:0];
    end
endfunction

localparam integer T_POWERUP = clocks_for_ns(200000, 1'b1);
localparam integer T_RCD = clocks_for_ns(21, 1'b1);
localparam integer T_RP = clocks_for_ns(21, 1'b1);
localparam integer T_RFC = clocks_for_ns(63, 1'b1);
localparam integer T_RAS = clocks_for_ns(42, 1'b1);
localparam integer CAS_LATENCY = 2;
localparam integer READ_TO_PRE = T_RAS > T_RCD + CAS_LATENCY ?
                                 T_RAS - T_RCD - CAS_LATENCY : 1;
localparam integer WRITE_TO_PRE = T_RAS - T_RCD > 2 ? T_RAS - T_RCD : 2;
localparam integer REFRESH_INTERVAL = clocks_for_ns(15625, 1'b0);
// Refresh early enough that an in-flight access cannot overrun tREFI.
localparam integer MAX_ACCESS = T_RCD + CAS_LATENCY + READ_TO_PRE + WRITE_TO_PRE + T_RP + 8;
localparam integer REFRESH_TRIGGER = REFRESH_INTERVAL - MAX_ACCESS;

localparam [3:0] POWERUP = 0, ENABLE = 1, INIT_PRE = 2, INIT_REF1 = 3,
                 INIT_REF2 = 4, MODE_SET = 5, IDLE = 6, ACTIVATE = 7,
                 READ_CMD = 8, WRITE_CMD = 9, CAPTURE = 10, PRECHARGE = 11,
                 FINISH = 12, REFRESH = 13, GAP = 14;

localparam [2:0] NOP = 3'b111, ACT = 3'b011, READ = 3'b101, WRITE = 3'b100,
                 PRE = 3'b010, AUTO_REFRESH = 3'b001, MODE = 3'b000;

reg [3:0] state, resume_state;
integer gap_count, refresh_count;
reg initialized;
reg writing;
reg [20:0] word_addr;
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
    command = NOP;
    sdram_addr = 11'b0;
    sdram_ba = 2'b0;
    sdram_dqm = initialized && !reset ? 4'b0000 : 4'b1111;
    if (!reset) begin
        case (state)
            INIT_PRE: begin
                command = PRE;
                sdram_addr = 11'b10000000000; // All banks.
            end
            INIT_REF1, INIT_REF2, REFRESH: command = AUTO_REFRESH;
            MODE_SET: begin
                command = MODE;
                sdram_addr = 11'h020; // Sequential, burst length 1, CAS 2.
            end
            ACTIVATE: begin
                command = ACT;
                sdram_addr = word_addr[18:8];
                sdram_ba = word_addr[20:19];
            end
            READ_CMD, WRITE_CMD: begin
                command = state == WRITE_CMD ? WRITE : READ;
                sdram_addr = {3'b000, word_addr[7:0]};
                sdram_ba = word_addr[20:19];
                if (state == WRITE_CMD)
                    sdram_dqm = write_mask;
            end
            PRECHARGE: begin
                command = PRE;
                sdram_ba = word_addr[20:19];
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
            MODE_SET:  after_cycles(2, IDLE);
            IDLE: begin
                initialized <= 1'b1;
                if (refresh_due)
                    state <= REFRESH;
                else if (req_valid && req_ready) begin
                    if (|req_addr[31:23]) begin
                        rsp_valid <= 1'b1;
                        rsp_error <= 1'b1;
                        rsp_rdata <= 32'b0;
                    end else begin
                        writing <= req_write;
                        word_addr <= req_addr[22:2];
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

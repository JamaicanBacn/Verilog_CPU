// One instruction remains active until writeback, system execution or a trap.
module PipelineController (
    input wire sys_clk, reset, system_redirect, system_valid,
    input wire i_req_ready, i_rsp_valid, i_rsp_error,
    input wire d_req_ready, d_rsp_valid, d_rsp_error,
    input wire memory_access, misaligned, alu_busy,
    input wire decode_bubble, branch_taken, target_unaligned,
    output wire fault, i_req_valid, i_rsp_ready, d_req_valid, d_rsp_ready,
    output wire fetched, complete, retire, execute_system, start,
    output wire fetch_error, decode_error, target_misaligned,
    output wire data_misaligned, data_error
);

localparam [3:0] FETCH_REQUEST = 0, FETCH_RESPONSE = 1, DECODE = 2,
                 EXECUTE = 3, EXECUTE_WAIT = 4, MEMORY = 5,
                 DATA_RESPONSE = 6, WRITEBACK = 7, FAULT = 8,
                 SYSTEM_EXECUTE = 9;

reg [3:0] state;

// One instruction owns the stage registers and at most one memory port
// until retirement. Its PC and IF/ID payload stay stable through memory
// waits and multicycle arithmetic. Register writes happen only at retirement.
assign fetched = state == FETCH_RESPONSE && i_rsp_valid && !i_rsp_error;
assign complete = (state == MEMORY && !memory_access) ||
                  (state == DATA_RESPONSE && d_rsp_valid && !d_rsp_error);
assign retire = state == WRITEBACK && !reset;
// System instructions commit here while the fetched instruction is still latched.
assign execute_system = state == SYSTEM_EXECUTE && !reset;

assign fault = state == FAULT;
assign i_req_valid = !reset && state == FETCH_REQUEST;
assign i_rsp_ready = state == FETCH_RESPONSE;

assign d_req_valid = !reset && state == MEMORY && memory_access && !misaligned;
assign d_rsp_ready = state == DATA_RESPONSE;

assign start = state == EXECUTE;
assign fetch_error = i_rsp_ready && i_rsp_valid && i_rsp_error;
assign decode_error = state == DECODE && decode_bubble;
assign target_misaligned = state == EXECUTE_WAIT && !alu_busy && branch_taken && target_unaligned;
assign data_misaligned = state == MEMORY && memory_access && misaligned;
assign data_error = d_rsp_ready && d_rsp_valid && d_rsp_error;


// State machine transitions on the rising edge of sys_clk. The reset signal is synchronous.

always @(posedge sys_clk) begin
    if (reset) begin
        state <= FETCH_REQUEST;
    end else if (system_redirect) begin
        // Trap entry and MRET redirect the PC on this same clock edge.
        state <= FETCH_REQUEST;
    end else begin
        case (state)
            FETCH_REQUEST: if (i_req_ready)
                state <= FETCH_RESPONSE;
            FETCH_RESPONSE: if (i_rsp_valid)
                state <= DECODE;
            DECODE:
                state <= system_valid ? SYSTEM_EXECUTE : EXECUTE;
            SYSTEM_EXECUTE:
                state <= FETCH_REQUEST;
            EXECUTE:
                state <= EXECUTE_WAIT;
            EXECUTE_WAIT: if (!alu_busy)
                state <= MEMORY;
            MEMORY: begin
                if (!memory_access)
                    state <= WRITEBACK;
                else if (d_req_ready)
                    state <= DATA_RESPONSE;
            end
            DATA_RESPONSE: if (d_rsp_valid)
                state <= WRITEBACK;
            WRITEBACK:
                state <= FETCH_REQUEST;
            FAULT:
                state <= FAULT;
            default:
                state <= FAULT;
        endcase
    end
end

endmodule

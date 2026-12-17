module PipelineController (
    input wire sys_clk, reset, system_redirect, system_valid,
    input wire incoming_memory, i_req_ready, instruction_response_available, i_rsp_error,
    input wire d_req_ready, data_response_available, d_rsp_error,
    input wire ifid_bubble, ex_bubble, mem_bubble, wb_bubble, load_use,
    input wire memory_in_decode, memory_in_execute, memory_access, misaligned, multicycle, alu_busy,
    input wire decode_bubble, branch_taken, target_unaligned,

    output wire branch_redirect, pc_enable, idex_enable, exmem_enable, memwb_enable,
    output wire ifid_flush, idex_flush, exmem_flush, memwb_flush,
    output wire fault, i_req_valid, i_rsp_ready, d_req_valid, d_rsp_ready,
    output wire request_held, fetched, retire, execute_system, start,
    output wire fetch_error, decode_error, target_misaligned,
    output wire data_misaligned, data_error
);

// Readiness propagates from WB to IF. A stage can accept a replacement
// on the same edge that its current instruction moves forward.
reg fetch_pending, data_pending, ex_started, system_pending;

// WB retires in one cycle, including when MEM has a replacement ready.
assign retire = !wb_bubble && !reset;
wire wb_ready = !reset && (wb_bubble || retire);


// MEM holds a load or store through request acceptance and response.
assign data_misaligned = wb_bubble && !mem_bubble && memory_access && misaligned;
// Keep each data transaction separate from the previous RVFI retirement.
assign d_req_valid = wb_bubble && !reset && !mem_bubble && memory_access && !misaligned && !data_pending;
assign d_rsp_ready = data_pending && wb_ready;
wire data_response = d_rsp_ready && data_response_available;
assign data_error = data_response && d_rsp_error;
wire mem_done = !mem_bubble && (!memory_access || (data_response && !d_rsp_error));
assign memwb_enable = mem_done && wb_ready;
wire mem_ready = mem_bubble || memwb_enable;

// EX starts once and holds its result if MEM is occupied.
assign start = !reset && !ex_bubble && !ex_started;
// Combinational results can leave on the start edge. MUL/DIV must first
// launch, since busy is still low before their first clock.
wire ex_done = !ex_bubble && (!multicycle || (ex_started && !alu_busy));
// Wait for older instructions to retire before taking a synchronous trap.
wire older_drained = mem_bubble && wb_bubble;
wire bad_target = branch_taken && target_unaligned;
assign target_misaligned = ex_done && bad_target && older_drained;
assign exmem_enable = ex_done && !bad_target && mem_ready;
assign branch_redirect = branch_taken && exmem_enable;
wire ex_ready = ex_bubble || exmem_enable;

// System instructions and illegal encodings must survive older redirects.
wire decode = !ifid_bubble && !system_pending && !load_use && !branch_redirect;
wire decode_oldest = ex_bubble && older_drained;
assign decode_error = decode && decode_oldest && decode_bubble;
assign execute_system = system_pending && !reset;
assign idex_enable = decode && !system_valid && !decode_bubble && ex_ready;
wire id_ready = ifid_bubble || idex_enable || execute_system;

// The shared bus services one request at a time. Reserve it for loads and
// stores from decode through response, including instruction stream writes.
wire bus_reserved = memory_in_decode || memory_in_execute || memory_access;
wire redirect = branch_redirect || system_redirect;
reg stalled_request, discard_fetch, pending_fetch_error;
assign request_held = stalled_request;
// Replace a consumed fetch immediately unless it needs the shared data port.
wire slot_free = !fetch_pending || (fetched && !incoming_memory);
wire if_ready = slot_free && !pending_fetch_error && id_ready && !bus_reserved;
assign i_req_valid = !reset && (stalled_request || (if_ready && !redirect));
wire request_accepted = i_req_valid && i_req_ready;

// Consume a stale response even if decode is blocked. A fetch fault is
// speculative until all older instructions (including branches) finish.
assign i_rsp_ready = fetch_pending && (discard_fetch || redirect || id_ready);
wire response_accepted = i_rsp_ready && instruction_response_available;
wire keep_response = response_accepted && !discard_fetch && !redirect;
assign fetched = keep_response && !i_rsp_error;
assign fetch_error = pending_fetch_error && ifid_bubble && decode_oldest;
assign pc_enable = request_accepted && !discard_fetch;

assign ifid_flush = redirect || ((execute_system || idex_enable) && !fetched);
assign idex_flush = redirect || (exmem_enable && !idex_enable);
assign exmem_flush = system_redirect || (memwb_enable && !exmem_enable);
assign memwb_flush = system_redirect || (retire && !memwb_enable);

// A redirect cannot cancel a request already presented to the bus.
// Preserve its address through acceptance and drain exactly one response.
always @(posedge sys_clk) begin
    if (reset) begin
        stalled_request <= 0;
        fetch_pending <= 0;
        discard_fetch <= 0;
        pending_fetch_error <= 0;
    end else begin
        stalled_request <= i_req_valid && !i_req_ready;
        if (request_accepted)
            fetch_pending <= 1;
        else if (response_accepted)
            fetch_pending <= 0;

        if (response_accepted)
            discard_fetch <= 0;
        else if (redirect && (fetch_pending || stalled_request))
            discard_fetch <= 1;

        if (redirect)
            pending_fetch_error <= 0;
        else if (keep_response && i_rsp_error)
            pending_fetch_error <= 1;
    end
end

// A pending operation must still have its owning stage.
assign fault = (data_pending && mem_bubble) ||
               (ex_started && ex_bubble) || (system_pending && ifid_bubble);

always @(posedge sys_clk) begin
    if (reset || system_redirect) begin
        data_pending <= 1'b0;
        ex_started <= 1'b0;
        system_pending <= 1'b0;
    end else begin
        if (d_req_valid && d_req_ready)
            data_pending <= 1'b1;
        else if (d_rsp_ready && data_response_available)
            data_pending <= 1'b0;

        ex_started <= (start || ex_started) && !exmem_enable;
        system_pending <= decode && decode_oldest && system_valid;
    end
end

endmodule

module PipelineController (
    input wire sys_clk, reset, system_redirect, system_valid,
    input wire i_req_ready, i_rsp_valid, i_rsp_error,
    input wire d_req_ready, data_response_available, d_rsp_error,
    input wire ifid_bubble, ex_bubble, mem_bubble, wb_bubble, load_use,
    input wire memory_access, misaligned, alu_busy,
    input wire decode_bubble, branch_taken, target_unaligned,

    output wire pc_enable, idex_enable, exmem_enable, memwb_enable,
    output wire ifid_flush, idex_flush, exmem_flush, memwb_flush,
    output wire fault, i_req_valid, i_rsp_ready, d_req_valid, d_rsp_ready,
    output wire fetched, retire, execute_system, start,
    output wire fetch_error, decode_error, target_misaligned,
    output wire data_misaligned, data_error
);

// Readiness propagates from WB to IF. A stage can accept a replacement
// on the same edge that its current instruction moves forward.
reg fetch_pending, data_pending, ex_started, system_pending;

// WB retires in one cycle, including when MEM has a replacement ready.
assign retire = !wb_bubble && !reset;
wire wb_ready = !reset && (wb_bubble || retire);

wire branch_redirect = branch_taken && exmem_enable;



// MEM holds a load or store through request acceptance and response.
assign data_misaligned = !mem_bubble && memory_access && misaligned;
assign d_req_valid = !reset && !mem_bubble && memory_access && !misaligned && !data_pending;
assign d_rsp_ready = data_pending && wb_ready;
wire data_response = d_rsp_ready && data_response_available;
assign data_error = data_response && d_rsp_error;
wire mem_done = !mem_bubble && (!memory_access || (data_response && !d_rsp_error));
assign memwb_enable = mem_done && wb_ready;
wire mem_ready = mem_bubble || memwb_enable;

// EX starts once and holds its result if MEM is occupied.
assign start = !reset && !ex_bubble && !ex_started;
wire ex_done = !ex_bubble && ex_started && !alu_busy;
assign target_misaligned = ex_done && branch_taken && target_unaligned;
assign exmem_enable = ex_done && !target_misaligned && mem_ready;
wire ex_ready = ex_bubble || exmem_enable;

// ID keeps a dependent instruction until its operands and EX are ready.
// System instructions stay in IF/ID through their commit cycle.
wire decode = !ifid_bubble && !system_pending && !load_use;
assign decode_error = decode && decode_bubble;
assign execute_system = system_pending && !reset;
assign idex_enable = decode && !system_valid && !decode_bubble && ex_ready;
wire id_ready = ifid_bubble || idex_enable || execute_system;

// IF has one outstanding request slot. Keep the shared PC and trap
// interface serialized until each instruction carries its own PC.
wire if_ready = !fetch_pending && id_ready;
wire empty = ifid_bubble && ex_bubble && mem_bubble && wb_bubble;
assign i_req_valid = !reset && if_ready;
assign i_rsp_ready = fetch_pending && id_ready;
assign fetched = i_rsp_ready && i_rsp_valid && !i_rsp_error;
assign fetch_error = i_rsp_ready && i_rsp_valid && i_rsp_error;

assign pc_enable = fetched;

// Flush wins over enable in the registers. Clear a departing instruction
// only if no replacement arrives, unless a system redirect discards it.
assign ifid_flush = branch_taken || system_redirect || ((execute_system || idex_enable) && !fetched);
assign idex_flush = branch_taken || system_redirect || (exmem_enable && !idex_enable);
assign exmem_flush = system_redirect || (memwb_enable && !exmem_enable);
assign memwb_flush = system_redirect || (retire && !memwb_enable);

// A pending operation must still have its owning stage.
assign fault = (data_pending && mem_bubble) ||
               (ex_started && ex_bubble) || (system_pending && ifid_bubble);

always @(posedge sys_clk) begin
    if (reset || system_redirect) begin
        fetch_pending <= 1'b0;
        data_pending <= 1'b0;
        ex_started <= 1'b0;
        system_pending <= 1'b0;
    end else begin
        if (i_req_valid && i_req_ready)
            fetch_pending <= 1'b1;
        else if (i_rsp_ready && i_rsp_valid)
            fetch_pending <= 1'b0;

        if (d_req_valid && d_req_ready)
            data_pending <= 1'b1;
        else if (d_rsp_ready && data_response_available)
            data_pending <= 1'b0;

        ex_started <= start || (ex_started && !exmem_enable);
        system_pending <= decode && system_valid;
    end
end

endmodule

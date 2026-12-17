#include "TestSupport.h"
#include "VSystemBus.h"

void test_bus(Checks& t, VerilatedContext& context) {
    VSystemBus b(&context);
    constexpr uint32_t ram = 0x80000000; // Alternate map selected by Make.
    constexpr uint32_t io = 0x10000000;
    b.reset = 1;
    b.i_req_valid = b.d_req_valid = b.i_rsp_ready = b.d_rsp_ready = 0;
    b.ram_req_ready = b.ram_rsp_valid = b.ram_rsp_error = 0;
    b.io_req_ready = 1;
    b.io_rsp_valid = b.io_rsp_error = 0;
    tick(b);
    b.reset = 0;

    // A later fetch cannot steal a stalled store, even with fetch priority.
    b.d_req_valid = b.d_req_write = 1;
    b.d_req_addr = ram + 0x7fffff;
    b.d_req_wstrb = 8;
    b.d_req_wdata = 0xab000000;
    tick(b);
    b.i_req_valid = 1;
    b.i_req_addr = ram;
    b.eval();
    t.equal("stalled", b.d_req_ready, 0);
    t.equal("last byte offset", b.ram_req_addr, 0x7fffff);
    t.equal("lanes", b.ram_req_wstrb, 8);
    t.equal("payload", b.ram_req_wdata, 0xab000000);
    b.ram_req_ready = 1;
    b.eval();
    t.equal("store accepted", b.d_req_ready && b.ram_req_write && b.ram_req_valid, true);
    t.equal("fetch waits", b.i_req_ready, 0);
    tick(b);

    b.d_req_addr = io + 4;
    b.d_req_write = 0;
    b.ram_rsp_valid = b.ram_rsp_error = 1;
    tick(b);
    t.equal("response held", b.data_response_available && b.d_rsp_error, true);
    t.equal("no early request", b.io_req_valid || b.ram_req_valid, false);
    t.equal("target stalled", b.ram_rsp_ready, 0);
    // Sample both transfers before the edge changes the response owner.
    b.d_rsp_ready = 1;
    b.eval();
    t.equal("fetch wins contention", b.i_req_ready && !b.d_req_ready, true);
    t.equal("RAM base", b.ram_req_addr, 0);
    tick(b);
    b.ram_rsp_error = 0;
    b.i_req_addr = ram + 4;
    b.ram_rsp_valid = 1;
    b.ram_rsp_rdata = 0x12345678;
    b.i_rsp_ready = 1;
    b.eval();
    t.equal("fetch only", b.instruction_response_available && !b.data_response_available, true);
    t.equal("instruction", b.i_rsp_rdata, 0x12345678);
    t.equal("data wins next", b.io_req_valid && b.d_req_ready && !b.i_req_ready, true);
    t.equal("register offset", b.io_req_addr, 4);
    tick(b);
    b.ram_rsp_valid = 0;
    b.d_req_valid = 0;
    b.io_rsp_valid = 1;
    b.io_rsp_rdata = 42;
    b.eval();
    t.equal("IO response", b.data_response_available && b.io_rsp_ready && !b.d_rsp_error, true);
    t.equal("IO value", b.d_rsp_rdata, 42);
    // The old owner must be released even if RAM rejects the replacement.
    b.ram_req_ready = 0;
    tick(b);
    b.io_rsp_valid = 0;
    b.ram_req_ready = 1;
    b.eval();
    t.equal("retry fetch", b.i_req_ready && !b.data_response_available, true);
    tick(b);
    b.ram_rsp_valid = 1;
    for (unsigned i = 1; i <= 64; ++i) {
        b.i_req_addr = ram + 4 * (i + 1);
        b.ram_rsp_rdata = i;
        b.eval();
        t.equal("stream response", b.instruction_response_available && b.i_rsp_rdata == i, true, i);
        t.equal("stream request", b.i_req_ready && b.ram_req_addr == 4 * (i + 1), true, i);
        tick(b);
    }
    b.i_req_valid = 0;
    tick(b);
    b.ram_rsp_valid = 0;
    b.i_req_valid = 1;

    b.i_req_addr = io;
    b.eval();
    t.equal("no speculative IO", b.io_req_valid, 0);
    tick(b);
    t.equal("execute fault", b.instruction_response_available && b.i_rsp_error, true);
    b.i_req_valid = 0;
    tick(b);
    for (uint32_t addr : {ram - 1, ram + 0x800000, io - 1, io + 8}) {
        b.d_req_addr = addr;
        b.d_req_valid = 1;
        b.eval();
        t.equal("miss isolated", b.ram_req_valid || b.io_req_valid, false, addr);
        tick(b);
        t.equal("access fault", b.data_response_available && b.d_rsp_error, true, addr);
        b.d_req_valid = 0;
        tick(b);
    }
}

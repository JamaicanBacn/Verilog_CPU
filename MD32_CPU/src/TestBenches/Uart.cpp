#include "TestSupport.h"
#include "VUart.h"

void test_uart(Checks& t, VerilatedContext& context) {
    VUart u(&context);
    constexpr int clocks = 8; // 921600 Hz model at 115200 baud.
    u.rx = u.reset = u.rsp_ready = 1;
    u.req_valid = 0;
    tick(u);
    u.reset = 0;

    auto access = [&](unsigned offset, bool write = false, unsigned lanes = 1,
                      bool error = false) {
        u.req_valid = 1;
        u.req_addr = offset;
        u.req_write = write;
        u.req_wdata = 0xa5;
        u.req_wstrb = lanes;
        u.eval();
        t.equal("request accepted", u.req_ready, true);
        tick(u);
        u.req_valid = 0;
        t.equal("response", u.rsp_valid, true);
        t.equal("access error", u.rsp_error, error);
        unsigned value = u.rsp_rdata;
        tick(u);
        return value;
    };

    t.equal("idle", access(4), 1);
    access(4, true, 1, true);
    access(0, true, 2, true);
    access(1, false, 0, true);
    u.rsp_ready = 0;
    access(0, true);
    t.equal("held response", u.rsp_valid, true);
    u.rsp_ready = 1;
    u.req_valid = 1; // Queue another write while the first frame shifts out.
    constexpr unsigned frame = (1 << 9) | (0xa5 << 1);
    for (int cycle = 1; cycle < clocks * 10; ++cycle) {
        t.equal("serial bit", u.tx, (frame >> (cycle / clocks)) & 1, cycle);
        t.equal("busy", u.req_ready, false, cycle);
        tick(u);
    }
    t.equal("ready after stop", u.req_ready, true);
    tick(u);
    t.equal("second start", u.tx, 0);
    u.req_valid = 0;
    u.reset = 1;
    tick(u);
    u.reset = 0;
    t.equal("reset aborts TX", u.tx, 1);

    auto receive = [&](unsigned byte, bool stop) {
        unsigned bits = (unsigned(stop) << 9) | (byte << 1);
        for (int i = 0; i < clocks * 10; ++i) {
            u.rx = (bits >> (i / clocks)) & 1;
            tick(u);
        }
        u.rx = 1;
        for (int i = 0; i < clocks; ++i) tick(u);
    };
    receive(0x93, true);
    t.equal("RX valid", access(4), 3);
    receive(0x42, true);
    t.equal("overrun", access(4), 7);
    t.equal("oldest byte retained", access(0), 0x93);
    t.equal("read clears flags", access(4), 1);
    receive(0xff, false);
    t.equal("bad stop bit", access(4), 9);
    t.equal("bad frame discarded", access(0), 0);
    t.equal("error cleared", access(4), 1);
}

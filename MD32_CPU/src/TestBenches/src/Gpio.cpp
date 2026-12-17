#include "TestSupport.h"
#include "VGpio.h"

void test_gpio(Checks& t, VerilatedContext& context) {
    VGpio g(&context);
    g.pins = 21;
    g.reset = 1;
    g.req_valid = g.rsp_ready = 0;
    tick(g);
    g.reset = 0;
    tick(g);
    tick(g);
    auto access = [&](unsigned addr, bool write, unsigned data, unsigned lanes, bool error) {
        g.req_addr = addr;
        g.req_write = write;
        g.req_wdata = data;
        g.req_wstrb = lanes;
        g.req_valid = 1;
        g.rsp_ready = 0;
        tick(g);
        auto result = g.rsp_rdata;
        g.req_valid = 0;
        tick(g);
        t.equal("held response", g.rsp_valid && !g.req_ready, true);
        t.equal("stable data", g.rsp_rdata, result);
        t.equal("access fault", g.rsp_error, error);
        g.rsp_ready = 1;
        tick(g);
        return result;
    };
    t.equal("synchronized input", access(4, false, 0, 0, false), 21);
    access(0, true, 0xaa, 1, false);
    access(8, true, 63, 15, false);
    access(4, true, 0, 1, true);
    access(0, true, 0, 2, true);
    access(1, false, 0, 0, true);
    t.equal("output masked to six bits", access(0, false, 0, 0, false), 42);
    t.equal("software owns LEDs", access(8, false, 0, 0, false), 63);
    g.reset = 1;
    tick(g);
    t.equal("restore diagnostics", g.direction, 0);
    t.equal("clear output", g.value, 0);
}

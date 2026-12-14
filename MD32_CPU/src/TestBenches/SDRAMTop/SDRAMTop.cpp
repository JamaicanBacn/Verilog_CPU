#include "VMemory_Controller.h"
#include "SdramModel.h"
#include <random>

void test_memory_pins(Checks& t, VerilatedContext& context) {
    SdramModel model(t, context);

    // The controller cannot accept requests before SDRAM initialization.
    model.step();
    t.equal("no request during reset", model.dut.req_ready, 0);
    t.equal("clock disabled during reset", model.dut.sdram_cke, 0);
    model.dut.reset = 0;
    t.equal("startup still busy", model.dut.req_ready, 0);
    if (!model.ready()) return;

    // Use distinct words on either side of row and bank boundaries.
    constexpr uint32_t addresses[] = {0, 4, 0x03fc, 0x0400, 0x1ffffc,
        0x200000, 0x3ffffc, 0x400000, 0x5ffffc, 0x600000, 0x7ffffc};
    for (uint32_t address : addresses)
        t.equal("write completion data", model.access(true, address, address ^ 0xa5362dcbu), 0, address);
    for (uint32_t address : addresses)
        t.equal("bank, row and column address mapping",
                model.access(false, address), address ^ 0xa5362dcbu, address);

    // Masked writes must preserve neighboring bytes, even in the last word.
    model.access(true, 0x7fffff, 0x10203040u, 0b1010);
    t.equal("byte-mask write at top of SDRAM", model.access(false, 0x7ffffc),
            0x10493037u);
    model.access(true, 4, 0, 0);
    t.equal("zero strobes leave data untouched", model.access(false, 4), 0xa5362dcfu);

    // Rejected addresses must never activate an SDRAM bank.
    const unsigned old_activates = model.activates;
    t.equal("read outside the window", model.access(false, 0x800000, 0, 0, true), 0);
    t.equal("write outside the window", model.access(true, 0x800004, 0, 15, true), 0);
    t.equal("out of range never activates SDRAM", model.activates, old_activates);

    // Hold a completed response across two refresh intervals.
    if (!model.issue(false, 4, 0, 0) || !model.response()) return;
    const unsigned old_refreshes = model.refreshes;
    for (unsigned i = 0; i < 1100; ++i) {
        model.step();
        t.equal("response held across backpressure", model.dut.rsp_valid, 1, i);
        t.equal("read data stable during backpressure", model.dut.rsp_rdata, 0xa5362dcfu, i);
        t.equal("busy with unconsumed response", model.dut.req_ready, 0, i);
    }
    t.equal("refresh continues under backpressure", model.refreshes - old_refreshes >= 2, true);
    model.dut.rsp_ready = 1;
    model.step();
    model.dut.rsp_ready = 0;

    // Compare mixed strobes against a byte-mask reference across all four banks.
    std::mt19937 random(0x53445241u);
    std::unordered_map<uint32_t, uint32_t> reference;
    for (unsigned n = 0; n < 800; ++n) {
        const uint32_t address = 0x10000u | (random() % 64) * 4 | (random() & 3) << 21;
        const uint32_t value = random();
        const unsigned strobes = random() & 15;
        uint32_t mask = 0;
        for (unsigned lane = 0; lane < 4; ++lane)
            if (strobes & (1u << lane)) mask |= 0xffu << (lane * 8);
        reference[address] = (reference[address] & ~mask) | (value & mask);
        model.access(true, address, value, strobes);
        t.equal("randomized masked readback", model.access(false, address), reference[address], n);
    }
    for (auto [address, expected] : reference)
        t.equal("randomized retained word", model.access(false, address), expected, address);
    t.equal("refresh under sustained transactions", model.refreshes > old_refreshes + 10, true);

    // Reset cancels the request and reinitializes the controller. SDRAM contents persist.
    if (!model.issue(false, 0, 0, 0)) return;
    model.dut.reset = 1;
    model.step();
    t.equal("reset drops outstanding response", model.dut.rsp_valid, 0);
    model.dut.reset = 0;
    if (model.ready())
        t.equal("read works after reinitialization", model.access(false, 0x7ffffc), 0x10493037u);

    // Check the board wrapper's clock and pin mapping independently of the model.
    VMemory_Controller wrapper(&context, "controller_pins");
    wrapper.sys_clk = 1;
    wrapper.reset = 1;
    wrapper.req_valid = 0;
    wrapper.rsp_ready = 0;
    wrapper.eval();
    t.equal("pad clock phase high input", wrapper.O_sdram_clk, 0);
    t.equal("pad deselect during reset", wrapper.O_sdram_cs_n, 1);
    t.equal("pad mask during reset", wrapper.O_sdram_dqm, 15);
    wrapper.sys_clk = 0;
    wrapper.eval();
    t.equal("pad clock phase low input", wrapper.O_sdram_clk, 1);

    auto step = [&] {
        wrapper.sys_clk = 1;
        wrapper.eval();
        wrapper.sys_clk = 0;
        wrapper.eval();
    };

    wrapper.reset = 0;
    for (unsigned i = 0; i < 5600 && !wrapper.req_ready; ++i) step();
    t.equal("pad wrapper initializes", wrapper.req_ready, 1);

    wrapper.req_addr = 0x600104;
    wrapper.req_wdata = 0x08251326u;
    wrapper.req_wstrb = 5;
    wrapper.req_valid = wrapper.req_write = 1;
    step();
    wrapper.req_valid = 0;

    bool saw_write = false;
    for (unsigned i = 0; i < 32 && !wrapper.rsp_valid; ++i) {
        if (!wrapper.O_sdram_cs_n && wrapper.O_sdram_ras_n && !wrapper.O_sdram_cas_n &&
            !wrapper.O_sdram_wen_n) {
            saw_write = true;
            t.equal("pad write data", wrapper.IO_sdram_dq, 0x08251326u);
            t.equal("pad write bank", wrapper.O_sdram_ba, 3);
            t.equal("pad write column", wrapper.O_sdram_addr, 65);
            t.equal("pad write DQM", wrapper.O_sdram_dqm, 10);
        }
        step();
    }
    t.equal("pad emits write command", saw_write, true);
    t.equal("pad write completed", wrapper.rsp_valid, 1);
    t.equal("pad reports no write error", wrapper.rsp_error, 0);
}

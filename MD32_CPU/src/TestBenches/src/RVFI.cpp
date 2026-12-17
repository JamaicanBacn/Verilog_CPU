#include "VCPUCore.h"
#include "VRVFI_Monitor.h"
#include "Encodings.h"
#include "TestSupport.h"

namespace {
// Exercise timing independently of the CPU. Change bus values after each
// handshake so a monitor that samples them at retirement fails this test.
void check_monitor(Checks& t, VerilatedContext& context) {
    VRVFI_Monitor m(&context);
    m.rst_n = 0;
    m.fetch_error = m.retired = m.retire = m.trap = 0;
    m.d_req_valid = m.d_req_ready = m.d_req_write = 0;
    m.data_response_available = m.d_rsp_ready = m.d_rsp_error = 0;
    m.system_writeback = m.system_redirect = m.wb_redirect = 0;
    m.wb_write = m.wb_load = 0;
    auto idle = [&] {
        tick(m);
        t.equal("no early/duplicate record", m.rvfi_valid, 0);
    };
    idle();
    m.rst_n = 1;
    m.pc = 0x100;
    const auto load = rv::i(rv::load, 0, 1, 2, 2);
    m.instruction = load;
    m.operand_a = 0x200;
    idle();

    m.d_req_valid = 1;
    idle(); // Bus stalled.
    m.d_req_ready = 1;
    m.d_req_addr = 0x201;
    m.d_req_wstrb = 2;
    idle();
    m.d_req_valid = m.d_req_ready = 0;
    m.d_req_addr = m.d_req_wstrb = 0;
    m.data_response_available = 1;
    idle(); // Response stalled.
    m.d_rsp_ready = 1;
    m.d_rsp_rdata = 0x12348000;
    idle();
    m.data_response_available = m.d_rsp_ready = 0;
    m.d_rsp_rdata = 0;
    m.wb_load_data = 0xffffff80;
    m.wb_rd = 2;
    m.wb_write = m.wb_load = m.retire = m.retired = 1;
    tick(m);
    t.equal("load valid", m.rvfi_valid, 1);
    t.equal("first order", m.rvfi_order, 0);
    t.equal("saved instruction", m.rvfi_insn, load);
    t.equal("original base", m.rvfi_rs1_rdata, 0x200);
    t.equal("aligned address", m.rvfi_mem_addr, 0x200);
    t.equal("read lane", m.rvfi_mem_rmask, 2);
    t.equal("raw word", m.rvfi_mem_rdata, 0x12348000);
    t.equal("signed byte", m.rvfi_rd_wdata, 0xffffff80);
    m.retire = m.retired = 0;
    idle();

    // Reset during an outstanding transaction must discard its payload.
    m.d_req_valid = m.d_req_ready = m.d_req_write = 1;
    m.d_req_wstrb = 15;
    idle();
    m.d_req_valid = 0;
    m.rst_n = 0;
    idle();
    m.rst_n = 1;
    m.pc = 0x400;
    m.fetch_error = m.trap = m.system_redirect = 1;
    m.system_pc = 0x80;
    tick(m);
    t.equal("fetch fault valid", m.rvfi_valid, 1);
    t.equal("reset order", m.rvfi_order, 0);
    t.equal("fault PC", m.rvfi_pc_rdata, 0x400);
    t.equal("no stale instruction", m.rvfi_insn, 0);
    t.equal("no stale store", m.rvfi_mem_wmask, 0);
    t.equal("no stale load", m.rvfi_mem_rmask, 0);
}

// Issue one instruction at a time and check the registered record against
// independently specified results and the actual address of the next fetch.
void check_core(Checks& t, VerilatedContext& context) {
    VCPUCore c(&context);
    auto edge = [&] {
        c.sys_clk = 0; c.eval();
        c.sys_clk = 1; c.eval();
        c.sys_clk = 0; c.eval();
    };
    c.reset = 1;
    c.i_req_ready = c.instruction_response_available = c.i_rsp_error = 0;
    c.d_req_ready = c.data_response_available = c.d_rsp_error = 0;
    edge();
    c.reset = 0;
    unsigned order = 0;
    bool handler = false;
    auto step = [&](uint32_t pc, uint32_t insn, uint32_t next, unsigned rd = 0,
                    uint32_t value = 0, bool trap = false, bool data_error = false) {
        c.i_req_ready = 1;
        c.eval();
        t.equal("fetch request", c.i_req_valid, 1, pc);
        t.equal("fetch address", c.i_req_addr, pc, pc);
        edge();
        t.equal("no record at request", c.rvfi_valid, 0, pc);
        c.i_req_ready = 0;
        c.instruction_response_available = 1;
        c.i_rsp_rdata = insn;
        edge();
        c.instruction_response_available = 0;
        t.equal("no record at fetch", c.rvfi_valid, 0, pc);

        // Delay both request acceptance and response by multiple clocks.
        unsigned waits = 0, delay = 0;
        for (unsigned cycle = 0; cycle < 128 && !c.rvfi_valid; ++cycle) {
            c.d_req_ready = c.d_req_valid && ++waits == 3;
            c.data_response_available = delay && --delay == 0;
            c.d_rsp_error = c.data_response_available && data_error;
            c.d_rsp_rdata = c.data_response_available ? 0x80001234 : 0;
            if (c.d_req_ready) delay = 4;
            edge();
        }
        t.equal("record within timeout", c.rvfi_valid, 1, pc);
        t.equal("order", c.rvfi_order, order++, pc);
        t.equal("instruction", c.rvfi_insn, insn, pc);
        t.equal("PC", c.rvfi_pc_rdata, pc, pc);
        t.equal("next PC", c.rvfi_pc_wdata, next, pc);
        t.equal("destination", c.rvfi_rd_addr, rd, pc);
        t.equal("write data", c.rvfi_rd_wdata, value, pc);
        t.equal("trap", c.rvfi_trap, trap, pc);
        t.equal("handler entry", c.rvfi_intr, handler, pc);
        t.equal("halt", c.rvfi_halt, 0, pc);
        t.equal("machine mode", c.rvfi_mode, 3, pc);
        t.equal("RV32", c.rvfi_ixl, 1, pc);
        if (trap || !waits) {
            t.equal("no read", c.rvfi_mem_rmask, 0, pc);
            t.equal("no write", c.rvfi_mem_wmask, 0, pc);
        }
        // A stalled sequential request must finish even after an EX redirect.
        if (c.i_req_valid && c.i_req_addr != next) {
            t.equal("held sequential request", c.i_req_addr, pc + 4, pc);
            c.i_req_ready = 1;
            edge();
            c.i_req_ready = 0;
            c.instruction_response_available = c.i_rsp_error = 1;
            edge();
            c.instruction_response_available = c.i_rsp_error = 0;
            t.equal("discarded response cannot trap", c.rvfi_valid, 0, pc);
        }
        t.equal("next fetch agrees", c.i_req_addr, next, pc);
        handler = trap;
    };

    // Overwrite a source register and check its pre-write value survives.
    step(0, rv::i(rv::op_imm, 0, 6, 1, 0), 4, 1, 6);
    t.equal("immediate is not rs2", c.rvfi_rs2_addr, 0);
    step(4, rv::r(1, 0, 1, 1, 1), 8, 1, 36);
    t.equal("multiply rs1", c.rvfi_rs1_addr, 1);
    t.equal("multiply rs2", c.rvfi_rs2_addr, 1);
    t.equal("old rs1", c.rvfi_rs1_rdata, 6);
    t.equal("old rs2", c.rvfi_rs2_rdata, 6);
    step(8, rv::i(rv::op_imm, 0, 1, 0, 1), 12);
    step(12, rv::b(0, 8, 1, 1), 20);
    step(20, rv::b(1, 8, 1, 1), 24);
    step(24, rv::j(8, 3), 32, 3, 28);

    step(32, rv::s(0, 3, 1, 1), 36);
    t.equal("store base", c.rvfi_mem_addr, 36);
    t.equal("store mask", c.rvfi_mem_wmask, 8);
    t.equal("store lanes", c.rvfi_mem_wdata, 0x24000000);
    t.equal("store has no read", c.rvfi_mem_rmask, 0);
    step(36, rv::i(rv::load, 1, 2, 1, 1), 40, 1, 0xffff8000);
    t.equal("load base", c.rvfi_mem_addr, 36);
    t.equal("load mask", c.rvfi_mem_rmask, 12);
    t.equal("load lanes", c.rvfi_mem_rdata, 0x80001234);
    t.equal("load has no write", c.rvfi_mem_wmask, 0);

    // CSRRW writes mscratch, CSRRWI reads its old value and uses zimm.
    step(40, rv::i(0x73, 1, 0x340, 0, 1), 44);
    t.equal("CSR register source", c.rvfi_rs1_rdata, 0xffff8000);
    step(44, rv::i(0x73, 5, 0x340, 4, 1), 48, 4, 0xffff8000);
    t.equal("CSR immediate", c.rvfi_rs1_addr, 0);
    t.equal("unused CSR operand", c.rvfi_rs1_rdata, 0);

    // mtvec resets to zero. MRET uses mepc and must not signal another trap.
    step(48, 0xffffffff, 0, 0, 0, true);
    step(0, 0x30200073, 48);
    step(48, 0x00000073, 0, 0, 0, true);
    step(0, rv::i(rv::load, 2, 1, 2, 0), 0, 0, 0, true);
    step(0, rv::s(2, 0, 0, 1), 0, 0, 0, true, true);
    step(0, rv::i(rv::op_imm, 0, 1, 2, 0), 4, 2, 1);
}

// The sequential fetch can return before, on, or after the EX redirect.
// Even a wrong-path store or fetch fault must leave no architectural trace.
void check_redirect(Checks& t, VerilatedContext& context) {
    VCPUCore c(&context);
    auto edge = [&] {
        c.sys_clk = 0; c.eval();
        c.sys_clk = 1; c.eval();
        c.sys_clk = 0; c.eval();
    };
    for (unsigned delay : {1u, 2u, 5u}) {
        c.reset = 1;
        c.i_req_ready = c.d_req_ready = 1;
        c.instruction_response_available = c.i_rsp_error = 0;
        c.data_response_available = c.d_rsp_error = 0;
        edge();
        c.reset = 0;
        unsigned requests = 0, records = 0, wait = 0;
        uint32_t address = 0;
        for (unsigned cycle = 0; cycle < 24 && records < 2; ++cycle) {
            c.instruction_response_available = wait && --wait == 0;
            c.i_rsp_error = c.instruction_response_available && address == 4 && delay != 1;
            c.i_rsp_rdata = address == 0 ? rv::j(16, 1) :
                            address == 4 ? rv::s(2, 0, 1, 0) :
                            rv::i(rv::op_imm, 0, 3, 2, 1);
            c.eval();
            if (c.i_req_valid) {
                t.equal("one outstanding fetch", wait, 0, delay);
                address = c.i_req_addr;
                if (requests < 3)
                    t.equal("redirect fetch order", address, requests == 2 ? 16 : requests * 4, delay);
                if (requests == 2 && delay <= 2)
                    t.equal("redirect before retirement", records, 0, delay);
                ++requests;
                wait = address == 4 ? delay : 1;
            }
            if (c.instruction_response_available)
                t.equal("consume response", c.i_rsp_ready, 1, delay);
            t.equal("wrong-path store suppressed", c.d_req_valid, 0, delay);
            edge();
            if (c.rvfi_valid) {
                t.equal("no wrong-path trap", c.rvfi_trap, 0, delay);
                t.equal("redirect PC", c.rvfi_pc_rdata, records ? 16 : 0, delay);
                t.equal("link and dependent result", c.rvfi_rd_wdata, records ? 7 : 4, delay);
                ++records;
            }
        }
        t.equal("branch and target retire", records, 2, delay);
    }
}
} // namespace

void test_rvfi(Checks& t, VerilatedContext& context) {
    check_monitor(t, context);
    check_core(t, context);
    check_redirect(t, context);
}

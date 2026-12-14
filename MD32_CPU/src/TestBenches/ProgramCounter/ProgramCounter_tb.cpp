#include "VBTB.h"
#include "VProgramCounter.h"
#include "TestSupport.h"

void test_pc(Checks& t, VerilatedContext& context) {
    VProgramCounter dut(&context);
    dut.halt = 0;
    dut.PcWrite = 0;
    dut.Src1 = 0;
    dut.reset = 1;
    tick(dut);
    dut.reset = 0;

    // Sequential RV32 instructions advance by four bytes per enabled edge.
    for (unsigned i = 1; i <= 20; ++i) {
        tick(dut);
        t.equal("sequential PC", dut.PC_output, 4 * i, i);
    }

    dut.halt = 1;
    tick(dut);
    t.equal("halt holds PC", dut.PC_output, 80);

    // A redirect wins over halt. The next sequential advance wraps to zero.
    dut.PcWrite = 1;
    dut.Src1 = 0xfffffffc;
    tick(dut);
    t.equal("redirect overrides halt", dut.PC_output, 0xfffffffcu);
    dut.PcWrite = dut.halt = 0;
    tick(dut);
    t.equal("wraparound", dut.PC_output, 0);

    // Let reset compete with a redirect, including before the next edge.
    tick(dut);
    dut.PcWrite = 1;
    dut.Src1 = 0x124;
    dut.reset = 1;
    dut.eval();
    t.equal("asynchronous reset", dut.PC_output, 0);
    tick(dut);
    t.equal("reset overrides redirect", dut.PC_output, 0);
    dut.reset = 0;
    tick(dut);
    t.equal("redirect after reset", dut.PC_output, 0x124);
}

void test_btb(Checks& t, VerilatedContext& context) {
    VBTB dut(&context);
    dut.reset = 1;
    dut.update_en = 0;
    tick(dut);
    dut.reset = 0;

    auto lookup = [&](uint32_t address, bool hit, uint32_t target) {
        dut.lookup_pc = address;
        dut.eval();
        t.equal("tag match", dut.hit, hit, address);
        t.equal("prediction target", dut.target, target, address);
    };

    auto update = [&](uint32_t address, bool taken, uint32_t target) {
        dut.branch_pc = address;
        dut.Branch = taken;
        dut.BranchAddr_in = target;
        tick(dut);
    };

    // Disabled updates cannot create a prediction.
    lookup(0, false, 0);
    update(0, true, 0x100);
    lookup(0, false, 0);

    // PCs 0 and 32 use the same slot with different tags. An untaken
    // update for the mismatched tag must leave the current prediction intact.
    dut.update_en = 1;
    update(0, true, 0x100);
    update(2, true, 0x200);
    lookup(0, true, 0x100);
    lookup(2, true, 0x200);
    lookup(32, false, 0);
    update(32, false, 0);
    lookup(0, true, 0x100);

    // A taken alias replaces the slot. A matching untaken update clears it.
    update(32, true, 0);
    lookup(32, true, 0);
    lookup(0, false, 0);
    update(32, false, 0);
    lookup(32, false, 0);
    lookup(2, true, 0x200);

    dut.reset = 1;
    update(2, true, 0x300);
    lookup(2, false, 0);
}

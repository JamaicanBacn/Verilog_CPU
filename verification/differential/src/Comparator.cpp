#include "Comparator.h"
#include <sstream>
#include <stdexcept>

namespace {
uint32_t lanes(unsigned mask) {
    uint32_t bits = 0;
    for (unsigned i = 0; i < 4; ++i)
        if (mask & (1u << i)) bits |= 0xffu << (8 * i);
    return bits;
}
}

void Comparator::check(const InstructionRecord& actual, const InstructionRecord& expected) {
    auto compare = [&](const char* name, uint64_t got, uint64_t want) {
        if (got == want) return;
        std::ostringstream out;
        out << "Mismatch at record " << expected.order << std::hex
            << " PC=0x" << expected.pc << " instruction=0x" << expected.insn
            << "\n" << name << " MD32=0x" << got << " Spike=0x" << want
            << "\nRecent matching records (PC, instruction, next PC)";
        for (auto& r : history)
            out << "\n  0x" << r.pc << "  0x" << r.insn << "  0x" << r.next;
        // Keep both snapshots even when the first differing field is early.
        for (auto r : {&actual, &expected}) {
            out << (r == &actual ? "\nMD32" : "\nSpike")
                << " (hex) order=" << r->order << " pc=" << r->pc << " insn=" << r->insn
                << " next=" << r->next << " trap=" << r->trap << " intr=" << r->intr
                << " mode=" << r->mode << " ixl=" << r->ixl << " halt=" << r->halt
                << " rs1=" << r->rs1 << "/" << r->a << " rs2=" << r->rs2 << "/" << r->b
                << " rd=" << r->rd << "/" << r->result << " addr=" << r->address
                << " read=" << r->rmask << "/" << r->read
                << " write=" << r->wmask << "/" << r->written;
        }
        throw std::runtime_error(out.str());
    };
    compare("order", actual.order, expected.order);
    compare("pc", actual.pc, expected.pc);
    compare("insn", actual.insn, expected.insn);
    compare("trap", actual.trap, expected.trap);
    compare("intr", actual.intr, expected.intr);
    compare("mode", actual.mode, expected.mode);
    compare("ixl", actual.ixl, expected.ixl);
    compare("halt", actual.halt, expected.halt);
    compare("next PC", actual.next, expected.next);
    compare("rs1", actual.rs1, expected.rs1);
    compare("rs1 data", actual.a, expected.a);
    compare("rs2", actual.rs2, expected.rs2);
    compare("rs2 data", actual.b, expected.b);
    compare("rd", actual.rd, expected.rd);
    compare("rd data", actual.result, expected.result);
    compare("rmask", actual.rmask, expected.rmask);
    compare("wmask", actual.wmask, expected.wmask);
    // Inactive lanes are unspecified. The masks themselves must match exactly.
    if (expected.rmask || expected.wmask)
        compare("memory address", actual.address, expected.address);
    compare("load data", actual.read & lanes(expected.rmask), expected.read & lanes(expected.rmask));
    compare("store data", actual.written & lanes(expected.wmask), expected.written & lanes(expected.wmask));
    history.push_back(actual);
    if (history.size() > 16) history.pop_front();
}

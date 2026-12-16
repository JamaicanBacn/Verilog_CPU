#include "Comparator.h"
#include <iostream>
#include <stdexcept>
#include <string>

// Change one field at a time. Only bytes outside active masks may differ.
int main() {
    InstructionRecord expected;
    expected.pc = 0x104;
    expected.insn = 0x0080a283;
    expected.rmask = 2;
    expected.wmask = 8;
    unsigned rejected = 0;
    auto mismatch = [&](auto field, uint32_t change, const char* label) {
        auto mutated = expected;
        mutated.*field ^= change;
        Comparator comparator;
        try {
            comparator.check(mutated, expected);
        } catch (const std::runtime_error& e) {
            if (std::string(e.what()).find(std::string("\n") + label + " MD32=") == std::string::npos)
                throw;
            ++rejected;
            return;
        }
        throw std::runtime_error(std::string("Accepted corrupt ") + label);
    };
    mismatch(&InstructionRecord::order, 1, "order");
    mismatch(&InstructionRecord::pc, 1, "pc");
    mismatch(&InstructionRecord::insn, 1, "insn");
    mismatch(&InstructionRecord::trap, 1, "trap");
    mismatch(&InstructionRecord::intr, 1, "intr");
    mismatch(&InstructionRecord::mode, 1, "mode");
    mismatch(&InstructionRecord::ixl, 1, "ixl");
    mismatch(&InstructionRecord::halt, 1, "halt");
    mismatch(&InstructionRecord::next, 1, "next PC");
    mismatch(&InstructionRecord::rs1, 1, "rs1");
    mismatch(&InstructionRecord::a, 1, "rs1 data");
    mismatch(&InstructionRecord::rs2, 1, "rs2");
    mismatch(&InstructionRecord::b, 1, "rs2 data");
    mismatch(&InstructionRecord::rd, 1, "rd");
    mismatch(&InstructionRecord::result, 1, "rd data");
    mismatch(&InstructionRecord::rmask, 1, "rmask");
    mismatch(&InstructionRecord::wmask, 1, "wmask");
    mismatch(&InstructionRecord::address, 1, "memory address");
    mismatch(&InstructionRecord::read, 0x100, "load data");
    mismatch(&InstructionRecord::written, 0x80000000, "store data");
    auto other = expected;
    other.read = 0xffff00ff;
    other.written = 0x00ffffff;
    Comparator{}.check(other, expected);
    std::cout << "Rejected " << rejected << " mismatches and ignored inactive lanes\n";
}

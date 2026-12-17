#pragma once
#include <cstdint>

// All memory addresses are word bases. Each mask bit selects a byte lane.
struct InstructionRecord {
    uint64_t order = 0;
    uint32_t insn = 0, pc = 0, next = 0;
    unsigned mode = 3, ixl = 1;
    bool trap = false, intr = false, halt = false;
    unsigned rs1 = 0, rs2 = 0, rd = 0;
    uint32_t a = 0, b = 0, result = 0;
    uint32_t address = 0, read = 0, written = 0;
    unsigned rmask = 0, wmask = 0;
};

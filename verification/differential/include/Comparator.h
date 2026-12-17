#pragma once
#include "InstructionRecord.h"
#include <deque>

class Comparator {
    // Keep recent successes so a failure includes the path into the instruction.
    std::deque<InstructionRecord> history;
public:
    void check(const InstructionRecord& actual, const InstructionRecord& expected);
};

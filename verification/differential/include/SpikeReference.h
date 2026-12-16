#pragma once
#include "InstructionRecord.h"
#include <memory>
#include <vector>

// Isolate Spike's version-specific C++ headers from Verilator's headers.
class SpikeReference {
    struct Impl;
    std::unique_ptr<Impl> impl;
public:
    explicit SpikeReference(const std::vector<uint32_t>& image);
    ~SpikeReference();
    InstructionRecord step(uint64_t elapsed_clocks);
};

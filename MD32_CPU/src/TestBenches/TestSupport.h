#ifndef TEST_SUPPORT_H
#define TEST_SUPPORT_H

#include <cstdint>
#include <iostream>
#include <verilated.h>

class Checks {
public:
    explicit Checks(const char* suite) : suite_(suite) {}

    void equal(const char* field, uint64_t actual, uint64_t expected, uint64_t test_case = 0) {
        ++total_;
        if (actual == expected) return;

        // Limit repeated diagnostics from exhaustive loops but count every failure.
        if (++failures_ <= 20) {
            std::cerr << suite_ << " / " << field << " (case 0x" << std::hex << test_case
                      << "): got 0x" << actual << ", expected 0x" << expected << std::dec << '\n';
        }
    }

    bool passed() const { return failures_ == 0; }

    bool report() const {
        std::cout << (failures_ ? "[FAIL] " : "[PASS] ") << suite_ << " ("
                  << total_ << " checks, " << failures_ << " failures)\n";
        return failures_ == 0;
    }

private:
    const char* suite_;
    uint64_t total_ = 0;
    unsigned failures_ = 0;
};

template <typename Model>
void tick(Model& dut) {
    // Settle inputs before the rising edge and return with the clock low.
    dut.clk = 0;
    dut.eval();
    dut.clk = 1;
    dut.eval();
    dut.clk = 0;
    dut.eval();
}

// Compute in int64_t to represent every signed RV32 value without host overflow.
inline int64_t signed_word(uint32_t value) {
    return value < 0x80000000u ? value : static_cast<int64_t>(value) - 0x100000000ll;
}

#endif

#include "CpuBoard.h"
#include "Image.h"
#include "VCPU_top.h"
#include "VCPU_top___024root.h"
#include <charconv>
#include <iomanip>
#include <string_view>

// Decode the external pin at bit centers. Only guest bytes go to stdout.
class Terminal {
    static constexpr int clocks = (27000000 + 115200 / 2) / 115200;
    int wait = 0, bit = -1;
    unsigned byte = 0;
public:
    void sample(bool high) {
        if (!wait) {
            if (!high) wait = clocks / 2;
            return;
        }
        if (--wait) return;
        if (bit == -1) {
            if (high) return; // Short pulse, not a start bit.
            byte = 0;
        } else if (bit < 8) {
            byte |= unsigned(high) << bit;
        } else {
            if (!high) throw std::runtime_error("UART framing error");
            std::cout.put(char(byte)).flush();
            bit = -1;
            return;
        }
        ++bit;
        wait = clocks;
    }
};

int main(int argc, char** argv) try {
    if (argc < 2 || argc > 3)
        throw std::runtime_error("usage: md32 IMAGE.elf|IMAGE.bin [MAX_CYCLES]");
    uint64_t limit = 10000000;
    if (argc == 3) {
        std::string_view arg(argv[2]);
        auto result = std::from_chars(arg.begin(), arg.end(), limit);
        if (!limit || result.ec != std::errc{} || result.ptr != arg.end())
            throw std::runtime_error("invalid cycle limit");
    }

    auto words = image::load(argv[1]);
    VerilatedContext context;
    context.threads(1);
    Checks checks("CPU board");
    CpuBoard<VCPU_top> board(checks, context);
    if (!board.boot(words) || !checks.passed())
        throw std::runtime_error("SDRAM boot failed");

    // Read the same retirement counter as the machine CSR without inserting
    // instrumentation into the guest. Exclude SDRAM initialization and upload.
    const auto& retired = board.dut.rootp->CPU_top__DOT__core__DOT__machine__DOT__minstret;
    const uint64_t start = retired;
    Terminal terminal;
    for (uint64_t cycle = 0; cycle < limit; ++cycle) {
        board.step();
        if (board.dut.fault || !checks.passed())
            throw std::runtime_error("CPU or SDRAM fault");
        terminal.sample(board.dut.uart_tx);

        // Match a fresh full-word write, never an existing zero in RAM.
        for (const auto& transfer : board.transfers) {
            if (!transfer.write || transfer.address != image::exit_address || transfer.dqm)
                continue;
            const uint64_t count = retired - start;
            std::cerr << "Exit: " << int32_t(transfer.value) << "  Cycles: " << cycle + 1
                      << "  Instructions: " << count << "  CPI: ";
            if (count) std::cerr << std::fixed << std::setprecision(3) << double(cycle + 1) / count;
            else std::cerr << "n/a";
            std::cerr << '\n';
            return transfer.value <= 255 ? int(transfer.value) : 1;
        }
        board.transfers.clear();
    }
    std::cerr << "Timeout after " << limit << " cycles\n";
    return 124;
} catch (const std::exception& error) {
    std::cerr << "md32: " << error.what() << '\n';
    return 125;
}

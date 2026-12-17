#include "VCPUCore.h"
#include "Comparator.h"
#include "Memory.h"
#include "SpikeReference.h"
#include <charconv>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <random>
#include <stdexcept>
#include <tuple>
#if VM_TRACE
#include <verilated_vcd_c.h>
#endif

namespace {
InstructionRecord sample(const VCPUCore& c) {
    InstructionRecord r;
    r.order = c.rvfi_order;
    r.pc = c.rvfi_pc_rdata;
    r.next = c.rvfi_pc_wdata;
    r.insn = c.rvfi_insn;
    r.mode = c.rvfi_mode;
    r.ixl = c.rvfi_ixl;
    r.trap = c.rvfi_trap;
    r.intr = c.rvfi_intr;
    r.halt = c.rvfi_halt;
    r.rs1 = c.rvfi_rs1_addr;
    r.rs2 = c.rvfi_rs2_addr;
    r.rd = c.rvfi_rd_addr;
    r.a = c.rvfi_rs1_rdata;
    r.b = c.rvfi_rs2_rdata;
    r.result = c.rvfi_rd_wdata;
    r.address = c.rvfi_mem_addr;
    r.read = c.rvfi_mem_rdata;
    r.written = c.rvfi_mem_wdata;
    r.rmask = c.rvfi_mem_rmask;
    r.wmask = c.rvfi_mem_wmask;
    return r;
}

// A seed controls bus timing independently of the assembly generator. With
// no timing arguments the original one-clock response remains the default.
struct Timing {
    std::mt19937 random{0};
    unsigned accept = 0, fetch = 1, load = 1, store = 1;
    unsigned delay(unsigned range) { return random() % range; }
};

// Serve the real request pins independently of the monitor. MD32 permits
// one outstanding transaction, including during a delayed error response.
struct Bus {
    Memory ram;
    Timing timing;
    unsigned wait = 0, remaining = 0;
    using Request = std::tuple<bool, uint32_t, bool, unsigned, uint32_t>;
    Request held{};
    bool stalled = false;
#if VM_TRACE
    VerilatedVcdC wave;
    uint64_t timestamp = 0;
#endif
    bool instruction = false, data = false, error = false, exiting = false;
    uint32_t word = 0, status = 0;
    explicit Bus(const std::vector<uint32_t>& program) : ram(program) {}

    void cycle(VCPUCore& c) {
        c.i_req_ready = c.d_req_ready = 0;
        c.instruction_response_available = instruction && remaining == 1;
        c.data_response_available = data && remaining == 1;
        c.i_rsp_error = c.instruction_response_available && error;
        c.d_rsp_error = c.data_response_available && error;
        // Poison idle cycles so sampling a response early cannot succeed by accident.
        c.i_rsp_rdata = c.instruction_response_available ? word : 0xdeadbeef;
        c.d_rsp_rdata = c.data_response_available ? word : 0xbad0cafe;
        c.sys_clk = 0;
        c.eval();
        // A stalled response keeps its payload. A consumed one frees the
        // single memory slot for another request on this same clock.
        const bool consumed = (c.instruction_response_available && c.i_rsp_ready) ||
                              (c.data_response_available && c.d_rsp_ready);
        const bool requesting = c.i_req_valid || c.d_req_valid;
        if (requesting && ((remaining && !consumed) || (c.i_req_valid && c.d_req_valid)))
            throw std::runtime_error("Overlapping requests");
        Request pins = c.i_req_valid ? Request{true, c.i_req_addr, false, 0, 0}
                                     : Request{false, c.d_req_addr, c.d_req_write,
                                               c.d_req_wstrb, c.d_req_write ? c.d_req_wdata : 0};
        if (stalled && (!requesting || pins != held))
            throw std::runtime_error("Request changed under backpressure");
        if (requesting && !stalled) {
            held = pins;
            wait = timing.delay(timing.accept + 1);
        }
        stalled = requesting && wait != 0;
        if (stalled) --wait;
        c.i_req_ready = c.d_req_ready = !stalled;
        c.eval();
#if VM_TRACE
        wave.dump(timestamp++);
#endif
        if (remaining > 1 || consumed) --remaining;
        if (requesting && !stalled) accept(c);
        c.sys_clk = 1;
        c.eval();
#if VM_TRACE
        wave.dump(timestamp++);
#endif
    }

    void accept(VCPUCore& c) {
        instruction = c.i_req_valid;
        data = c.d_req_valid;
        remaining = 1 + timing.delay(instruction ? timing.fetch :
                                     c.d_req_write ? timing.store : timing.load);
        error = false;
        if (instruction) {
            error = c.i_req_addr >= image::ram_size;
            word = error ? 0 : ram.read(c.i_req_addr);
        } else if (data) {
            const uint32_t addr = c.d_req_addr;
            if (addr >= image::ram_size) {
                // Deterministic TX only. Spike observes the same ready status.
                error = c.d_req_write ? addr != uart_data || c.d_req_wstrb != 15
                                      : addr != uart_status || c.d_req_wstrb != 15;
                word = ram.read(addr);
                if (!error && c.d_req_write) std::cout.put(char(c.d_req_wdata));
            } else if (c.d_req_write) {
                auto& dest = ram.words[addr / 4];
                for (unsigned i = 0; i < 4; ++i) {
                    if (!(c.d_req_wstrb & (1u << i))) continue;
                    uint32_t mask = 0xffu << (8 * i);
                    dest = (dest & ~mask) | (c.d_req_wdata & mask);
                }
                if (addr == image::exit_address && c.d_req_wstrb == 15) {
                    exiting = true;
                    status = dest;
                }
            } else {
                word = ram.read(addr);
            }
        }
    }
};

uint64_t number(const char* text, uint64_t min = 1, uint64_t max = UINT64_MAX) {
    uint64_t n = 0;
    auto end = text + std::strlen(text);
    auto parsed = std::from_chars(text, end, n);
    if (parsed.ec != std::errc{} || parsed.ptr != end || n < min || n > max)
        throw std::runtime_error("Invalid numeric argument");
    return n;
}
}

int main(int argc, char** argv) try {
    if (argc != 2 && argc != 3 && argc != 9)
        throw std::runtime_error("Usage: differential IMAGE [MAX_CYCLES [SEED ACCEPT FETCH LOAD STORE RECORDS]]");
    const auto max_cycles = argc >= 3 ? number(argv[2]) : 10000000;
    auto program = image::load(argv[1]);
    SpikeReference spike(program);
    Bus bus(program);
    std::ofstream log;
    if (argc == 9) {
        bus.timing.random.seed(number(argv[3], 0, UINT32_MAX));
        bus.timing.accept = number(argv[4], 0, 1000000);
        bus.timing.fetch = number(argv[5], 1, 1000000);
        bus.timing.load = number(argv[6], 1, 1000000);
        bus.timing.store = number(argv[7], 1, 1000000);
        log.exceptions(std::ios::badbit | std::ios::failbit);
        log.open(argv[8]);
    }
    Comparator comparator;
    VerilatedContext context;
    context.threads(1);
    VCPUCore cpu(&context);
#if VM_TRACE
    context.traceEverOn(true);
    cpu.trace(&bus.wave, 99);
    bus.wave.open("trace.vcd");
#endif
    cpu.reset = 1;
    bus.cycle(cpu);
    cpu.reset = 0;

    uint32_t expected_pc = cpu.i_req_addr;
    uint64_t records = 0, traps = 0, elapsed = 0;
    for (uint64_t cycle = 0; cycle < max_cycles; ++cycle) {
        bus.cycle(cpu);
        ++elapsed;
        if (cpu.fault) throw std::runtime_error("Core entered FAULT");
        if (!cpu.rvfi_valid) continue;

        const auto trace = sample(cpu);
        comparator.check(trace, spike.step(elapsed));
        // Only matched observations count towards coverage. The handler's
        // first instruction reads mcause, checking the actual trap reason.
        if (log.is_open()) {
            log << trace.pc << ' ' << trace.insn << ' ' << trace.next << ' '
                << trace.rs1 << ' ' << trace.rs2 << ' ' << trace.rd << ' '
                << trace.a << ' ' << trace.b << ' ' << trace.result << ' '
                << trace.rmask << ' ' << trace.wmask << ' ' << trace.trap << ' '
                << trace.intr << ' ' << elapsed << '\n';
        }
        elapsed = 0;
        ++records;
        traps += trace.trap;
        // Speculative fetch may already be several instructions ahead.
        if (trace.pc != expected_pc)
            throw std::runtime_error("Retirement PC disagrees with previous RVFI next PC");
        expected_pc = trace.next;
        // Wait for the exit store itself to retire before accepting success.
        if (bus.exiting) {
            if (trace.address != image::exit_address || trace.wmask != 15 ||
                trace.written != bus.status)
                throw std::runtime_error("Exit store missing from trace");
            std::cerr << "Matched " << records << " records, " << traps
                      << " traps, " << cycle + 1 << " cycles, exit " << bus.status << '\n';
            return bus.status == 0 ? 0 : 1;
        }
    }
    std::cerr << "Timeout after " << max_cycles << " clocks, " << records << " records\n";
    return 124;
} catch (const std::exception& e) {
    std::cerr << "differential: " << e.what() << '\n';
    return 125;
}

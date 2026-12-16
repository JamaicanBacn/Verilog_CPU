#include "VCPU_Core.h"
#include "Comparator.h"
#include "Memory.h"
#include "SpikeReference.h"
#include <charconv>
#include <iostream>
#include <stdexcept>

namespace {
InstructionRecord sample(const VCPU_Core& c) {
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

// Serve the real request pins, independently of what the monitor reports.
// Each request receives one response on the following clock.
struct Bus {
    Memory ram;
    bool instruction = false, data = false, error = false, exiting = false;
    uint32_t word = 0, status = 0;
    explicit Bus(const std::vector<uint32_t>& program) : ram(program) {}

    void cycle(VCPU_Core& c) {
        c.i_rsp_valid = instruction;
        c.d_rsp_valid = data;
        c.i_rsp_error = instruction && error;
        c.d_rsp_error = data && error;
        c.i_rsp_rdata = c.d_rsp_rdata = word;
        c.sys_clk = 0;
        c.eval();
        if ((instruction && !c.i_rsp_ready) || (data && !c.d_rsp_ready))
            throw std::runtime_error("Core did not accept its pending response");

        instruction = c.i_req_valid && c.i_req_ready;
        data = c.d_req_valid && c.d_req_ready;
        if (instruction && data) throw std::runtime_error("Overlapping requests");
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
        c.sys_clk = 1;
        c.eval();
    }
};

uint64_t limit(const char* text) {
    uint64_t n = 0;
    auto end = text + std::strlen(text);
    auto parsed = std::from_chars(text, end, n);
    if (parsed.ec != std::errc{} || parsed.ptr != end || !n)
        throw std::runtime_error("Expected a positive cycle limit");
    return n;
}
}

int main(int argc, char** argv) try {
    if (argc < 2 || argc > 3) throw std::runtime_error("Usage: differential IMAGE [MAX_CYCLES]");
    const auto max_cycles = argc == 3 ? limit(argv[2]) : 10000000;
    auto program = image::load(argv[1]);
    SpikeReference spike(program);
    Bus bus(program);
    Comparator comparator;
    VerilatedContext context;
    context.threads(1);
    VCPU_Core cpu(&context);
    cpu.i_req_ready = cpu.d_req_ready = 1;
    cpu.reset = 1;
    bus.cycle(cpu);
    cpu.reset = 0;

    uint64_t records = 0, traps = 0, elapsed = 0;
    for (uint64_t cycle = 0; cycle < max_cycles; ++cycle) {
        bus.cycle(cpu);
        ++elapsed;
        if (cpu.fault) throw std::runtime_error("Core entered FAULT");
        if (!cpu.rvfi_valid) continue;

        const auto trace = sample(cpu);
        comparator.check(trace, spike.step(elapsed));
        elapsed = 0;
        ++records;
        traps += trace.trap;
        if (!cpu.i_req_valid || cpu.i_req_addr != trace.next)
            throw std::runtime_error("Next fetch disagrees with RVFI");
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

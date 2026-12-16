#include "SpikeReference.h"
#include "Memory.h"
#include <riscv/processor.h>
#include <riscv/simif.h>
#include <riscv/csrs.h>
#include <iostream>
#include <stdexcept>

// Use a bare hart so there is no boot ROM, debug module or host syscall
// interceptor competing with MD32's RAM at address zero.
struct SpikeReference::Impl : simif_t {
    cfg_t cfg;
    Memory ram;
    std::map<size_t, processor_t*> harts;
    std::unique_ptr<FILE, int(*)(FILE*)> sink{fopen("/dev/null", "w"), fclose};
    std::unique_ptr<processor_t> hart;
    uint64_t order = 0;
    bool handler = false;

    explicit Impl(const std::vector<uint32_t>& program) : ram(program) {
        if (!sink) throw std::runtime_error("Cannot open Spike log sink");
        cfg.isa = "rv32im_zicsr_zifencei";
        cfg.priv = "m";
        cfg.pmpregions = cfg.trigger_count = 0;
        cfg.mem_layout = {mem_cfg_t(0, image::ram_size)};
        cfg.wfi_as_nop = true;
        hart = std::make_unique<processor_t>(cfg.isa, cfg.priv, &cfg, this, 0,
                                             false, sink.get(), std::cerr);
        harts.emplace(0, hart.get());
        hart->get_state()->pc = 0;
        hart->get_state()->mtvec->write(0);
        hart->enable_log_commits();
    }

    const cfg_t& get_cfg() const override { return cfg; }
    const std::map<size_t, processor_t*>& get_harts() const override { return harts; }
    void proc_reset(unsigned) override {}
    const char* get_symbol(uint64_t) override { return nullptr; }
    char* addr_to_mem(reg_t addr) override {
        if (addr >= image::ram_size) return nullptr;
        return reinterpret_cast<char*>(ram.words.data()) + addr;
    }
    bool mmio_fetch(reg_t, size_t, uint8_t*) override { return false; }
    bool mmio_load(reg_t addr, size_t size, uint8_t* data) override {
        if (addr != uart_status || size != 4) return false;
        const uint32_t ready = 1;
        std::memcpy(data, &ready, size);
        return true;
    }
    bool mmio_store(reg_t addr, size_t size, const uint8_t*) override {
        return addr == uart_data && size == 4;
    }
};

SpikeReference::SpikeReference(const std::vector<uint32_t>& image)
    : impl(std::make_unique<Impl>(image)) {}
SpikeReference::~SpikeReference() = default;

InstructionRecord SpikeReference::step(uint64_t clocks) {
    auto& ref = *impl;
    auto& s = *ref.hart->get_state();
    InstructionRecord r;
    r.order = ref.order++;
    r.pc = s.pc;
    r.mode = s.prv;
    r.intr = ref.handler;
    r.insn = r.pc < image::ram_size ? ref.ram.read(r.pc) : 0;

    // Capture pre-state before a write can destroy a source. Immediate CSR
    // instructions use a five-bit constant in the rs1 field.
    insn_t insn(r.insn);
    switch (r.insn & 0x7f) {
    case 0x33: case 0x23: case 0x63: // register arithmetic, stores, branches
        r.rs2 = insn.rs2();
        [[fallthrough]];
    case 0x03: case 0x13: case 0x67:
        r.rs1 = insn.rs1();
        break;
    case 0x73:
        if (insn.funct3() >= 1 && insn.funct3() <= 3) r.rs1 = insn.rs1();
        break;
    }
    r.a = s.XPR[r.rs1];
    r.b = s.XPR[r.rs2];

    // Spike counts one cycle per retired instruction. Add the intervening
    // MD32 clocks before execution so reads of mcycle see the pre-edge count.
    const bool count = !(s.mcountinhibit->read() & MCOUNTINHIBIT_CY);
    if (count) s.mcycle->bump(clocks - 1);
    // An instruction-fetch fault bypasses Spike's normal per-instruction reset.
    s.log_reg_write.clear();
    s.log_mem_read.clear();
    s.log_mem_write.clear();
    ref.hart->step(1);
    r.next = s.pc;

    // Spike's pinned commit-log format tags CSRs with 4 and GPRs with 0.
    // Trap entry writes both CSRs, whereas a software CSR instruction can
    // write only one. This also works when mtvec equals the faulting PC.
    r.trap = s.log_reg_write.count((CSR_MEPC << 4) | 4) &&
             s.log_reg_write.count((CSR_MCAUSE << 4) | 4);
    ref.handler = r.trap;
    if (r.trap) {
        if (count) s.mcycle->bump(1);
        return r;
    }
    for (const auto& entry : s.log_reg_write) {
        if (entry.first && !(entry.first & 15)) {
            r.rd = entry.first >> 4;
            r.result = s.XPR[r.rd];
        }
    }

    // Spike logs byte addresses and unshifted stores. Reconstruct the
    // aligned RVFI masks from actual accesses, independent of the RTL bus.
    if (s.log_mem_read.size() + s.log_mem_write.size() > 1)
        throw std::runtime_error("Unexpected multiple memory accesses in RV32IM");
    for (auto [address, unused, size] : s.log_mem_read) {
        r.address = address & ~3u;
        r.rmask = ((1u << size) - 1) << (address & 3);
        r.read = ref.ram.read(r.address);
    }
    for (auto [address, data, size] : s.log_mem_write) {
        r.address = address & ~3u;
        r.wmask = ((1u << size) - 1) << (address & 3);
        r.written = data << (8 * (address & 3));
    }
    return r;
}

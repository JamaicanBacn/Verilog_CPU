#include "VCPU_rom_top.h"
#include "VCPU_top.h"
#include "Encodings.h"
#include "TestSupport.h"
#include <array>
#include <unordered_map>
#include <vector>

namespace {
constexpr uint32_t data_bank = 0x200000;
constexpr uint32_t packed_addr = data_bank + 0x3fc;
constexpr uint32_t copy_addr = data_bank + 0x400;
constexpr uint32_t product_addr = data_bank + 0x404;
constexpr uint32_t signature_addr = data_bank + 0x408;
constexpr uint32_t signature = 0x5a5;

// The test owns the simulated SDRAM chips only. Instructions, data and byte
// masks cross the same bidirectional pins that the FPGA would drive.
template <typename Cpu>
class CpuBoard {
public:
    CpuBoard(Checks& checks, VerilatedContext& context)
        : dut(&context), checks_(checks) {}

    void reset_cpu() {
        dut.reset = 1;
        dut.IO_sdram_dq = 0;
        read_cycle_ = 0;
        dut.sys_clk = 0;
        dut.eval();
        step();
        dut.reset = 0;
        transfers.clear();
    }

    bool boot(const std::vector<uint32_t>& image) {
        dut.boot_valid = dut.boot_start = 0;
        dut.boot_data = 0;
        reset_cpu();
        for (unsigned index = 0; index < image.size(); ++index) {
            if (!wait_for_boot_ready()) return false;
            dut.boot_data = image[index];
            dut.boot_valid = 1;
            // A start requested with the final word must wait for that write.
            dut.boot_start = index + 1 == image.size();
            step();
            checks_.equal("boot pauses while the write is in flight", dut.boot_ready, false, index);
        }
        dut.boot_valid = 0;
        if (!wait_for_boot_ready()) return false;
        checks_.equal("one SDRAM write per boot word", transfers.size(), image.size());
        for (unsigned index = 0; index < image.size(); ++index)
            checks_.equal("boot image written through pins", read_word(index * 4), image[index], index);
        transfers.clear();
        dut.boot_start = 1;
        step();
        dut.boot_start = 0;
        checks_.equal("boot port closes after start", dut.boot_ready, false);
        return true;
    }

    void step() {
        dut.sys_clk = 1;
        dut.eval();
        dut.sys_clk = 0;
        dut.eval();
        ++cycle_;

        const bool reading = read_cycle_ == cycle_;
        const bool cpu_driving = dut.IO_sdram_dq__en != 0;
        checks_.equal("SDRAM bus drivers never overlap", reading && cpu_driving, 0, cycle_);
        dut.IO_sdram_dq = reading ? read_data_ : 0;
        if (dut.O_sdram_cke && !dut.O_sdram_cs_n) {
            const unsigned bank = dut.O_sdram_ba;
            const unsigned command = dut.O_sdram_ras_n << 2 |
                                     dut.O_sdram_cas_n << 1 | dut.O_sdram_wen_n;
            checks_.equal("only WRITE drives data pins", cpu_driving, command == 4, cycle_);
            switch (command) {
            case 3: // ACTIVATE
                checks_.equal("ACTIVATE targets a closed bank", active_[bank], false, cycle_);
                active_[bank] = true;
                row_[bank] = dut.O_sdram_addr;
                break;
            case 4: // WRITE
            case 5: { // READ
                checks_.equal("transfer targets an open bank", active_[bank], true, cycle_);
                const uint32_t address = bank << 21 | row_[bank] << 10 | dut.O_sdram_addr << 2;
                uint32_t& word = memory_[address];
                if (command == 4) {
                    const unsigned dqm = dut.O_sdram_dqm;
                    const uint32_t value = dut.IO_sdram_dq__out;
                    for (unsigned lane = 0; lane < 4; ++lane) {
                        if (!(dqm & (1u << lane))) {
                            const uint32_t mask = 0xffu << (lane * 8);
                            word = (word & ~mask) | (value & mask);
                        }
                    }
                    transfers.push_back({address, word, dqm, true});
                } else {
                    read_data_ = word;
                    read_cycle_ = cycle_ + 2;
                    transfers.push_back({address, word, dut.O_sdram_dqm, false});
                }
                break;
            }
            case 2: // PRECHARGE
                if (dut.O_sdram_addr & 0x400)
                    active_.fill(false);
                else
                    active_[bank] = false;
                break;
            case 1: // AUTO REFRESH
                for (bool open : active_)
                    checks_.equal("refresh runs with closed banks", open, false, cycle_);
                break;
            default:
                break;
            }
        }
        dut.eval();
    }

    uint32_t read_word(uint32_t address) const {
        const auto word = memory_.find(address);
        return word == memory_.end() ? 0u : word->second;
    }

    bool wait_for_fault() {
        for (unsigned wait = 0; wait < 500 && !dut.fault; ++wait)
            step();
        checks_.equal("fault raised within cycle limit", dut.fault, true);
        return dut.fault;
    }

    struct Transfer { uint32_t address, value; unsigned dqm; bool write; };
    Cpu dut;
    std::vector<Transfer> transfers;

private:
    bool wait_for_boot_ready() {
        dut.eval();
        for (unsigned wait = 0; wait < 5600 && !dut.boot_ready && !dut.fault; ++wait)
            step();
        checks_.equal("boot loader accepts next command", dut.boot_ready, true);
        return dut.boot_ready;
    }

    Checks& checks_;
    std::unordered_map<uint32_t, uint32_t> memory_;
    std::array<bool, 4> active_{};
    std::array<unsigned, 4> row_{};
    unsigned cycle_ = 0, read_cycle_ = 0;
    uint32_t read_data_ = 0;
};

std::vector<uint32_t> boot_program() {
    std::vector<uint32_t> code;
    struct Compare { unsigned index, actual, expected; };
    std::vector<Compare> comparisons;
    auto emit = [&](uint32_t word) { code.push_back(word); };
    auto addi = [&](unsigned rd, unsigned rs, int imm) { emit(rv::i(rv::op_imm, 0, imm, rd, rs)); };
    auto compare = [&](unsigned actual, unsigned expected) {
        comparisons.push_back({static_cast<unsigned>(code.size()), actual, expected});
        emit(0); // BNE to the failure instruction, patched after layout.
    };

    emit(rv::u(rv::lui, data_bank, 1));
    emit(rv::u(rv::lui, 0x12345000, 2));
    addi(2, 2, 0x678);
    emit(rv::s(2, 0x3fc, 1, 2));        // SW followed by two writes to specific lanes.
    addi(3, 0, -128);
    emit(rv::s(0, 0x3fd, 1, 3));        // SB
    addi(4, 0, -2);
    emit(rv::s(1, 0x3fe, 1, 4));        // SH
    emit(rv::i(rv::load, 0, 0x3fd, 5, 1)); // LB
    compare(5, 3);
    emit(rv::i(rv::load, 4, 0x3fd, 6, 1)); // LBU
    addi(31, 0, 128);
    compare(6, 31);
    emit(rv::i(rv::load, 1, 0x3fe, 7, 1)); // LH
    compare(7, 4);
    emit(rv::i(rv::load, 5, 0x3fe, 8, 1)); // LHU
    emit(rv::u(rv::lui, 0x10000, 31));
    addi(31, 31, -2);
    compare(8, 31);
    emit(rv::i(rv::load, 2, 0x3fc, 9, 1)); // LW
    emit(rv::u(rv::lui, 0xfffe8000, 31));
    addi(31, 31, 0x78);
    compare(9, 31);

    emit(rv::s(2, 0x400, 1, 9));        // Copy across a row boundary.
    emit(rv::i(rv::load, 2, 0x400, 10, 1));
    compare(10, 9);
    emit(rv::r(1, 0, 11, 6, 6));        // MUL builds the value observed at product_addr.
    emit(rv::r(1, 5, 12, 11, 6));       // DIVU uses the preceding product.
    compare(12, 6);

    const auto call = code.size();
    emit(0);
    addi(31, 0, 0x55);
    compare(14, 31);
    emit(rv::s(2, 0x404, 1, 11));
    addi(31, 0, signature);
    emit(rv::s(2, 0x408, 1, 31));       // Publish the signature only after all CPU checks.
    emit(rv::j(0, 0));

    code[call] = rv::j(static_cast<int>(code.size() - call) * 4, 13);
    addi(14, 0, 0x55);
    emit(rv::i(rv::jalr, 0, 0, 0, 13));
    const auto failed = code.size();
    emit(0);                           // An illegal instruction raises fault.
    for (auto entry : comparisons)
        code[entry.index] = rv::b(1, static_cast<int>(failed - entry.index) * 4,
                                  entry.actual, entry.expected);
    return code;
}
}

void test_cpu_top(Checks& t, VerilatedContext& context) {
    CpuBoard<VCPU_top> board(t, context);
    if (!board.boot(boot_program())) return;
    for (unsigned wait = 0; wait < 8000 && !board.dut.fault &&
         board.read_word(signature_addr) != signature; ++wait)
        board.step();

    t.equal("program ran without fault", board.dut.fault, false);
    t.equal("program published success through SDRAM", board.read_word(signature_addr), signature);
    t.equal("byte and halfword stores preserve adjacent lanes", board.read_word(packed_addr), 0xfffe8078u);
    t.equal("load and store crossed an SDRAM row", board.read_word(copy_addr), 0xfffe8078u);
    t.equal("arithmetic reached SDRAM writeback", board.read_word(product_addr), 16384);

    std::vector<unsigned> packed_masks;
    unsigned packed_reads = 0;
    for (auto transfer : board.transfers) {
        if (transfer.address != packed_addr) continue;
        if (transfer.write)
            packed_masks.push_back(transfer.dqm);
        else
            ++packed_reads;
    }
    t.equal("all five load variants reached SDRAM", packed_reads, 5);
    t.equal("one command per packed-word store", packed_masks.size(), 3);
    if (packed_masks.size() == 3) {
        t.equal("SW drives all byte lanes", packed_masks[0], 0);
        t.equal("SB drives byte lane one", packed_masks[1], 0b1101);
        t.equal("SH drives the high halfword", packed_masks[2], 0b0011);
    }

    // A faulting access must stop the CPU before another memory request.
    // Reboot between cases to test reset of both the controller and the PC.
    const std::vector<uint32_t> fault_cases[] = {
        {rv::i(rv::load, 2, 1, 1, 0)},                  // Unaligned LW.
        {rv::s(1, 1, 0, 0)},                           // Unaligned SH.
        {rv::u(rv::lui, 0x00800000, 1), rv::i(rv::load, 2, 0, 2, 1)}, // Beyond SDRAM.
        {rv::j(2, 0)},                                 // Misaligned jump.
        {0},                                           // Unsupported instruction.
    };
    for (const auto& image : fault_cases) {
        if (!board.boot(image) || !board.wait_for_fault()) return;
        for (unsigned wait = 0; wait < 32; ++wait) board.step();
        t.equal("fault stops additional memory transfers", board.transfers.size(), image.size());
        for (unsigned i = 0; i < board.transfers.size(); ++i) {
            t.equal("fault only allowed instruction fetches", board.transfers[i].write, false, i);
            t.equal("fault test fetched from reset PC", board.transfers[i].address, i * 4, i);
        }
    }
}

void test_cpu_rom_top(Checks& t, VerilatedContext& context) {
    constexpr uint32_t readback_address = 0x100;
    constexpr uint32_t success_address = 0x104;
    constexpr uint32_t expected = 42;
    constexpr unsigned boot_timeout = 8000;

    CpuBoard<VCPU_rom_top> board(t, context);
    for (unsigned attempt = 0; attempt < 2; ++attempt) {
        board.reset_cpu();
        bool read_back = false;
        bool wrote_signature = false;
        for (unsigned cycle = 0; cycle < boot_timeout && !board.dut.fault && !wrote_signature;
             ++cycle) {
            const auto transfer_count = board.transfers.size();
            board.step();
            if (board.transfers.size() == transfer_count) continue;

            // Require fresh bus activity. The model retains SDRAM contents across reset.
            const auto& transfer = board.transfers.back();
            if (!transfer.write && transfer.address == readback_address) {
                t.equal("ROM program read back 42", transfer.value, expected, attempt);
                read_back = true;
            }
            if (transfer.write && transfer.address == success_address) {
                t.equal("readback precedes signature", read_back, true, attempt);
                t.equal("ROM program wrote 42 to 0x104", transfer.value, expected, attempt);
                wrote_signature = true;
            }
        }
        t.equal("ROM boot ran without fault", board.dut.fault, false, attempt);
        t.equal("signature write observed before timeout", wrote_signature, true, attempt);
        t.equal("signature in SDRAM at 0x104", board.read_word(success_address), expected, attempt);
    }
}

void test_machine_trap(Checks& t, VerilatedContext& context) {
    constexpr unsigned mstatus = 0x300, mtvec = 0x305, mepc = 0x341, mcause = 0x342;
    constexpr uint32_t handler_pc = 0x100;
    constexpr uint32_t results_base = 0x400, trap_signature_addr = 0x480;
    constexpr uint32_t trap_signature = 42;
    enum CsrOp { csrrw = 1, csrrs, csrrc, csrrwi = 5, csrrsi, csrrci };

    const auto csr = [](unsigned op, unsigned rd, unsigned address, unsigned source) {
        return address << 20 | source << 15 | op << 12 | rd << 7 | 0x73u;
    };
    std::vector<uint32_t> image;
    struct Result { const char* name; uint32_t value; };
    std::vector<Result> results;
    const auto emit = [&](uint32_t instruction) { image.push_back(instruction); };
    const auto save = [&](unsigned reg, const char* name, uint32_t value) {
        emit(rv::s(2, static_cast<int>(results_base + results.size() * 4), 0, reg));
        results.push_back({name, value});
    };

    emit(rv::i(rv::op_imm, 0, handler_pc | 3, 1, 0));
    emit(csr(csrrw, 2, mtvec, 1));
    emit(csr(csrrs, 3, mtvec, 0));
    emit(rv::i(rv::op_imm, 0, 8, 4, 0));
    emit(csr(csrrs, 0, mstatus, 4)); // Set MIE and discard the old value.
    const uint32_t ecall_pc = static_cast<uint32_t>(image.size() * 4);
    emit(0x00000073); // ECALL

    // Execution reaches these stores only after returning from the handler.
    save(2, "CSRRW returned the previous mtvec", 0);
    save(3, "mtvec selected the aligned direct-mode address", handler_pc);
    save(5, "handler read the machine ECALL cause", 11);
    save(6, "mepc captured the ECALL PC", ecall_pc);
    save(7, "trap cleared MIE and saved it in MPIE", 0x1880);
    emit(csr(csrrc, 10, mstatus, 0));
    save(10, "MRET restored MIE and set MPIE", 0x1888);
    emit(csr(csrrc, 11, mstatus, 4));
    save(11, "CSRRC returned the prior status", 0x1888);
    emit(csr(csrrs, 12, mstatus, 0));
    save(12, "CSRRC cleared MIE", 0x1880);

    emit(csr(csrrwi, 13, mepc, 8));
    save(13, "mepc aligned the software return address", ecall_pc + 4);
    emit(csr(csrrsi, 14, mepc, 4));
    save(14, "CSRRSI read the old mepc", 8);
    emit(csr(csrrci, 15, mepc, 8));
    save(15, "CSRRCI saw the set bit", 12);
    emit(csr(csrrsi, 16, mepc, 0));
    save(16, "zero immediate reads the cleared mepc", 4);
    emit(csr(csrrwi, 17, mcause, 3));
    save(17, "mcause write returned the original cause", 11);
    emit(csr(csrrs, 18, mcause, 0));
    save(18, "mcause read returned the updated cause", 3);

    emit(rv::i(rv::op_imm, 0, trap_signature, 31, 0));
    emit(rv::s(2, trap_signature_addr, 0, 31));
    emit(rv::j(0, 0));

    image.resize(handler_pc / 4, 0);
    emit(csr(csrrs, 5, mcause, 0));
    emit(csr(csrrs, 6, mepc, 0));
    emit(csr(csrrs, 7, mstatus, 0));
    emit(rv::i(rv::op_imm, 0, 7, 8, 6)); // Low PC bits are discarded by the CSR write.
    emit(csr(csrrw, 0, mepc, 8));
    emit(0x30200073); // MRET

    CpuBoard<VCPU_top> board(t, context);
    if (!board.boot(image)) return;
    for (unsigned cycle = 0; cycle < 2000 && !board.dut.fault &&
         board.read_word(trap_signature_addr) != trap_signature; ++cycle)
        board.step();

    t.equal("ECALL handler returned without fault", board.dut.fault, false);
    t.equal("resumed program wrote its signature", board.read_word(trap_signature_addr), trap_signature);
    for (unsigned index = 0; index < results.size(); ++index) {
        const uint32_t address = results_base + index * 4;
        t.equal(results[index].name, board.read_word(address), results[index].value, address);
    }

    // An unsupported CSR and a reserved SYSTEM encoding use the existing fault path.
    for (uint32_t invalid : {csr(csrrs, 1, 0xfff, 0), csr(4, 1, mstatus, 0)}) {
        if (!board.boot({invalid}) || !board.wait_for_fault()) return;
        t.equal("invalid SYSTEM instruction only issued its fetch", board.transfers.size(), 1, invalid);
    }
}

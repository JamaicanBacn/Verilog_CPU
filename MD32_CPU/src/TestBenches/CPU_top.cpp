#include "VCPU_rom_top.h"
#include "VCPU_top.h"
#include "Encodings.h"
#include "TestSupport.h"
#include <array>
#include <unordered_map>
#include <vector>

namespace {
// Place the packed data word at the end of a row and its copy at the start of the next.
constexpr uint32_t data_bank = 0x200000;
constexpr uint32_t packed_addr = data_bank + 0x3fc;
constexpr uint32_t copy_addr = data_bank + 0x400;
constexpr uint32_t product_addr = data_bank + 0x404;
constexpr uint32_t signature_addr = data_bank + 0x408;
constexpr uint32_t signature = 0x5a5;

enum CsrOp { csrrw = 1, csrrs, csrrc, csrrwi = 5, csrrsi, csrrci };
constexpr unsigned mstatus = 0x300, misa = 0x301, mtvec = 0x305, mcountinhibit = 0x320;
constexpr unsigned mscratch = 0x340, mepc = 0x341, mcause = 0x342, mtval = 0x343;
constexpr unsigned mcycle = 0xb00, minstret = 0xb02, mcycleh = 0xb80, minstreth = 0xb82;
constexpr unsigned mhartid = 0xf14;

uint32_t csr(unsigned op, unsigned rd, unsigned address, unsigned source) {
    return address << 20 | source << 15 | op << 12 | rd << 7 | 0x73u;
}

// The test owns the simulated SDRAM chips only. Instructions, data and byte
// masks cross the same bidirectional pins that the FPGA would drive.
template <typename Cpu>
class CpuBoard {
public:
    CpuBoard(Checks& checks, VerilatedContext& context)
        : dut(&context), checks_(checks) {}

    void reset_cpu() {
        dut.uart_rx = 1;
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

        // Check the complete upload before handing the memory port to the CPU.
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

        // On the read-data cycle the model drives DQ. The FPGA drives it on writes.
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

    bool wait_for_write(uint32_t address, uint32_t value) {
        // Detect a fresh bus write even when RAM retained the same value across reset.
        for (unsigned wait = 0; wait < 2000 && !dut.fault; ++wait) {
            const auto transfer_count = transfers.size();
            step();
            if (transfer_count == transfers.size()) continue;
            const auto& transfer = transfers.back();
            if (transfer.write && transfer.address == address && transfer.value == value)
                return true;
        }
        return false;
    }

    struct Transfer {
        uint32_t address;
        uint32_t value;
        unsigned dqm;
        bool write;
    };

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
    struct Compare {
        unsigned index;
        unsigned actual;
        unsigned expected;
    };

    std::vector<Compare> comparisons;
    auto emit = [&](uint32_t word) { code.push_back(word); };
    auto addi = [&](unsigned rd, unsigned rs, int imm) { emit(rv::i(rv::op_imm, 0, imm, rd, rs)); };
    auto compare = [&](unsigned actual, unsigned expected) {
        comparisons.push_back({static_cast<unsigned>(code.size()), actual, expected});
        emit(0); // BNE to the failure instruction, patched after layout.
    };

    // Pack a word with overlapping stores, then check sign and zero extension.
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

    // Backpatch the call after laying out the main program and its subroutine.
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
    emit(0);                           // Branch here to trap before publishing success.

    for (auto entry : comparisons)
        code[entry.index] = rv::b(1, static_cast<int>(failed - entry.index) * 4,
                                  entry.actual, entry.expected);
    return code;
}
} // namespace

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

    // Verify the bus commands as well as the final contents of the packed word.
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

    // Replace an instruction in SDRAM, read it back, then execute it.
    constexpr uint32_t patched_pc = 0x40, fence_result = 0x100;
    constexpr uint32_t new_instruction = 0x02a00193; // addi x3, x0, 42
    std::vector<uint32_t> image = {
        rv::i(rv::op_imm, 0, patched_pc, 1, 0),
        rv::u(rv::lui, new_instruction & ~0xfffu, 2),
        rv::i(rv::op_imm, 0, new_instruction & 0xfff, 2, 2),
        rv::s(2, 0, 1, 2),
        0x0330000f, // FENCE RW,RW.
        rv::i(rv::load, 2, 0, 4, 1),
        0x0000100f, // FENCE.I.
        rv::b(1, 2, 0, 0), // An untaken misaligned branch must not trap.
        rv::j(patched_pc - 0x20, 0),
    };
    image.resize(patched_pc / 4, 0);
    image.push_back(rv::i(rv::op_imm, 0, 1, 3, 0));
    image.push_back(rv::s(2, fence_result, 0, 4));
    image.push_back(rv::s(2, fence_result + 4, 0, 3));
    image.push_back(rv::j(0, 0));
    if (!board.boot(image)) return;
    t.equal("FENCE.I lets fetch see the patched instruction", board.wait_for_write(fence_result + 4, 42), true);
    t.equal("FENCE lets the later load see the preceding store", board.read_word(fence_result), new_instruction);
}

void test_cpu_rom_top(Checks& t, VerilatedContext& context) {
    constexpr uint32_t readback_address = 0x100;
    constexpr uint32_t success_address = 0x104;
    constexpr uint32_t expected = 42;
    constexpr unsigned boot_timeout = 8000;

    // The second boot should upload and execute the same ROM after reset.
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

namespace {
void test_synchronous_exceptions(Checks& t, VerilatedContext& context) {
    constexpr uint32_t handler_pc = 0x80;
    constexpr uint32_t fault_pc = 5 * 4, resume_pc = fault_pc + 4;
    constexpr uint32_t invalid_address = 0x00800000;
    constexpr uint32_t log_address = 0x200, unchanged = 27;

    struct TrapCase {
        const char* name;
        uint32_t instruction, cause, value;
        uint32_t saved_pc = fault_pc;
    };
    constexpr uint32_t unknown_csr = 0xfff;
    const TrapCase cases[] = {
        {"taken branch target alignment", rv::b(0, 2, 0, 0), 0, fault_pc + 2},
        {"JAL target alignment", rv::j(2, 9), 0, fault_pc + 2},
        {"JALR clears bit zero before checking alignment", rv::i(rv::jalr, 0, 3, 9, 0), 0, 2},
        {"instruction access fault", rv::i(rv::jalr, 0, 0, 0, 2), 1, invalid_address, invalid_address},
        {"misaligned load", rv::i(rv::load, 2, 1, 9, 0), 4, 1},
        {"misaligned store", rv::s(1, 1, 0, 9), 6, 1},
        {"load access fault", rv::i(rv::load, 2, 0, 9, 2), 5, invalid_address},
        {"store access fault", rv::s(2, 0, 2, 9), 7, invalid_address},
        {"breakpoint", 0x00100073, 3, fault_pc},
        {"illegal instruction", 0xffffffff, 2, 0xffffffff},
        {"unsupported CSR", csr(csrrs, 9, unknown_csr, 0), 2, csr(csrrs, 9, unknown_csr, 0)},
        {"reserved SYSTEM encoding", csr(4, 9, mstatus, 0), 2, csr(4, 9, mstatus, 0)},
        {"write to read-only CSR", csr(csrrw, 9, mhartid, 0), 2, csr(csrrw, 9, mhartid, 0)},
        {"encoded nonzero rs1 attempts a write", csr(csrrs, 9, mhartid, 8), 2, csr(csrrs, 9, mhartid, 8)},
    };

    CpuBoard<VCPU_top> board(t, context);
    for (const auto& test : cases) {
        // Install one handler and give it a safe return PC. This also lets
        // the instruction-fetch failure recover from outside the RAM window.
        std::vector<uint32_t> image = {
            rv::i(rv::op_imm, 0, handler_pc, 1, 0),
            csr(csrrw, 0, mtvec, 1),
            rv::u(rv::lui, invalid_address, 2),
            rv::i(rv::op_imm, 0, unchanged, 9, 0),
            rv::i(rv::op_imm, 0, resume_pc, 13, 0),
            test.instruction,
            rv::s(2, log_address + 12, 0, 9),
            rv::j(0, 0),
        };
        image.resize(handler_pc / 4, 0);
        image.insert(image.end(), {
            csr(csrrs, 10, mcause, 0),
            csr(csrrs, 11, mepc, 0),
            csr(csrrs, 12, mtval, 0),
            rv::s(2, log_address, 0, 10),
            rv::s(2, log_address + 4, 0, 11),
            rv::s(2, log_address + 8, 0, 12),
            csr(csrrw, 0, mepc, 13),
            0x30200073, // MRET.
        });

        if (!board.boot(image)) return;
        t.equal(test.name, board.wait_for_write(log_address + 12, unchanged), true);
        t.equal("trap reports its architectural cause", board.read_word(log_address), test.cause, test.instruction);
        t.equal("trap saves the faulting PC", board.read_word(log_address + 4), test.saved_pc, test.instruction);
        t.equal("trap records the faulting address or encoding", board.read_word(log_address + 8), test.value, test.instruction);

        unsigned writes = 0;
        for (const auto& transfer : board.transfers) {
            if (!transfer.write) continue;
            t.equal("only the handler and resumed program write to SDRAM",
                    transfer.address, log_address + writes * 4, test.instruction);
            ++writes;
        }
        t.equal("all trap results written before continuing", writes, 4, test.instruction);
        t.equal("architectural exception does not halt the core", board.dut.fault, false, test.instruction);
    }
}

void test_machine_csrs(Checks& t, CpuBoard<VCPU_top>& board) {
    constexpr uint32_t results = 0x240;

    const std::vector<uint32_t> image = {
        csr(csrrwi, 0, misa, 0), // RV32IM is the only legal misa setting.
        csr(csrrs, 3, misa, 0),
        csr(csrrs, 4, mhartid, 0),
        csr(csrrwi, 0, mscratch, 19),
        csr(csrrs, 5, mscratch, 0),

        csr(csrrwi, 0, mcountinhibit, 5), // Freeze both counters while setting their halves.
        rv::i(rv::op_imm, 0, -1, 1, 0),
        csr(csrrw, 0, minstret, 1),
        csr(csrrwi, 0, minstreth, 1),
        csr(csrrwi, 0, mcycle, 7),
        csr(csrrwi, 0, mcycleh, 2),
        csr(csrrs, 6, mcycle, 0),
        csr(csrrs, 7, mcycleh, 0),

        csr(csrrci, 0, mcountinhibit, 4), // Release only the instruction counter.
        rv::i(rv::op_imm, 0, 0, 0, 0), // Low half wraps, carrying into the high half.
        0x10500073, // WFI retires without sleeping on this core.
        csr(csrrs, 8, minstret, 0),
        csr(csrrs, 9, minstreth, 0),

        rv::s(2, results, 0, 3),
        rv::s(2, results + 4, 0, 4),
        rv::s(2, results + 8, 0, 5),
        rv::s(2, results + 12, 0, 6),
        rv::s(2, results + 16, 0, 7),
        rv::s(2, results + 20, 0, 8),
        rv::s(2, results + 24, 0, 9),
        rv::j(0, 0),
    };

    if (!board.boot(image)) return;
    t.equal("CSR test reached its final store", board.wait_for_write(results + 24, 2), true);
    t.equal("misa advertises RV32IM", board.read_word(results), 0x40001100u);
    t.equal("the single hart has ID zero", board.read_word(results + 4), 0);
    t.equal("mscratch retains its value", board.read_word(results + 8), 19);
    t.equal("mcycle low half stays frozen", board.read_word(results + 12), 7);
    t.equal("mcycle high half stays frozen", board.read_word(results + 16), 2);
    t.equal("minstret counts normal instructions and WFI", board.read_word(results + 20), 1);
    t.equal("minstret carries into its high half", board.read_word(results + 24), 2);
}
} // namespace

void test_machine_trap(Checks& t, VerilatedContext& context) {
    constexpr uint32_t handler_pc = 0x100;
    constexpr uint32_t results_base = 0x400, trap_signature_addr = 0x480;
    constexpr uint32_t trap_signature = 42;

    std::vector<uint32_t> image;
    struct Result {
        const char* name;
        uint32_t value;
    };

    std::vector<Result> results;
    const auto emit = [&](uint32_t instruction) { image.push_back(instruction); };
    const auto save = [&](unsigned reg, const char* name, uint32_t value) {
        emit(rv::s(2, static_cast<int>(results_base + results.size() * 4), 0, reg));
        results.push_back({name, value});
    };

    // Seed trap state and enable MIE so the handler can observe the entry transition.
    emit(rv::i(rv::op_imm, 0, handler_pc | 3, 1, 0));
    emit(csr(csrrw, 2, mtvec, 1));
    emit(csr(csrrs, 3, mtvec, 0));
    emit(rv::i(rv::op_imm, 0, 8, 4, 0));
    emit(csr(csrrs, 0, mstatus, 4)); // Set MIE and discard the old value.
    emit(csr(csrrwi, 0, mtval, 31));
    const uint32_t ecall_pc = static_cast<uint32_t>(image.size() * 4);
    emit(0x00000073); // ECALL

    // Execution reaches these stores only after returning from the handler.
    save(2, "CSRRW returned the previous mtvec", 0);
    save(3, "mtvec selected the aligned direct-mode address", handler_pc);
    save(5, "handler read the machine ECALL cause", 11);
    save(6, "mepc captured the ECALL PC", ecall_pc);
    save(7, "trap cleared MIE and saved it in MPIE", 0x1880);
    save(9, "ECALL cleared mtval", 0);
    save(20, "ECALL did not retire", ecall_pc / 4);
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
    emit(csr(csrrs, 20, minstret, 0));
    emit(csr(csrrs, 5, mcause, 0));
    emit(csr(csrrs, 6, mepc, 0));
    emit(csr(csrrs, 7, mstatus, 0));
    emit(csr(csrrs, 9, mtval, 0));
    emit(rv::i(rv::op_imm, 0, 7, 8, 6)); // Low PC bits are discarded by the CSR write.
    emit(csr(csrrw, 0, mepc, 8));
    emit(0x30200073); // MRET

    CpuBoard<VCPU_top> board(t, context);
    if (!board.boot(image)) return;
    t.equal("resumed program wrote its signature", board.wait_for_write(trap_signature_addr, trap_signature), true);
    t.equal("ECALL handler returned without fault", board.dut.fault, false);
    for (unsigned index = 0; index < results.size(); ++index) {
        const uint32_t address = results_base + index * 4;
        t.equal(results[index].name, board.read_word(address), results[index].value, address);
    }

    test_machine_csrs(t, board);
    test_synchronous_exceptions(t, context);
}

void test_uart_boot(Checks& t, VerilatedContext& context) {
    CpuBoard<VCPU_top> board(t, context);
    // Read STATUS, add 64 to TX-ready, then transmit 'A'.
    if (!board.boot({
        0x100000b7,                        // lui x1, 0x10000
        rv::i(rv::load, 2, 4, 2, 1),       // lw x2, 4(x1)
        rv::i(rv::op_imm, 0, 64, 2, 2),    // addi x2, x2, 64
        rv::s(0, 0, 1, 2),                 // sb x2, 0(x1)
        rv::j(0, 0)
    })) return;
    for (int i = 0; i < 1000 && board.dut.uart_tx; ++i) board.step();
    constexpr unsigned frame = (1 << 9) | ('A' << 1);
    for (int bit = 0; bit < 10; ++bit) {
        t.equal("UART frame from CPU", board.dut.uart_tx, (frame >> bit) & 1, bit);
        for (int i = 0; i < 234; ++i) board.step();
    }
    t.equal("idle after stop", board.dut.uart_tx, 1);
    t.equal("booted without fault", board.dut.fault, 0);
}

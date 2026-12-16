#pragma once

#include "TestSupport.h"
#include <array>
#include <unordered_map>
#include <vector>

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
    uint64_t cycle_ = 0, read_cycle_ = 0;
    uint32_t read_data_ = 0;
};

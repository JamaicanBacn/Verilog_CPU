#ifndef SDRAM_MODEL_H
#define SDRAM_MODEL_H

#include "VSDRAM.h"
#include "TestSupport.h"
#include <array>
#include <unordered_map>

// Model the chip's commands, data bus and timing at the SDRAM controller pins.
class SdramModel {
public:
    SdramModel(Checks& tests, VerilatedContext& context) : dut(&context), tests_(tests) {
        dut.clk = 0;
        dut.reset = 1;
        dut.req_valid = dut.req_write = dut.rsp_ready = 0;
        dut.req_addr = dut.req_wdata = dut.req_wstrb = dut.dq_in = 0;
        dut.eval();
    }

    void step() {
        dut.clk = 1;
        dut.eval();
        dut.clk = 0;
        dut.eval();
        ++cycle;

        if (dut.reset) {
            init_step_ = 0;
            begin_ = cycle;
            last_refresh_ = 0;
            read_due_ = 0;
        }

        // Supply read data only on the CAS-latency edge.
        const bool driving = read_due_ && cycle == read_due_;
        dut.dq_in = driving ? read_word_ : 0xdeadbeefu;
        dut.eval();
        if (dut.sdram_cs_n || !dut.sdram_cke) {
            tests_.equal("driver off when deselected", dut.dq_oe, 0, cycle);
            previous_cke_ = false;
            return;
        }

        const unsigned cmd = dut.sdram_ras_n * 4 + dut.sdram_cas_n * 2 + dut.sdram_we_n;
        tests_.equal("FPGA drives only WRITE", dut.dq_oe, cmd == 4, cycle);
        tests_.equal("no simultaneous bus drive", dut.dq_oe && driving, false, cycle);

        // Initialization must precharge all banks, refresh twice, then set the mode.
        if (init_step_ < 4) {
            tests_.equal("DQM high during initialization", dut.sdram_dqm, 15, cycle);
            if (cmd != 7) {
                constexpr unsigned sequence[] = {2, 1, 1, 0};
                tests_.equal("initialization command", cmd, sequence[init_step_], cycle);
                tests_.equal("CKE high on preceding edge", previous_cke_, true, cycle);
                tests_.equal("startup delay at least 200 us", cycle - begin_ >= 5400, true, cycle);
                tests_.equal("precharge/refresh spacing", cycle - last_command_ >=
                             (init_step_ >= 2 ? 2u : 1u), true, cycle);
                if (init_step_ == 0) {
                    tests_.equal("precharge all banks", dut.sdram_addr, 0x400, cycle);
                    open_.fill(false);
                    last_precharge_ = cycle;
                }
                if (init_step_ == 3) {
                    tests_.equal("mode burst length 1, CAS 2", dut.sdram_addr, 0x20, cycle);
                    mode_cycle_ = cycle;
                }
                last_command_ = cycle;
                ++init_step_;
            }
            previous_cke_ = true;
            return;
        }

        const unsigned bank = dut.sdram_ba;
        switch (cmd) {
        case 3: // ACTIVATE
            tests_.equal("idle bank before ACT", open_[bank], false, cycle);
            tests_.equal("precharge/ACT timing", cycle - last_precharge_ >= 1, true, cycle);
            tests_.equal("mode register recovery", cycle - mode_cycle_ >= 2, true, cycle);
            if (last_refresh_)
                tests_.equal("refresh recovery", cycle - last_refresh_ >= 2, true, cycle);
            open_[bank] = true;
            row_[bank] = dut.sdram_addr;
            activated_ = cycle;
            ++activates;
            break;

        case 4: // WRITE
        case 5: { // READ
            tests_.equal("column command needs open bank", open_[bank], true, cycle);
            tests_.equal("activate/column timing", cycle - activated_ >= 1, true, cycle);
            tests_.equal("column on pins A[7:0]", dut.sdram_addr <= 255, true, cycle);
            const uint32_t word = bank << 19 | row_[bank] << 8 | dut.sdram_addr;
            if (cmd == 4) {
                uint32_t mask = 0;
                for (unsigned lane = 0; lane < 4; ++lane)
                    if (!(dut.sdram_dqm & (1u << lane))) mask |= 0xffu << (8 * lane);
                memory_[word] = (memory_[word] & ~mask) | (dut.dq_out & mask);
                wrote_ = cycle;
            } else {
                tests_.equal("reads unmasked", dut.sdram_dqm, 0, cycle);
                read_word_ = memory_[word];
                read_due_ = cycle + 2;
            }
            break;
        }

        case 2: // PRECHARGE
            tests_.equal("runtime precharge is bank-specific", dut.sdram_addr, 0, cycle);
            tests_.equal("precharge open bank", open_[bank], true, cycle);
            tests_.equal("minimum active time", cycle - activated_ >= 2, true, cycle);
            if (wrote_ >= activated_)
                tests_.equal("write recovery", cycle - wrote_ >= 2, true, cycle);
            open_[bank] = false;
            last_precharge_ = cycle;
            break;

        case 1: // AUTO REFRESH
            for (bool open : open_)
                tests_.equal("refresh needs all banks closed", open, false, cycle);
            tests_.equal("precharge/refresh timing", cycle - last_precharge_ >= 1, true, cycle);
            tests_.equal("maximum refresh interval",
                         cycle - (last_refresh_ ? last_refresh_ : mode_cycle_) <= 421, true, cycle);
            last_refresh_ = cycle;
            ++refreshes;
            break;

        case 7: // NOP
            break;
        default:
            tests_.equal("unexpected runtime command", cmd, 7, cycle);
        }
        previous_cke_ = true;
    }

    bool ready() {
        for (unsigned n = 0; n < 5600 && !dut.req_ready; ++n) step();
        tests_.equal("request ready before timeout", dut.req_ready, 1, cycle);
        return dut.req_ready;
    }

    bool response() {
        for (unsigned n = 0; n < 32 && !dut.rsp_valid; ++n) step();
        tests_.equal("response before timeout", dut.rsp_valid, 1, cycle);
        return dut.rsp_valid;
    }

    bool issue(bool write, uint32_t address, uint32_t data, unsigned strobes) {
        dut.req_valid = 1;
        dut.req_write = write;
        dut.req_addr = address;
        dut.req_wdata = data;
        dut.req_wstrb = strobes;
        dut.eval();
        if (!ready()) return false;
        step();

        // Change the request pins after acceptance to catch missing latches.
        dut.req_valid = 0;
        dut.req_write = !write;
        dut.req_addr = ~address;
        dut.req_wdata = ~data;
        dut.req_wstrb = strobes ^ 15;
        return true;
    }

    uint32_t access(bool write, uint32_t address, uint32_t data = 0, unsigned strobes = 15,
                    bool error = false) {
        if (!issue(write, address, data, strobes) || !response()) return 0;

        tests_.equal("response status", dut.rsp_error, error, address);
        uint32_t result = dut.rsp_rdata;
        dut.rsp_ready = 1;
        step();
        dut.rsp_ready = 0;
        dut.eval();
        tests_.equal("response consumed once", dut.rsp_valid, 0, address);
        return result;
    }

    VSDRAM dut;
    unsigned cycle = 0, refreshes = 0, activates = 0;

private:
    Checks& tests_;
    std::array<bool, 4> open_{};
    std::array<uint32_t, 4> row_{};
    std::unordered_map<uint32_t, uint32_t> memory_;
    unsigned init_step_ = 0, begin_ = 0, last_command_ = 0, mode_cycle_ = 0;
    unsigned activated_ = 0, wrote_ = 0, last_precharge_ = 0, last_refresh_ = 0;
    unsigned read_due_ = 0;
    uint32_t read_word_ = 0;
    bool previous_cke_ = false;
};

#endif

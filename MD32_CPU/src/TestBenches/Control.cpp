#include "VBranch_decision_Unit.h"
#include "VForwardingUnit.h"
#include "VHarzardDetection_Control.h"
#include "Encodings.h"
#include "TestSupport.h"

void test_branch(Checks& t, VerilatedContext& context) {
    VBranch_decision_Unit dut(&context);

    auto check = [&](uint32_t instruction, uint32_t pc, uint32_t a, uint32_t b,
                     bool enabled, bool taken, uint32_t target) {
        dut.instruction_in = instruction;
        dut.instruction_addr = pc;
        dut.input1 = a;
        dut.input2 = b;
        dut.branch_in = enabled;
        dut.eval();
        t.equal("branch taken", dut.branch_out, taken, instruction);
        t.equal("branch target", dut.branch_destination, target, instruction);
    };

    // Mix comparison boundaries with extreme offsets and a PC near wraparound.
    for (int offset : {-4096, -2048, -2, 0, 2, 2048, 4094}) {
        for (uint32_t a : {0u, 1u, 0x7fffffffu, 0x80000000u, 0xffffffffu}) {
            for (uint32_t b : {0u, 1u, 0x7fffffffu, 0x80000000u, 0xffffffffu}) {
                const bool taken[] = {a == b, a != b, false, false,
                    signed_word(a) < signed_word(b), signed_word(a) >= signed_word(b),
                    a < b, a >= b};
                for (unsigned f = 0; f < 8; ++f) {
                    for (bool enabled : {false, true}) {
                        check(rv::b(f, offset), 0xfffffffcu, a, b, enabled,
                              enabled && taken[f], 0xfffffffcu + offset);
                    }
                }
            }
        }
    }

    // JAL is PC-relative. JALR uses rs1 and clears bit zero of the target.
    for (bool enabled : {false, true}) {
        check(rv::j(-1048576), 0, 0, 0, enabled, enabled, 0xfff00000u);
        check(rv::j(1048574), 0xffffffffu, 0, 0, enabled, enabled, 1048573);
        check(rv::i(rv::jalr, 0, -3), 7, 0, 0, enabled, enabled, 0xfffffffcu);
        check(rv::i(rv::jalr, 0, 3), 7, 0xfffffffeu, 0, enabled, enabled, 0);
        check(rv::i(rv::jalr, 1, 21), 7, 0, 0, enabled, false, 7);
        check(rv::i(rv::op_imm, 0, 17), 7, 1, 1, enabled, false, 7);
    }
}

namespace {
struct OperandUse {
    unsigned opcode;
    bool rs1;
    bool rs2;
};

// A register field can overlap an immediate. Only true operands participate
// in forwarding and load-use hazard detection.
constexpr OperandUse instructions[] = {
    {rv::op, true, true}, {rv::op_imm, true, false}, {rv::load, true, false},
    {rv::store, true, true}, {rv::branch, true, true}, {rv::jalr, true, false},
    {rv::lui, false, false}, {rv::auipc, false, false}, {rv::jal, false, false},
    {0x73, false, false}, {0x7f, false, false},
};
} // namespace

void test_forward(Checks& t, VerilatedContext& context) {
    VForwardingUnit dut(&context);
    const uint32_t values[] = {0, 0x11112222u, 0x33334444u, 0x55556666u};
    dut.exmem_alu_out = values[1];
    dut.memwb_alu_out = values[2];
    dut.memwb_memory_out = values[3];
    dut.exmem_rs2 = 0xaaaabbbbu;

    // Exercise every combination of producer validity and data availability.
    for (auto instruction : instructions) {
        dut.opcode = instruction.opcode;
        for (unsigned flags = 0; flags < 128; ++flags) {
            dut.exmem_WriteToRegister = flags & 1;
            dut.memwb_WriteToRegister = flags >> 1 & 1;
            dut.exmem_bubble = flags >> 2 & 1;
            dut.memwb_bubble = flags >> 3 & 1;
            dut.idex_bubble = flags >> 4 & 1;
            dut.exmem_MemRead = flags >> 5 & 1;
            dut.MemRead = flags >> 6 & 1;
            for (unsigned ex_rd : {0u, 1u, 2u}) {
                for (unsigned wb_rd : {0u, 1u, 2u}) {
                    dut.exmem_rd = ex_rd;
                    dut.memwb_rd = wb_rd;
                    dut.idex_rs1 = 1;
                    dut.idex_rs2 = 2;

                    // The younger matching producer wins. A load in EX/MEM
                    // has no data to forward yet, even if MEM/WB also matches.
                    auto source = [&](bool use, unsigned rs) {
                        if (!use || dut.idex_bubble || !rs) return 0;
                        if (ex_rd == rs && dut.exmem_WriteToRegister && !dut.exmem_bubble)
                            return dut.exmem_MemRead ? 0 : 1;
                        if (wb_rd == rs && dut.memwb_WriteToRegister && !dut.memwb_bubble)
                            return dut.MemRead ? 3 : 2;
                        return 0;
                    };

                    dut.eval();
                    const unsigned id = (instruction.opcode << 16) | (flags << 4) | ex_rd * 4 + wb_rd;
                    const int rs1 = source(instruction.rs1, dut.idex_rs1);
                    const int rs2 = source(instruction.rs2, dut.idex_rs2);
                    t.equal("rs1 source", dut.rs1_fwd, rs1, id);
                    t.equal("rs2 source", dut.rs2_fwd, rs2, id);
                    t.equal("rs1 data", dut.rs1_fwd_data, values[rs1], id);
                    t.equal("rs2 data", dut.rs2_fwd_data, values[rs2], id);
                }
            }
        }
    }

    // Writes targeting x0 never create a forwarding dependency.
    dut.opcode = rv::op;
    dut.idex_rs1 = dut.idex_rs2 = dut.exmem_rd = dut.memwb_rd = 0;
    dut.exmem_WriteToRegister = dut.memwb_WriteToRegister = 1;
    dut.exmem_bubble = dut.memwb_bubble = dut.idex_bubble = 0;
    dut.exmem_MemRead = dut.MemRead = 0;
    dut.eval();
    t.equal("x0 never forwards", dut.rs1_fwd | dut.rs2_fwd, 0);
}

void test_hazard(Checks& t, VerilatedContext& context) {
    VHarzardDetection_Control dut(&context);
    dut.JmpDestination = 0xa9876540u;

    // A taken redirect flushes younger work even when a load-use stall overlaps.
    for (auto instruction : instructions) {
        dut.ifid_opcode = instruction.opcode;
        for (unsigned redirect_op : {rv::branch, rv::jal, rv::jalr, rv::op}) {
            dut.exmem_opcode = redirect_op;
            for (unsigned flags = 0; flags < 8; ++flags) {
                dut.branch_taken = flags & 1;
                dut.MemRead = flags >> 1 & 1;
                dut.ifid_bubble = flags >> 2 & 1;
                for (unsigned rd = 0; rd < 4; ++rd) {
                    dut.idex_rd = rd;
                    dut.ifid_rs1 = 1;
                    dut.ifid_rs2 = 2;
                    const bool redirect = redirect_op != rv::op && dut.branch_taken;
                    const bool hazard = dut.MemRead && !dut.ifid_bubble &&
                        ((rd == 1 && instruction.rs1) || (rd == 2 && instruction.rs2));
                    const bool stall = hazard && !redirect;
                    dut.eval();
                    const unsigned id = instruction.opcode << 16 | redirect_op << 8 | flags << 4 | rd;
                    t.equal("IF flush", dut.ifid_reset, redirect, id);
                    t.equal("ID bubble", dut.idex_reset, redirect || hazard, id);
                    t.equal("PC redirect", dut.PCwrite, redirect, id);
                    t.equal("redirect address", dut.PCSrc1, dut.JmpDestination, id);
                    t.equal("fetch stall", dut.halt, stall, id);
                    t.equal("IF write enable", dut.ifid_write, !stall, id);
                }
            }
        }
    }

    // x0 never creates a load-use dependency.
    dut.exmem_opcode = rv::op;
    dut.branch_taken = 0;
    dut.MemRead = 1;
    dut.ifid_bubble = 0;
    dut.ifid_opcode = rv::op;
    dut.idex_rd = dut.ifid_rs1 = dut.ifid_rs2 = 0;
    dut.eval();
    t.equal("x0 never stalls", dut.halt | dut.idex_reset, 0);
}

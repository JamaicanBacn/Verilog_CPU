#include "VInstructionDecoder.h"
#include "VALU_control.h"
#include "Encodings.h"
#include "TestSupport.h"

void test_decoder(Checks& t, VerilatedContext& context) {
    VInstructionDecoder dut(&context);
    VALU_control control(&context, "alu_control");
    enum Flags { read = 1, write = 2, reg = 4, branch = 8, bubble = 16 };

    auto check = [&](uint32_t bits, unsigned alu, unsigned src, unsigned flags) {
        dut.instruction_in = control.instruction_in = bits;
        dut.eval();
        control.eval();
        t.equal("ALU operation", dut.aluop, alu, bits);
        t.equal("ALU control wrapper", control.ALU_OP, alu, bits);
        t.equal("operand source", dut.alusrc, src, bits);
        unsigned actual = dut.memread | dut.memwrite << 1 | dut.regwrite << 2 |
                          dut.branch << 3 | dut.bubble << 4;
        t.equal("control signals", actual, flags, bits);
        t.equal("rs1", dut.rs1, bits >> 15 & 31, bits);
        t.equal("rs2", dut.rs2, bits >> 20 & 31, bits);
        t.equal("rd", dut.rd, bits >> 7 & 31, bits);
    };

    // Build the expected ALU mapping separately from the RTL decoder.
    constexpr unsigned base[] = {rv::add, rv::sll, rv::slt, rv::sltu,
                                 rv::xor_, rv::srl, rv::or_, rv::and_};
    constexpr unsigned m[] = {rv::mul, rv::mulh, rv::mulhsu, rv::mulhu,
                              rv::div, rv::divu, rv::rem, rv::remu};
    // Check every funct7 and funct3 combination, including reserved shift encodings.
    for (unsigned funct7 = 0; funct7 < 128; ++funct7) {
        for (unsigned funct3 = 0; funct3 < 8; ++funct3) {
            unsigned alu = rv::invalid;
            if (funct7 == 0) alu = base[funct3];
            if (funct7 == 1) alu = m[funct3];
            if (funct7 == 0x20 && funct3 == 0) alu = rv::sub;
            if (funct7 == 0x20 && funct3 == 5) alu = rv::sra;
            check(rv::r(funct7, funct3, funct7 & 31, 31 - (funct7 & 31), 29),
                  alu, rv::rs2, alu ? reg : bubble);

            alu = base[funct3];
            if (funct3 == 1 || funct3 == 5) {
                alu = funct7 == 0 ? base[funct3] : rv::invalid;
                if (funct7 == 0x20 && funct3 == 5) alu = rv::sra;
            }
            check(rv::i(rv::op_imm, funct3, funct7 * 32 + 31), alu,
                  alu ? rv::immediate : rv::rs2, alu ? reg : bubble);
        }
    }

    // Check legal width and condition fields for memory and control-flow opcodes.
    for (unsigned f = 0; f < 8; ++f) {
        const bool load = (0x37u >> f) & 1;
        const bool store = (0x07u >> f) & 1;
        const bool conditional = (0xf3u >> f) & 1;
        check(rv::i(rv::load, f, -2048), load ? rv::add : rv::invalid,
              load ? rv::immediate : rv::rs2, load ? reg | read : bubble);
        check(rv::s(f, 2047), store ? rv::add : rv::invalid,
              store ? rv::immediate : rv::rs2, store ? write : bubble);
        check(rv::b(f, -4096), rv::invalid, rv::rs2, conditional ? branch : bubble);
        check(rv::i(rv::jalr, f, -7, 31, 0), f ? rv::invalid : rv::add,
              f ? rv::rs2 : rv::link, f ? bubble : reg | branch);
        // FENCE and FENCE.I ignore the operand fields and never write rd.
        check(rv::i(0x0f, f, -1, 31, 31), rv::invalid, rv::rs2, f < 2 ? 0 : bubble);
    }

    check(rv::j(1048574), rv::add, rv::link, reg | branch);
    check(rv::u(rv::lui, 0xfffff000), rv::pass_b, rv::immediate, reg);
    check(rv::u(rv::auipc, 0x80000000), rv::add, rv::pc_immediate, reg);
    for (uint32_t unsupported : {0u, 0xffffffffu, 0x00000073u, 0x00100073u})
        check(unsupported, rv::invalid, rv::rs2, bubble);
}

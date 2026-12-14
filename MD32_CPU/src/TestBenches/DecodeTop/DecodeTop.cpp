#include "VDecodeTop.h"
#include "VImmGen.h"
#include "VImm_gen.h"
#include "VRegFile.h"
#include "Encodings.h"
#include "TestSupport.h"
#include <random>

void test_immediates(Checks& t, VerilatedContext& context) {
    VImmGen dut(&context);
    VImm_gen wrapper(&context, "wrapper");

    auto check = [&](uint32_t bits, uint32_t expected) {
        dut.instruction_in = wrapper.instruction_in = bits;
        dut.eval();
        wrapper.eval();
        t.equal("immediate", dut.Imm_out, expected, bits);
        t.equal("immediate wrapper", wrapper.Imm_out, expected, bits);
    };

    // Exhaust the signed 12-bit immediates and even branch offsets.
    for (int offset = -2048; offset <= 2047; ++offset) {
        check(rv::i(rv::op_imm, 0, offset), offset);
        check(rv::i(rv::load, 2, offset), offset);
        check(rv::i(rv::jalr, 0, offset), offset);
        check(rv::s(2, offset), offset);
    }
    for (int offset = -4096; offset <= 4094; offset += 2)
        check(rv::b(0, offset), offset);

    // Jumps scatter their immediate bits across the word. Check each bit
    // separately as well as the sign and range boundaries.
    for (int offset : {-1048576, -1048574, -2048, -2, 0, 2, 1048574})
        check(rv::j(offset), offset);
    for (int bit = 1; bit < 20; ++bit)
        check(rv::j(1 << bit), 1 << bit);

    std::mt19937 rng(0x1a296u);
    for (unsigned n = 0; n < 1024; ++n) {
        const int offset = static_cast<int>(rng() & 0xffffe) - 1048576 * (n & 1);
        check(rv::j(offset), offset);
        const uint32_t upper = rng() & 0xfffff000u;
        check(rv::u(rv::lui, upper), upper);
        check(rv::u(rv::auipc, upper), upper);
    }

    // R-type and unrecognized words supply no immediate.
    check(rv::r(1, 7, 31, 31, 31), 0);
    check(0xffffffffu, 0);
}

void test_regs(Checks& t, VerilatedContext& context) {
    VRegFile dut(&context);
    dut.reset = 1;
    dut.write_en = 0;
    tick(dut);
    dut.reset = 0;

    auto read_pairs = [&](bool cleared) {
        for (unsigned i = 0; i < 32; ++i) {
            dut.rs1_addr = i;
            dut.rs2_addr = 31 - i;
            dut.eval();
            t.equal("read port 1", dut.rs1_out, cleared || !i ? 0 : 0xba000000u + i, i);
            t.equal("read port 2", dut.rs2_out, cleared || i == 31 ? 0 : 0xba000000u + 31 - i, i);
        }
    };

    // Verify both read ports, then try writing every register, including x0.
    read_pairs(true);
    dut.write_en = 1;
    for (unsigned i = 0; i < 32; ++i) {
        dut.write_addr = dut.rs1_addr = dut.rs2_addr = i;
        dut.data_in = 0xba000000u + i;
        dut.eval();
        t.equal("no write before rising edge", dut.rs1_out, 0, i);
        tick(dut);
        t.equal("read after write", dut.rs2_out, i ? dut.data_in : 0, i);
    }

    // Disabling writes must leave an existing value intact.
    dut.write_en = 0;
    dut.write_addr = 31;
    dut.data_in = 0;
    tick(dut);
    read_pairs(false);

    // Reset has priority over a concurrent write.
    dut.write_en = dut.reset = 1;
    dut.write_addr = 8;
    dut.data_in = 0xffffffffu;
    tick(dut);
    read_pairs(true);
}

void test_decode_top(Checks& t, VerilatedContext& context) {
    VDecodeTop dut(&context);
    dut.reset = 1;
    dut.write_en = 0;
    tick(dut);
    dut.reset = 0;

    // Seed the register file through writeback before decoding a real store.
    dut.write_en = 1;
    dut.writeAddr = 2;
    dut.writeData = 0x80000000u;
    tick(dut);
    dut.writeAddr = 3;
    dut.writeData = 0x12345678u;
    tick(dut);
    dut.write_en = 0;

    dut.instruction_in = rv::s(2, -16);
    dut.eval();
    t.equal("instruction passthrough", dut.instruction_out, dut.instruction_in);
    t.equal("store base register", dut.rs1_addr_out, 2);
    t.equal("store data register", dut.rs2_addr_out, 3);
    t.equal("store base value", dut.rs1_data_out, 0x80000000u);
    t.equal("store data value", dut.rs2_data_out, 0x12345678u);
    t.equal("store offset", dut.Imm_out, 0xfffffff0u);
    t.equal("store flags", dut.memwrite_out | dut.regwrite_out << 1 | dut.memread_out << 2, 1);

    // JALR reads its base register and requests the link-address operand.
    dut.instruction_in = rv::i(rv::jalr, 0, -17, 31, 3);
    dut.eval();
    t.equal("JALR register", dut.rd_addr_out, 31);
    t.equal("JALR base data", dut.rs1_data_out, 0x12345678u);
    t.equal("JALR immediate", dut.Imm_out, 0xffffffefu);
    t.equal("JALR flags", dut.memwrite_out | dut.regwrite_out << 1 | dut.branch_out << 2, 6);
    t.equal("JALR link source", dut.alusrc, rv::link);

    dut.instruction_in = 0xffffffffu;
    dut.eval();
    t.equal("unsupported operation bubbles", dut.bubble_out, 1);
    t.equal("unsupported operation has no side effects",
            dut.memwrite_out | dut.memread_out | dut.regwrite_out | dut.branch_out, 0);
}

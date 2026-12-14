#include "VALU_top.h"
#include "VBasic_ALU.h"
#include "VDivisionUnit.h"
#include "VMultiplicationUnit.h"
#include "Encodings.h"
#include "TestSupport.h"
#include <random>

namespace {
constexpr uint32_t edges[] = {0, 1, 2, 7, 31, 32, 33, 0x7fffffffu,
                              0x80000000u, 0x80000001u, 0xaaaaaaaau, 0xfffffffeu, 0xffffffffu};

template <typename Check>
void operand_pairs(Check check) {
    // Pair every boundary with every other boundary before sampling general inputs.
    for (uint32_t a : edges)
        for (uint32_t b : edges)
            check(a, b);

    std::mt19937 random(0x7559u);
    for (unsigned i = 0; i < 1024; ++i)
        check(random(), random());
}

uint32_t expected_div(uint32_t a, uint32_t b, bool signed_op, bool quotient) {
    // RV32 defines results for zero divisors. Widen signed division so the
    // host can also compute INT32_MIN / -1 without overflow.
    if (!b) return quotient ? UINT32_MAX : a;
    if (signed_op) {
        const int64_t dividend = signed_word(a);
        const int64_t divisor = signed_word(b);
        return quotient ? dividend / divisor : dividend % divisor;
    }
    return quotient ? a / b : a % b;
}

template <typename Model>
void await_arithmetic(Checks& t, Model& dut, uint64_t test_case) {
    t.equal("accepted request", dut.busy, 1, test_case);
    for (unsigned cycle = 0; cycle < 32; ++cycle) {
        t.equal("busy before completion", dut.busy, 1, test_case);
        tick(dut);
    }
    t.equal("finishes in 32 cycles", dut.busy, 0, test_case);
}
} // namespace

void test_basic_alu(Checks& t, VerilatedContext& context) {
    VBasic_ALU dut(&context);
    dut.clk = 0;

    // Use instruction-width arithmetic for wraparound and shift boundaries.
    operand_pairs([&](uint32_t a, uint32_t b) {
        const unsigned shift = b & 31;
        const uint32_t sign_fill = a & 0x80000000u && shift ? UINT32_MAX << (32 - shift) : 0;
        struct Entry {
            const char* name;
            unsigned operation;
            uint32_t result;
        };

        const Entry cases[] = {
            {"ADD", rv::add, a + b}, {"SUB", rv::sub, a - b}, {"SLL", rv::sll, a << shift},
            {"SLT", rv::slt, signed_word(a) < signed_word(b)}, {"SLTU", rv::sltu, a < b},
            {"XOR", rv::xor_, a ^ b}, {"SRL", rv::srl, a >> shift},
            {"SRA", rv::sra, (a >> shift) | sign_fill}, {"OR", rv::or_, a | b},
            {"AND", rv::and_, a & b}, {"PASS_B", rv::pass_b, b}, {"invalid", 31, 0},
        };
        dut.data1 = a;
        dut.data2 = b;

        for (auto entry : cases) {
            dut.OpCode = entry.operation;
            dut.eval();
            t.equal(entry.name, dut.ALU_output, entry.result, uint64_t(a) << 32 | b);
        }
    });
}

void test_multiply(Checks& t, VerilatedContext& context) {
    VMultiplicationUnit dut(&context);
    dut.reset = 1;
    dut.start = 0;
    tick(dut);
    dut.reset = 0;

    // Check both halves of the product for every operand signedness.
    operand_pairs([&](uint32_t a, uint32_t b) {
        for (unsigned mode = 0; mode < 8; ++mode) {
            const bool sign_a = mode & 1;
            const bool sign_b = mode & 2;
            const bool high = mode & 4;
            const int64_t lhs = sign_a ? signed_word(a) : a;
            const int64_t rhs = sign_b ? signed_word(b) : b;
            const uint64_t exact = (sign_a || sign_b) ? uint64_t(lhs * rhs) : uint64_t(a) * b;

            dut.Multiplicand = a;
            dut.Multiplier = b;
            dut.rs1_signed = sign_a;
            dut.rs2_signed = sign_b;
            dut.Mulh = high;
            dut.start = 1;
            tick(dut);

            // Change each live input and assert another start during the busy interval.
            dut.Multiplicand = ~a;
            dut.Multiplier = ~b;
            dut.rs1_signed = !sign_a;
            dut.rs2_signed = !sign_b;
            dut.Mulh = !high;
            const uint64_t id = uint64_t(a) << 32 | b;
            await_arithmetic(t, dut, id);
            dut.start = 0;
            const uint32_t expected = high ? exact >> 32 : exact;
            t.equal("product", dut.Product_out, expected, id);
            tick(dut);
            t.equal("idle result holds", dut.Product_out, expected, id);
        }
    });

    // Reset during an accepted operation must discard its pending result.
    dut.start = 1;
    tick(dut);
    dut.reset = 1;
    tick(dut);
    t.equal("cancel busy multiply", dut.busy, 0);
    t.equal("reset product", dut.Product_out, 0);
}

void test_divide(Checks& t, VerilatedContext& context) {
    VDivisionUnit dut(&context);
    dut.reset = 1;
    dut.start = 0;
    tick(dut);
    dut.reset = 0;

    // Check quotient and remainder for both signed and unsigned division.
    operand_pairs([&](uint32_t a, uint32_t b) {
        for (unsigned mode = 0; mode < 4; ++mode) {
            const bool sign = mode & 1;
            const bool quotient = mode & 2;
            dut.rs1 = a;
            dut.rs2 = b;
            dut._signed = sign;
            dut.Div = quotient;
            dut.start = 1;
            tick(dut);

            // The divider should keep the operands and mode it accepted.
            dut.rs1 = ~a;
            dut.rs2 = ~b;
            dut._signed = !sign;
            dut.Div = !quotient;
            const uint64_t id = uint64_t(a) << 32 | b;
            await_arithmetic(t, dut, id);
            dut.start = 0;
            const uint32_t expected = expected_div(a, b, sign, quotient);
            t.equal(quotient ? "quotient" : "remainder", dut.result, expected, id);
            tick(dut);
            t.equal("idle result holds", dut.result, expected, id);
        }
    });

    // Reset must also cancel a divide that is still in progress.
    dut.start = 1;
    tick(dut);
    dut.reset = 1;
    tick(dut);
    t.equal("cancel busy divide", dut.busy, 0);
    t.equal("reset result", dut.result, 0);
}

void test_alu_top(Checks& t, VerilatedContext& context) {
    VALU_top dut(&context);
    dut.reset = 1;
    dut.start = 0;
    dut.fwdMux1 = dut.fwdMux2 = 0;
    tick(dut);
    dut.reset = 0;

    // Exercise forwarding and each operand selection on the combined ALU.
    dut.aluop = rv::add;
    dut.alusrc = rv::rs2;
    dut.pc = 0xfffffffcu;
    dut.rs1 = 7;
    dut.rs2 = 9;
    dut.imm = 0x12345000;
    dut.rs1_fwd_data = 80;
    dut.rs2_fwd_data = 100;

    auto evaluate = [&](uint32_t result, uint32_t store) {
        dut.eval();
        t.equal("execute result", dut.ALU_output, result);
        t.equal("store operand", dut.store_data, store);
        t.equal("zero flag", dut.zero, result == 0);
    };

    evaluate(16, 9);
    dut.fwdMux1 = 1;
    dut.fwdMux2 = 3;
    evaluate(180, 100);
    dut.alusrc = rv::immediate;
    evaluate(0x12345050, 100);
    dut.alusrc = rv::pc_immediate;
    evaluate(0x12344ffc, 100);
    dut.alusrc = rv::link;
    evaluate(0, 100);

    // Check that the combined ALU dispatches to the correct iterative unit.
    dut.alusrc = rv::rs2;
    dut.fwdMux1 = dut.fwdMux2 = 0;
    dut.rs1 = 0xfffffffeu;
    dut.rs2 = 0xffffffffu;
    const struct {
        unsigned op;
        uint32_t result;
    } cases[] = {
        {rv::mul, 2}, {rv::mulh, 0}, {rv::mulhsu, 0xfffffffeu}, {rv::mulhu, 0xfffffffdu},
        {rv::div, 2}, {rv::divu, 0}, {rv::rem, 0}, {rv::remu, 0xfffffffeu},
    };

    for (auto entry : cases) {
        dut.aluop = entry.op;
        dut.start = 1;
        tick(dut);
        // An opposite-unit request cannot begin while the current unit is busy.
        dut.aluop = entry.op == rv::mul ? rv::div : rv::mul;
        tick(dut);
        dut.aluop = entry.op;
        for (unsigned cycle = 1; cycle < 32; ++cycle) {
            t.equal("top busy", dut.busy, 1, entry.op);
            tick(dut);
        }
        dut.start = 0;
        t.equal("top completion", dut.busy, 0, entry.op);
        evaluate(entry.result, dut.rs2);
    }
}

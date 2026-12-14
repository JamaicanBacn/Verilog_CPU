#ifndef TEST_ENCODINGS_H
#define TEST_ENCODINGS_H

#include <cstdint>

namespace rv {
// Build complete instruction words so tests exercise RTL field extraction.
constexpr uint32_t load = 0x03, op_imm = 0x13, auipc = 0x17, store = 0x23, op = 0x33;
constexpr uint32_t lui = 0x37, branch = 0x63, jalr = 0x67, jal = 0x6f;

// These values describe the decoder's internal outputs, not instruction fields.
enum AluOp {
    invalid, add, sub, mul, sll, mulh, slt, mulhsu, sltu, mulhu,
    xor_, div, srl, sra, divu, or_, rem, and_, remu, pass_b,
};
enum OperandSource { rs2, immediate, pc_immediate, link };

inline uint32_t r(unsigned funct7, unsigned funct3, unsigned rd = 1, unsigned a = 2, unsigned b = 3) {
    return funct7 << 25 | b << 20 | a << 15 | funct3 << 12 | rd << 7 | op;
}

inline uint32_t i(uint32_t opcode, unsigned funct3, int offset, unsigned rd = 1, unsigned a = 2) {
    return (static_cast<uint32_t>(offset) & 0xfff) << 20 | a << 15 | funct3 << 12 | rd << 7 | opcode;
}

inline uint32_t s(unsigned funct3, int offset, unsigned a = 2, unsigned b = 3) {
    uint32_t raw = static_cast<uint32_t>(offset) & 0xfff;
    return (raw >> 5) << 25 | b << 20 | a << 15 | funct3 << 12 | (raw & 31) << 7 | store;
}

inline uint32_t b(unsigned funct3, int offset, unsigned a = 2, unsigned b = 3) {
    // The branch format omits bit zero and places the sign bit at bit 31.
    uint32_t raw = static_cast<uint32_t>(offset) & 0x1fff;
    return (raw & 0x1000) << 19 | (raw & 0x7e0) << 20 | b << 20 | a << 15 |
           funct3 << 12 | (raw & 0x1e) << 7 | (raw & 0x800) >> 4 | branch;
}

inline uint32_t j(int offset, unsigned rd = 1) {
    uint32_t raw = static_cast<uint32_t>(offset) & 0x1fffff;
    return (raw & 0x100000) << 11 | (raw & 0x7fe) << 20 | (raw & 0x800) << 9 |
           (raw & 0xff000) | rd << 7 | jal;
}

inline uint32_t u(uint32_t opcode, uint32_t upper, unsigned rd = 1) {
    return (upper & 0xfffff000u) | rd << 7 | opcode;
}
} // namespace rv

#endif

#include "VEXMEM_reg.h"
#include "VIDEX_reg.h"
#include "VIFID_reg.h"
#include "VMEMWB_reg.h"
#include "TestSupport.h"

namespace {
template <typename Model>
void check_controls(Checks& t, Model& stage, unsigned flags, bool bubble) {
    // A bubble can carry payload bits, but it must never cause side effects.
    const unsigned controls = stage.RegisterWrite_out | stage.MemRead_out << 1 |
                              stage.MemWrite_out << 2 | stage.Branch_out << 3;
    t.equal("side effects", controls, bubble ? 0 : flags, flags);
    t.equal("bubble", stage.bubble_out, bubble, flags);
}
} // namespace

void test_ifid(Checks& t, VerilatedContext& context) {
    VIFID_reg dut(&context);
    dut.ifid_write = 1;
    dut.instruction_in = 0xa1ff3fef;
    dut.instruction_addr_in = 0xf0000004;
    dut.reset = 1;
    tick(dut);

    t.equal("reset instruction", dut.instruction_out, 0);
    t.equal("reset PC", dut.instruction_addr_out, 0);
    t.equal("reset opcode", dut.opcode, 0);
    t.equal("reset bubble", dut.bubble, 1);

    // Latch an instruction, then stall while the inputs change.
    dut.reset = 0;
    tick(dut);
    dut.ifid_write = 0;
    dut.instruction_in = 0xffffffff;
    dut.instruction_addr_in = 0;
    tick(dut);
    t.equal("latched instruction holds", dut.instruction_out, 0xa1ff3fef);
    t.equal("latched PC holds", dut.instruction_addr_out, 0xf0000004);
    t.equal("latched opcode holds", dut.opcode, 0x6f);
    t.equal("fetched instruction valid", dut.bubble, 0);

    // A flush takes priority over the stall.
    dut.reset = 1;
    tick(dut);
    t.equal("flush overrides hold", dut.bubble, 1);
    t.equal("flushed instruction clears", dut.instruction_out, 0);
}

void test_idex(Checks& t, VerilatedContext& context) {
    VIDEX_reg dut(&context);
    dut.instruction_in = 0x901ff233;
    dut.instruction_addr = 0x80001000;
    dut.rs1_data_in = 0x001133ff;
    dut.rs2_data_in = 0x8899aaff;
    dut.imm = 0xfffffabc;
    dut.rs1_addr_in = 7;
    dut.rs2_addr_in = 21;
    dut.rd_addr_in = 31;
    dut.aluop_in = 17;
    dut.alusrc_in = 2;

    auto payload = [&](bool valid) {
        t.equal("instruction", dut.instruction_out, valid ? dut.instruction_in : 0);
        t.equal("PC", dut.instruction_addr_out, valid ? dut.instruction_addr : 0);
        t.equal("opcode", dut.opcode_out, valid ? 0x33 : 0);
        t.equal("rs1 data", dut.rs1_data_out, valid ? dut.rs1_data_in : 0);
        t.equal("rs2 data", dut.rs2_data_out, valid ? dut.rs2_data_in : 0);
        t.equal("immediate", dut.imm_out, valid ? dut.imm : 0);
        t.equal("rs1 address", dut.rs1_addr_out, valid ? dut.rs1_addr_in : 0);
        t.equal("rs2 address", dut.rs2_addr_out, valid ? dut.rs2_addr_in : 0);
        t.equal("rd address", dut.rd_addr_out, valid ? dut.rd_addr_in : 0);
        t.equal("aluop", dut.aluop_out, valid ? dut.aluop_in : 0);
        t.equal("alusrc", dut.alusrc_out, valid ? dut.alusrc_in : 0);
    };

    // Walk every control-bit combination with and without a bubble.
    dut.reset = 0;
    for (unsigned flags = 0; flags < 32; ++flags) {
        dut.RegisterWrite_in = flags & 1;
        dut.MemRead_in = flags >> 1 & 1;
        dut.MemWrite_in = flags >> 2 & 1;
        dut.Branch_in = flags >> 3 & 1;
        dut.bubble_in = flags >> 4;
        tick(dut);
        payload(true);
        check_controls(t, dut, flags & 15, dut.bubble_in);
    }

    dut.reset = 1;
    dut.bubble_in = 0;
    tick(dut);
    payload(false);
    check_controls(t, dut, 15, true);
}

void test_exmem(Checks& t, VerilatedContext& context) {
    VEXMEM_reg dut(&context);
    dut.instruction_in = 0x901ff223;
    dut.Alu_output_in = 0x801a0b0c;
    dut.Alu_input2_in = 0xfedcba98;
    dut.rd_addr_in = 23;
    dut.reset = 0;

    // Carry the effective address and store data independently of write controls.
    for (unsigned flags = 0; flags < 32; ++flags) {
        dut.RegisterWrite_in = flags & 1;
        dut.MemRead_in = flags >> 1 & 1;
        dut.MemWrite_in = flags >> 2 & 1;
        dut.Branch_in = flags >> 3 & 1;
        dut.bubble_in = flags >> 4;
        tick(dut);
        t.equal("instruction", dut.instruction_out, dut.instruction_in);
        t.equal("ALU result", dut.Alu_output_out, dut.Alu_output_in);
        t.equal("store data", dut.Alu_input2_out, dut.Alu_input2_in);
        t.equal("writeback register", dut.rd_addr_out, dut.rd_addr_in);
        check_controls(t, dut, flags & 15, dut.bubble_in);
    }

    dut.reset = 1;
    dut.bubble_in = 0;
    tick(dut);
    t.equal("reset clears payload", dut.instruction_out | dut.Alu_output_out |
            dut.Alu_input2_out | dut.rd_addr_out, 0);
    check_controls(t, dut, 15, true);
}

void test_memwb(Checks& t, VerilatedContext& context) {
    VMEMWB_reg dut(&context);
    dut.Alu_output_in = 0xaf00ffff;
    dut.Memory_output_in = 0xff00afe0;
    dut.rd_addr_in = 31;
    dut.reset = 0;

    // Preserve both candidate results while suppressing writeback for bubbles.
    for (unsigned flags = 0; flags < 8; ++flags) {
        dut.RegisterWrite_in = flags & 1;
        dut.MemRead_in = flags >> 1 & 1;
        dut.bubble_in = flags >> 2;
        tick(dut);
        t.equal("ALU result", dut.Alu_output_out, dut.Alu_output_in);
        t.equal("memory data", dut.Memory_output_out, dut.Memory_output_in);
        t.equal("writeback register", dut.rd_addr_out, dut.rd_addr_in);
        t.equal("writeback control", dut.RegisterWrite_out, dut.RegisterWrite_in && !dut.bubble_in);
        t.equal("memory control", dut.MemRead_out, dut.MemRead_in && !dut.bubble_in);
        t.equal("bubble", dut.bubble_out, dut.bubble_in);
    }

    dut.reset = 1;
    dut.bubble_in = 0;
    tick(dut);
    t.equal("reset clears outputs", dut.Memory_output_out | dut.Alu_output_out |
            dut.rd_addr_out | dut.MemRead_out | dut.RegisterWrite_out, 0);
    t.equal("reset creates bubble", dut.bubble_out, 1);
}

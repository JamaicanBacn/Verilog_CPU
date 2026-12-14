#include "VALU_top.h"
#include "VBranch_decision_Unit.h"
#include "VDecodeTop.h"
#include "VProgramCounter.h"
#include "Encodings.h"
#include "SdramModel.h"
#include "TestSupport.h"

void test_integration(Checks& t, VerilatedContext& context) {
    VProgramCounter pc(&context, "pc");
    VDecodeTop decode(&context, "decode");
    VALU_top execute(&context, "execute");
    VBranch_decision_Unit branch(&context, "branch");

    pc.halt = pc.PcWrite = 0;
    pc.Src1 = 0;
    decode.write_en = 0;
    execute.start = execute.fwdMux1 = execute.fwdMux2 = 0;
    pc.reset = decode.reset = execute.reset = 1;
    tick(pc);
    tick(decode);
    tick(execute);
    pc.reset = decode.reset = execute.reset = 0;

    // Each row describes one executed instruction and its expected effects.
    const struct Step {
        uint32_t pc;
        uint32_t instruction;
        uint32_t next;
        uint32_t value;
        bool writeback;
    } program[] = {
        {0,  rv::i(rv::op_imm, 0, -7, 1, 0), 4, 0xfffffff9u, true},
        {4,  rv::i(rv::op_imm, 0, 11, 2, 0), 8, 11, true},
        {8,  rv::r(0, 0, 3, 1, 2), 12, 4, true},
        {12, rv::b(0, 12, 3, 2), 16, 0, false},
        {16, rv::b(1, 8, 3, 2), 24, 0, false},
        {24, rv::j(8, 4), 32, 28, true},
        {32, rv::i(rv::op_imm, 0, 49, 5, 0), 36, 49, true},
        {36, rv::i(rv::jalr, 0, 0, 6, 5), 48, 40, true},
        {48, rv::u(rv::auipc, 0x1000, 7), 52, 0x1030, true},
        {52, rv::u(rv::lui, 0x7ffff000, 8), 56, 0x7ffff000, true},
        {56, rv::r(1, 0, 9, 3, 2), 60, 44, true},
        {60, rv::s(2, -48, 7, 9), 64, 0, false},
        {64, rv::i(rv::load, 2, -48, 10, 7), 68, 44, true},
        {68, rv::j(-20, 0), 48, 72, true},
    };

    // The testbench wires the standalone blocks through their public ports.
    // The CPU_top suite separately exercises the synthesizable wiring.
    SdramModel memory(t, context);
    memory.step();
    memory.dut.reset = 0;
    if (!memory.ready()) return;

    for (auto step : program) {
        t.equal("fetch PC", pc.PC_output, step.pc, step.pc);
        decode.instruction_in = step.instruction;
        decode.eval();
        t.equal("valid instruction", decode.bubble_out, 0, step.pc);
        t.equal("register-write control", decode.regwrite_out, step.writeback, step.pc);

        // Allow time for the iterative multiply as well as one-cycle ALU operations.
        execute.aluop = decode.aluop;
        execute.alusrc = decode.alusrc;
        execute.pc = pc.PC_output;
        execute.rs1 = decode.rs1_data_out;
        execute.rs2 = decode.rs2_data_out;
        execute.imm = decode.Imm_out;
        execute.start = 1;
        tick(execute);
        execute.start = 0;
        for (unsigned cycle = 0; cycle < 40 && execute.busy; ++cycle)
            tick(execute);
        t.equal("ALU available before writeback", execute.busy, 0, step.pc);

        branch.instruction_in = decode.instruction_out;
        branch.instruction_addr = pc.PC_output;
        branch.input1 = decode.rs1_data_out;
        branch.input2 = decode.rs2_data_out;
        branch.branch_in = decode.branch_out;
        branch.eval();
        if (decode.memwrite_out || decode.memread_out)
            t.equal("effective memory address", execute.ALU_output, 0x1000, step.pc);
        if (decode.memwrite_out)
            memory.access(true, execute.ALU_output, execute.store_data);

        if (decode.regwrite_out) {
            decode.write_en = 1;
            decode.writeAddr = decode.rd_addr_out;
            decode.writeData = decode.memread_out ? memory.access(false, execute.ALU_output) : execute.ALU_output;
            t.equal("writeback result", decode.writeData, step.value, step.pc);
            tick(decode);
            decode.write_en = 0;
        }

        pc.PcWrite = branch.branch_out;
        pc.Src1 = branch.branch_destination;
        tick(pc);
        t.equal("next PC", pc.PC_output, step.next, step.pc);
    }

    // Read the registers through decode after the last jump and load.
    decode.instruction_in = rv::r(0, 0, 0, 0, 10);
    decode.eval();
    t.equal("JAL x0 discards its link", decode.rs1_data_out, 0);
    t.equal("loaded word reached register file", decode.rs2_data_out, 44);
}

#include "TestSupport.h"
#include <string_view>

void test_pc(Checks&, VerilatedContext&);
void test_btb(Checks&, VerilatedContext&);
void test_decoder(Checks&, VerilatedContext&);
void test_decode_top(Checks&, VerilatedContext&);
void test_regs(Checks&, VerilatedContext&);
void test_immediates(Checks&, VerilatedContext&);
void test_basic_alu(Checks&, VerilatedContext&);
void test_alu_top(Checks&, VerilatedContext&);
void test_multiply(Checks&, VerilatedContext&);
void test_divide(Checks&, VerilatedContext&);
void test_branch(Checks&, VerilatedContext&);
void test_forward(Checks&, VerilatedContext&);
void test_hazard(Checks&, VerilatedContext&);
void test_ifid(Checks&, VerilatedContext&);
void test_idex(Checks&, VerilatedContext&);
void test_exmem(Checks&, VerilatedContext&);
void test_memwb(Checks&, VerilatedContext&);
void test_memory_pins(Checks&, VerilatedContext&);
void test_integration(Checks&, VerilatedContext&);
void test_cpu_top(Checks&, VerilatedContext&);
void test_cpu_rom_top(Checks&, VerilatedContext&);
void test_machine_trap(Checks&, VerilatedContext&);
void test_rvfi(Checks&, VerilatedContext&);

void test_gpio(Checks&, VerilatedContext&);
void test_bus(Checks&, VerilatedContext&);

void test_uart_boot(Checks&, VerilatedContext&);
void test_uart(Checks&, VerilatedContext&);

int main(int argc, char** argv) {
    // Make uses the same names for individual test targets.
    const struct Suite {
        const char* name;
        void (*run)(Checks&, VerilatedContext&);
    } suites[] = {
        {"ProgramCounter", test_pc},
        {"BTB", test_btb},

        {"InstructionDecoder", test_decoder},
        {"DecodeTop", test_decode_top},
        {"RegFile", test_regs},
        {"ImmGen", test_immediates},

        {"Basic_ALU", test_basic_alu},
        {"ALU_top", test_alu_top},
        {"MultiplicationUnit", test_multiply},
        {"DivisionUnit", test_divide},

        {"Branch_decision_Unit", test_branch},
        {"ForwardingUnit", test_forward},
        {"HarzardDetection_Control", test_hazard},

        {"IFID_reg", test_ifid},
        {"IDEX_reg", test_idex},
        {"EXMEM_reg", test_exmem},
        {"MEMWB_reg", test_memwb},

        {"Memory_Controller", test_memory_pins},
        {"Integration", test_integration},
        {"CPU_top", test_cpu_top},
        {"CPU_rom_top", test_cpu_rom_top},
        {"MachineTrap", test_machine_trap},
        {"RVFI", test_rvfi},
        {"Gpio", test_gpio},
        {"SystemBus", test_bus},
        {"Uart", test_uart},
        {"UartBoot", test_uart_boot},
    };

    if (argc > 2) {
        std::cerr << "Usage: regression [suite]\n";
        return 2;
    }

    bool matched = false;
    bool passed = true;
    VerilatedContext context;
    context.threads(1);

    // Run every selected suite even if an earlier suite reports a failure.
    for (const auto& suite : suites) {
        if (argc == 2 && std::string_view(argv[1]) != suite.name) continue;
        matched = true;
        Checks checks(suite.name);
        suite.run(checks, context);
        passed = checks.report() && passed;
    }

    if (!matched) {
        std::cerr << "Unknown suite: " << argv[1] << '\n';
        return 2;
    }
    return passed ? 0 : 1;
}

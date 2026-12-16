#include "CpuBoard.h"
#include "VBoardTop.h"
#include <string>

int main() {
    VerilatedContext context;
    context.threads(1);
    Checks t("BoardBoot");
    CpuBoard<VBoardTop> board(t, context);
    auto& dut = board.dut;
    dut.uart_rx = 1;
    dut.reset_btn = 0;
    dut.sys_clk = 0;
    dut.IO_sdram_dq = 0;
    dut.eval();

    // Boot from power-on initialization, then use the actual reset button.
    for (unsigned press : {0u, 1u}) {
        dut.key_btn = press;
        if (press) {
            dut.reset_btn = 1;
            for (int i = 0; i < 16; ++i) board.step();
            t.equal("reset clears status", dut.led, 63);
            dut.reset_btn = 0;
        }
        board.step(); // Clock the UART into its idle state during reset.
        board.transfers.clear();
        std::string expected = press ? "MD32 SDRAM OK KEY2=1\r\n" : "MD32 SDRAM OK KEY2=0\r\n";
        for (unsigned char c : expected) {
            unsigned wait = 0;
            while (dut.uart_tx && ++wait < 100000) board.step();
            t.equal("start bit", dut.uart_tx, 0);
            if (dut.uart_tx) return 1;
            for (int i = 0; i < 117; ++i) board.step();
            for (int bit = 0; bit <= 8; ++bit) {
                for (int i = 0; i < 234; ++i) board.step();
                t.equal("UART data and stop", dut.uart_tx, ((256u + c) >> bit) & 1);
            }
        }
        for (int i = 0; i < 2000; ++i) board.step();
        bool exited = false;
        for (auto& transfer : board.transfers)
            if (transfer.write && transfer.address == 0x7ffffc && transfer.value == 0)
                exited = true;
        t.equal("firmware returned zero", exited, true);
        t.equal("active-low GPIO", dut.led & 1, !press);
        t.equal("init, running, retire, TX and no fault", dut.led & 62, 32);
    }
    return t.report() ? 0 : 1;
}

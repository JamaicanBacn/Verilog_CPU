# RV32 CPU with SDRAM

This repository contains a 32-bit, little-endian RISC-V core and a controller for the Tang Nano 20K's 8 MiB SDRAM. The synthesizable entry point is [`CPU_top`](Single_Cycle/src/CPU/CPU_top.v). It uses the existing fetch, decode, execute, memory and writeback blocks. One instruction moves through those stages at a time, and instruction fetch and data accesses share the SDRAM interface.

## Current features

| Feature | Behavior |
| --- | --- |
| Boot and fetch | A host or the onboard ROM loader streams instruction words into SDRAM at byte address zero. The program counter starts there, advances by four, and takes resolved branch and jump targets. |
| Registers and decode | The register file has 32 integer registers, two read ports and one write port. `x0` is hardwired to zero. Decode extracts register fields and reconstructs immediates from their instruction formats. |
| Integer execute | Supports `ADD`, `SUB`, `SLT`, `SLTU`, `SLL`, `SRL`, `SRA`, `XOR`, `OR` and `AND`, their applicable immediate forms, and `LUI` and `AUIPC`. |
| Multiply and divide | The iterative units support `MUL`, `MULH`, `MULHSU`, `MULHU`, `DIV`, `DIVU`, `REM` and `REMU`. They handle divide by zero and signed division overflow. |
| Control flow | Supports `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`, `JAL` and `JALR`. Jump instructions can write the link address. The core requires four-byte instruction alignment. |
| Loads and stores | Implements `LB`, `LBU`, `LH`, `LHU`, `LW`, `SB`, `SH` and `SW`. Addresses are byte offsets in SDRAM. Stores use byte masks to preserve neighboring bytes. |
| SDRAM | The controller initializes the chip, schedules refreshes, and issues single-word reads and writes with CAS latency two. The pin wrapper uses the opposite phase of the system clock for SDRAM command sampling. |
| Fault indication | Unsupported instructions, misaligned memory or control-flow accesses, and out-of-range SDRAM accesses assert `fault` and stop instruction execution until reset. SDRAM refresh continues. |
| Standalone pipeline control | The branch target buffer, forwarding unit and hazard detector have unit tests. The top resolves branches and completes writeback before fetching the next instruction, so it does not need prediction or forwarding. |

The core currently targets bare-metal programs using this instruction subset. Running Linux will require a platform and privileged architecture, including trap handling and the other features required by the chosen kernel configuration.

## Boot interface

Use [`CPU_rom_top`](Single_Cycle/src/CPU/CPU_rom_top.v) to boot automatically after reset. It connects [`BootRom`](Single_Cycle/src/CPU/Control/BootRom.v) to the CPU's boot inputs. The eight-word program writes and reads back `42` at `0x100`, then writes `42` to `0x104` as a success signature. If the readback fails, the program raises `fault` by executing an illegal instruction.

Use `CPU_top` to supply an image through the boot port.

1. Assert `reset` through a rising edge of `sys_clk` and release it in sync with that clock. The controller initializes SDRAM before asserting `boot_ready`. The default system clock is 27 MHz.
2. Present each 32-bit image word on `boot_data` with `boot_valid` high. A word is accepted on a rising edge when `boot_ready` is high. Hold the word stable while waiting. The loader increments its address by four after each completed SDRAM write.
3. After the final word, drive `boot_valid` low and assert `boot_start` on a rising edge with `boot_ready` high. The core then fetches at address zero.

The `O_sdram_*` and `IO_sdram_dq` ports connect to the SDRAM device. A board design supplies the clock, reset, and pin and timing constraints.

## Run the tests

Use GNU Make, a C++17 compiler and a Verilator version with `--pins-inout-enables`. The regression was developed with Verilator 5.032.

```sh
make -C Single_Cycle/src -j4 lint test
make -C Single_Cycle/src CPU_top
make -C Single_Cycle/src CPU_rom_top
```

The CPU-top test uploads a small RISC-V program through the boot port and then runs it against a pin-level SDRAM model. It checks each load and store size, byte masks, a copy across an SDRAM row boundary, branches, jumps, multiply and divide, and the error paths. A success word written into SDRAM is the completion marker. The existing unit tests exercise the individual blocks and SDRAM timing sequences.

The ROM boot test starts the CPU using only clock and reset, then observes a fresh write of `42` to SDRAM address `0x104` on both the initial boot and a second boot after reset.

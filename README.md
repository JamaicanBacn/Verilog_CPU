# RV32 CPU with SDRAM

This repository contains a 32-bit, little-endian RISC-V core and a controller for the Tang Nano 20K's 8 MiB SDRAM. One instruction moves through fetch, decode, execute, memory and writeback at a time. Separate instruction and data ports share a system bus connected to SDRAM and a memory-mapped UART.

[Follow the boot and trap logic line by line](docs/MD32-walkthrough.md) or inspect the [physical 8 MiB SDRAM test and captured results](FPGA_Projects/Gowin/tang_nano_20k/SDRAM-test.md).

## Packages and setup for Debian WSL

Use Debian 13 x86-64. Run the package commands as root and the Make
commands as your regular Debian user from the repository root. To open a
root shell without a Debian password, run `wsl -d Debian -u root` in
PowerShell. Run `exit` when the package installation finishes.

```sh
apt-get update
apt-get install -y --no-install-recommends ca-certificates git gettext-base \
    build-essential make g++ pkg-config python3 verilator \
    gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf \
    device-tree-compiler libboost-regex-dev libboost-system-dev \
    yosys z3 cvc5
```

| Packages | Purpose |
| --- | --- |
| `ca-certificates`, `git`, `gettext-base` | HTTPS downloads, pinned source checkouts and Git submodule support |
| `build-essential`, `make`, `g++`, `pkg-config`, `python3`, `verilator` | Native build tools, simulator generation and test scripts |
| `gcc-riscv64-unknown-elf`, `binutils-riscv64-unknown-elf` | Assemble, link and inspect RV32 bare-metal programs using the ILP32 ABI |
| `device-tree-compiler`, `libboost-regex-dev`, `libboost-system-dev` | Spike build dependencies |
| `yosys`, `z3`, `cvc5` | RTL synthesis, Yosys SMTBMC and two independent solvers for the MS4 formal checks |

### Reference models and downloaded tools

```sh
make architecture-setup
make spike-setup
make formal-setup
make -j4 spike-test
make -j4 architecture-test
```

The setup targets download into `~/.local/share/md32`. The first
Spike build compiles many instruction handlers, including extensions MD32
does not implement. Set `JOBS=8 make spike-setup` to use eight build jobs.

| Setup target | Installed components |
| --- | --- |
| [architecture-setup](verification/architecture/setup.py) | ACT4 revision `718c33f2`, uv 0.13.16, Sail RISC-V 0.17.1, xPack RISC-V GCC 15.2.0-1 and the [locked ACT Python environment](https://github.com/riscv/riscv-arch-test/blob/718c33f2b536fd35c3b4096c294e84c96cad48d0/uv.lock) |
| [spike-setup](verification/spike/setup.sh) | Spike revision `129eaa19` with Berkeley SoftFloat 3 revision `afdc157e`, native libraries and headers. Run `~/.local/share/md32/spike/bin/spike --help` directly. |
| [formal-setup](verification/formal/setup.sh) | SymbiYosys v0.52 in `~/.local/bin` and RISC-V Formal revision `c992aa61`. Runs the setup proofs with Z3 and cvc5. |

### Phase 3 milestone 4 — formal toolchain

On an existing Debian installation, run these commands from PowerShell
in the repository root. The first command installs the system packages.
The second installs the pinned tools as your normal WSL user and tests them.

```powershell
wsl -d Debian -u root -- make formal-packages
wsl -d Debian -- make formal-setup
```

Run `make formal-test` in Debian to repeat the proofs offline. Both
solvers check the MD32 ADD result against RISC-V Formal and check x0,
reset and writes on both register-file read ports. See the
[formal setup guide](verification/formal/README.md) for package versions,
paths and proof scope. The formal checks run separately from `make test-all`.

The ACT environment contains `act`, `annotated-doc`, `annotated-types`,
`attrs`, `covergroupgen`, `ctpgen`, `jsonschema`, `jsonschema-specifications`,
`markdown-it-py`, `mdurl`, `nodeenv`, `pydantic`, `pydantic_core`,
`Pygments`, `pyjson5`, `pyright`, `referencing`, `rich`, `riscv-udb`,
`rpds-py`, `ruamel.yaml`, `ruff`, `shellingham`, `testgen`, `typer`,
`typing-inspection`, `typing_extensions` and `z3-solver`. The setup
target installs these automatically with uv.

On the original Debian 13.5 installation, APT also installed `bzip2`,
`dpkg-dev`, `icu-devtools`, `libboost-regex1.83-dev`, `libboost-regex1.83.0`,
`libboost-system1.83-dev`, `libboost-system1.83.0`, `libboost1.83-dev`,
`libdpkg-perl`, `libfdt1`, `libicu-dev`, `libicu76`, `libpkgconf3`,
`libyaml-0-2`, `patch`, `pkgconf`, `pkgconf-bin` and `xz-utils`, and
upgraded `liblzma5`. APT resolves these dependencies for your Debian release.

### What the Spike check proves

[The smoke program](verification/spike/smoke.S) runs the same ELF on Spike
and Verilated MD32 with 8 MiB of memory at zero. It checks that 6 × 7
survives an `mscratch` round trip, executes `fence.i` and reports status
through Spike's `tohost` and MD32's exit word. The script also checks
Spike's commit log for x7 = 42. For instruction-by-instruction checks, use
[the differential runner](#differential-testing-with-spike).

## RTL top modules

Start with [CPUCore](MD32_CPU/src/CPU/Top/CPUCore.v) for the processor, the [pipeline guide](MD32_CPU/src/CPU/Pipeline/README.md) for instruction timing, or [SoC](MD32_CPU/src/SoC) for boot, memory and peripherals.

| Module | Role |
| --- | --- |
| [`CPUCore`](MD32_CPU/src/CPU/Top/CPUCore.v) | Board-independent CPU with separate instruction and data ports and a configurable reset vector. |
| [`Pipeline`](MD32_CPU/src/CPU/Pipeline/Pipeline.v) | Connects the five stages, pipeline registers, hazard detector and forwarding unit. |
| [`PipelineController`](MD32_CPU/src/CPU/Pipeline/PipelineController.v) | Controls stage readiness, stalls, EX redirects and outstanding bus requests. |
| [`CPUTop`](MD32_CPU/src/SoC/CPUTop.v) | CPU, system bus, UART and SDRAM controller with a host boot port. |
| [`CPURomTop`](MD32_CPU/src/SoC/CPURomTop.v) | CPU and SDRAM controller that boot from the onboard program. |
| [`DecodeStage`](MD32_CPU/src/CPU/Pipeline/Decode/DecodeStage.v) | Connects instruction decode, immediate generation, and the integer register file. |
| [`ExecuteStage`](MD32_CPU/src/CPU/Pipeline/Execute/ExecuteStage.v) | Connects operand selection to the integer ALU and the multiply and divide units. |
| [`MemoryController`](MD32_CPU/src/SoC/MemoryController.sv) | Connects the SDRAM controller to the board pins. |

## Current features

| Feature | Behavior |
| --- | --- |
| Boot and fetch | A host or the onboard ROM loader streams instruction words into SDRAM at local offset zero. The program counter starts at `RAM_BASE`, advances by four, and takes resolved branch and jump targets. |
| Registers and decode | The register file has 32 integer registers, two read ports and one write port. `x0` is hardwired to zero. Decode extracts register fields and reconstructs immediates from their instruction formats. |
| Integer execute | Supports `ADD`, `SUB`, `SLT`, `SLTU`, `SLL`, `SRL`, `SRA`, `XOR`, `OR` and `AND`, their applicable immediate forms, and `LUI` and `AUIPC`. |
| Multiply and divide | The iterative units support `MUL`, `MULH`, `MULHSU`, `MULHU`, `DIV`, `DIVU`, `REM` and `REMU`. They handle divide by zero and signed division overflow. |
| Memory ordering | `FENCE` and `FENCE.I` retire after earlier accesses finish. Fetch reads SDRAM directly, so later instructions see any completed writes to code. |
| Control flow | Supports `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`, `JAL` and `JALR`. Jump instructions can write the link address. The core requires four-byte instruction alignment. |
| Loads and stores | Implements `LB`, `LBU`, `LH`, `LHU`, `LW`, `SB`, `SH` and `SW`. The bus translates physical byte addresses to device offsets. Stores use byte masks to preserve neighboring bytes. |
| SDRAM | The controller initializes the chip, schedules refreshes, and issues single-word reads and writes with CAS latency two. The pin wrapper uses the opposite phase of the system clock for SDRAM command sampling. |
| Machine-mode traps | `ECALL`, `EBREAK`, illegal instructions, misaligned targets and data accesses, and instruction or data access faults enter the software handler. `MRET` returns to the saved PC. |
| Fault indication | A failed SDRAM upload or an invalid internal CPU state asserts `fault` until reset. SDRAM refresh continues. |
| Pipeline control | Sequential fetch overlaps execution. Taken branches and jumps redirect in EX and flush younger instructions. The core forwards operands and discards stale fetch responses. The BTB is tested separately. |

The current bare-metal target is RV32IM with `Zicsr` and `Zifencei` in machine mode. Linux with virtual memory needs additional CPU and platform features, including atomics, supervisor and user modes, interrupts, and Sv32 address translation.

## Phase 4.5 throughput

Run `make -j4 ipc-test` from the repository root with the differential toolchain installed.
CI and `make test-all` run the same test. Each stream contains 4,096 instructions.
Spike checks every retirement. The test checks the PC and requires exactly one clock
between each pair of retirements inside the stream, excluding startup and exit.

| Stream | One-clock intervals | Steady-state IPC |
| --- | ---: | ---: |
| Independent ADDI | 4,095 / 4,095 | 1.00 |
| Independent ADD | 4,095 / 4,095 | 1.00 |
| ADDI using the previous result | 4,095 / 4,095 | 1.00 |

The independent ADDI baseline at `fecf479` took two clocks per retirement.
Single-cycle EX and overlapping fetch transfers remove both sources of bubbles.
These measurements assume a ready bus and one-clock instruction responses.
SDRAM waits, data accesses, redirects, system operations and multiply/divide
can lower application throughput. The FPGA timing build checks the clock period
separately from this simulation.

## RTL constants

The headers under `MD32_CPU/src/Macros` group constants by the hardware that uses them. State-machine states and values derived from the local logic stay with their modules. The [datasheet and specification index](docs/datasheets/README.md) lists the local PDFs and the pages that explain these constants.

| Folder | Contents and users |
| --- | --- |
| [`ISA`](MD32_CPU/src/Macros/ISA) | RISC-V opcodes and function fields used by decode, branch, and memory access logic. `MachineMode.vh` defines machine CSR addresses, field positions, and exception codes for `MachineTrap`. |
| [`Datapath`](MD32_CPU/src/Macros/Datapath) | Internal ALU and forwarding selectors, multiply and divide step counts, and branch target buffer geometry. |
| [`Platform`](MD32_CPU/src/Macros/Platform) | The Tang Nano 20K clock, shared memory-port byte lanes, and EM638325 SDRAM commands, geometry, and timings. |
| [`Boot`](MD32_CPU/src/Macros/Boot) | The SDRAM smoke-test program words used by `BootRom`, with the assembly instruction beside each word. |

## System bus, UART and GPIO

[`SystemBus`](MD32_CPU/src/SoC/SystemBus.sv) keeps one outstanding transaction. It can accept a replacement on the edge that consumes the previous response. On contention it alternates between instruction and data requests. Hold each request and its byte address, data and write strobes stable until `valid && ready` on a rising edge. Targets return a separate response starting no earlier than the following cycle and hold it until accepted. Reset cancels pending transfers on both sides.

| Default physical range | Target |
| --- | --- |
| `0x00000000–0x007FFFFF` | 8 MiB SDRAM, executable |
| `0x10000000` | UART DATA, read or write the low byte |
| `0x10000004` | UART STATUS, read only |
| `0x10001000` | GPIO output, low six bits |
| `0x10001004` | GPIO synchronized inputs, read only |
| `0x10001008` | GPIO direction, one selects software LED control |

`CPUTop` parameters `RAM_BASE` and `UART_BASE` relocate the windows. GPIO follows UART at offset `0x1000`. Keep the RAM and peripheral windows word aligned and disjoint. The first fetch uses `RAM_BASE` and the loader always writes local SDRAM offset zero. Link uploaded programs for the selected base. The built-in ROM smoke test uses the default map. Unmapped accesses and fetches from the UART raise access faults.

[`Uart`](MD32_CPU/src/SoC/Uart.sv) uses 8N1, least significant bit first. The divisor rounds to the nearest clock count (234 at 27 MHz and the default `UART_BAUD` of 115200). Connect `uart_tx` and `uart_rx` at the board wrapper and tie unused RX high.

- STATUS bits 0 through 3 report TX ready, RX valid, overrun and framing error respectively.
- A DATA write waits until TX is ready. Use a byte or word store at offset zero. Writes without lane zero, writes to STATUS and accesses at other offsets return an error.
- Reading DATA returns the oldest buffered byte or zero if empty and clears RX valid and both error flags. Check RX valid to distinguish a received zero. The one-byte buffer drops additional bytes on overrun and discards frames with a bad stop bit.

## Boot interface

Use `CPURomTop` to boot automatically after reset. It connects [`BootRom`](MD32_CPU/src/SoC/BootRom.v) to the CPU's boot inputs. The eight-word program writes and reads back `42` at `0x100`, then writes `42` to `0x104` as a success signature. If the readback fails, the program loops without writing the signature.

Use `CPUTop` to supply an image through the boot port. Its [`BootLoader`](MD32_CPU/src/SoC/BootLoader.v) writes the image to SDRAM and waits for each write response. After accepting the start command, it hands the SDRAM port to the CPU so the first instruction fetch can proceed.

1. Assert `reset` through a rising edge of `sys_clk` and release it in sync with that clock. The controller initializes SDRAM before asserting `boot_ready`. The default system clock is 27 MHz.
2. Present each 32-bit image word on `boot_data` with `boot_valid` high. A word is accepted on a rising edge when `boot_ready` is high. Hold the word stable while waiting. The loader increments its address by four after each completed SDRAM write.
3. After the final word, drive `boot_valid` low and assert `boot_start` on a rising edge with `boot_ready` high. The core then fetches at `RAM_BASE` (zero by default).

The `O_sdram_*` and `IO_sdram_dq` ports connect to the SDRAM device. A board design supplies the clock, reset, and pin and timing constraints.

## Machine-mode traps

[`MachineTrap`](MD32_CPU/src/CPU/Privileged/MachineTrap.v) handles trap entry, `MRET`, `WFI`, and the six register and immediate CSR instructions. `WFI` retires immediately on this hart. [`MemoryAccess`](MD32_CPU/src/CPU/Pipeline/Memory/MemoryAccess.v) handles load extension, store byte masks, and alignment checks.

| CSR | Address | Role |
| --- | --- | --- |
| `mstatus` | `0x300` | Tracks the current and saved machine interrupt-enable bits (`MIE` and `MPIE`). `MPP` reads as machine mode. |
| `misa` | `0x301` | Reports fixed RV32IM support. |
| `mtvec` | `0x305` | Holds the four-byte-aligned handler address. This implementation uses direct mode. |
| `mscratch` | `0x340` | Holds a value chosen by machine-mode software, such as a handler context pointer. |
| `mepc` | `0x341` | Saves the faulting instruction PC. Software can write a new return address. |
| `mcause` | `0x342` | Records the reason for the trap. An `ECALL` from machine mode records `11`. |
| `mtval` | `0x343` | Records the faulting address or illegal instruction bits when applicable. |
| `mcycle` / `mcycleh` | `0xb00` / `0xb80` | Hold the low and high halves of the cycle counter. |
| `minstret` / `minstreth` | `0xb02` / `0xb82` | Hold the low and high halves of the retired-instruction counter. Faulting instructions do not retire. |
| `mcountinhibit` | `0x320` | Lets machine-mode software stop the cycle and retirement counters independently. |

Set `mtvec` during startup. On trap entry, the CPU saves `MIE` in `MPIE`, clears `MIE`, and jumps to the handler. The handler can inspect `mcause`, `mepc`, and `mtval` before choosing where to resume. To continue after an `ECALL`, advance `mepc` by four and execute `MRET`. That restores `MIE` from `MPIE` and resumes at `mepc`.

## Tang Nano 20K FPGA

Open [MD32.gprj](FPGA_Projects/Gowin/tang_nano_20k/build/MD32.gprj) in Gowin IDE. See the [Gowin project and bring-up instructions](FPGA_Projects/Gowin/tang_nano_20k/README.md). From Debian WSL run `make board-test` for the simulated board or `make fpga PROGRAM=board` for the diagnostic bitstream.

## Run bare-metal C

In Debian WSL or Linux, install the [software dependencies](software/README.md) and run these commands from the repository root.

```sh
make -j4 run
make run PROGRAM=fibonacci
make -j4 software-test
make -j4 test
```

The runner uploads compiled C through the host boot port and samples UART TX. The root `test` target runs RTL lint, hardware tests and the software regression. GitHub Actions runs the hardware and software jobs on pushes and pull requests.

## Run the tests

All Verilator testbench sources are in [TestBenches/src](MD32_CPU/src/TestBenches/src).
Shared headers live in [TestBenches/include](MD32_CPU/src/TestBenches/include).
`Regression.cpp` runs the CPU suites. `BoardTest.cpp` has its own entry point
and builds separately with the Gowin board model.

Use GNU Make, a C++17 compiler and a Verilator version with `--pins-inout-enables`. The regression was developed with Verilator 5.032.

### Full RTL regression

Run from the repository root in Linux or WSL.

```sh
make -C MD32_CPU/src -j4 lint test
```

From PowerShell, start the same command in Debian WSL.

```powershell
wsl -d Debian -- make -C MD32_CPU/src -j4 lint test
```

### Phase 3 milestone 1

From the repository root in Debian WSL, run `make architecture-setup` once,
then `make -j4 architecture-test` after RTL changes. From PowerShell prefix
each command with `wsl -d Debian --`. See [architecture verification](verification/architecture/README.md)
for the tool versions, test flow and limits. This suite runs separately from `make test`.

### Phase 3 milestone 2 — RVFI monitor

Run `make -C MD32_CPU/src -j4 RVFI` for the [monitor and CPU tests](MD32_CPU/src/TestBenches/src/RVFI.cpp).
The normal RTL regression also runs this suite. The Makefile enables
`MD32_RVFI` on the standalone Verilator CPUCore model only. The board
models and FPGA build keep their original interfaces.

Sample [the monitor](MD32_CPU/src/Verification/RVFI_Monitor.v) after the rising
edge when `rvfi_valid` is high. Each successful instruction or synchronous
trap gets one order number, starting at zero. A fetch fault reports the
faulting PC and a zero instruction word. The first handler record sets
`rvfi_intr`. Memory addresses use the aligned word base and byte masks
select the active lanes. Failed accesses report a trap with zero masks.
The pipeline carries instruction PCs and operands to retirement. The monitor
tracks one outstanding data request. It does not implement optional CSR or bus-fault trace channels.

### Differential testing with Spike

Run these from the repository root in Debian after `make spike-setup`.

```sh
make -j4 differential-test
make -j4 ipc-test
make differential IMAGE=software/build/fibonacci.elf MAX_CYCLES=1000000
# Requires make architecture-setup as well
make -j4 differential-architecture-test
```

The [runner](verification/differential/src/Runner.cpp) loads a zero-based ELF
or flat binary into two independent 8 MiB RAMs. It clocks the Verilated
CPUCore and steps [Spike](verification/differential/src/SpikeReference.cpp)
once for each valid RVFI record. The [comparator](verification/differential/src/Comparator.cpp)
checks the instruction, PC transition, source values, register write, trap
flags, privilege, memory address, masks and active data bytes. A mismatch
prints the field, both values and up to 16 preceding instructions.

The runner models single-cycle bus responses and an always-ready transmit
UART. Run `make test` for board, GPIO and SDRAM timing checks. Machine
cycle reads include elapsed RTL clocks. CSR effects are observable through
register reads and control flow. Internal CSR state is not compared directly.
The Spike adapter uses the commit log format pinned by `make spike-setup`.

A full-word write to `0x007ffffc` ends execution after the store matches.
The host returns 0 for guest success, 1 for nonzero guest status, 124 for
timeout and 125 for mismatches or runner errors. Both differential suites
run separately from `make test`. CI runs `differential-test` on pushes
and pull requests. The ACT4 comparison remains a separate local target.

### Phase 3 milestone 3 — randomized differential verification

Run `make spike-setup` once in Debian with the packages listed above.
The [generator](verification/differential/generate.py) combines directed
edge cases with seeded RV32IM arithmetic, CSR operations, loads, stores,
branches and subroutine calls. Some instructions deliberately consume
the previous result. All code runs on the Verilated core and Spike with
independent memories. No FPGA or new Python packages are required.

From the repository root, choose a run size or replay one seed.

```sh
make -j4 random-test
make -j4 random-test SEED=12345
make -j4 random-test SEED=12345 ACCEPT=0 FETCH=1 LOAD=1 STORE=1
make -j4 coverage
make -j4 replay-test
make -j4 stress-test
```

| Setting | Default | Meaning |
| --- | --- | --- |
| `SEED` | 32 for random and stress, 0 for coverage | First unsigned 32-bit seed. An explicit seed selects one quick run. Stress always runs 100 consecutive seeds with wraparound. |
| `BLOCKS` | 512 quick, 10000 stress | Number of generated blocks per seed, from 9 to 50000. Some blocks contain several instructions. |
| `ACCEPT` | 20 | Maximum extra cycles before accepting a request, starting at zero. The runner checks that stalled requests stay stable. |
| `FETCH`, `LOAD`, `STORE` | 10, 100, 100 | Maximum response latencies in clocks, each starting at one. Error responses use the same delays. |
| `MAX_CYCLES` | 10000000 | Clock limit per seed. The driver also applies a 120-second timeout per subprocess. |

Quick runs use four seeds unless one is selected. Each program takes
nine deliberately placed traps in randomized order, including loads,
stores and instruction fetches to unmapped addresses. Its handler reads
`mcause` and resumes through `mret`. Each cause must occur exactly once.

**Reading the report.** Open `MD32_CPU/src/obj_dir/ms3/<target>.json`.
The [coverage checker](verification/differential/functional.py) counts
only executed records that matched Spike. It requires all 57 supported
instruction types, nine synchronous exception causes, both outcomes for
six branches, all four read and write lanes, seven dependency patterns,
eight arithmetic boundary cases and all 32 register numbers in each
operand position. Destination x0 means a discarded write. These are
functional coverage goals for the current core. They do not measure RTL
line coverage or prove correctness for every possible input.

**Replaying a failure.** Each failed seed gets its own `failure-*` directory
under `obj_dir/ms3`. Run the command in `replay.txt` from the repository
root. The directory preserves settings, assembly, build products, matched
records and the diagnostic log. A comparison mismatch includes both RVFI
snapshots and up to 16 preceding matching instructions. Append `WAVE=1`
to the replay command for a separate VCD-enabled build. A successful
replay writes `seed-<seed>.vcd` under `obj_dir/ms3`. A failed replay
keeps `trace.vcd` in its failure directory. Large runs can produce large
waveforms, so tracing is limited to one seed.

CI runs the four MS3 targets on pushes and pull requests and retains
reports and failure files in the `md32-ms3` artifact for 14 days.
For the full local suite, also run `make architecture-setup` once and
then `make -j4 test-all`. This includes both ACT4 paths and board
simulation. It does not program a physical board.

### Individual suites

Replace `MachineTrap` with any Make target in the table. From PowerShell, prefix the command with `wsl -d Debian --`.

```sh
make -C MD32_CPU/src -j4 MachineTrap
```

| Make target | What it checks |
| --- | --- |
| `random-test` (repository root) | Compares generated RV32 programs with Spike under seeded request and response stalls. |
| `coverage` (repository root) | Runs a fresh randomized sample and checks functional coverage from matching RVFI records. |
| `replay-test` (repository root) | Forces two identical timeouts, checks the saved failure files and compares fast and delayed bus runs. |
| `stress-test` (repository root) | Requires 100 distinct seeds, at least one million matching records and every required coverage bin. |
| `test-all` (repository root) | Runs lint, RTL, software, board simulation, Spike, both ACT4 runners and randomized verification including stress. |
| `differential` (repository root) | Builds the Spike comparator. Supply `IMAGE=path/to/file.elf` or a flat `.bin` to run one program. |
| `ipc-test` (repository root) | Requires 4,095 consecutive one-clock RVFI intervals for each 4,096-instruction ADD, ADDI and dependent ADDI stream, with Spike checking results. |
| `differential-test` (repository root) | Checks mismatch detection and compares C programs, directed traps and seeded instructions against Spike one RVFI record at a time. |
| `differential-architecture-test` (repository root) | Runs all 54 configured ACT4 programs with simultaneous MD32 and Spike comparison. |
| `spike-test` (repository root) | Runs one shared RV32 ELF on Spike and MD32, verifies Spike commit logging and checks both exit statuses. |
| `architecture-test` (repository root) | Runs MachineTrap and 54 Sail-checked ACT4 programs on the Verilated MD32 SoC for RV32I, M, Zicsr and Zifencei. |
| `ProgramCounter` | Sequential stepping, halt, redirects, reset priority, and address wraparound. |
| `BTB` | Branch target hits and misses, tag collisions, updates, invalidation, and reset. |
| `InstructionDecoder` | Register fields, control signals, integer and M-extension operations, and reserved encodings. |
| `DecodeStage` | Instruction decode, immediate generation, and register-file wiring. |
| `RegFile` | Both read ports, clocked writes, reset, and `x0` staying zero. |
| `ImmGen` | Immediate formats, sign extension, and boundary offsets. |
| `BasicALU` | Integer arithmetic, comparisons, shifts, and bitwise operations. |
| `ExecuteStage` | Operand selection, forwarded operands, and routing to the multiplier and divider. |
| `MultiplicationUnit` | Low and high product words for signed, unsigned, and mixed operands, plus busy and reset behavior. |
| `DivisionUnit` | Quotients and remainders, division by zero, signed overflow, and busy and reset behavior. |
| `BranchDecisionUnit` | Branch conditions, signed and unsigned comparisons, and jump targets. |
| `ForwardingUnit` | Forwarding source selection, producer priority, bubbles, and load data. |
| `HazardDetectionUnit` | Load-use stalls and control-flow redirects, including bubble handling. |
| `IFIDReg` | Fetch payload capture, hold, and flush. |
| `IDEXReg` | Decode payload and control transfer, reset, and bubble masking. |
| `EXMEMReg` | Execute result and store data transfer, reset, and bubble masking. |
| `MEMWBReg` | ALU and memory result transfer, writeback control, reset, and bubble masking. |
| `MemoryController` | SDRAM initialization, bus commands, byte masks, address mapping, refresh, and response backpressure. |
| `Integration` | Existing CPU blocks executing a small instruction sequence with SDRAM reads and writes. |
| `CPUTop` | Host boot handshake and SDRAM handoff, all load and store sizes, SDRAM row crossing, `FENCE`, and execution of rewritten code after `FENCE.I`. |
| `CPURomTop` | Boot from reset without a host upload and a fresh SDRAM write of `42` to `0x104` on both boots. |
| `MachineTrap` | Precise exceptions and `MRET` recovery, all CSR instruction forms, read-only CSR protection, and cycle and retirement counters. |
| `RVFI` | Checks the standalone monitor and traced CPUCore for instruction order, register effects, EX redirects, wrong-path responses, memory stalls, byte lanes and exceptions. |
| `Gpio` | Input synchronization, output and direction registers, reset, byte enables, invalid writes and held responses. |
| `BoardBoot` | ROM conversion and limits, booting compiled C twice, SDRAM banks, GPIO, reset, diagnostic LEDs and UART frames. |
| `Uart` | 8N1 transmit and receive timing, register access, stalls, overrun and framing errors. |
| `UartBoot` | Host boot through SDRAM, CPU status read and byte store, and the resulting serial frame on TX. |
| `software-test` (repository root) | GCC-built ELF and binary programs on CPUTop, serial output, startup, counters, exit codes, timeout and invalid images. |
| `SystemBus` | Relocated RAM, arbitration under stalls, response routing, byte enables and invalid addresses. |

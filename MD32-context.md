# MD32 CPU development handoff — December 16, 2026

Use this as background for the existing VS Code conversation. Follow Maxim's latest request. Preserve current edits and check the live files before changing anything.

## Current work

- Windows repo Verilog_CPU, branch RVFI_Monitor, last checked commit 81b0b75. Run Make in Debian WSL from the repo root. From PowerShell prefix commands with `wsl -d Debian --`.
- Maxim is working on forwarding and hazards in MD32_CPU/src/CPU/Top/CPU_Core.v and MD32_CPU/src/CPU/Control/HazardDetection_Unit.v. These have uncommitted edits and VS Code had unsaved changes. The saved CPU_Core.v diff at handoff declared ex_rd twice and used six bits for register indices. RV32 register indices are five bits. Check the latest buffer before suggesting fixes. Earlier test results predate these edits.
- Explain hardware concepts step by step using existing signals and timing examples. When asked to teach without code, leave files unchanged. For implementation requests, use readable comments, small local commits and tests. Follow AGENTS.md and update the README Individual suites table for added or renamed Verilator suites.

## Architecture and goal

Long-term target is a Linux-capable RISC-V machine with graphics and games. Tang Nano 20K, 8 MiB SDRAM at zero, UART at 0x10000000, simulator exit word at 0x007ffffc. Gowin files live in FPGA_Projects/Gowin/tang_nano_20k. Hardware bring-up and an extended RAM test are documented there. Linux, virtual memory, GPU support and a fully overlapping pipeline are future work.

The stable core is a multi-cycle RV32IM Zicsr Zifencei machine-mode hart. IF/ID, ID/EX, EX/MEM and MEM/WB exist, but a central FSM serializes instructions. The baseline ALU forwarding inputs were tied to FWD_NONE. Normal retire occurs in WRITEBACK. MachineTrap.retired also includes successful system instructions. Trap entry redirects without retiring. MRET redirects and retires.

## Verification baseline

- README.md covers tools, setup and tests. TestBenches/src holds C++ sources and TestBenches/include shared headers. The BoardBoot test builds separately.
- Phase 3 MS1–3 passed on the committed baseline. ACT4/Sail passed 54 selected programs. Native Spike checks the RVFI trace. Random stress matched 1,130,873 records across 100 seeds, all 57 instruction types and nine exception causes. This is functional coverage, not certification.
- The RVFI monitor in MD32_CPU/src/Verification is enabled by MD32_RVFI on the standalone Verilator core. It assumes one instruction in flight. The runner in verification/differential/src also assumes only one outstanding bus transaction across both ports.
- MS4 setup is installed. Yosys, SymbiYosys, Z3, cvc5 and RISC-V Formal passed ADD and register-file setup proofs. See verification/formal/README.md. Complete core and RVFI proofs, remaining CI coverage and physical FPGA architecture tests are still outstanding.
- Useful commands include `make -C MD32_CPU/src -j4 lint-CPU_Core`, `make -C MD32_CPU/src -j4 RVFI`, `make -j4 differential-test`, `make -j4 random-test SEED=12345`, `make formal-test` and `make -j4 test-all`. Formal runs separately. Check git status and avoid overwriting work in progress.

## Phase 4 proposal

Keep a working multi-cycle reference. Start with pipeline valid bits, stage enables, stalls, flushes and reset/redirect priority. Integrate forwarding, load-use interlocks and writeback bypass. Handle wrong-path fetch responses, delayed stores, multi-cycle arithmetic and precise exceptions. Carry RVFI metadata with each instruction and update the differential runner for simultaneous instruction/data traffic before claiming pipelined correctness. Add BTB prediction and FPGA benchmarks after correctness. This is a proposed plan, not authorization to implement all of it.

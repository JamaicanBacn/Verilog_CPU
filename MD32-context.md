# MD32 project context for VS Code

Updated 2026-12-17. Read this first, then check the live files. This is a project handoff and proposed roadmap. Follow the user's latest request, including requests to explain without editing.

## Where we are

**Phase 4 is partially complete.** MD32 has an overlapping, in-order five-stage datapath. The old one-instruction FSM description applies to the historical baseline. The current implementation still limits fetch and ordinary EX throughput. Dynamic prediction, measured FPGA timing and physical pipeline validation remain open.

- Repository on Windows at C:\Users\Maxim\Repositories\Verilog_CPU. Branch `PipeLine`, tested RTL revision `fecf479`. Historical multicycle reference at `81b0b75`. Do not reset the working tree to compare them.
- The 12 saved changes on top of `7cf43ce` were committed as `fecf479` during the review. Every tracked working file except this handoff matched the tested copy afterward. Check `git status -sb`, `git diff`, `git diff --cached` and unsaved VS Code buffers before changing anything. Preserve the user's edits. Do not stage them incidentally.
- Goal: build an understandable FPGA RISC-V computer, eventually boot conventional Linux and run games, even slowly. A simple local display and an external GPU are separate goals. The current Tang Nano 20K is the development platform. Do not assume it is the final Linux/GPU board.
- Maxim wants explanations grounded in actual file names, signals and clock edges. When implementing, comment the timing and design reasons, test the changes and make small local commits. Follow AGENTS.md. Add or rename Verilator suites in the README Individual suites table in the same change, with the exact Make target. Keep the Gowin project under FPGA_Projects/Gowin. No automatic pushes or FPGA programming.

## Evidence from the December 17 review

A fresh build in Debian WSL used a temporary copy of all tracked files with the saved edits included. All tracked files matched that copy at the end of testing, before this handoff was updated.

| Check | Result |
| --- | --- |
| `make -j6 test-all` | Passed, including RTL lint/regression, C firmware, board simulation, Spike smoke, differential and replay tests |
| Standalone RTL suites | 27 passed, including 447 RVFI checks, 50,689 forwarding checks and 8,449 hazard checks |
| BoardBoot | 270,274 simulation checks passed. Physical FPGA execution was not tested in this review |
| ACT4 on SoC and differential runner | 54/54 passed on each path for the selected I, M, Zicsr and Zifencei programs |
| Stress | Seeds 32–131, 1,130,873 matched RVFI records, 34,449,454 clocks. All defined bins hit, including 57 instruction types and nine exception causes |
| `make formal-test` | Z3 and cvc5 both passed ADD and register-file smoke proofs only |
| Independent ADDI throughput | 4,096 consecutive ADDIs, all 4,095 intervals exactly two clocks. Steady 0.50 IPC. Including exit code, 4,099 records in 8,204 clocks |

The throughput probe used an ad hoc assembly program in the temporary copy. To reproduce, repeat four independent ADDIs writing x1 through x4 from x0 with immediates 1 through 4, 1,024 times. Append `li x31, 0x007ffffc` and `sw zero, 0(x31)`. Link at zero without relaxation. After `make differential`, run `MD32_CPU/src/obj_dir/differential throughput.elf 100000 1 0 1 1 1 records.txt`. Column 14 is elapsed clocks per record. Exclude startup and exit. This measures the core on a synthetic bus, not SDRAM speed or FPGA frequency. No persistent benchmark target was added.

## Current design map

- [Root README](README.md) has packages, memory map, features, targets and software instructions. [Pipeline guide](MD32_CPU/src/CPU/Pipeline/README.md) explains stage timing. Use current CamelCase paths, e.g. CPUCore.v and CPUTop.v. Older chats use CPU_Core.v and CPU_top.v.
- [CPUCore](MD32_CPU/src/CPU/Top/CPUCore.v) joins the [pipeline](MD32_CPU/src/CPU/Pipeline/Pipeline.v), [MachineTrap](MD32_CPU/src/CPU/Privileged/MachineTrap.v) and optional [RVFI monitor](MD32_CPU/src/Verification/RVFI_Monitor.v). The CPU is RV32IM with Zicsr and Zifencei, machine mode only, direct mtvec, WFI completing immediately.
- [PipelineController](MD32_CPU/src/CPU/Pipeline/PipelineController.v) owns readiness, valid state via inverse bubble bits, redirect priority and request lifetime. [Registers](MD32_CPU/src/CPU/Pipeline/Registers) hold on disabled cycles. Flush and reset override hold. Trace IF/ID, ID/EX, EX/MEM and MEM/WB on rising edges.
- Pipeline.v has WB-to-ID bypass and EX forwarding. Selected operands are held so an older producer leaving WB cannot change a waiting operation. HazardDetectionUnit supplies load_use. Its legacy redirect outputs are disconnected. The controller handles live redirects. Use the named instruction-field macros in MD32_CPU/src/Macros/ISA.
- Normal WB and serialized system instructions both retire. A synchronous trap generates a trace entry without incrementing minstret. MRET is a redirect and a successful retirement. RVFI carries instruction metadata to completion. Maintain one in-order record per architectural event.
- [SoC](MD32_CPU/src/SoC) contains CPUTop and SystemBus. RAM starts at zero, size 8 MiB. The simulator exits after a completed full-word store at 0x007ffffc. UART data/status at 0x10000000/04. GPIO output/input/direction at 0x10001000/04/08. The [differential bus](verification/differential/src/Runner.cpp) models RAM and always-ready TX, with configurable latency. It explicitly rejects overlapping requests.
- Shared C++ headers live in MD32_CPU/src/TestBenches/include and tests in MD32_CPU/src/TestBenches/src. BoardTest.cpp has its own main. The Spike adapter and comparator have their own verification/differential/include and src directories. [RVFI tests](MD32_CPU/src/TestBenches/src/RVFI.cpp) exercise redirects around delayed or faulting fetch responses.

## Phase-by-phase plan

Use the latest phase numbering below. Future phases are proposed acceptance criteria. Revisit sequencing when hardware constraints become known.

### Phase 1 — CPU, SoC and software foundation | baseline working

- Existing: hardware-independent CPU, separate request/response interfaces, physical address decoding, shared bus, SDRAM path, boot paths, UART, GPIO, RV32 C runtime and compiler integration.
- Preserve zero-based ELF and raw binary images, startup/BSS, stack, UART and exit codes. Keep linker scripts, register maps, test models and documentation aligned when changing the platform.
- Gate: lint, RTL, software and board regression must pass. Exercise boot, access faults and error exits whenever the bus changes.

### Phase 2 — Tang Nano 20K bring-up | historical hardware baseline

- [Gowin project](FPGA_Projects/Gowin/tang_nano_20k/build/MD32.gprj) and [board instructions](FPGA_Projects/Gowin/tang_nano_20k/README.md). Check the part, clock, pin constraints and board revision before synthesis or programming.
- [Physical SDRAM report](FPGA_Projects/Gowin/tang_nano_20k/SDRAM-test.md) records twelve passes, 25,165,824 comparisons and zero errors at 27 MHz on December 15. The standalone sequencer replaces the CPU. This proves neither new CPU timing nor the pipelined boot path.
- Preserve a known-good image. For a new hardware milestone, record bitstream hash, synthesis and timing reports, serial log, boot/reset behavior and repeat full memory checks if the interface changed.

### Phase 3 — verification | MS1–3 working, MS4–6 open

1. **MS1 architectural testing.** Maintain [ACT4/Sail](verification/architecture/README.md) configuration and 54 current programs. Expand the selection when ISA features change. This is not certification.
2. **MS2 differential verification.** Maintain RVFI, independent memory images, Spike comparison and negative tests. Include direct CSR/bus fault visibility if needed. Adapt the runner alongside any concurrency changes.
3. **MS3 randomized verification.** Preserve replayable programs, bus stalls, nine exception causes, coverage and one million matching records across at least 100 seeds. Add pipeline-specific hazard distances, wrong-path effects and simultaneous stall/redirect cases.
4. **MS4 formal.** [Setup and smoke proofs](verification/formal/README.md) are complete. Next add scoped assertions for stage hold/flush, stable requests, no duplicate stores or retirement, x0, forwarding priority and oldest-fault ordering. Build a full RVFI formal wrapper. Add bounded instruction checks and induction where feasible. State assumptions and check reachability to avoid vacuous passes.
5. **MS5 CI.** [Workflow](.github/workflows/ci.yml) covers RTL, software, board simulation, Spike and MS3. Add the formal targets and ACT4 checks with appropriate pinned tool setup, caching and timeouts. Verify hosted runs and required branch checks before declaring this complete.
6. **MS6 physical architecture checks.** Adapt test delivery and pass/fail reporting to the board, using serial or a monitored mailbox. Run real CPU test images, record per-image results, errors and bitstream IDs. Compare against simulation. The simulator exit mailbox by itself does not report physical success.

### Phase 4 — five-stage in-order pipeline | active

| Milestone | What exists | Remaining work and exit check |
| --- | --- | --- |
| MS1 control | Bubble, enable, hold, flush and pending state | Prove simultaneous priority cases. Assert no loss, duplication or side effects from invalid stages. |
| MS2 overlap | Fetch overlaps older instructions. Stages can accept replacements. | Add a permanent throughput test. Current if_ready excludes fetch_pending, so there is no replacement fetch request on the response edge. EX requires ex_started before ex_done even on simple operations. Address both limits to approach one independent ALU retirement per cycle under ideal memory. |
| MS3 hazards | WB bypass, EX forwarding, branch and store operands, load-use interlock | Test youngest producer wins, x0, repeated rd, operand distances, WB disappearing under stalls and actual load-use events. Measure whether reservation hides dependencies. |
| MS4 branches | Static sequential fetch, EX redirect, held address and stale response discard | Expand wrong-path store, CSR, trap and link-register tests. Check a redirect while an older transaction completes. |
| MS5 memory | One outstanding shared transaction. Data operations reserve the bus starting in decode. Random wait states pass. | Establish separate instruction/data outstanding state or a fetch queue with arbitration. Update runner and protocol assertions first. Guarantee response ownership, fairness and one store per instruction. Shared physical SDRAM can still serialize service. |
| MS6 multiply/divide | Start/busy and operand holding integrated | Test back-to-back long operations, delayed MEM, flush/reset and consumers of the result. Keep slow operations interlocked when shortening ordinary EX. |
| MS7 precise traps | Older instructions drain for system operations, traps and MRET implemented | Prove oldest fault wins, younger stores never commit, counters and CSRs remain precise. Test FENCE.I with prefetch and self-modifying code. |
| MS8 RVFI | Pipelined metadata and Spike checks pass under current bus policy | Recheck with genuinely concurrent requests, same-cycle handoffs, stale fetch errors and sustained retirements. Keep all existing comparisons enabled. |
| MS9 prediction | BTB has a standalone test. It is outside live fetch. | Integrate optional BTB and two-bit counters, carry prediction metadata, recover incorrect targets and directions, invalidate stale entries, measure accuracy and net CPI. A return stack is optional. |
| MS10 board and performance | BoardBoot simulation passes. Gowin project lists the new pipeline files. | Synthesize and place/route this exact revision, check timing at the board clock, resource use and maximum clock. Boot it physically. Compare identical C workloads, cycles, retirement, CPI, stalls and branch penalties against the old reference. |

**Recommended next change.** Use `fecf479` as the passing baseline. Its commit message proposes instruction and data caches next. Cache design can start now. First add a repeatable independent-ALU benchmark and stage occupancy counters to distinguish fetch wait, EX wait, data wait and flush cycles. A cache hit alone will not remove the two-cycle EX limit. Review handshake changes in the controller, runner and SoC together. Do not simply remove pending flags. Introduce prediction only after correct recovery and a measured baseline.

### Phase 5 — caches and memory performance | planned

- Measure instruction versus data traffic, SDRAM latency and working sets. Budget BRAM and timing before choosing line size and associativity.
- Begin with a small blocking instruction cache, then data caching with an explicit write policy, byte enables and refill/error handling. Bypass device addresses. Specify reset, eviction, FENCE, FENCE.I and future DMA coherence.
- Gate: hit/miss, conflict, dirty eviction if applicable, alias, faults, self-modification and uncached device tests. Run differential, FPGA timing and before/after benchmarks.

### Phase 6 — interrupts, timers and privilege | planned

- Add a machine timer and compare registers, software interrupt delivery, external interrupt controller and UART interrupt path. Implement interrupt enable/pending, priorities, masking and precise entry at instruction boundaries.
- Add supervisor and user modes, delegated traps, required privileged CSRs, access controls, return instructions, WFI wakeup, counters and a suitable physical memory protection policy. Update Spike and RVFI mode handling.
- Gate: timer ticks and external events under stalls, nested and delegated traps, illegal privilege accesses, correct resume state and no lost interrupts. Run small supervisor/user programs.

### Phase 7 — atomics and Sv32 | planned

- Implement RV32A LR/SC reservations and AMOs with alignment, ordering and interference rules. Specify interaction with caches, bus masters and invalidation.
- Implement satp, Sv32 translation and page walks, permissions and A/D policy, superpages, page faults, TLB and SFENCE.VMA. Distinguish physical access faults from page faults. Test privilege transitions and instruction/data translation independently.
- Gate: atomic contention and reservation-loss tests, page tables, remapping, stale translations, negative permissions and fault recovery. Update ISA declarations and reference models only as features work.

### Phase 8 — firmware and Linux | planned

- Decide early whether 8 MiB is practical for the selected kernel and userspace. Move Phase 9 RAM expansion ahead of this phase if needed. Select a supported RV32 Linux toolchain, kernel configuration and firmware versions.
- Define a load map, bootloader, device tree for RAM, UART, CPU, timers and interrupt controller, SBI firmware such as OpenSBI, kernel and minimal initramfs. Verify firmware-to-supervisor handoff, early console, timer and traps in simulation before board deployment.
- Gate: reproducible cold boot to a shell with memory allocation, scheduling, serial I/O and user programs tested. Preserve build configs and boot logs.

### Phase 9 — RAM and persistent storage | planned, evaluate early

- Estimate memory for Linux, storage buffers, graphics and applications. Choose a larger board or external memory design if required. Verify controller training, refresh, timing, arbitration and full-address stability.
- Add SD or other block storage, boot image loading, drivers, partition layout, filesystem and root device configuration. Provide a recovery path.
- Gate: sustained memory tests plus storage read/write integrity and repeatable boot from persistent media.

### Phase 10 — local display and graphics | planned

- Start with a framebuffer and a supported display output. Calculate resolution, stride, pixel clock, required bandwidth and arbitration. Add buffering, scanout DMA, vblank and cache synchronization.
- Add keyboard/controller input and a Linux framebuffer or DRM/KMS path. Begin with software rendering, then consider blits, fills and sprites.
- Gate: stable test pattern, interactive framebuffer demo and a simple game with measured frame time, CPU load and no underruns.

### Phase 11 — external GPU and games | feasibility first

- Choose the actual device and host link before promising compatibility. Assess board I/O, bandwidth, power, clocking, host controller, DMA/address limits, interrupt routing, firmware, RV32 driver and userspace graphics support. A desktop PCIe GPU requires suitable host hardware and software. No such interface is established on the current board.
- Select a viable board and GPU or a simpler external graphics accelerator. Bring up enumeration, safe DMA, command submission, synchronization, display and input. Test an application compiled for the target ISA.
- Gate: demonstrate a rendered frame and then an interactive game on the chosen hardware. Record frame rate, bottlenecks and reproducible configuration.

## Commands for VS Code

From the repo root in Debian WSL. In PowerShell prefix a command with `wsl -d Debian --`. Setup targets are documented in README.md. The existing Debian environment already has Verilator, bare-metal GCC, ACT4, Sail, Spike, Yosys, SymbiYosys, Z3 and cvc5.

~~~sh
git status -sb
git diff --stat
make -C MD32_CPU/src -j4 lint-CPUCore RVFI ForwardingUnit HazardDetectionUnit
make -j4 differential-test
make -j4 random-test SEED=12345
make -j4 random-test SEED=12345 WAVE=1
make -j4 test-all
make formal-test
~~~

Run the last two commands separately. The full simulation regression excludes the formal suite. Generated seed artifacts reside under MD32_CPU/src/obj_dir/ms3. Preserve failure bundles before cleaning. Rerun checks after edits and update this file when the active milestone changes.

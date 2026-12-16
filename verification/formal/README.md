# MD32 formal verification setup

The MS4 tools run in Debian 13 x86-64 under WSL. The setup checks use the
repository's Verilog directly. No FPGA connection, Spike build, ACT4
checkout or Python virtual environment is needed.

## Install

From PowerShell at the repository root, run the following commands.

```powershell
wsl -d Debian -u root -- make formal-packages
wsl -d Debian -- make formal-setup
```

For a minimal Debian installation without Make, run
`wsl -d Debian -u root -- bash verification/formal/setup.sh --packages`
for the first step.

From Debian, use `make formal-packages` in a root shell, then switch
back to the normal user and run `make formal-setup`. Skip the root step
if you already installed all packages in the [root README](../../README.md#packages-and-setup-for-debian-wsl).

The [installer](setup.sh) checks for prerequisites and verifies each
checkout's revision before installing SymbiYosys. Existing modified or
unexpected checkouts cause setup to stop. Keep your own upstream changes
in separate directories. The user installation writes `~/.local/bin/sby`
and its Python modules under `~/.local/share/yosys/python3`.

## Versions tested

| Tool | Installed version or revision | Location |
| --- | --- | --- |
| Yosys and yosys-smtbmc | 0.52-2 | Debian package `yosys` |
| ABC | Debian dependency of Yosys | `/usr/bin/yosys-abc` |
| Z3 | 4.13.3-1 | `/usr/bin/z3` |
| cvc5 | 1.1.2-2+b3 | `/usr/bin/cvc5` |
| [SymbiYosys](https://github.com/YosysHQ/sby/tree/1b36b27d90c99f4bd8c732532ccd88e361d5b5d9) | v0.52 | `~/.local/share/md32/sby` |
| [RISC-V Formal](https://github.com/YosysHQ/riscv-formal/tree/c992aa61fdfe0846c5ed90324c596202a1c69b76) | c992aa61fdfe0846c5ed90324c596202a1c69b76 | `~/.local/share/md32/riscv-formal` |

APT also supplies `ca-certificates`, `git`, `make` and `python3`. On the
tested machine it pulled in `yosys-abc`, `python3-click`, `libcln6`,
`libcryptominisat5-5.11t64`, `libcvc5-1`, `libcvc5parser1` and `libtcl8.6`.
APT chooses the available Debian package revisions. The two Git revisions
are pinned. The project explicitly selects Z3 and cvc5 in the SBY file.
SystemVerilog assertions are compiled by Yosys.

## Verify or troubleshoot

Run these from the repository root in Debian.

```sh
make formal-test
# Run one solver independently
~/.local/bin/sby -t verification/formal/smoke.sby z3
~/.local/bin/sby -t verification/formal/smoke.sby cvc5
```

Expect two `DONE (PASS, rc=0)` summaries from the Make target. It uses
temporary work directories. To keep logs and any counterexample trace,
run a single task with a new output directory instead of `-t`.

```sh
mkdir -p MD32_CPU/src/obj_dir
~/.local/bin/sby -d MD32_CPU/src/obj_dir/formal-debug verification/formal/smoke.sby z3
```

If a terminal cannot find `sby`, use the absolute path above or add
`~/.local/bin` to your shell's PATH. The Make targets use the explicit path.

## What the setup proves

[smoke.sby](smoke.sby) runs the [SystemVerilog harness](smoke.sv)
with each solver independently. The ADD instruction selects x3 as its
destination and compares the real Basic_ALU result for arbitrary 32-bit
operands with the upstream instruction model. Separate assertions check
both register-file read ports for x0, the effect of reset, and readback
after a nonzero register write. The register assertions use clocked
history and induction. The harness does not yet prove CPU_Core, the RVFI
monitor, the memory bus or the complete instruction set.

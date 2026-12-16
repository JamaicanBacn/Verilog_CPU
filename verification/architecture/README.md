# MD32 architecture verification

Run these commands from the repository root in Debian 13 x86-64 with
Git, Python 3.13, Make, G++ and Verilator installed.

```sh
make architecture-setup
make -j4 architecture-test
```

Setup needs internet access. It installs [ACT4](https://github.com/riscv/riscv-arch-test/tree/718c33f2b536fd35c3b4096c294e84c96cad48d0),
uv 0.13.16, Sail RISC-V 0.17.1 and xPack GCC 15.2.0-1 under
`~/.local/share/md32` (about 2.8 GiB after building). The launcher sets
PATH for its subprocesses only. Run setup again after changing the target
configuration or exit macros. The ACT checkout and generated files are
shared by this Debian user, so run one architecture build at a time.

## What runs

1. Make builds the existing MD32 simulator and runs the local MachineTrap
   suite for exception entry, CSR behavior, counters and MRET recovery.
2. ACT reads the MD32 configuration derived from the upstream SERV example.
   Both systems start at zero with 8 MiB of RAM. MD32 disables compressed
   instructions, implements misa and reports fault addresses in mtval.
3. GCC assembles each test. Sail executes a reference version to generate
   expected results. ACT embeds those results in a self-checking program.
   The pinned selection has 39 I, 8 M, 6 Zicsr and 1 Zifencei programs.
4. The launcher checks the architecture attributes and exports a flat
   binary because some ACT ELF headers carry the RVC flag. The simulator
   streams it into simulated SDRAM and runs the real CPU_top RTL.
5. Each program reports success with a word store of zero to 0x007ffffc,
   or failure with one. A timeout or simulator error also fails Make.
   The default budget is 10 million cycles per program.

To replay one test after building, run

```sh
MD32_CPU/src/obj_dir/md32 ~/.local/share/md32/act4/work/md32/elfs/rv32i/I/I-add-00.bin 10000000
```

The matching ELF is available for disassembly alongside the binary.
ACT stores reference signatures under `act4/work/md32/build/rv32i`.
These tests compare architectural results. They do not compare every
retired instruction, verify physical FPGA timing or establish certification.
Run `make -j4 test` separately for the repository's broader regression.

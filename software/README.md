# Bare-metal C on MD32

Use Debian 13 (native or WSL) from the repository root. The workflow uses these packages. Install them as root if needed.

```sh
apt-get update
apt-get install make g++ verilator python3 gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf
```

The Debian cross-compiler uses its RV32 multilib with `-march=rv32im_zicsr_zifencei -mabi=ilp32`. The simulator uses Verilator 5.032, including its generated hierarchy for reading the machine retirement counter.

## Build and run

```sh
make -j4 run                               # Hello World
make run PROGRAM=fibonacci                 # recursive calls and stack frames
make run PROGRAM=sort                      # initialized data and BSS
make run PROGRAM=arithmetic                # signed multiply, divide and remainder
make software PROGRAM=sort                 # build only
make -C software disasm PROGRAM=sort
make run IMAGE=software/build/sort.bin MAX_CYCLES=500000
make -j4 software-test                     # standalone software regression
make -j4 test                              # RTL lint, hardware and software tests
```

The build produces a debug ELF, flat binary and linker map in `software/build/`. The simulator streams the image through the host boot port, models SDRAM pins and decodes UART TX at 115200 baud, 8N1. A path ending in `.bin` selects flat binary loading. Other paths use ELF32 program headers. Executable code must start at address zero. Both formats use little-endian 32-bit words.

For scripts, run `make simulator` and then invoke the runner directly to preserve exit codes and keep build output separate from the serial bytes.

```sh
MD32_CPU/src/obj_dir/md32 software/build/hello_world.elf 1000000
```

UART bytes go to stdout. Diagnostics and statistics go to stderr. The optional execution limit defaults to 10 million cycles after boot. Statistics start at boot handoff and stop when the exit store reaches the SDRAM pins, before that store retires. CPI uses the change in `minstret` and assumes the program leaves that counter enabled and unmodified.

## Add a program

Create `software/examples/name/main.c` with `int main(void)` and run `make run PROGRAM=name`. Include `console.h` for `putchar`, `puts` and a small `printf` supporting `%c`, `%s`, `%d`, `%u`, `%x` and `%%`. Include `uart.h` for direct output without newline conversion. There is no OS or hosted C library.

Startup initializes the stack at `0x007ffff0` and clears BSS. The upload places initialized data directly in SDRAM. After main returns, startup drains the transmitter, stores the return value at `0x007ffffc` and loops. Reserve the top 16 bytes for this convention. Other images must also perform a full-word store to that address to terminate simulation.

The runner returns guest codes 0–255 directly and maps other values to 1. It uses 124 for a timeout and 125 for image or simulation errors. The `exit_code` example deliberately returns 7. Make reports failed recipes using its own exit status.

## Regression coverage

[The regression](tests/regression.py) builds five programs and checks exact serial bytes, exit codes and statistics for both image formats. It also checks a dirty BSS region, an infinite loop, a truncated ELF and a wrong entry point. Add a program and its expected UART bytes to `PROGRAMS` to extend coverage.

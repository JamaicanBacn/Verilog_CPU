# Bare-metal RV32IM software

From the repository root in Debian WSL, build the default example and inspect the generated instructions.

```sh
make -C software
make -C software disasm
```

Debian packages are `make`, `gcc-riscv64-unknown-elf` and `binutils-riscv64-unknown-elf`. The compiler uses the 32-bit ILP32 ABI and targets RV32IM with Zicsr and Zifencei. Relaxation is disabled because startup does not initialize the global pointer.

The build writes an ELF with debug symbols, a linker map and a flat binary under `software/build/`. Upload `hello_world.bin` in little-endian 32-bit words through the host boot port. The default CPU starts at zero and sends `Hello, World!\r\n` at 115200 baud, 8N1. Building the image does not start a simulator.

For another program, add `examples/name/main.c` and run `make -C software PROGRAM=name`. Provide `int main(void)`. The boot upload initializes writable data in place. Startup clears BSS and sets the stack at the end of the 8 MiB RAM. Returning from main leaves the CPU in a loop. No operating system or standard C library is linked.

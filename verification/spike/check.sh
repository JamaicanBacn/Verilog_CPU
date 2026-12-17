#!/usr/bin/env bash
# Check the executable, ISA flags, commit logging and shared ELF layout.
set -euo pipefail
spike="$HOME/.local/share/md32/spike/bin/spike"
work=$(mktemp -d)
trap 'rm -f "$work/smoke.elf" "$work/commits.log"; rmdir "$work"' EXIT
riscv64-unknown-elf-gcc -march=rv32im_zicsr_zifencei -mabi=ilp32 \
    -nostdlib -Wl,-Ttext=0,-Tdata=0x2000,--no-relax \
    verification/spike/smoke.S -o "$work/smoke.elf"
# Spike's debug module would occupy the first 4 KiB of MD32 RAM.
timeout 10 "$spike" --isa=rv32im_zicsr_zifencei --priv=m --disable-dtb --no-dm \
    -m0:0x800000 --log-commits --log="$work/commits.log" "$work/smoke.elf"
grep -m1 -E 'x *7 +0x0000002a' "$work/commits.log"
echo "PASS Spike RV32IM and commit logging"
"$1" "$work/smoke.elf" 100000
echo "PASS MD32 shared ELF"

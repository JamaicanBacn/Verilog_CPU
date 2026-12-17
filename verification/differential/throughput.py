"""Check sustained retirement with Spike and one-clock instruction memory."""
from pathlib import Path
import subprocess
import sys
import tempfile

COUNT = 4096


def check(runner, directory, name, body):
    source = directory / f"{name}.S"
    image = source.with_suffix(".elf")
    log = source.with_suffix(".txt")
    # Two setup instructions give ADD nonzero inputs. Disable relaxation so
    # every measured PC is known independently of the processor's trace.
    source.write_text(f"""
        .text
        .globl _start
    _start:
        addi x5, zero, 11
        addi x6, zero, 13
        .rept {COUNT // len(body)}
        {chr(10).join(body)}
        .endr
        li x31, 0x007ffffc
        sw zero, 0(x31)
    1:  j 1b
    """)
    subprocess.run(["riscv64-unknown-elf-gcc", "-march=rv32im_zicsr_zifencei",
                    "-mabi=ilp32", "-nostdlib", "-Wl,-Ttext=0,--no-relax",
                    source, "-o", image], check=True)
    subprocess.run([runner, image, "100000", "1", "0", "1", "1", "1", log],
                   check=True)

    # Spike checks each instruction and result. Independently check the
    # measured window and each interval, excluding pipeline fill and exit.
    records = log.read_text().splitlines()[2:2 + COUNT]
    if len(records) != COUNT:
        raise RuntimeError(f"{name}: only {len(records)} retirements")
    for index, line in enumerate(records):
        pc, _insn, next_pc, *_fields, trap, intr, clocks = map(int, line.split())
        if pc != 8 + 4 * index or next_pc != pc + 4 or trap or intr:
            raise RuntimeError(f"{name}: unexpected record {index}: {line}")
        if index and clocks != 1:
            raise RuntimeError(f"{name}: {clocks} clocks before PC {pc:#x}")
    print(f"[PASS] {name}: {COUNT} instructions, {COUNT - 1} one-clock intervals, 1.00 IPC")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        for label, program in [
            ("independent-addi", [f"addi x{i}, zero, {i}" for i in range(1, 5)]),
            ("independent-add", [f"add x{i}, x5, x6" for i in range(1, 5)]),
            ("forwarded-addi", ["addi x5, x5, 1"]),
        ]:
            check(sys.argv[1], Path(tmp), label, program)

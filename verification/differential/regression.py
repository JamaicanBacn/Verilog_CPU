"""Build real guest programs and check both success and failure paths."""
from pathlib import Path
import os
import random
import subprocess
import sys
import tempfile

runner = Path(sys.argv[1]).resolve()


def run(path, expected="exit 0", code=0, limit=1_000_000):
    result = subprocess.run([runner, path, str(limit)], capture_output=True, text=True, timeout=60)
    if result.returncode != code or expected not in result.stderr:
        raise SystemExit(f"{path} returned {result.returncode}\n{result.stderr}")
    print(f"[PASS] {path.name} {result.stderr.strip()}")


def assemble(source, elf):
    subprocess.run(["riscv64-unknown-elf-gcc", "-march=rv32im_zicsr_zifencei",
                    "-mabi=ilp32", "-nostdlib", "-Wl,-Ttext=0,--no-relax",
                    source, "-o", elf], check=True)


def random_program(seed):
    # Keep x31 as a data pointer outside the generated text. Forward-only
    # branches and naturally aligned addresses ensure bounded executions.
    rng = random.Random(seed)
    reg = lambda: f"x{rng.randrange(31)}"
    yield ".text\n.globl _start\n_start:\nli x31, 0x10000"
    for i in range(1, 31):
        yield f"li x{i}, {rng.getrandbits(32)}"
    alu = "add sub and or xor slt sltu sll srl sra mul mulh mulhsu mulhu div divu rem remu".split()
    for _ in range(2048):
        op = rng.choice(alu + "lb lbu lh lhu lw sb sh sw beq bne".split())
        if op in alu:
            yield f"{op} {reg()}, {reg()}, {reg()}"
        elif op in ("beq", "bne"):
            yield f"{op} {reg()}, {reg()}, 1f\naddi {reg()}, {reg()}, -1\n1:"
        else:
            width = {"b": 1, "h": 2, "w": 4}[op[1]]
            yield f"{op} {reg()}, {rng.randrange(0, 256, width)}(x31)"
    yield "li x31, 0x007ffffc\nsw zero, 0(x31)\n2: j 2b"


for name in ("hello_world", "arithmetic", "sort", "fibonacci", "exit_code"):
    subprocess.run(["make", "-s", "-C", "software", "PROGRAM=" + name],
                   check=True, env={k: v for k, v in os.environ.items()
                                    if k not in ("MAKEFLAGS", "MFLAGS")})
    for suffix in ("elf", "bin"):
        path = Path(f"software/build/{name}.{suffix}")
        if name == "exit_code":
            run(path, "exit 7", 1)
        else:
            run(path)

with tempfile.TemporaryDirectory() as work:
    root = Path(work)
    assemble(Path(__file__).parent / "src/traps.S", root / "traps.elf")
    run(root / "traps.elf", "7 traps,")
    for seed in (32, 2026, 0xdeadbeef):
        source = root / f"random-{seed}.S"
        source.write_text("\n".join(random_program(seed)) + "\n")
        assemble(source, source.with_suffix(".elf"))
        run(source.with_suffix(".elf"), " 0 traps,")
    loop = root / "loop.bin"
    loop.write_bytes(bytes.fromhex("6f000000"))
    run(loop, "Timeout", 124, 500)
    broken = root / "bad.elf"
    broken.write_bytes(b"ELF")
    run(broken, "truncated ELF", 125)

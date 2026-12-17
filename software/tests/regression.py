"""Build guest code with GCC and compare the serial pin output byte for byte."""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SOFTWARE = Path(__file__).resolve().parents[1]
BUILD = SOFTWARE / "build"
RUNNER = Path(sys.argv[1]).resolve()
PROGRAMS = {
    "hello_world": b"Hello, World!\r\n",
    "fibonacci": b"fib(12) = 144\n",
    "sort": b"-21 -5 0 3 3 17 42\n",
    "arithmetic": b"RV32M: -456765 -333 -24\n-2147483648 4294967295 deadbeef %\n",
    "exit_code": b"",
}


def check(path, output=b"", status=0, limit=1000000, error=None):
    result = subprocess.run(
        [RUNNER, path, str(limit)], capture_output=True, timeout=60
    )
    info = result.stderr.decode()
    if result.returncode != status or result.stdout != output:
        raise RuntimeError(
            f"{path.name}: expected {status}, {output!r}, "
            f"got {result.returncode}, {result.stdout!r}\n{info}"
        )
    if error is not None:
        if error not in info:
            raise RuntimeError(f"{path.name}: expected {error!r}, got {info}")
    else:
        stats = re.fullmatch(
            rf"Exit: {status}  Cycles: (\d+)  Instructions: (\d+)  CPI: ([\d.]+)\n",
            info,
        )
        if not stats:
            raise RuntimeError(f"{path.name}: missing execution statistics: {info}")
        cycles, retired, cpi = map(float, stats.groups())
        if not 0 < retired <= cycles <= limit or abs(cpi - cycles / retired) > 0.00051:
            raise RuntimeError(f"{path.name}: inconsistent statistics: {info}")
    print(f"[PASS] {path.name}: {info.strip()}", flush=True)


for name, expected in PROGRAMS.items():
    subprocess.run(["make", "-s", "-C", SOFTWARE, f"PROGRAM={name}"], check=True)
    for ext in ("elf", "bin"):
        check(BUILD / f"{name}.{ext}", expected, 7 if name == "exit_code" else 0)

with tempfile.TemporaryDirectory() as directory:
    temp = Path(directory)
    # Put nonzero bytes after the initialized data so a missing startup
    # clear cannot be hidden by the simulator's initially empty SDRAM.
    dirty = temp / "dirty_bss.bin"
    dirty.write_bytes((BUILD / "sort.bin").read_bytes() + b"\xa5" * 128)
    check(dirty, PROGRAMS["sort"])

    loop = temp / "loop.bin"
    loop.write_bytes(bytes.fromhex("6f000000"))  # jal zero, 0
    check(loop, status=124, limit=500, error="Timeout after 500 cycles")

    truncated = temp / "truncated.elf"
    truncated.write_bytes(b"\x7fELF")
    check(truncated, status=125, error="truncated ELF header")

    # Retain all code but change e_entry. The boot port always starts at zero.
    wrong_entry = temp / "bad_entry.elf"
    elf = bytearray((BUILD / "hello_world.elf").read_bytes())
    elf[24:28] = (4).to_bytes(4, "little")
    wrong_entry.write_bytes(elf)
    check(wrong_entry, status=125, error="executable at zero")

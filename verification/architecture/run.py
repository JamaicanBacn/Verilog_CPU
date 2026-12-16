"""Build Sail-checked ACT programs and run each with a fresh MD32 reset."""
import os
from pathlib import Path
import subprocess
import sys

home = Path.home() / ".local/share/md32"
act = home / "act4"
if not (home / "md32/test_config.yaml").exists():
    raise SystemExit("Run make architecture-setup first")
gcc = next((home / "gcc").glob("*/bin"))
sail = next((home / "sail").glob("*/bin"))
os.environ["PATH"] = os.pathsep.join(map(str, [gcc, sail, act / ".venv/bin", os.environ["PATH"]]))
groups = {"I": 39, "M": 8, "Zicsr": 6, "Zifencei": 1}
subprocess.run(["act", "../md32/test_config.yaml", "-e", ",".join(groups), "-j4"],
               cwd=act, check=True)

# Enumerate the pinned sources, so missing ELFs or stale extra builds cannot
# silently change the test count. Never execute Sail's intermediate .sig.elf.
failures = []
for group, count in groups.items():
    sources = sorted((act / "tests/rv32i" / group).glob("*.S"))
    if len(sources) != count:
        raise SystemExit(f"Expected {count} tests in {group}, found {len(sources)}")
    for source in sources:
        elf = act / "work/md32/elfs/rv32i" / group / (source.stem + ".elf")
        # ACT assembly can set EF_RISCV_RVC even for a non-C target. Check
        # the architecture attribute before exporting the zero-based image.
        attrs = subprocess.check_output(["riscv-none-elf-readelf", "-A", elf], text=True)
        arch = next(line.split('"')[1] for line in attrs.splitlines() if "Tag_RISCV_arch" in line)
        if not arch.startswith("rv32i") or "_c" in arch or "_zca" in arch:
            raise SystemExit(f"Unexpected architecture {arch} for {elf}")
        image = elf.with_suffix(".bin")
        subprocess.run(["riscv-none-elf-objcopy", "-O", "binary", elf, image], check=True)
        result = subprocess.run([sys.argv[1], image, sys.argv[2]], capture_output=True, text=True)
        if result.returncode:
            failures.append(source.stem)
            print("FAIL", source.stem, result.returncode, result.stderr, flush=True)
        else:
            print("PASS", source.stem, flush=True)

total = sum(groups.values())
print(f"MD32 ACT4: {total - len(failures)}/{total} passed")
sys.exit(bool(failures))

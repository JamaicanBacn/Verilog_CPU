"""Generate, assemble and compare bounded programs. Preserve every failing seed."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from functional import REQUIRED, observe
from generate import program

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "MD32_CPU/src/obj_dir/ms3"


def setting(name, default, low, high):
    value = int(os.environ.get(name) or default)
    if not low <= value <= high:
        raise ValueError(f"{name} must be in [{low}, {high}]")
    return value


def check_seed(runner, folder, config):
    # Build in Linux temporary storage so large traces don't cross the WSL
    # filesystem boundary. Copy diagnostics back to the checkout on failure.
    (folder / "config.json").write_text(json.dumps(config, indent=2) + "\n")
    (folder / "program.S").write_text(program(config["SEED"], config["BLOCKS"]))
    # Give the intermediate object a stable name. GCC's temporary name
    # otherwise leaks into the ELF symbol table and changes on every replay.
    cc = ["riscv64-unknown-elf-gcc", "-march=rv32im_zicsr_zifencei", "-mabi=ilp32"]
    assemble = cc + ["-c", "program.S", "-o", "program.o"]
    link = cc + ["-nostdlib", "-Wl,-Ttext=0,--no-relax", "program.o", "-o", "program.elf"]
    args = [config[k] for k in ("MAX_CYCLES", "SEED", "ACCEPT", "FETCH", "LOAD", "STORE")]
    execute = [runner, "program.elf", *map(str, args), "records.txt"]
    with (folder / "run.log").open("w") as log:
        for cmd in (assemble, link, execute):
            subprocess.run(cmd, cwd=folder, check=True, timeout=120, stdout=log, stderr=log)
    records, clocks, bins = observe(folder / "records.txt")
    # Nine directed faults per seed. An extra trap is an error even when
    # both models took it and the handler managed to return.
    causes = bins["exceptions"]
    if set(causes) != REQUIRED["exceptions"] or any(n != 1 for n in causes.values()):
        raise ValueError(f"Unexpected exception counts: {causes}")
    return records, clocks, bins


def main(runner, suite, output=OUT):
    stress = suite == "stress-test"
    wave = setting("WAVE", 0, 0, 1)
    start = setting("SEED", 0 if suite == "coverage" else 32, 0, 2**32 - 1)
    count = 100 if stress else (1 if os.environ.get("SEED") or wave else 4)
    defaults = dict(BLOCKS=10000 if stress else 512, ACCEPT=20, FETCH=10, LOAD=100,
                    STORE=100, MAX_CYCLES=10000000)
    config = {key: setting(key, default, 0 if key == "ACCEPT" else 1,
                           2**63 - 1 if key == "MAX_CYCLES" else 1000000)
              for key, default in defaults.items()}
    if not 9 <= config["BLOCKS"] <= 50000:
        raise ValueError("BLOCKS must be in [9, 50000]")
    if wave and stress:
        raise ValueError("Use random-test SEED=... WAVE=1 for a single trace")
    output.mkdir(parents=True, exist_ok=True)
    report = {"settings": config, "seeds": [], "records": 0, "cycles": 0,
              "hits": {group: {} for group in REQUIRED}}
    summary = output / (suite + ".json")
    summary.write_text('{"passed": false}\n')
    for index in range(count):
        seed = (start + index) % 2**32
        settings = dict(config, SEED=seed)
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            try:
                records, cycles, bins = check_seed(runner, folder, settings)
            except (subprocess.SubprocessError, ValueError, OSError, KeyError) as error:
                # Never overwrite earlier failures, even on an identical replay.
                saved = Path(tempfile.mkdtemp(prefix=f"failure-{seed}-", dir=output))
                shutil.copytree(folder, saved, dirs_exist_ok=True)
                replay = "make random-test " + " ".join(f"{k}={v}" for k, v in settings.items())
                (saved / "replay.txt").write_text(replay + "\n")
                if (saved / "run.log").exists():
                    print((saved / "run.log").read_text()[-3000:], file=sys.stderr)
                raise SystemExit(f"Seed {seed} failed: {error}\nArtifacts: {saved}\n{replay}")
            if wave:
                shutil.copyfile(folder / "trace.vcd", output / f"seed-{seed}.vcd")
        report["seeds"].append({"seed": seed, "records": records, "cycles": cycles})
        report["records"] += records
        report["cycles"] += cycles
        for group, counts in bins.items():
            hits = report["hits"][group]
            for item, hits_this_seed in counts.items():
                hits[item] = hits.get(item, 0) + hits_this_seed
        print(f"Seed {seed}: {records} records, {cycles} cycles", flush=True)

    missing = {}
    for group, required in REQUIRED.items():
        absent = required - report["hits"][group].keys()
        if absent:
            missing[group] = sorted(absent)
        print(f"{group}: {len(required) - len(absent)}/{len(required)}")
    report["missing"] = missing
    report["passed"] = not missing and (not stress or report["records"] >= 1_000_000)
    summary.write_text(json.dumps(report, sort_keys=True, indent=2) + "\n")
    print(f"{count} seeds, {report['records']} matched records, {report['cycles']} clocks\n{summary}")
    if not report["passed"]:
        raise SystemExit(f"Coverage or stress record threshold missed. Missing bins: {missing}")


if __name__ == "__main__":
    main(Path(sys.argv[1]).resolve(), sys.argv[2])

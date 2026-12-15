"""Run Gowin on the Windows checkout from WSL, then check the routed design."""
import os
from pathlib import Path
import re
import subprocess

board = Path(__file__).resolve().parent
work = board / "build"
shell = os.environ.get("GW_SH")
if not shell:
    installs = sorted(Path("/mnt/c/Gowin").glob("*/IDE/bin/gw_sh.exe"))
    if not installs:
        raise SystemExit("Set GW_SH to your Gowin gw_sh executable")
    shell = installs[-1]

with (work / "build.log").open("w") as log:
    result = subprocess.run([shell, "../build.tcl"], cwd=work,
                            stdout=log, stderr=subprocess.STDOUT)
messages = (work / "build.log").read_text(errors="replace")
for line in messages.splitlines():
    if "WARN " in line or "ERROR " in line:
        print(line)
if result.returncode or "Bitstream generation completed" not in messages:
    raise SystemExit(f"Gowin failed. See {work / 'build.log'}")

pnr = work / "impl/pnr"
report = (pnr / "md32.rpt.txt").read_text(errors="replace")
for line in report.splitlines():
    if re.match(r"^  (Logic|Register|BSRAM|DSP) +[|]", line):
        print(line)
html = (pnr / "md32_tr_content.html").read_text(errors="replace")
cells = [s.strip() for s in re.sub("<[^>]+>", "", html).splitlines() if s.strip()]
for clock in ("sys_clk", "dram_clk"):
    if clock not in cells:
        raise SystemExit(f"Missing timing clock {clock}")
for check in ("Setup", "Hold"):
    failures = int(cells[cells.index(f"Numbers of {check} Violated Endpoints") + 1])
    first = cells.index("Data Delay", cells.index(f"{check} Paths Table")) + 1
    print(f"{check}: {failures} violations, worst slack {cells[first+1]} ns")
    if failures:
        raise SystemExit("Timing failed")
bitstream = pnr / "md32.fs"
if not bitstream.stat().st_size:
    raise SystemExit("Empty bitstream")
print(bitstream)

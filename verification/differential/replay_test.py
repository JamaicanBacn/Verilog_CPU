"""Check seed replay, preserved failures and the independence of bus timing."""
import contextlib
import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from unittest.mock import patch

from stress import main


def verify(runner, output):
    # Force a timeout twice. Check the failure bundle without polluting the
    # real output directory or mistaking an assembler failure for a timeout.
    with patch.dict(os.environ, SEED="12345", BLOCKS="512", MAX_CYCLES="500",
                    ACCEPT="20", FETCH="10", LOAD="100", STORE="100", WAVE="0"):
        for _ in range(2):
            with contextlib.redirect_stderr(io.StringIO()) as log:
                try:
                    main(runner, "random-test", output)
                except SystemExit as error:
                    if "Seed 12345 failed" not in str(error) or "Timeout" not in log.getvalue():
                        raise
                else:
                    raise RuntimeError("Expected a cycle timeout")

    first, second = sorted(output.glob("failure-*"))
    for name in ("config.json", "program.S", "program.elf", "records.txt", "replay.txt", "run.log"):
        data = (first / name).read_bytes()
        if not data or data != (second / name).read_bytes():
            raise RuntimeError(f"Replay changed {name}")

    # Run to completion twice with the same executable. The final column
    # measures time, while all architectural fields must remain identical.
    def execute(timing):
        path = output / "matched.txt"
        subprocess.run([runner, first / "program.elf", "1000000", "12345",
                        *timing, path], check=True, timeout=30)
        return [row.rsplit(" ", 1) for row in path.read_text().splitlines()]

    fast = execute(["0", "1", "1", "1"])
    slow = execute(["20", "10", "100", "100"])
    if fast == slow or [row[0] for row in fast] != [row[0] for row in slow]:
        raise RuntimeError("Latency variation changed execution or had no effect")
    print(f"[PASS] Identical failure bundles and {len(fast)} matched records across timings")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        verify(Path(sys.argv[1]).resolve(), Path(work))

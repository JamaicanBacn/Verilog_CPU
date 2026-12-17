"""Install pinned ACT tools in Debian's home directory."""
import hashlib
import subprocess
import tarfile
import urllib.request
from pathlib import Path

home = Path.home() / ".local/share/md32"
home.mkdir(parents=True, exist_ok=True)
act = home / "act4"
revision = "718c33f2b536fd35c3b4096c294e84c96cad48d0"
if not act.exists():
    subprocess.run(["git", "init", str(act)], check=True)
    subprocess.run(["git", "fetch", "--depth=1", "https://github.com/riscv/riscv-arch-test.git", revision], cwd=act, check=True)
    subprocess.run(["git", "checkout", "--detach", revision], cwd=act, check=True)
if subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=act).decode().strip() != revision:
    raise SystemExit("Unexpected ACT checkout revision")

for name, asset, digest in [
    ("uv", "astral-sh/uv/releases/download/0.13.16/uv-x86_64-unknown-linux-gnu.tar.gz", "26978cb79bfc8ce241cbe9d991003bd83a261c4e585d54c8a02901ee4783f806"),
    ("sail", "riscv/sail-riscv/releases/download/0.17.1/sail-riscv-Linux-x86_64.tar.gz", "840cc6e51834ad9ef2906bb96f948aee6d5e18ddbe6d40fc30310c58b9d8893d"),
    ("gcc", "xpack-dev-tools/riscv-none-elf-gcc-xpack/releases/download/v15.2.0-1/xpack-riscv-none-elf-gcc-15.2.0-1-linux-x64.tar.gz", "aaaa8060c914851a3e5ee1ba82cc3d6f80972f90638a05c6e823a37557a33758"),
]:
    archive = home / (name + ".tar.gz")
    if (home / name / digest).exists():
        continue
    print("Installing", name, flush=True)
    urllib.request.urlretrieve("https://github.com/" + asset, archive)
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != digest:
            raise SystemExit("Checksum failed for " + name)
    with tarfile.open(archive) as bundle:
        bundle.extractall(home / name, filter="data")
    (home / name / digest).touch()
    archive.unlink()

subprocess.run([next((home / "uv").glob("*/uv")), "sync", "--frozen"], cwd=act, check=True)
subprocess.run([act / ".venv/bin/python", Path(__file__).with_name("configure.py")], check=True)

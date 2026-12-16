"""Adapt ACT's single-hart, zero-based 8 MiB example to MD32."""
from pathlib import Path
import json
import re
import shutil
import pyjson5

home = Path.home() / ".local/share/md32"
source = home / "act4/config/cores/serv/serv-rv32imc"
dest = home / "md32"
dest.mkdir(exist_ok=True)
shutil.copyfile(Path(__file__).with_name("rvmodel_macros.h"), dest / "rvmodel_macros.h")
config = (source / "test_config.yaml").read_text()
(dest / "test_config.yaml").write_text(config.replace("serv-rv32imc", "md32").replace("riscv64-unknown", "riscv-none"))
link = (source / "link.ld").read_text()
# Reserve the simulator exit word at the very top of SDRAM.
(dest / "link.ld").write_text(link[link.index("RAM_ORIGIN ="):].replace("0x800000", "0x7ffffc"))

udb = (source / "serv-rv32imc.yaml").read_text()
udb = re.sub(r"^ *#(?! Copyright| SPDX).*\n", "", udb, flags=re.M)
udb = udb.replace("  MUTABLE_MISA_C: false", "")
udb = re.sub(r"^description: .*", "description: MD32 RV32IM machine mode", udb, flags=re.M)
udb = re.sub(r"^  - .*name: (C|Zca),.*\n", "", udb, flags=re.M)
udb = re.sub(r"^  (MISA_CSR_IMPLEMENTED|TRAP_ON_UNIMPLEMENTED_\w+|REPORT_\w+): false", r"  \1: true", udb, flags=re.M)
(dest / "md32.yaml").write_text(udb.replace("serv-rv32imc", "md32"))

sail = pyjson5.decode((source / "sail.json").read_text())
sail["base"]["misa"]["implemented"] = True
for section in sail.values():
    if isinstance(section, dict):
        if "Zca" in section:
            section["Zca"]["supported"] = False
        if "xtval_nonzero" in section:
            for key in ["illegal_instruction", "load_access_fault", "samo_access_fault", "fetch_access_fault"]:
                section["xtval_nonzero"][key] = True
(dest / "sail.json").write_text(json.dumps(sail, indent=2))

"""Functional coverage derived only from RVFI records checked against Spike."""
from collections import Counter
from generate import BRANCH, CSR, IMM, LIMITS, MEM, REG

# Spell out instruction encodings separately from the assembly generator.
R_TYPE = "add sll slt sltu xor srl or and".split()
M_TYPE = "mul mulh mulhsu mulhu div divu rem remu".split()
I_TYPE = "addi slli slti sltiu xori srli ori andi".split()
SYSTEM = {0x73: "ecall", 0x100073: "ebreak", 0x30200073: "mret", 0x10500073: "wfi"}
CAUSES = {0, 1, 2, 3, 4, 5, 6, 7, 11}
WRITES = set(REG + IMM + CSR + "lb lh lw lbu lhu lui auipc jal jalr".split())
REQUIRED = {
    "instructions": set(REG + IMM + BRANCH + MEM + CSR + list(SYSTEM.values())
                        + "jal jalr lui auipc fence fence.i".split()),
    "exceptions": {str(i) for i in CAUSES},
    "branches": {f"{op}.{direction}" for op in BRANCH for direction in ("taken", "fallthrough")},
    "lanes": {f"{kind}.{i}" for kind in ("read", "write") for i in range(4)},
    "dependencies": {"RAW.rs1", "RAW.rs2", "WAW", "WAR", "load-use", "result-store", "result-branch"},
    "boundaries": {hex(i) for i in LIMITS} | {"signed-overflow", "divide-zero", "unsigned-max"},
}
for position in ("rs1", "rs2", "rd"):
    REQUIRED[position] = {f"x{i}" for i in range(32)}


def decode(word):
    opcode, f3, f7 = word & 127, (word >> 12) & 7, word >> 25
    if opcode == 0x33:
        if f7 == 32:
            return {0: "sub", 5: "sra"}[f3]
        return (M_TYPE if f7 == 1 else R_TYPE)[f3]
    if opcode == 0x13:
        return "srai" if f3 == 5 and f7 == 32 else I_TYPE[f3]
    if opcode == 0x73:
        return SYSTEM[word] if not f3 else CSR[f3 - (1 if f3 < 4 else 2)]
    if opcode == 0x63:
        return BRANCH[f3 if f3 < 2 else f3 - 2]
    if opcode == 3:
        return {0: "lb", 1: "lh", 2: "lw", 4: "lbu", 5: "lhu"}[f3]
    if opcode == 0x23:
        return ("sb", "sh", "sw")[f3]
    if opcode == 15:
        return ("fence", "fence.i")[f3]
    return {0x37: "lui", 0x17: "auipc", 0x6f: "jal", 0x67: "jalr"}[opcode]


def observe(path):
    bins = {group: Counter() for group in REQUIRED}
    records = clocks = 0
    prior_rd = prior_read = 0
    prior_sources = ()
    pending = False
    with path.open() as log:
        for line in log:
            pc, insn, nxt, rs1, rs2, rd, a, b, result, read, write, trap, intr, elapsed = map(int, line.split())
            records += 1
            clocks += elapsed
            # Every trap must lead to a checked CSRRS x28,mcause,x0.
            if bool(intr) != pending or (intr and insn != 0x34202e73):
                raise ValueError(f"Unexpected trap entry at {pc:#x}")
            if intr:
                bins["exceptions"][str(result)] += 1
            pending = bool(trap)
            if trap and insn not in (0x73, 0x100073):
                prior_rd = prior_read = 0
                prior_sources = ()
                continue
            op = decode(insn)
            bins["instructions"][op] += 1
            if op in BRANCH:
                direction = "taken" if nxt != pc + 4 else "fallthrough"
                bins["branches"][op + "." + direction] += 1

            # Only count genuine register fields. x0 as an encoded destination
            # is exercised even though it cannot change architectural state.
            sources = []
            if op in REG or op in IMM or op in MEM or op in BRANCH or op in CSR[:3] or op == "jalr":
                bins["rs1"][f"x{rs1}"] += 1
                sources.append(rs1)
                if a in LIMITS:
                    bins["boundaries"][hex(a)] += 1
            if op in REG or op in BRANCH or write:
                bins["rs2"][f"x{rs2}"] += 1
                sources.append(rs2)
            if op in WRITES:
                bins["rd"][f"x{(insn >> 7) & 31}"] += 1
            if op == "div" and a == 0x80000000 and b == 0xffffffff:
                bins["boundaries"]["signed-overflow"] += 1
            if op in ("div", "divu") and b == 0:
                bins["boundaries"]["divide-zero"] += 1
            if op == "sltu" and b == 0xffffffff:
                bins["boundaries"]["unsigned-max"] += 1

            for kind, mask in (("read", read), ("write", write)):
                if mask:
                    for i in range(4):
                        if mask & (1 << i):
                            bins["lanes"][f"{kind}.{i}"] += 1
            deps = bins["dependencies"]
            if prior_rd:
                if prior_rd == rs1:
                    deps["RAW.rs1"] += 1
                if prior_rd == rs2:
                    deps["RAW.rs2"] += 1
                if prior_rd == rd:
                    deps["WAW"] += 1
                if prior_read and prior_rd in sources:
                    deps["load-use"] += 1
                if write and prior_rd == rs2:
                    deps["result-store"] += 1
                if op in BRANCH and prior_rd in sources:
                    deps["result-branch"] += 1
            if rd and rd in prior_sources:
                deps["WAR"] += 1
            prior_rd, prior_read, prior_sources = rd, read, sources
    if pending:
        raise ValueError("Missing trap handler")
    return records, clocks, bins

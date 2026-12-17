"""Reproducible, bounded RV32IM programs for the MD32 differential runner."""
import random

REG = "add sub sll slt sltu xor srl sra or and mul mulh mulhsu mulhu div divu rem remu".split()
IMM = "addi slti sltiu xori ori andi slli srli srai".split()
MEM = "lb lbu lh lhu lw sb sh sw".split()
BRANCH = "beq bne blt bge bltu bgeu".split()
CSR = "csrrw csrrs csrrc csrrwi csrrsi csrrci".split()
LIMITS = [0, 1, 0x7fffffff, 0x80000000, 0xffffffff]


def program(seed, blocks):
    rng = random.Random(seed)
    lines = []
    emit = lines.append

    # Keep random writes below x28. The handler uses x28/x29, the leaf
    # subroutine uses x30 as its link, and x31 points at private data RAM.
    def reg():
        return f"x{rng.randrange(1, 28)}"

    def memory(op, offset, value):
        emit(f"{op} {value}, {offset}(x31)")

    def fault(insn):
        # A fetch access fault leaves mepc outside RAM. Use an explicit
        # return label instead of adding four to a potentially invalid PC.
        emit("la x29, 2f")
        emit(insn)
        emit("2:")

    emit(""".section .text
.globl _start
.option norvc
.option norelax
_start:
    la x1, handler
    csrw mtvec, x1
    j body
handler:
    csrr x28, mcause
    csrw mepc, x29
    mret
leaf:
    xor x4, x4, x3
    jalr zero, 0(x30)
body:""")
    # Exercise all three operand positions, including writes discarded by x0.
    for i in range(32):
        emit(f"add x{i}, x{i}, x{i}")
    for i in range(1, 28):
        emit(f"li x{i}, {rng.getrandbits(32)}")
    emit("li x31, 0x400000")
    for i, value in enumerate(LIMITS, 1):
        emit(f"li x{i}, {value}")
        emit(f"add x6, x{i}, x{i}")
    for op in REG:
        emit(f"{op} x6, x4, x5")  # INT_MIN and -1 include signed divide overflow.
    for op in ("div", "divu", "rem", "remu"):
        emit(f"{op} x6, x4, zero")
    for op in IMM:
        emit(f"{op} x6, x4, {31 if op in ('slli', 'srli', 'srai') else -1}")
    emit("lui x7, 0x12345")
    emit("auipc x7, 0")
    emit("fence rw, rw")
    emit("fence.i")
    emit("wfi")
    emit("jal x30, leaf")
    for op in CSR:
        emit(f"{op} x7, mscratch, {'17' if op.endswith('i') else 'x6'}")
    # Opposite conditions ensure both directions even for a single seed.
    for op in BRANCH:
        for left, right in [(1, 1), (1, 2)]:
            emit(f"{op} x{left}, x{right}, 1f")
            emit("addi x7, x7, 1")
            emit("1:")
    for op in MEM:
        width = {"b": 1, "h": 2, "w": 4}[op[1]]
        for offset in range(0, 4, width):
            memory(op, offset, "x7")

    # Back-to-back ALU, store, load-use and branch dependencies.
    emit("""add x6, x3, x4
sub x6, x6, x6
mul x7, x4, x6
sw x7, 8(x31)
lw x8, 8(x31)
add x9, x8, x7
beq x9, zero, 1f
addi x10, x10, 1
1:""")

    # Unmapped, aligned addresses cause real access faults in both memories.
    # Shuffle their positions and vary the target without modifying Spike.
    bad = 0x40000000 + 4 * rng.randrange(65536)
    faults = ["ecall", "ebreak", ".word 0xffffffff", "jalr zero, 2(zero)",
              "lw x6, 1(x31)", "sh x5, 1(x31)", "lw x6, 0(x27)",
              "sw x5, 0(x27)", "jalr zero, 0(x27)"]
    rng.shuffle(faults)
    positions = dict(zip(rng.sample(range(blocks), len(faults)), faults))
    previous = "x9"
    for i in range(blocks):
        if i in positions:
            emit(f"li x27, {bad}")
            fault(positions[i])
        # Bias sources toward the previous result to create dependency chains.
        dest, other = reg(), reg()
        src = previous if i and rng.randrange(4) else reg()
        op = rng.choice(REG + IMM + MEM + BRANCH + CSR + ["call"])
        if op in REG:
            emit(f"{op} {dest}, {src}, {other}")
        elif op in IMM:
            imm = rng.randrange(32) if op in ("slli", "srli", "srai") else rng.randrange(-2048, 2048)
            emit(f"{op} {dest}, {src}, {imm}")
        elif op in MEM:
            width = {"b": 1, "h": 2, "w": 4}[op[1]]
            memory(op, rng.randrange(0, 256, width), src if op.startswith("s") else dest)
        elif op in BRANCH:
            emit(f"{op} {src}, {other}, 1f")
            emit(f"addi {dest}, {other}, -1")
            emit("1:")
        elif op in CSR:
            emit(f"{op} {dest}, mscratch, {rng.randrange(32) if op.endswith('i') else src}")
        else:
            emit("jal x30, leaf")
        previous = dest
    emit("li x31, 0x007ffffc\nsw zero, 0(x31)\n3: j 3b")
    return "\n".join(lines) + "\n"

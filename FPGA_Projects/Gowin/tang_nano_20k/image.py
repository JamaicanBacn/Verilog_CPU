"""Pack a flat RV32 image into a synchronous, word-addressed FPGA ROM."""
from pathlib import Path
import sys

# Bound ROM usage on this board. This limit is independent of SDRAM capacity.
MAX_BYTES = 16 * 1024


def generate(source, output):
    size = source.stat().st_size
    if not 0 < size <= MAX_BYTES:
        raise ValueError("expected a nonempty image of at most 16 KiB")
    data = source.read_bytes()
    words = [int.from_bytes(data[i:i+4], "little") for i in range(0, size, 4)]
    output.mkdir(parents=True, exist_ok=True)
    (output / "boot.hex").write_text("".join(f"{word:08x}\n" for word in words))
    (output / "image.vh").write_text(f"`define IMAGE_WORDS {len(words)}\n")


if __name__ == "__main__":
    generate(Path(sys.argv[1]), Path(sys.argv[2]))

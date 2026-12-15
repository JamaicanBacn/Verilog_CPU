import tempfile
import unittest
from pathlib import Path
from image import generate, MAX_BYTES


class ImageTest(unittest.TestCase):
    def test_order_padding_and_limits(self):
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory)
            src = out / "input.bin"
            src.write_bytes(bytes.fromhex("123456789a"))
            generate(src, out)
            self.assertEqual((out / "boot.hex").read_text(), "78563412\n0000009a\n")
            self.assertEqual((out / "image.vh").read_text(), "`define IMAGE_WORDS 2\n")
            for size in (0, MAX_BYTES + 1):
                src.write_bytes(bytes(size))
                with self.assertRaises(ValueError):
                    generate(src, out)
            src.write_bytes(bytes(MAX_BYTES))
            generate(src, out)
            self.assertEqual(len((out / "boot.hex").read_text().splitlines()), MAX_BYTES // 4)


if __name__ == "__main__":
    unittest.main()

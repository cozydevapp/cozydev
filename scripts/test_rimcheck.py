# Tests for rimcheck.py: python3 -I scripts/test_rimcheck.py -v
import os
import struct
import sys
import tempfile
import unittest
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rimcheck import min_luminance  # noqa: E402


def write_png(path, width, height, pixels):
    """An 8-bit RGB PNG, rows unfiltered, from a flat list of (r, g, b)."""
    def chunk(kind, body):
        crc = zlib.crc32(kind + body) & 0xFFFFFFFF
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", crc)

    raw = b""
    for y in range(height):
        raw += b"\x00" + bytes(c for p in pixels[y * width:(y + 1) * width] for c in p)
    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n")
        fh.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
        fh.write(chunk(b"IDAT", zlib.compress(raw)))
        fh.write(chunk(b"IEND", b""))


class MinLuminanceTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.png = os.path.join(self.dir.name, "row.png")
        white, black = (255, 255, 255), (0, 0, 0)
        write_png(self.png, 4, 1, [white, white, black, white])

    def tearDown(self):
        self.dir.cleanup()

    def test_whole_row_finds_the_black_pixel(self):
        self.assertEqual(min_luminance(self.png, row=0, x0=0, x1=3), 0.0)

    def test_white_part_only(self):
        self.assertEqual(min_luminance(self.png, row=0, x0=0, x1=1), 1.0)


if __name__ == "__main__":
    unittest.main()

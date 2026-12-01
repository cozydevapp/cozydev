# Tests for contrast.py. Run: python3 -I -m unittest test_contrast -v
import os
import struct
import sys
import tempfile
import unittest
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from contrast import luminance, min_alpha, over, pairs, ratio, read_png, specimen, target, worst, xterm_default, Variant


def paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    return a if pa <= pb and pa <= pc else (b if pb <= pc else c)


def write_png(path, w, rows, filters):
    """Rows of RGBA pixels, each row encoded with the given PNG filter (0, 1 Sub or 4 Paeth)."""
    raw = b""
    prev = bytes(w * 4)
    for row, f in zip(rows, filters):
        cur = bytes(c for px in row for c in px)
        out = bytearray()
        for i, x in enumerate(cur):
            a = cur[i - 4] if i >= 4 else 0
            b = prev[i]
            c = prev[i - 4] if i >= 4 else 0
            out.append((x - (0 if f == 0 else a if f == 1 else paeth(a, b, c))) & 255)
        raw += bytes([f]) + bytes(out)
        prev = cur

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n")
        fh.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, len(rows), 8, 6, 0, 0, 0)))
        fh.write(chunk(b"IDAT", zlib.compress(raw)))
        fh.write(chunk(b"IEND", b""))


V0 = Variant("clear", (14, 20, 48), 0.0, 0.45)


class ContrastTest(unittest.TestCase):
    def test_ratio_known_values(self):
        self.assertAlmostEqual(ratio((255, 255, 255), (0, 0, 0)), 21.0, places=2)
        self.assertAlmostEqual(ratio((119, 119, 119), (255, 255, 255)), 4.48, places=2)
        self.assertAlmostEqual(luminance((255, 255, 255)), 1.0)

    def test_over(self):
        self.assertEqual(over((0, 0, 0), 0.5, (255, 255, 255)), (128, 128, 128))

    def test_png_roundtrip(self):
        rows = [[(1, 2, 3, 255), (40, 50, 60, 255), (7, 8, 9, 255)],
                [(200, 100, 50, 255), (10, 20, 30, 255), (90, 80, 70, 255)]]
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "t.png")
            write_png(path, 3, rows, [1, 4])
            w, h, out = read_png(path)
        self.assertEqual((w, h), (3, 2))
        self.assertEqual(out[1][3:6], bytes((10, 20, 30)))
        self.assertEqual(out[0][3:6], bytes((40, 50, 60)))

    def test_pairs_truecolor_and_reset(self):
        ps = pairs("\x1b[38;2;1;2;3;48;2;4;5;6mab\x1b[0mcd", {})
        self.assertIn(((1, 2, 3), (4, 5, 6), "ab", 2), ps)
        self.assertIn(((244, 241, 234), None, "cd", 2), ps)

    def test_pairs_indexed_uses_palette(self):
        ps = pairs("\x1b[34mx\x1b[38;5;12my", {4: (9, 9, 9)})
        fg_of = {p[2]: p[0] for p in ps}
        self.assertEqual(fg_of["x"], (9, 9, 9))
        self.assertEqual(fg_of["y"], xterm_default(12))

    def test_pairs_skip_private_csi_m(self):
        # CSI > 4 ; 2 m sets the keyboard's modifyOtherKeys, not a colour.
        ps = pairs("\x1b[>4;2m\x1b[31mx", {})
        self.assertEqual(ps, [((205, 0, 0), None, "x", 1)])

    def test_pairs_skip_strings_and_intermediates(self):
        # A DECRQM query (CSI ? 2026 $ p) and a kitty graphics query (APC G … ST) draw nothing.
        ps = pairs("\x1b[?2026$p\x1b_Gi=31,s=1,v=1;AAAA\x1b\\x", {})
        self.assertEqual(ps, [((244, 241, 234), None, "x", 1)])

    def test_pairs_drop_block_art(self):
        # Half blocks and box drawing are pictures (a band's pixel art, a rule), not text.
        ps = pairs("\x1b[38;2;1;1;1;48;2;2;2;2m▀▀▀\x1b[0m────ab", {})
        self.assertEqual(ps, [((244, 241, 234), None, "ab", 2)])

    def test_target_caps_at_plain_terminal(self):
        # A colour that misses 4.9 even on the plain dark terminal is held to what it gets there.
        ink = (14, 20, 48)
        self.assertAlmostEqual(target((((179, 89, 107)), None, "-2", 2), ink), 0.95 * ratio((179, 89, 107), ink))
        self.assertEqual(target(((255, 255, 255), None, "a", 1), ink), 4.9)
        self.assertAlmostEqual(target(((153, 153, 153), (55, 55, 55), "a", 1), ink), 0.95 * ratio((153, 153, 153), (55, 55, 55)))

    def test_min_alpha_capped_pair_needs_less_than_all(self):
        # A pair held to its plain-terminal ratio must not need the scene hidden completely
        # just because one scene pixel is a shade lighter than the ink.
        scene = (2, 1, [bytes((14, 20, 48, 30, 36, 64))])
        pair = ((179, 89, 107), None, "-2", 2)
        self.assertLess(min_alpha(scene, (0, 0, 2, 1), [pair], 4.9, win_bg=(14, 20, 48), stride=1), 0.9)

    def test_specimen_draws_each_pair_in_its_colours(self):
        ps = [((1, 2, 3), (4, 5, 6), "ab", 2), ((7, 8, 9), None, "cd", 1)]
        lines = specimen(ps, rows=3).split("\n")
        self.assertEqual(len(lines), 3)
        self.assertIn("\x1b[38;2;1;2;3;48;2;4;5;6m", lines[0])
        self.assertIn("ab", lines[0])
        self.assertIn("\x1b[38;2;7;8;9;49m", lines[1])
        self.assertIn("ab", lines[2])  # the pairs repeat down the rows

    def test_no_bg_uses_scene_pixels(self):
        scene = (2, 1, [bytes((255, 255, 255, 0, 0, 0))])
        self.assertLess(worst(scene, (0, 0, 2, 1), ((255, 255, 255), None, "", 1), V0, stride=1), 1.1)

    def test_min_alpha_holds_a_capped_pair(self):
        # Over a scene of its own colour, a red that gets only 3.92:1 on the plain terminal needs
        # most of the dim, and never more than all.
        scene = (1, 1, [bytes((179, 89, 107))])
        pair = ((179, 89, 107), None, "-2", 2)
        a = min_alpha(scene, (0, 0, 1, 1), [pair], 4.9, win_bg=(14, 20, 48), stride=1)
        self.assertGreater(a, 0.5)
        self.assertLessEqual(a, 1.0)


if __name__ == "__main__":
    unittest.main()

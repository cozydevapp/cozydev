# Tests for dmg-window: python3 -I scripts/test_dmg_window.py -v
#
# Each test runs the script as a subprocess in a temp folder and reads the store it wrote back with the venv's Python
# and ds_store. What is protected: the store says what the description says (and not what a default says), the same
# description gives the same bytes wherever and whenever it is made (a release checks the file in, so a store that
# changed with the clock would never match), and the checked-in store is what the checked-in description makes.
#
# The picture's tests write small PNGs of their own and run `judge` and `double` on them, with no studio: a picture is
# refused when Finder's black labels would not read over it, when it differs from the theme anywhere but the arrow's
# box, and when the arrow is missing; and the 2x representation is the 1x with every pixel doubled, never resampled.
import json
import os
import shutil
import struct
import subprocess
import tempfile
import time
import unittest
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SCRIPT = os.path.join(HERE, "dmg-window")
VENV_PYTHON = os.path.join(ROOT, "build", "dmg-window", "venv", "bin", "python")
with open(os.path.join(ROOT, "App", "dmg", "window.json")) as _fh:
    WINDOW = json.load(_fh)
ARROW = tuple(WINDOW["arrow"])
WIDTH, HEIGHT = WINDOW["picture"]


def write_png(path, width, height, pixels):
    """pixels[y][x] is an (r, g, b); the rows are written with a filter of their own (Sub), not the doubler's."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    raw = bytearray()
    for row in pixels:
        flat = [v for px in row for v in px]
        raw.append(1)
        raw.extend((flat[i] - (flat[i - 3] if i >= 3 else 0)) & 0xFF for i in range(len(flat)))
    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                 + chunk(b"IDAT", zlib.compress(bytes(raw))) + chunk(b"IEND", b""))


def read_png(path):
    """(width, height, pixels[y][x]) of an 8-bit RGB PNG whose rows are unfiltered or Sub-filtered."""
    with open(path, "rb") as fh:
        data = fh.read()
    at, idat = 8, b""
    while at < len(data):
        (n,) = struct.unpack(">I", data[at:at + 4])
        kind, body = data[at + 4:at + 8], data[at + 8:at + 8 + n]
        if kind == b"IHDR":
            width, height = struct.unpack(">II", body[:8])
            assert body[8:10] == b"\x08\x02", "not 8-bit RGB"
        elif kind == b"IDAT":
            idat += body
        at += 12 + n
    raw, stride, pixels = zlib.decompress(idat), width * 3, []
    for y in range(height):
        kind, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        assert kind in (0, 1), "filter %d" % kind
        if kind == 1:
            for i in range(3, stride):
                line[i] = (line[i] + line[i - 3]) & 0xFF
        pixels.append([tuple(line[x * 3:x * 3 + 3]) for x in range(width)])
    return width, height, pixels

READ = r"""
import plistlib, sys
from ds_store import DSStore
what, path, name = sys.argv[1:4]
with DSStore.open(path, "r") as d:
    if what == "iloc":
        print(*d[name]["Iloc"])
    else:
        v = d["."][what]
        v = plistlib.loads(bytes(v)) if isinstance(v, (bytes, bytearray)) else v
        print(v["WindowBounds"] if what == "bwsp" else v["iconSize"])
"""


class DmgWindow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        done = subprocess.run([SCRIPT, "venv"], capture_output=True, text=True)
        assert done.returncode == 0, done.stderr

    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)

    def make(self, items=None, content=None, icon=None, out=None, description=None):
        """Makes a store from a description of its own in the temp folder (or the one given) and returns its path."""
        if description is None:
            description = os.path.join(self.tmp, "window.json")
            with open(os.path.join(ROOT, "App", "dmg", "window.json")) as fh:
                data = json.load(fh)
            for key, value in (("items", items), ("content", content), ("icon", icon)):
                if value is not None:
                    data[key] = value
            with open(description, "w") as fh:
                json.dump(data, fh)
        out = out or os.path.join(self.tmp, "store")
        done = subprocess.run([SCRIPT, "store", "--description", description, "--out", out], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        return out

    def read(self, what, store, name="."):
        done = subprocess.run([VENV_PYTHON, "-I", "-c", READ, what, store, name], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        return done.stdout.strip()

    def iloc(self, store, name):
        x, y = self.read("iloc", store, name).split()[:2]
        return (int(x), int(y))

    def bounds(self, store):
        return self.read("bwsp", store)

    def icon_size(self, store):
        return float(self.read("icvp", store))

    def test_the_store_says_what_the_description_says(self):
        store = self.make(items={"cozydev.app": [120, 200], "Applications": [520, 200]}, content=[640, 400], icon=128)
        self.assertEqual(self.iloc(store, "cozydev.app"), (120, 200))
        self.assertEqual(self.iloc(store, "Applications"), (520, 200))
        self.assertEqual(self.bounds(store), "{{240, 174}, {640, 432}}")
        self.assertEqual(self.icon_size(store), 128.0)

    def test_the_store_is_the_same_bytes_wherever_and_whenever_it_is_made(self):
        a = self.make(out=os.path.join(self.tmp, "a", "s"))
        time.sleep(1.1)
        b = self.make(out=os.path.join(self.tmp, "b", "elsewhere", "s"))
        with open(a, "rb") as fa, open(b, "rb") as fb:
            self.assertEqual(fa.read(), fb.read())

    def test_the_checked_in_store_is_what_the_description_makes(self):
        made = self.make(description=os.path.join(ROOT, "App", "dmg", "window.json"))
        with open(made, "rb") as fa, open(os.path.join(ROOT, "App", "dmg", "window.dsstore"), "rb") as fb:
            self.assertEqual(fa.read(), fb.read())



class Picture(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.plain = self.png(WIDTH, HEIGHT, fill=(200, 190, 180))

    def png(self, width, height, fill, boxes=None):
        pixels = [[fill] * width for _ in range(height)]
        for (x, y, w, h), colour in (boxes or {}).items():
            for row in range(y, y + h):
                pixels[row][x:x + w] = [colour] * w
        path = os.path.join(self.tmp, "%d.png" % len(os.listdir(self.tmp)))
        write_png(path, width, height, pixels)
        return path

    def judge(self, picture, plain):
        return subprocess.run([SCRIPT, "judge", picture, "--plain", plain], capture_output=True, text=True)

    def test_a_picture_too_dark_under_a_label_is_refused_and_the_label_is_named(self):
        dark = {tuple(WINDOW["labels"]["Applications"]): (40, 40, 60)}   # dark in the theme's own render too, so only the label is at fault
        plain = self.png(WIDTH, HEIGHT, fill=(200, 190, 180), boxes=dark)
        pic = self.png(WIDTH, HEIGHT, fill=(200, 190, 180), boxes={**dark, ARROW: (250, 240, 220)})
        r = self.judge(pic, plain)
        self.assertEqual(r.returncode, 1)
        self.assertIn("Applications", r.stderr)
        self.assertNotIn("cozydev.app", r.stderr)

    def test_a_picture_that_differs_from_the_theme_outside_the_arrow_is_refused(self):
        pic = self.png(WIDTH, HEIGHT, fill=(200, 190, 180), boxes={ARROW: (250, 240, 220), (600, 300, 4, 4): (0, 0, 0)})
        self.assertEqual(self.judge(pic, self.plain).returncode, 1)

    def test_a_picture_without_its_arrow_is_refused(self):
        self.assertEqual(self.judge(self.plain, self.plain).returncode, 1)

    def test_a_picture_with_its_arrow_and_nothing_else_changed_passes(self):
        pic = self.png(WIDTH, HEIGHT, fill=(200, 190, 180), boxes={ARROW: (250, 240, 220)})
        r = self.judge(pic, self.plain)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_doubling_keeps_every_pixel(self):
        colours = [[(255, 0, 0), (0, 255, 0), (0, 0, 255)], [(10, 20, 30), (250, 128, 7), (1, 1, 1)]]
        source, out = os.path.join(self.tmp, "s.png"), os.path.join(self.tmp, "d.png")
        write_png(source, 3, 2, colours)
        done = subprocess.run([SCRIPT, "double", source, out], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        width, height, pixels = read_png(out)
        self.assertEqual((width, height), (6, 4))
        for y in range(4):
            for x in range(6):
                self.assertEqual(pixels[y][x], colours[y // 2][x // 2], (x, y))


if __name__ == "__main__":
    unittest.main()

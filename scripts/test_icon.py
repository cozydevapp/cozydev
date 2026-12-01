# Tests for icon.py: python3 -I scripts/test_icon.py -v
#
# Each test makes a throwaway folder of masters and small drawings and runs the script on it. What is protected is the
# choice of picture for each size of the set (a drawing of its own wins, otherwise the master by a whole factor, never
# a blur) and the refusal when a size has neither.
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import icon  # noqa: E402

SCRIPT = os.path.join(HERE, "icon.py")


class IconTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def solid(self, size, color):
        return [[color] * size for _ in range(size)]

    def folder(self, master, small, name="art"):
        path = os.path.join(self.tmp, name)
        os.makedirs(path)
        icon.write_png(os.path.join(path, "master.png"), master)
        for size, pixels in small.items():
            icon.write_png(os.path.join(path, f"small-{size}.png"), pixels)
        return path

    def run_icon_raw(self, master, small, badge=None):
        art = self.folder(master, small)
        if badge is not None:
            shutil.copytree(self.folder(*badge, name="badge-art"), os.path.join(art, "badge"))
        out = os.path.join(self.tmp, "out", "Assets.xcassets")
        result = subprocess.run(["python3", "-I", SCRIPT, art, out], capture_output=True, text=True)
        return result.returncode, result.stderr, out

    def run_icon(self, master, small, badge=None):
        code, err, out = self.run_icon_raw(master, small, badge)
        self.assertEqual(code, 0, err)
        return out

    def read(self, out, name, folder="AppIcon.appiconset"):
        return icon.read_png(os.path.join(out, folder, name))

    def test_every_pixel_of_the_master_becomes_one_square_of_its_colour(self):
        master = [[(x * 8, y * 8, 40, 255) for x in range(32)] for y in range(32)]
        big = icon.scale(master, 64)
        for y in range(64):
            for x in range(64):
                self.assertEqual(big[y][x], master[y // 2][x // 2])

    def test_a_size_the_master_does_not_divide_is_refused(self):
        with self.assertRaises(icon.Refusal):
            icon.scale([[(0, 0, 0, 255)] * 32] * 32, 48)

    def test_a_master_that_is_not_square_is_refused_in_the_scripts_own_words(self):
        with self.assertRaises(icon.Refusal) as caught:
            icon.scale([[(0, 0, 0, 255)] * 32] * 31, 62)
        self.assertIn("not square", str(caught.exception))

    def test_a_size_with_a_drawing_of_its_own_uses_it_and_not_the_master(self):
        out = self.run_icon(self.solid(32, (10, 20, 30, 255)), {16: self.solid(16, (200, 100, 50, 255))})
        self.assertEqual(self.read(out, "icon_16x16.png")[0][0], (200, 100, 50, 255))
        self.assertEqual(self.read(out, "icon_32x32.png")[0][0], (10, 20, 30, 255))

    def test_a_size_with_neither_a_drawing_nor_a_whole_factor_stops_the_set(self):
        code, err, _ = self.run_icon_raw(self.solid(256, (10, 20, 30, 255)), {16: self.solid(16, (1, 2, 3, 255))})
        self.assertEqual(code, 1)
        self.assertIn("small-32.png", err)

    def test_the_set_is_the_ten_files_of_a_macos_icon_and_its_contents_file(self):
        small = {n: self.solid(n, (n, 0, 0, 255)) for n in (16, 32, 64, 128)}
        out = self.run_icon(self.solid(256, (9, 9, 9, 255)), small)
        names = sorted(os.listdir(os.path.join(out, "AppIcon.appiconset")))
        self.assertEqual(len(names), 11)
        with open(os.path.join(out, "AppIcon.appiconset", "Contents.json")) as fh:
            images = json.load(fh)["images"]
        self.assertEqual(sorted(i["filename"] for i in images), [n for n in names if n != "Contents.json"])
        self.assertEqual(self.read(out, "icon_512x512@2x.png")[0][0], (9, 9, 9, 255))
        self.assertEqual(len(self.read(out, "icon_512x512@2x.png")), 1024)

    def test_a_badge_folder_makes_a_second_set_from_its_own_drawings(self):
        small = {n: self.solid(n, (n, 0, 0, 255)) for n in (16, 32, 64, 128)}
        badge = (self.solid(256, (7, 7, 7, 255)), {n: self.solid(n, (0, n, 0, 255)) for n in (16, 32, 64, 128)})
        out = self.run_icon(self.solid(256, (9, 9, 9, 255)), small, badge)
        self.assertEqual(self.read(out, "icon_16x16.png", "ThemeBadge.iconset")[0][0], (0, 16, 0, 255))
        self.assertEqual(self.read(out, "icon_16x16.png")[0][0], (16, 0, 0, 255))
        self.assertTrue(os.path.isfile(os.path.join(out, "ThemeBadge.iconset", "Contents.json")))


if __name__ == "__main__":
    unittest.main()

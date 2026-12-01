# Tests for dmg-check: python3 -I scripts/test_dmg_check.py -v
#
# Each test lays a stage folder and a window folder in a temp folder, checks that it passes as laid, changes one thing
# and expects exit 1 and the thing named. What is protected is the refusal: a volume that is not the described window
# (another layout or picture, a missing app or link, a link elsewhere, a stray file, another name) does not pass.
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "dmg-check")


class DmgCheckTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.window = os.path.join(self.tmp, "window")
        self.stage = os.path.join(self.tmp, "stage")
        os.makedirs(self.window)
        os.makedirs(os.path.join(self.stage, "cozydev.app"))
        with open(os.path.join(self.window, "window.json"), "w") as fh:
            json.dump({"volume": "cozydev", "background": ".background.tiff",
                       "items": {"cozydev.app": [1, 2], "Applications": [3, 4]}}, fh)
        for name, data in (("window.dsstore", b"Bud1 layout"), ("background.tiff", b"II* picture")):
            with open(os.path.join(self.window, name), "wb") as fh:
                fh.write(data)
        shutil.copy(os.path.join(self.window, "window.dsstore"), os.path.join(self.stage, ".DS_Store"))
        shutil.copy(os.path.join(self.window, "background.tiff"), os.path.join(self.stage, ".background.tiff"))
        os.symlink("/Applications", os.path.join(self.stage, "Applications"))
        code, err = self.run_check()
        self.assertEqual((code, err), (0, ""))

    def run_check(self, *extra):
        result = subprocess.run(["python3", "-I", SCRIPT, self.stage, "--window", self.window, *extra],
                                capture_output=True, text=True)
        return result.returncode, result.stderr

    def assertRefused(self, *named, extra=()):
        code, err = self.run_check(*extra)
        self.assertEqual(code, 1, err)
        for line in err.splitlines():
            self.assertTrue(line.startswith("dmg-check:"), line)
        for word in named:
            self.assertIn(word, err)

    def test_a_volume_whose_layout_is_not_the_checked_in_one_is_refused(self):
        with open(os.path.join(self.stage, ".DS_Store"), "r+b") as fh:
            fh.seek(3)
            fh.write(b"X")
        self.assertRefused(".DS_Store")

    def test_a_volume_without_the_picture_its_layout_points_at_is_refused(self):
        picture = os.path.join(self.stage, ".background.tiff")
        os.rename(picture, os.path.join(self.stage, "background.tiff"))
        self.assertRefused(".background.tiff")
        os.rename(os.path.join(self.stage, "background.tiff"), picture)
        with open(picture, "ab") as fh:
            fh.write(b"\0")
        self.assertRefused(".background.tiff")
        os.remove(picture)
        self.assertRefused(".background.tiff")

    def test_a_volume_without_its_app_or_its_link_is_refused(self):
        os.rmdir(os.path.join(self.stage, "cozydev.app"))
        self.assertRefused("cozydev.app")
        os.makedirs(os.path.join(self.stage, "cozydev.app"))
        os.remove(os.path.join(self.stage, "Applications"))
        self.assertRefused("Applications")

    def test_a_volume_with_a_file_nobody_put_there_is_refused(self):
        for stray in (".Trashes", "README"):
            path = os.path.join(self.stage, stray)
            with open(path, "w") as fh:
                fh.write("x")
            self.assertRefused(stray)
            os.remove(path)

    def test_a_volume_named_otherwise_than_its_layout_was_made_for_is_refused(self):
        self.assertRefused("cozydev-1", extra=("--volume-name", "cozydev-1"))
        code, err = self.run_check("--volume-name", "cozydev")
        self.assertEqual((code, err), (0, ""))

    def test_a_link_that_does_not_lead_to_applications_is_refused(self):
        link = os.path.join(self.stage, "Applications")
        os.remove(link)
        os.symlink("/tmp", link)
        self.assertRefused("Applications")
        os.remove(link)
        os.makedirs(link)
        self.assertRefused("Applications")


if __name__ == "__main__":
    unittest.main()

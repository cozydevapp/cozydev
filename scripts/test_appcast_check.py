# Tests for appcast-check: python3 -I scripts/test_appcast_check.py -v
#
# Each test writes the feed it needs and runs the script on it. What is protected is the refusal: an entry that
# Sparkle would reject or that offers the package to a Mac it cannot run on, or to the wrong place, is not believed.
import os
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "appcast-check")
NS = "http://www.andymatuschak.org/xml-namespaces/sparkle"


def item(build, version="1.0.0", minos="15.0", hardware="arm64", signature="c2ln", length="1234",
         url="https://github.com/cozydevapp/cozydev/releases/download/v1.0.0/cozydev.dmg"):
    """One feed item; a None leaves that part out."""
    parts = [f"<sparkle:version>{build}</sparkle:version>",
             f"<sparkle:shortVersionString>{version}</sparkle:shortVersionString>"]
    if minos is not None:
        parts.append(f"<sparkle:minimumSystemVersion>{minos}</sparkle:minimumSystemVersion>")
    if hardware is not None:
        parts.append(f"<sparkle:hardwareRequirements>{hardware}</sparkle:hardwareRequirements>")
    sig = f' sparkle:edSignature="{signature}"' if signature is not None else ""
    parts.append(f'<enclosure url="{url}" length="{length}" type="application/octet-stream"{sig}/>')
    return "<item><title>cozydev</title>" + "".join(parts) + "</item>"


class AppcastCheckTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)

    def feed(self, *items):
        path = os.path.join(self.tmp.name, f"appcast{len(os.listdir(self.tmp.name))}.xml")
        with open(path, "w") as fh:
            fh.write(f'<?xml version="1.0"?><rss version="2.0" xmlns:sparkle="{NS}"><channel><title>cozydev</title>'
                     + "".join(items) + "</channel></rss>")
        return path

    def run_script(self, *args):
        result = subprocess.run(["python3", "-I", SCRIPT, *args], capture_output=True, text=True)
        return result.returncode, result.stdout, result.stderr

    def entry(self, feed, build, version="1.0.0", minos="15.0", url=None):
        args = ["entry", feed, "--build", str(build), "--version", version, "--minos", minos]
        if url:
            args += ["--url", url]
        code, _, err = self.run_script(*args)
        return code, err

    def highest(self, feed):
        return self.run_script("highest", feed)[1].strip()

    def test_a_whole_entry_passes(self):
        self.assertEqual(self.entry(self.feed(item(build=7)), build=7), (0, ""))

    def test_an_entry_without_a_signature_is_refused(self):
        code, err = self.entry(self.feed(item(build=7, signature=None)), build=7)
        self.assertEqual(code, 1); self.assertIn("edSignature", err)

    def test_two_entries_with_one_build_number_are_refused(self):
        code, err = self.entry(self.feed(item(build=7), item(build=7)), build=7)
        self.assertEqual(code, 1); self.assertIn("two", err)

    def test_an_entry_offered_to_intel_macs_is_refused(self):
        code, err = self.entry(self.feed(item(build=7, hardware=None)), build=7)
        self.assertEqual(code, 1); self.assertIn("arm64", err)

    def test_an_entry_for_an_older_system_than_the_package_is_refused(self):
        code, err = self.entry(self.feed(item(build=7, minos="14.0")), build=7, minos="15.0")
        self.assertEqual(code, 1); self.assertIn("14.0", err)

    def test_an_entry_that_points_somewhere_else_is_refused(self):
        code, err = self.entry(self.feed(item(build=7, url="https://example.com/cozydev.dmg")), build=7,
                               url="https://github.com/cozydevapp/cozydev/releases/download/v1.0.0/cozydev.dmg")
        self.assertEqual(code, 1); self.assertIn("example.com", err)

    def test_the_highest_build_is_read_from_many_and_a_feed_without_items_has_none(self):
        self.assertEqual(self.highest(self.feed(item(build=3), item(build=12), item(build=7))), "12")
        self.assertEqual(self.highest(self.feed()), "0")


if __name__ == "__main__":
    unittest.main()

# Tests for release.sh: python3 -I scripts/test_release.py -v
#
# Each test makes a throwaway clone of this checkout, gives it a tester's identity, lays the working tree's
# scripts/release.sh and App/release.conf over the clone's (the feed's two keys and the team blanked, whatever they
# hold here) and scripts/bundle.sh too, commits, then changes one thing and runs the clone's script. What is protected is the refusal: a
# release that should not be made stops before anything is built and before any call to the network, and what was
# only a dry run, a trial or another commit's build is never published.
import os
import re
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
BLANKED = ("PUBLIC_KEY", "TEST_PUBLIC_KEY", "TEAM_ID")


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.clone = os.path.join(self.tmp, "clone")
        subprocess.run(["git", "clone", "-q", "--no-hardlinks", ROOT, self.clone], check=True, capture_output=True)
        self.git("config", "user.name", "Tester")
        self.git("config", "user.email", "tester@example.com")
        shutil.copy(os.path.join(ROOT, "scripts", "release.sh"), os.path.join(self.clone, "scripts", "release.sh"))
        shutil.copy(os.path.join(ROOT, "App", "release.conf"), os.path.join(self.clone, "App", "release.conf"))
        shutil.copy(os.path.join(ROOT, "scripts", "bundle.sh"), os.path.join(self.clone, "scripts", "bundle.sh"))
        shutil.copy(os.path.join(ROOT, "scripts", "dmg-check"), os.path.join(self.clone, "scripts", "dmg-check"))
        shutil.rmtree(os.path.join(self.clone, "App", "dmg"), True)
        shutil.copytree(os.path.join(ROOT, "App", "dmg"), os.path.join(self.clone, "App", "dmg"))
        self.conf(**{key: "" for key in BLANKED})
        self.commit()

    def git(self, *args):
        return subprocess.run(["git", "-C", self.clone, *args], check=True, capture_output=True, text=True).stdout

    def write(self, path, data):
        full = os.path.join(self.clone, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as fh:
            fh.write(data)

    def conf(self, **values):
        """Sets the given lines of the clone's App/release.conf."""
        path = os.path.join(self.clone, "App", "release.conf")
        with open(path) as fh:
            text = fh.read()
        for key, value in values.items():
            text, count = re.subn(rf"^{key}=.*$", f"{key}={value}", text, flags=re.M)
            self.assertEqual(count, 1, key)
        with open(path, "w") as fh:
            fh.write(text)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "A change")

    def head(self):
        return self.git("rev-parse", "HEAD").strip()

    def feed_with_build(self, build):
        """A published feed, outside the clone, whose one entry carries the build."""
        path = os.path.join(self.tmp, f"feed-{build}.xml")
        with open(path, "w") as fh:
            fh.write('<?xml version="1.0" encoding="utf-8"?>\n'
                     '<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">\n'
                     f'<channel><item><sparkle:version>{build}</sparkle:version></item></channel></rss>\n')
        return path

    def ready_to_build(self):
        """What the refusals ahead of the feed ask for, in the clone's ignored folders: smoke's word on HEAD and
        stand-ins for Sparkle's two tools, which nothing runs."""
        self.write("build/smoke.passed", self.head() + "\n")
        for tool in ("generate_appcast", "sign_update"):
            path = os.path.join(self.clone, ".build", "artifacts", "x", "Sparkle", "bin", tool)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as fh:
                fh.write("#!/bin/sh\nexit 1\n")
            os.chmod(path, 0o755)

    def finished_folder(self, mode, commit):
        """build/release/1.0.0-1/ (the clone's version and build) with its mode and commit files."""
        folder = os.path.join(self.clone, "build", "release", "1.0.0-1")
        os.makedirs(folder, exist_ok=True)
        for name, value in (("mode", mode), ("commit", commit)):
            with open(os.path.join(folder, name), "w") as fh:
                fh.write(value + "\n")

    def release(self, *args, path=None):
        env = {key: value for key, value in os.environ.items() if not key.startswith("COZYDEV_")}
        if path:
            env["PATH"] = path + os.pathsep + env["PATH"]
        result = subprocess.run([os.path.join(self.clone, "scripts", "release.sh"), *args], cwd=self.clone,
                                env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        return result.returncode, result.stderr

    def assertNothingBuilt(self):
        self.assertFalse(os.path.exists(os.path.join(self.clone, "build", "cozydev.app")))

    def test_a_working_tree_that_is_not_clean_is_refused_before_anything_is_built(self):
        self.write("README.md", "changed\n")
        code, err = self.release("--dry-run")
        self.assertEqual(code, 1); self.assertIn("not clean", err); self.assertNothingBuilt()

    def test_a_release_without_its_window_files_is_refused_before_anything_is_built(self):
        os.remove(os.path.join(self.clone, "App", "dmg", "window.dsstore")); self.commit()
        code, err = self.release("--dry-run")
        self.assertEqual(code, 1); self.assertIn("window.dsstore", err); self.assertNothingBuilt()

    def test_a_release_without_the_feeds_key_or_the_team_is_refused_and_names_the_file(self):
        code, err = self.release()
        self.assertEqual(code, 1); self.assertIn("App/release.conf", err); self.assertNothingBuilt()

    def test_a_build_number_that_does_not_rise_above_the_feeds_is_refused(self):
        self.conf(BUILD="5", PUBLIC_KEY="k", TEAM_ID="ABCDE12345"); self.commit(); self.ready_to_build()
        code, err = self.release("--feed-file", self.feed_with_build(5))
        self.assertEqual(code, 1); self.assertIn("does not rise above 5", err); self.assertNothingBuilt()

    def test_a_release_without_its_notes_is_refused(self):
        self.conf(VERSION="1.0.1", BUILD="2", PUBLIC_KEY="k", TEAM_ID="ABCDE12345"); self.commit()
        code, err = self.release("--feed-file", self.feed_with_build(1))
        self.assertEqual(code, 1); self.assertIn("App/notes/1.0.1.md", err); self.assertNothingBuilt()

    def test_a_commit_smoke_has_not_passed_on_is_refused(self):
        self.conf(BUILD="2", PUBLIC_KEY="k", TEAM_ID="ABCDE12345"); self.commit()
        code, err = self.release("--feed-file", self.feed_with_build(1))
        self.assertEqual(code, 1); self.assertIn("smoke", err); self.assertNothingBuilt()

    def test_what_was_only_a_dry_run_or_a_trial_is_never_published(self):
        for mode in ("dry-run", "test"):
            self.finished_folder(mode=mode, commit=self.head())
            code, err = self.release("--publish")
            self.assertEqual(code, 1); self.assertIn(mode, err)

    def test_a_release_built_from_another_commit_is_never_published(self):
        self.finished_folder(mode="release", commit="0" * 40)
        code, err = self.release("--publish")
        self.assertEqual(code, 1); self.assertIn("not HEAD", err)

    def test_a_submission_the_notary_has_not_finished_in_time_is_named_with_the_way_to_wait_for_it(self):
        # The account's first submission sat "In Progress" past the script's 30 minutes (2026-11-28), and notarytool
        # said so on stderr with exit 124, the id in its JSON; the script said it had been given no id at all. A line of
        # progress before the JSON must not hide the id either.
        submission = "d92cec05-9b9f-4a03-83d1-802dc835abda"
        self.write("scripts/bundle.sh", "#!/bin/sh\nmkdir -p build/cozydev.app/Contents\n")
        self.write("scripts/bundle-check", "#!/bin/sh\nexit 0\n")
        for name in ("scripts/bundle.sh", "scripts/bundle-check"):
            os.chmod(os.path.join(self.clone, name), 0o755)
        self.conf(TEST_PUBLIC_KEY="k", TEAM_ID="ABCDE12345"); self.commit(); self.ready_to_build()
        stubs = os.path.join(self.tmp, "stubs")
        os.makedirs(stubs)
        for name, body in (
            ("security", 'echo \'  1) 0000 "Developer ID Application: Someone (ABCDE12345)"\''),
            ("xcrun", 'case "$1 $2" in\n'
                      '  "notarytool history") exit 0 ;;\n'
                      '  "notarytool submit") echo "Conducting pre-submission checks for app.zip..." >&2;'
                      ' echo \'{"message":"Timeout of 1800 second(s) was reached before'
                      ' processing completed.","id":"' + submission + '"}\' >&2; exit 124 ;;\n'
                      'esac\nexit 1'),
        ):
            with open(os.path.join(stubs, name), "w") as fh:
                fh.write("#!/bin/sh\n" + body + "\n")
            os.chmod(os.path.join(stubs, name), 0o755)
        code, err = self.release("--test", "--feed-url", "http://192.168.64.1:8000/appcast.xml", path=stubs)
        self.assertEqual(code, 1)
        self.assertIn(submission, err)
        self.assertIn(f"notarytool wait {submission}", err)

    def test_a_package_for_everyone_takes_its_build_number_only_from_the_committed_file(self):
        env = {key: value for key, value in os.environ.items() if not key.startswith("COZYDEV_")}
        env.update(COZYDEV_CHANNEL="release", COZYDEV_BUILD="7")
        self.conf(PUBLIC_KEY="k"); self.commit()
        result = subprocess.run([os.path.join(self.clone, "scripts", "bundle.sh")], cwd=self.clone, env=env,
                                stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 1); self.assertIn("COZYDEV_BUILD", result.stderr)
        self.assertNothingBuilt()


if __name__ == "__main__":
    unittest.main()

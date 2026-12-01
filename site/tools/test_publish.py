# Tests for publish.py: python3 -I site/tools/test_publish.py -v
#
# publish.py is run the way its owner runs it: in a terminal, which the test makes with a pty. Every test lays out into a
# bare repository of its own, never anywhere else. What is protected is that nothing reaches the remote without the
# typed word, a passing check, a working download and the word list, that the blank page can go first and the site
# replaces it whole, and that the commit carries the checkout's identity and not the clone's.
import functools
import http.server
import os
import pty
import subprocess
import sys
import tempfile
import threading
import unittest
import warnings
from types import SimpleNamespace

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "publish.py")
CHECKOUT = os.path.dirname(os.path.dirname(HERE))


PAGE = ('<!doctype html><title>cozydev</title><meta name="robots" content="x">'
        '<a href="https://github.com/cozydevapp/cozydev/releases/latest/download/cozydev.dmg">Download for macOS</a>'
        '<img src="media/another-tab.jpg">')
BLANK = '<!doctype html><meta name="robots" content="noindex"><title>cozydev</title><p>cozydev</p>'


def git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True, check=True).stdout.strip()


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass


class PublishTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.remote = self.path("remote.git")
        git("init", "--bare", "-b", "main", self.remote)
        self.clone = self.path("clone")
        git("clone", self.remote, self.clone)
        git("config", "--local", "user.name", "Someone Else", cwd=self.clone)
        git("config", "--local", "user.email", "else@example.invalid", cwd=self.clone)
        self.out = self.path("build")
        self.write_out("out/index.html", PAGE)
        self.write_out("out/css/page.css", "body{margin:0}")
        self.write_out("out/media/another-tab.jpg", "jpg")
        self.write_out("out/CNAME", "cozydev.io\n")
        self.write_out("out/.nojekyll", "")
        self.write_out("placeholder/index.html", BLANK)
        self.write_out("placeholder/CNAME", "cozydev.io\n")
        self.write_out("placeholder/.nojekyll", "")
        self.words = self.path("one.words")
        with open(self.words, "w") as f:
            f.write("zzzunlistedzzz\n")
        site = self.path("served")
        os.makedirs(site)
        with open(os.path.join(site, "cozydev.dmg"), "wb") as f:
            f.write(b"dmg")
        self.httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0),
                                                     functools.partial(Quiet, directory=site))
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()
        self.addCleanup(self.httpd.server_close)
        self.addCleanup(self.httpd.shutdown)

    def path(self, *p):
        return os.path.join(self.tmp.name, *p)

    def url(self, p):
        return "http://127.0.0.1:%d%s" % (self.httpd.server_address[1], p)

    def write_out(self, rel, text):
        full = os.path.join(self.out, rel)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        if rel == "index.html":
            rel = "out/index.html"
            full = os.path.join(self.out, rel)
        with open(full, "w") as f:
            f.write(text)

    def commit_to_clone(self, name):
        with open(os.path.join(self.clone, name), "w") as f:
            f.write("x")
        git("add", name, cwd=self.clone)
        git("commit", "-m", "stray", cwd=self.clone)
        git("push", "origin", "HEAD:main", cwd=self.clone)

    def publish(self, what, typed, download=None, words=None, repo=None, media_base=None):
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env["COZYDEV_SITE_REPO"] = repo or self.clone
        cmd = [sys.executable, "-I", SCRIPT, what, "--out", self.out, "--words", words or self.words]
        if download:
            cmd += ["--download-url", download]
        if media_base:
            cmd += ["--media-base", media_base]
        r, w = os.pipe()
        with warnings.catch_warnings():
            # pty.fork warns that the process has threads (the test's own download server); the child execs a fresh
            # interpreter at once, so there is no deadlock to fear, and the warning would only bury the output.
            # (Scoped here: unittest's runner resets any filter set at the top of the module.)
            warnings.filterwarnings("ignore", message=r".*is multi-threaded, use of forkpty",
                                    category=DeprecationWarning)
            pid, fd = pty.fork()
        if pid == 0:
            os.close(r)
            os.dup2(w, 2)
            os.execve(sys.executable, cmd, env)
        os.close(w)
        os.write(fd, typed.encode())
        err = b""
        while True:
            chunk = os.read(r, 4096)
            if not chunk:
                break
            err += chunk
        os.close(r)
        try:
            while os.read(fd, 4096):
                pass
        except OSError:
            pass
        _, status = os.waitpid(pid, 0)
        os.close(fd)
        return SimpleNamespace(returncode=os.waitstatus_to_exitcode(status), stderr=err.decode())

    def remote_commits(self):
        r = subprocess.run(["git", "rev-list", "--count", "main"], cwd=self.remote, capture_output=True, text=True)
        return r.stdout.strip() if r.returncode == 0 else "0"

    def remote_files(self):
        return git("ls-tree", "-r", "--name-only", "main", cwd=self.remote).splitlines()

    def remote_tip(self, fmt):
        return git("log", "-1", "--format=" + fmt, "main", cwd=self.remote)

    def checkout_identity(self):
        return "%s <%s>" % (git("config", "--local", "user.name", cwd=CHECKOUT),
                            git("config", "--local", "user.email", cwd=CHECKOUT))

    def test_nothing_is_laid_out_without_the_word(self):
        before = self.remote_commits()
        r = self.publish("placeholder", typed="yes\n")
        self.assertEqual(r.returncode, 1)
        self.assertIn("nothing published", r.stderr)
        self.assertEqual(self.remote_commits(), before)

    def test_the_site_is_not_laid_out_while_its_download_answers_no(self):
        before = self.remote_commits()
        r = self.publish("site", typed="publish\n", download=self.url("/missing.dmg"))
        self.assertEqual(r.returncode, 1)
        self.assertIn("missing.dmg", r.stderr)
        self.assertEqual(self.remote_commits(), before)

    def test_the_blank_page_goes_out_before_there_is_a_download_and_the_site_replaces_it_whole(self):
        r = self.publish("placeholder", typed="publish\n", download=self.url("/missing.dmg"))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(sorted(self.remote_files()), [".nojekyll", "CNAME", "index.html"])
        self.commit_to_clone("stray.txt")
        r = self.publish("site", typed="publish\n", download=self.url("/cozydev.dmg"))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertNotIn("stray.txt", self.remote_files())
        self.assertIn("css/page.css", self.remote_files())

    def test_a_tree_that_fails_its_check_is_not_laid_out(self):
        self.write_out("index.html", '<img src="https://example.com/a.png">')
        before = self.remote_commits()
        r = self.publish("site", typed="publish\n", download=self.url("/cozydev.dmg"))
        self.assertEqual(r.returncode, 1)
        self.assertEqual(self.remote_commits(), before)

    def test_a_site_built_on_a_media_base_goes_out_with_that_base(self):
        self.write_out("index.html", PAGE + '<img src="https://media.example/media/the-context.jpg">')
        r = self.publish("site", typed="publish\n", download=self.url("/cozydev.dmg"), media_base="https://media.example/")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("index.html", self.remote_files())

    def test_nothing_is_laid_out_unguarded_where_the_word_list_is_missing(self):
        before = self.remote_commits()
        r = self.publish("placeholder", typed="publish\n", words=self.path("no-such.words"))
        self.assertEqual(r.returncode, 1)
        self.assertIn("no-such.words", r.stderr)
        self.assertEqual(self.remote_commits(), before)

    def test_what_is_laid_out_carries_the_checkouts_identity_whatever_the_clone_says(self):
        r = self.publish("placeholder", typed="publish\n")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.remote_tip("%an <%ae>|%cn <%ce>"), "{0}|{0}".format(self.checkout_identity()))
        self.assertNotIn("Someone Else", self.remote_tip("%an %cn"))

    def test_a_clone_holding_a_commit_the_remote_lacks_is_refused_and_never_reported_as_laid_out(self):
        self.assertEqual(self.publish("placeholder", typed="publish\n").returncode, 0)
        with open(os.path.join(self.clone, "unpushed.txt"), "w") as f:
            f.write("x")
        git("add", "unpushed.txt", cwd=self.clone)
        git("commit", "-m", "kept locally", cwd=self.clone)
        before = self.remote_commits()
        r = self.publish("placeholder", typed="publish\n")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not level with origin/main", r.stderr)
        self.assertEqual(self.remote_commits(), before)

    def test_a_clone_behind_its_remote_is_refused_not_pushed_over(self):
        self.assertEqual(self.publish("placeholder", typed="publish\n").returncode, 0)
        other = self.path("other")
        git("clone", self.remote, other)
        with open(os.path.join(other, "elsewhere.txt"), "w") as f:
            f.write("x")
        git("add", "elsewhere.txt", cwd=other)
        git("-c", "user.name=O", "-c", "user.email=o@example.invalid", "commit", "-m", "elsewhere", cwd=other)
        git("push", "origin", "HEAD:main", cwd=other)
        before = self.remote_commits()
        r = self.publish("placeholder", typed="publish\n")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not level with origin/main", r.stderr)
        self.assertEqual(self.remote_commits(), before)

    def test_a_folder_inside_a_clone_is_not_taken_for_the_clone(self):
        os.makedirs(os.path.join(self.clone, "sub"))
        r = self.publish("placeholder", typed="publish\n", repo=os.path.join(self.clone, "sub"))
        self.assertEqual(r.returncode, 1)
        self.assertIn("top of a clone", r.stderr)

    def test_the_repository_the_script_stands_in_is_never_emptied(self):
        r = self.publish("placeholder", typed="publish\n", repo=CHECKOUT)
        self.assertEqual(r.returncode, 1)
        self.assertIn("the repository this script stands in", r.stderr)

    def test_a_clone_git_cannot_read_is_not_taken_for_clean(self):
        with open(os.path.join(self.clone, ".git", "HEAD"), "w") as f:
            f.write("garbage\n")
        r = self.publish("placeholder", typed="publish\n")
        self.assertEqual(r.returncode, 1)
        self.assertIn("not a clean git clone", r.stderr)


if __name__ == "__main__":
    unittest.main()

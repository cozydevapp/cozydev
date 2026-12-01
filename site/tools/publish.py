#!/usr/bin/env python3
"""Lays the built site into its repository: python3 -I site/tools/publish.py placeholder|site [options]

  placeholder   the blank page (build/site/placeholder), which can go out before there is a download
  site          the whole site (build/site/out); its download address must answer 200 to anyone

  --download-url <url>   the address asked for a 200 before the site goes out; it changes nothing in the page,
                         whose buttons point at the release's (default: that address)
  --media-base <url>     the base the site was built with (build.py --media-base), which its check then allows
  --words <file>         the guard's word list (default: the checkout's own)
  --out <dir>            where build.py wrote (default build/site)

Needs COZYDEV_SITE_REPO: the absolute path of a clean clone of the site's repository. Refuses, one line on stderr
beginning `publish:` and exit 1, before anything is copied. Reads the word from /dev/tty and from nowhere else, as
scripts/release.sh does: it is run in a terminal, never by a session. Standard library only.
"""
import argparse
import os
import shutil
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CHECK = os.path.join(HERE, "check.py")
DEFAULT_WORDS = os.path.join(ROOT, "docs", "public-check.words")
DOWNLOAD = "https://github.com/cozydevapp/cozydev/releases/latest/download/cozydev.dmg"
MESSAGES = {"placeholder": "cozydev.io holds its address", "site": "cozydev.io"}
FOLDERS = {"placeholder": "placeholder", "site": "out"}


class Refusal(Exception):
    pass


def git(repo, *args, config=()):
    cmd = ["git"]
    for c in config:
        cmd += ["-c", c]
    r = subprocess.run(cmd + ["-C", repo, *args], capture_output=True, text=True)
    if r.returncode != 0:
        raise Refusal("git %s failed: %s" % (args[0], ((r.stderr or r.stdout).strip().splitlines() or [""])[-1]))
    return r.stdout.strip()


def own_config(key):
    r = subprocess.run(["git", "-C", ROOT, "config", "--local", key], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def download_answers(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "cozydev-site-publish"}),
                                    timeout=30) as r:
            return r.status == 200
    except Exception:
        return False


def toplevel(path):
    r = subprocess.run(["git", "-C", path, "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    return os.path.realpath(r.stdout.strip()) if r.returncode == 0 and r.stdout.strip() else None


def common_dir(path):
    r = subprocess.run(["git", "-C", path, "rev-parse", "--path-format=absolute", "--git-common-dir"],
                       capture_output=True, text=True)
    return os.path.realpath(r.stdout.strip()) if r.returncode == 0 and r.stdout.strip() else None


def origin_url(path):
    r = subprocess.run(["git", "-C", path, "config", "--get", "remote.origin.url"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def refuse_the_wrong_folder(repo):
    """The clone is emptied before the tree goes in, so it must be the site's clone and nothing else."""
    real = os.path.realpath(repo)
    mine = common_dir(ROOT)
    if real == os.path.realpath(ROOT) or toplevel(repo) == toplevel(ROOT) or (mine and common_dir(repo) == mine):
        raise Refusal("%s is the repository this script stands in, not the site's clone" % repo)
    status = subprocess.run(["git", "-C", repo, "status", "--porcelain"], capture_output=True, text=True)
    if status.returncode != 0 or status.stdout.strip():
        raise Refusal("%s is not a clean git clone" % repo)
    if toplevel(repo) != real:
        raise Refusal("%s is not the top of a clone" % repo)
    url = origin_url(repo)
    if url and url == origin_url(ROOT):
        raise Refusal("%s has this checkout's origin, not the site's repository" % repo)


def refuse_unless_level(repo):
    """A clone that is behind its remote cannot push; one that is ahead holds what was never pushed."""
    git(repo, "fetch", "origin")
    head = subprocess.run(["git", "-C", repo, "rev-parse", "-q", "--verify", "HEAD"], capture_output=True, text=True)
    tip = subprocess.run(["git", "-C", repo, "rev-parse", "-q", "--verify", "origin/main"], capture_output=True,
                         text=True)
    if head.stdout.strip() != tip.stdout.strip():
        raise Refusal("%s is not level with origin/main (HEAD %s, origin/main %s); make it level by hand"
                      % (repo, head.stdout.strip()[:9] or "none", tip.stdout.strip()[:9] or "none"))


def refuse_unless_ready(args):
    repo = os.environ.get("COZYDEV_SITE_REPO", "")
    if not repo or not os.path.isabs(repo):
        raise Refusal("COZYDEV_SITE_REPO must be the absolute path of a clean clone of the site's repository")
    if not os.path.isdir(repo):
        raise Refusal("%s is not a clean git clone" % repo)
    refuse_the_wrong_folder(repo)
    name, email = own_config("user.name"), own_config("user.email")
    if not name or not email:
        raise Refusal("this checkout has no user.name and user.email of its own (git config --local)")
    if not os.path.isfile(args.words):
        raise Refusal("the word list is not there: %s" % args.words)
    tree = os.path.join(os.path.abspath(args.out), FOLDERS[args.what])
    if not os.path.isdir(tree):
        raise Refusal("%s is not built (run build.py)" % tree)
    mode = "built" if args.what == "site" else "blank"
    command = [sys.executable, "-I", CHECK, mode, tree, "--words", args.words]
    if args.media_base:
        command += ["--media-base", args.media_base]
    r = subprocess.run(command, capture_output=True, text=True)
    if r.returncode != 0:
        first = (r.stdout.strip().splitlines() or ["its check failed"])[0]
        raise Refusal("the check of %s fails, %s" % (tree, first))
    if args.what == "site" and not download_answers(args.download_url):
        raise Refusal("the download does not answer 200 to anyone yet: %s" % args.download_url)
    refuse_unless_level(repo)
    return repo, tree, name, email


def ask_for_the_word(what):
    try:
        with open("/dev/tty", "w") as tty:
            tty.write("publish: type publish to lay the %s into the site's repository: " % what)
            tty.flush()
        with open("/dev/tty") as tty:
            word = tty.readline().strip()
    except OSError:
        raise Refusal("publishing asks for the word on a terminal, and there is none")
    if word != "publish":
        raise Refusal("nothing published")


def lay_out(repo, tree, what, name, email):
    for n in os.listdir(repo):
        if n == ".git":
            continue
        p = os.path.join(repo, n)
        shutil.rmtree(p) if os.path.isdir(p) and not os.path.islink(p) else os.remove(p)
    shutil.copytree(tree, repo, dirs_exist_ok=True)
    git(repo, "add", "-A")
    tip = subprocess.run(["git", "-C", repo, "rev-parse", "-q", "--verify", "origin/main"], capture_output=True)
    if tip.returncode == 0 and subprocess.run(["git", "-C", repo, "diff", "--cached", "--quiet", "origin/main"]
                                              ).returncode == 0:
        print("publish: origin/main already holds this; nothing to commit")
        return
    git(repo, "commit", "-m", MESSAGES[what], config=("user.name=" + name, "user.email=" + email))
    git(repo, "push", "origin", "HEAD:refs/heads/main")
    print("publish: laid out the %s" % what)


def main(argv):
    ap = argparse.ArgumentParser(prog="publish.py")
    ap.add_argument("what", choices=("placeholder", "site"))
    ap.add_argument("--download-url", default=DOWNLOAD)
    ap.add_argument("--media-base", default="")
    ap.add_argument("--words", default=DEFAULT_WORDS)
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "site"))
    args = ap.parse_args(argv)
    try:
        repo, tree, name, email = refuse_unless_ready(args)
        ask_for_the_word(args.what)
        lay_out(repo, tree, args.what, name, email)
    except Refusal as why:
        print("publish: %s" % why, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

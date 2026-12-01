#!/usr/bin/env python3
"""Builds the site into one folder: python3 -I site/tools/build.py [--media-base <url>] [--out build/site]

  <out>/out/          site/src without placeholder.html, <out>/media copied in but for its .key files and clips.js
                      (which becomes js/clips.js), CNAME and .nojekyll; with --media-base every `media/` prefix in
                      the markup and in js/clips.js is that base
  <out>/placeholder/  placeholder.html as index.html, CNAME and .nojekyll
  <out>/measure/      baseline.html (the first highlight's clip alone, looping) and frame.html?w=&h=&to= (../out/
                      index.html in an iframe of that size, scrolled); for headless Chrome with
                      --allow-file-access-from-files only, Safari reads nothing outside a local page's folder

Standard library only.
"""
import argparse
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(ROOT, "site", "src")
DOMAIN = "cozydev.io\n"
FIRST_HIGHLIGHT = "another-tab"
MEDIA_PREFIX = re.compile(r"""(?<=["'(=\s,])media/""")

FRAME = """<!doctype html>
<meta charset="utf-8">
<title>frame</title>
<style>html,body{margin:0;background:#000}iframe{border:0;display:block}</style>
<iframe id="f" src="../out/index.html"></iframe>
<script>
var q = new URLSearchParams(location.search), f = document.getElementById("f");
f.width = q.get("w") || 1280; f.height = q.get("h") || 800;
f.addEventListener("load", function () {
  f.contentDocument.documentElement.style.scrollBehavior = "auto";
  f.contentWindow.scrollTo(0, +(q.get("to") || 0));
});
</script>
"""

BASELINE = """<!doctype html>
<meta charset="utf-8">
<title>baseline</title>
<style>html,body{margin:0;background:#000}video{display:block;width:100%%}</style>
<video src="%s" autoplay loop muted playsinline></video>
"""


def reset(folder):
    shutil.rmtree(folder, ignore_errors=True)
    os.makedirs(folder)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


def rebase(text, base):
    return MEDIA_PREFIX.sub(lambda m: base, text)


def first_highlight(clips_js):
    try:
        with open(clips_js) as f:
            text = f.read()
        listing = json.loads(text[text.index("{"):text.rindex("}") + 1])
    except (OSError, ValueError):
        return None
    return listing.get(FIRST_HIGHLIGHT)


def build(out, base=None):
    media = os.path.join(out, "media")
    clips_js = os.path.join(media, "clips.js")
    site, blank, measure = (os.path.join(out, n) for n in ("out", "placeholder", "measure"))
    for d in (site, blank, measure):
        reset(d)

    for d, _, names in os.walk(SRC):
        for n in names:
            rel = os.path.relpath(os.path.join(d, n), SRC)
            if rel == "placeholder.html":
                continue
            dest = os.path.join(site, rel)
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            shutil.copy(os.path.join(d, n), dest)
    if os.path.isdir(media):
        for n in sorted(os.listdir(media)):
            if n.endswith(".key") or n == "clips.js" or not os.path.isfile(os.path.join(media, n)):
                continue
            os.makedirs(os.path.join(site, "media"), exist_ok=True)
            shutil.copy(os.path.join(media, n), os.path.join(site, "media", n))
    if os.path.isfile(clips_js):
        os.makedirs(os.path.join(site, "js"), exist_ok=True)
        shutil.copy(clips_js, os.path.join(site, "js", "clips.js"))
    write(os.path.join(site, "CNAME"), DOMAIN)
    write(os.path.join(site, ".nojekyll"), "")

    if base:
        base = base if base.endswith("/") else base + "/"
        targets = [os.path.join(site, "js", "clips.js")]
        for d, _, names in os.walk(site):
            targets += [os.path.join(d, n) for n in names if n.endswith(".html")]
        for t in targets:
            if os.path.isfile(t):
                with open(t) as f:
                    text = f.read()
                write(t, rebase(text, base))

    shutil.copy(os.path.join(SRC, "placeholder.html"), os.path.join(blank, "index.html"))
    write(os.path.join(blank, "CNAME"), DOMAIN)
    write(os.path.join(blank, ".nojekyll"), "")

    clip = first_highlight(clips_js)
    if clip:
        name = os.path.basename(clip["src"])
        shutil.copy(os.path.join(media, name), os.path.join(measure, name))
        write(os.path.join(measure, "baseline.html"), BASELINE % name)
        write(os.path.join(measure, "frame.html"), FRAME)


def main(argv):
    ap = argparse.ArgumentParser(prog="build.py")
    ap.add_argument("--media-base")
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "site"))
    args = ap.parse_args(argv)
    build(os.path.abspath(args.out), args.media_base)
    print("build: %s" % os.path.abspath(args.out))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
"""Checks the cozydev.io site: python3 -I site/tools/check.py source|built|blank <dir> [options].

  source [<dir>]   no address with a host but the allowed ones, every local link, picture and #fragment leads somewhere
  built <dir>      all of source with media/ and js/clips.js held to the files, the page stands without script
                   (download button and first picture are in its markup), it does not hide from search, the guard
                   passes, and the weights and the contrasts are said   [--media-base <url>] [--words <file>]
  blank <dir>      the launch's placeholder says nothing but its name    [--words <file>]

One finding a line, `<file>: <what>`; exit 1 when any finding fails. Standard library only.
"""
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
GUARD = os.path.join(ROOT, "scripts", "public-check")
DEFAULT_WORDS = os.path.join(ROOT, "docs", "public-check.words")
DOWNLOAD = "https://github.com/cozydevapp/cozydev/releases/latest/download/cozydev.dmg"
OWN_SITE = "https://cozydev.io"
GITHUB = "https://github.com/cozydevapp/"
NAMESPACE = "http://www.w3.org/"
FIRST_HIGHLIGHT = "another-tab"
OPENING_FILM = "img/opening-man.mp4"
OPENING_FONT = "fonts/jetbrains-mono.woff2"
LIMITS = {True: 3.0, False: 4.5}     # WCAG 2 AA: large text, small text

# The text roles the contrast table judges (see judge): {"name", "token", "large", "on": "sky"|"glass"|"band",
# "skies": [names of skies the text stands over], "stops": [indices of the sky's five stops it spans]}. A sky is a clip's
# own (its name), the page's copy of a highlight's (`page:<name>`, page_copy), `dusk` or `night`, or `a>b@f`, the sky
# the scroll passes a share f of the way from a to b. Text "on" a band stands free on a sky where it holds, and on the
# band (--band-fill) where it would not, as window.js lays it (WINDOW.banded).
# The first sheet is the clip itself, so its text is judged on each clip's own sky, the welcome's among them: the bar
# (wordmark and GitHub) at the top stop, the greeting and its comment line over the top three, and the choices at the
# bottom. The greeting's rows run from 62 to the comment line's foot at 162 on a computer (100 to 240 on a phone, where
# the line wraps to four rows), and the film covers the view anchored at its lower right, so a view wider than the film
# shows a share of it further down: over the views the page is made for, 1000 x 650 and larger from 16:10 to 21:9
# (2560 x 1080, 3440 x 1440, and 1920 x 800 at 2.4:1) and phones from 360 x 640 to 430 x 932 on the standing film,
# they lie between the film's shares 0.05 and 0.43 (worked out with VIEW.cover's rule), within its top three stops. The sheets below stand on the page's sky, which
# is the shown highlight's page copy toned by the scroll. Where each text below the first sheet stands was read in
# headless Chrome at 1000 x 650, 1280 x 800, 1440 x 900, 1920 x 1080, 820 x 1180 and 390 x 844, and the shares below
# were worked out from them by hand (with a throwaway simulation of the scroll, not kept in the repository), the scroll
# taking the window's sky to dusk over the first 45 % of the page's length and to night over the rest: the second sheet
# anywhere in the view from a scroll of 1 % on, before dusk for its heading and lead, the labels and cards on until a
# little past it; the third sheet from at least a quarter of the way from dusk to night (0.28 at the least of those
# sizes), and the foot from at least 0.65 of it (0.69). The requirements pills stand under the second and third sheets'
# leads. A change to the page's lengths means reading them again.
HIGHLIGHTS = ["another-tab", "the-context", "a-question", "his-own-day", "a-question-at-night", "commits"]
FIRST = HIGHLIGHTS + ["welcome"]
PAGE = ["page:" + n for n in HIGHLIGHTS]
ALL_STOPS = [0, 1, 2, 3, 4]
THIRD = ["dusk>night@0.25", "night"]
FOOT = ["dusk>night@0.65", "night"]
ROLES = [
    {"name": "wordmark", "token": "--text-on-sky", "large": True, "on": "sky", "skies": FIRST, "stops": [0]},
    {"name": "GitHub link", "token": "--text-on-glass", "large": False, "on": "glass", "skies": FIRST, "stops": [0]},
    {"name": "greeting and comment line", "token": "--text-on-sky", "large": False, "on": "band", "skies": FIRST,
     "stops": [0, 1, 2]},
    {"name": "choices", "token": "--text-on-glass", "large": False, "on": "glass", "skies": FIRST, "stops": [3, 4]},
    {"name": "second sheet's heading", "token": "--text-on-sky", "large": True, "on": "sky", "skies": PAGE + ["dusk"],
     "stops": ALL_STOPS},
    {"name": "second sheet's lead", "token": "--text-on-sky", "large": False, "on": "sky", "skies": PAGE + ["dusk"],
     "stops": ALL_STOPS},
    {"name": "requirements pill", "token": "--text-on-glass", "large": False, "on": "glass",
     "skies": PAGE + ["dusk"] + THIRD, "stops": ALL_STOPS},
    {"name": "group labels", "token": "--text-on-sky", "large": False, "on": "sky",
     "skies": PAGE + ["dusk", "night"], "stops": ALL_STOPS},
    {"name": "cards", "token": "--text-on-glass", "large": False, "on": "glass", "skies": PAGE + ["dusk", "night"],
     "stops": ALL_STOPS},
    {"name": "third sheet's heading", "token": "--text-on-sky", "large": True, "on": "sky", "skies": THIRD, "stops": ALL_STOPS},
    {"name": "third sheet's lead", "token": "--text-on-sky", "large": False, "on": "sky", "skies": THIRD, "stops": ALL_STOPS},
    {"name": "steps", "token": "--text-on-glass", "large": False, "on": "glass", "skies": THIRD, "stops": ALL_STOPS},
    {"name": "foot's cards", "token": "--text-on-glass", "large": False, "on": "glass", "skies": FOOT, "stops": ALL_STOPS},
    {"name": "foot's two lines", "token": "--text-on-sky", "large": False, "on": "sky", "skies": FOOT, "stops": ALL_STOPS},
]
BLANK_FILES = ("index.html", "CNAME", ".nojekyll")   # what publish.py placeholder puts out

URL = re.compile(r"""(?:[A-Za-z][A-Za-z0-9+.-]*:)?//[^\s"'<>)\\]+""")
HOSTED = re.compile(r"""(?:[A-Za-z][A-Za-z0-9+.-]*://|(?<=["'(=])//(?=[\w-]+\.\w))[^\s"'<>)\\]+""")
ANCHOR_HREF = re.compile(r"""<a\b[^>]*?\bhref\s*=\s*(["'])(.*?)\1""", re.I | re.S)
ATTR = re.compile(r"""(?<![\w-])(href|src|poster|srcset)\s*=\s*(["'])(.*?)\2""", re.I | re.S)
CSS_URL = re.compile(r"""url\(\s*["']?([^"')]+)""", re.I)
ID = re.compile(r"""(?<![\w-])id\s*=\s*["']([^"']+)["']""", re.I)
KINDS = (".html", ".css", ".js")


class Findings:
    def __init__(self):
        self.lines = []
        self.failed = False

    def add(self, where, what, fail=True):
        self.lines.append("%s: %s" % (where, what))
        self.failed = self.failed or fail


def read(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read()


def files_under(folder):
    out = []
    for d, _, names in os.walk(folder):
        for n in names:
            out.append(os.path.relpath(os.path.join(d, n), folder))
    return sorted(out)


# ---- contrast ---------------------------------------------------------------------------------------------------

def rgb(h):
    h = h.strip().lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]


def luminance(h):
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(c) for c in rgb(h))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(fg, bg):
    a, b = luminance(fg), luminance(bg)
    hi, lo = max(a, b), min(a, b)
    return (hi + 0.05) / (lo + 0.05)


def over(fg, alpha, bg):
    f, b = rgb(fg), rgb(bg)
    return "#%02x%02x%02x" % tuple(round(x * alpha + y * (1 - alpha)) for x, y in zip(f, b))


def paint(value):
    """A colour as the CSS paints it, `#rrggbb` or `rgb(r g b / a)`: (#rrggbb, alpha)."""
    m = re.match(r"rgb\(\s*(\d+)\s+(\d+)\s+(\d+)\s*(?:/\s*([\d.]+)\s*)?\)$", value.strip())
    if not m:
        return value.strip(), 1.0
    return "#%02x%02x%02x" % tuple(int(m.group(i)) for i in (1, 2, 3)), float(m.group(4) or 1)


def sky_stops(skies, name):
    """A sky's five stops by name; `a>b@f` is the sky the scroll passes on its way from a to b, a share f of the way."""
    if name in skies or ">" not in name:
        return skies[name]
    a, rest = name.split(">", 1)
    b, share = rest.split("@", 1)
    f = float(share)
    return ["#%02x%02x%02x" % tuple(round(x + (y - x) * f) for x, y in zip(rgb(p), rgb(q)))
            for p, q in zip(skies[a], skies[b])]


def page_copy(stops):
    """The page's copy of a highlight's sky (sky.js's pageCopy): its top two stops, where the headline stands, deepened
    just enough for large white text to hold 3:1; a sky that holds already is left as it is."""
    out = []
    for i, c in enumerate(stops):
        f, d = 1.0, c
        while i <= 1 and contrast("#ffffff", d) < LIMITS[True] and f > 0.5:
            f -= 0.01
            d = "#%02x%02x%02x" % tuple(int(v * f + 0.5) for v in rgb(c))   # as Math.round
        out.append(d)
    return out


def banded(fg, stops, indices):
    """Whether small text of colour fg over those of a sky's stops falls under 4.5:1 anywhere, and so stands on a band
    (window.js's WINDOW.banded is the same rule over the view's height)."""
    return min(contrast(fg, stops[i]) for i in indices) < LIMITS[False]


def judge(roles, colours, skies):
    """One row per role: (name, worst ratio, sky name, stop, verdict). Glass, and a band, under its limit fails; free text
    is `under`. Text on a band is judged on the band over each sky where it would not hold free."""
    rows = []
    for role in roles:
        fg = colours[role["token"]]
        limit = LIMITS[bool(role["large"])]
        worst = None
        for sky in role["skies"]:
            stops = sky_stops(skies, sky)
            band = role["on"] == "band" and banded(fg, stops, role["stops"])
            for stop in role["stops"]:
                bg = stops[stop]
                if role["on"] == "glass":
                    bg = over(colours["--glass"], float(colours["--glass-alpha"]), bg)
                elif band:
                    bg = over(*paint(colours["--band-fill"]), bg)
                ratio = contrast(fg, bg)
                if worst is None or ratio < worst[0]:
                    worst = (ratio, sky, stop)
        if worst is None:
            continue
        verdict = "ok" if worst[0] >= limit else ("under" if role["on"] == "sky" else "fail")
        rows.append((role["name"], worst[0], worst[1], worst[2], verdict))
    return rows


def token_colours(css):
    m = re.search(r":root\s*\{(.*?)\}", css, re.S)
    return {k: v.strip() for k, v in re.findall(r"(--[\w-]+)\s*:\s*([^;]+);", m.group(1) if m else "")}


def load_clips(folder):
    path = os.path.join(folder, "js", "clips.js")
    if not os.path.isfile(path):
        return None
    text = read(path)
    return json.loads(text[text.index("{"):text.rindex("}") + 1])


def contrast_table(folder, findings):
    tokens = os.path.join(folder, "css", "tokens.css")
    clips = load_clips(folder)
    if not os.path.isfile(tokens) or clips is None:
        findings.add("contrast", "no table: css/tokens.css or js/clips.js is not there", fail=False)
        return
    colours = token_colours(read(tokens))
    skies = {n: c["sky"] for n, c in clips.items() if "sky" in c}
    skies.update({"page:" + n: page_copy(c["sky"]) for n, c in clips.items() if "sky" in c})
    for group in ("sky", "dusk", "night"):
        stops = [colours.get("--%s-%d" % (group, i)) for i in range(5)]
        if all(stops):
            skies[group] = stops
    if not ROLES:
        findings.add("contrast", "no text roles are listed yet", fail=False)
    try:
        rows = judge(ROLES, colours, skies)
    except KeyError as e:
        findings.add("contrast", "no table: %s is not named" % e, fail=False)
        return
    for name, ratio, sky, stop, verdict in rows:
        findings.add("contrast", "%s %.2f : 1 worst at %s stop %d: %s" % (name, ratio, sky, stop, verdict),
                     fail=verdict == "fail")


# ---- source -----------------------------------------------------------------------------------------------------

def allowed(url, start, github_starts, media_base):
    if url == OWN_SITE or url.startswith(OWN_SITE) and url[len(OWN_SITE)] in "/?#":
        return True
    if url.startswith(NAMESPACE):
        return True
    if url.startswith(GITHUB) and start in github_starts:
        return True
    return bool(media_base) and url.startswith(media_base)


def check_addresses(folder, name, text, media_base, findings):
    github_starts = {m.start(2) for m in ANCHOR_HREF.finditer(text)} if name.endswith(".html") else set()
    for m in HOSTED.finditer(text):
        url = m.group(0).rstrip(".,;")
        if not allowed(url, m.start(), github_starts, media_base):
            findings.add(name, "an address at another host: " + url)


def local_target(ref):
    """The path and fragment of a reference that stays on the site, or None for one that leaves it."""
    if ref.startswith("//") or re.match(r"[A-Za-z][A-Za-z0-9+.-]*:", ref):
        return None
    path, _, frag = ref.partition("#")
    return path.partition("?")[0], frag


def check_links(folder, name, text, findings, ids_of, hold):
    """Every local reference names a file, and every #fragment an id. With hold, media/ and js/clips.js are left alone."""
    refs = []
    if name.endswith(".html"):
        for m in ATTR.finditer(text):
            if m.group(1).lower() == "srcset":
                refs += [p.split()[0] for p in m.group(3).split(",") if p.strip()]
            else:
                refs.append(m.group(3).strip())
    if name.endswith((".html", ".css")):
        refs += [r.strip() for r in CSS_URL.findall(text)]
    here = os.path.dirname(name)
    for ref in refs:
        t = local_target(ref) if ref else None
        if t is None:
            continue
        path, frag = t
        if path.startswith("/"):
            rel = path.lstrip("/")
        else:
            rel = os.path.normpath(os.path.join(here, path)) if path else name
        if path.endswith("/") or rel in ("", "."):
            rel = os.path.join("" if rel == "." else rel, "index.html")
        if hold and (rel.startswith("media/") or rel == "js/clips.js"):
            continue
        if not os.path.isfile(os.path.join(folder, rel)):
            findings.add(name, "leads nowhere: " + ref)
        elif frag and rel.endswith(".html") and frag not in ids_of(rel):
            findings.add(name, "leads nowhere: " + ref)


def source_check(folder, findings, media_base=None, hold=True):
    """With hold, media/ and js/clips.js are not looked for: clips.py makes them, and they are there only in `built`."""
    cache = {}

    def ids_of(rel):
        if rel not in cache:
            cache[rel] = set(ID.findall(read(os.path.join(folder, rel))))
        return cache[rel]

    for rel in files_under(folder):
        if rel.endswith(KINDS):
            text = read(os.path.join(folder, rel))
            check_addresses(folder, rel, text, media_base, findings)
            check_links(folder, rel, text, findings, ids_of, hold)


# ---- built ------------------------------------------------------------------------------------------------------

def guard(folder, words, findings, clips=None):
    if not os.path.isfile(words):
        findings.add("guard", "the words file is not there: " + words)
        return
    r = subprocess.run([sys.executable, GUARD, "tree", folder, "--words", words], capture_output=True, text=True)
    if r.returncode == 0:
        return
    findings.add("guard", "the guard exited %d" % r.returncode)
    for line in (r.stdout + r.stderr).splitlines():
        if not line.strip():
            continue
        findings.add("guard", line)
        m = re.search(r"media/([\w-]+)\.(mp4|jpg)", line)
        if m and clips and m.group(1).replace("-phone", "") in clips:
            n = m.group(1).replace("-phone", "")
            findings.add("guard", "  that is a match in encoded bytes of the clip %s (%s): the clip is made again, "
                         "or its still taken a frame later" % (n, json.dumps({k: clips[n].get(k) for k in ("src", "poster")})))


def first_screen(folder, page, phone, clips, opening=False):
    """What the first screen fetches, in bytes: the page, its stylesheets and their fonts, its scripts, the pictures it
    does not leave lazy, and the first clip. Without the opening the first clip is the first highlight with its still
    (the phone's rendition on a phone, which then fetches the phone's still in place of the wide one). With it the first
    clip is the welcome, which has no still, beside the man's film and the terminal's font; the still is not laid."""
    if opening:
        page = re.sub(r"<noscript\b.*?</noscript\s*>", "", page, flags=re.S | re.I)
    css = re.findall(r"""<link\b[^>]*rel\s*=\s*["']stylesheet["'][^>]*>""", page, re.I)
    paths = ["index.html"]
    for tag in css:
        m = re.search(r"""href\s*=\s*["']([^"']+)""", tag)
        if m:
            paths.append(m.group(1))
    paths += re.findall(r"""<script\b[^>]*\bsrc\s*=\s*["']([^"']+)""", page, re.I)
    for p in list(paths):
        if p.endswith(".css") and os.path.isfile(os.path.join(folder, p)):
            for u in CSS_URL.findall(read(os.path.join(folder, p))):
                if re.search(r"\.(woff2?|ttf|otf)$", u.partition("?")[0]):
                    paths.append(os.path.normpath(os.path.join(os.path.dirname(p), u)))
    first = (clips or {}).get(FIRST_HIGHLIGHT, {})
    stills = {first.get("poster"), first.get("phone", {}).get("poster")} - {None}
    if opening:
        clip = (clips or {}).get("welcome", {})
        use = clip.get("phone", clip) if phone else clip
        paths += [use.get("src"), OPENING_FILM, OPENING_FONT]
    elif first:
        use = first.get("phone", first) if phone else first
        paths += [use.get("src"), use.get("poster")]
    for tag in re.findall(r"<img\b[^>]*>", page, re.I):
        if re.search(r"""loading\s*=\s*["']lazy""", tag, re.I):
            continue
        m = re.search(r"""\bsrc\s*=\s*["']([^"']+)""", tag)
        if m and m.group(1) not in stills:
            paths.append(m.group(1))
    total, seen = 0, set()
    for p in paths:
        if p and p not in seen and os.path.isfile(os.path.join(folder, p)):
            seen.add(p)
            total += os.path.getsize(os.path.join(folder, p))
    return total


def markup(text):
    """The page as it stands without running anything: script, comments and templates are not markup."""
    for pattern in (r"<script\b.*?</script\s*>", r"<!--.*?-->", r"<template\b.*?</template\s*>"):
        text = re.sub(pattern, "", text, flags=re.S | re.I)
    return text


def built_check(folder, words, media_base, findings):
    source_check(folder, findings, media_base, hold=False)
    index = os.path.join(folder, "index.html")
    page = markup(read(index)) if os.path.isfile(index) else ""
    if not os.path.isfile(index):
        findings.add("index.html", "the page is not there")
    if not any(m.group(2) == DOWNLOAD for m in ANCHOR_HREF.finditer(page)):
        findings.add("index.html", "no <a> to the download address in the markup")
    pictures = [m.group(3) for m in ATTR.finditer(page) if m.group(1).lower() == "poster"]
    pictures += re.findall(r"""<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)""", page, re.I)
    if not any(os.path.isfile(os.path.join(folder, p)) for p in pictures if not local_target(p) is None):
        findings.add("index.html", "no <img> or poster in the markup that names a still which is there")
    if re.search(r"noindex", page, re.I):
        findings.add("index.html", "noindex: the page that goes out at the launch does not hide from search")
    clips = load_clips(folder)
    guard(folder, words, findings, clips)
    for rel in files_under(folder):
        findings.add("weight", "%8d B  %s" % (os.path.getsize(os.path.join(folder, rel)), rel), fail=False)
    for label, phone in (("computer", False), ("phone", True)):
        for opening, how in ((False, "without the opening"), (True, "with the opening")):
            findings.add("weight", "first screen, %s, %s: %d B" % (label, how, first_screen(folder, page, phone, clips,
                                                                                            opening)), fail=False)
    contrast_table(folder, findings)


# ---- blank ------------------------------------------------------------------------------------------------------

def blank_check(folder, words, findings):
    names = files_under(folder)
    for n in names:
        if n not in BLANK_FILES:
            findings.add(n, "the blank page stands alone: only index.html, CNAME and .nojekyll beside it")
    if "index.html" not in names:
        findings.add("index.html", "the page is not there")
        return
    page = read(os.path.join(folder, "index.html"))
    if HOSTED.search(page) or URL.search(page):
        findings.add("index.html", "an address with a host")
    for tag, what in (("<a", "a link"), ("<img", "a picture"), ("<script", "a script"), ("<link", "a stylesheet or link"),
                      ("<style", "a stylesheet"), ("<video", "a video"), ("<source", "a source")):
        if re.search(re.escape(tag) + r"[\s>/]", page, re.I):
            findings.add("index.html", "the blank page has " + what)
    if not re.search(r"""<meta\b[^>]*name\s*=\s*["']robots["'][^>]*noindex""", markup(page), re.I):
        findings.add("index.html", "no noindex: the blank page must hide from search")
    guard(folder, words, findings)


# ---- main -------------------------------------------------------------------------------------------------------

def main(argv):
    import argparse
    ap = argparse.ArgumentParser(prog="check.py")
    ap.add_argument("mode", choices=("source", "built", "blank"))
    ap.add_argument("dir", nargs="?")
    ap.add_argument("--media-base")
    ap.add_argument("--words", default=DEFAULT_WORDS)
    args = ap.parse_args(argv)
    folder = args.dir or (os.path.join(ROOT, "site", "src") if args.mode == "source" else None)
    if not folder or not os.path.isdir(folder):
        print("check.py: no such folder: %s" % folder, file=sys.stderr)
        return 2
    findings = Findings()
    if args.mode == "source":
        source_check(folder, findings, args.media_base)
    elif args.mode == "built":
        built_check(folder, args.words, args.media_base, findings)
    else:
        blank_check(folder, args.words, findings)
    for line in findings.lines:
        print(line)
    return 1 if findings.failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

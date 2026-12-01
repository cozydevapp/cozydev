#!/usr/bin/env python3
"""Makes the site's clips from its recipe: python3 -I site/tools/clips.py [--only a,b] [--force] [--keep-raw].

Each recipe entry is rendered by the studio (scripts/theme clip) in segments, encoded with ffmpeg at twice the art's
pixels from the studio's lossless clip.png, given a still and a sky read from it, and listed in <out>/media/clips.js.
A clip whose entry, theme sources, moments and engine are the same as when it was made is kept. Standard library only.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

FPS = 24
SEGMENT_SECONDS = 6          # the studio's clip.png is capped at 256 MB, and a whole window is about 10 MB a second
HIGHLIGHT_LIMIT = 30         # seconds
BAKED = ("*.scene.json", "*.scene.map.json", "*.cost*.json")
DEFAULT_SIZE = "960x600"
KINDS = ("highlight", "card", "still", "opening")

ENCODE = ["-an", "-c:v", "libx264", "-preset", "slower", "-tune", "animation", "-x264-params", "ref=4:keyint=240",
          "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv",
          "-movflags", "+faststart"]
COLOUR = "scale=iw:ih:flags=neighbor:out_color_matrix=bt709:out_range=tv,format=yuv420p"
SKY_STOPS = (0.01, 0.255, 0.5, 0.745, 0.99)


class Refusal(Exception):
    pass


def say(text):
    print("clips: " + text, flush=True)


def number(x):
    x = round(float(x), 6)
    return str(int(x)) if x == int(x) else repr(x)


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def ffmpeg(*args):
    r = run(["ffmpeg", "-v", "error", "-y", *args])
    if r.returncode != 0:
        raise Refusal("ffmpeg failed: " + r.stderr.strip()[-600:])


def sha(*parts):
    h = hashlib.sha256()
    for p in parts:
        data = p if isinstance(p, bytes) else p.encode()
        h.update(len(data).to_bytes(8, "big"))
        h.update(data)
    return h.hexdigest()


# ---- the recipe -------------------------------------------------------------------------------------------------

def load_recipe(path):
    try:
        with open(path) as f:
            entries = json.load(f)["clips"]
    except (OSError, ValueError, KeyError) as e:
        raise Refusal("the recipe %s cannot be read: %s" % (path, e))
    names = set()
    for n, e in enumerate(entries):
        name = e.get("name")
        if not name:
            raise Refusal("entry %d of the recipe has no name" % (n + 1))
        if name in names:
            raise Refusal("the name %s is used twice" % name)
        names.add(name)
        if e.get("kind") not in KINDS:
            raise Refusal("%s: kind must be one of %s" % (name, ", ".join(KINDS)))
        if not e.get("region"):
            raise Refusal("%s has no region" % name)
        if not e.get("theme"):
            raise Refusal("%s has no theme" % name)
        parse_size(e.get("size", DEFAULT_SIZE), name + " size")
        if e.get("phone") and not isinstance(e["phone"], (str, dict)):
            raise Refusal("%s: phone is a box x,y,w,h or {\"size\": \"w x h\"}" % name)
        phone_size(e)
        if e["kind"] == "still":
            if not e.get("at"):
                raise Refusal("%s is a still and has no at" % name)
            continue
        if not e.get("moment"):
            raise Refusal("%s has no moment" % name)
        if "from" not in e or "to" not in e or not e["to"] > e["from"]:
            raise Refusal("%s: to must be after from" % name)
        check_sway(e)
        if e["kind"] in ("highlight", "opening") and e["to"] - e["from"] > HIGHLIGHT_LIMIT:
            raise Refusal("%s is a highlight of %s s; the longest is %d s" % (name, number(e["to"] - e["from"]),
                                                                              HIGHLIGHT_LIMIT))
    return entries


def tiles(w, h, cap=1000):
    """Splits a w x h region into columns of equal width (the first ones one pixel wider when it does not divide), none
    wider than cap, each as (x, y, w, h) relative to the region. The studio caps a region's side, so a window wider
    than that is filmed in columns and joined; a region taller than the cap is refused."""
    if h > cap:
        raise Refusal("a region %d px tall is over the studio's cap of %d px" % (h, cap))
    n = -(-w // cap)
    base, extra = divmod(w, n)
    out = []
    x = 0
    for i in range(n):
        width = base + (1 if i < extra else 0)
        out.append((x, 0, width, h))
        x += width
    return out


def join(pngs, out_png, *output_args):
    """Puts the pictures side by side, losslessly. Animated ones are joined frame by frame; output_args go to
    ffmpeg's output."""
    if len(pngs) == 1:
        ffmpeg("-i", pngs[0], *output_args, out_png)
        return
    inputs = []
    for p in pngs:
        inputs += ["-i", p]
    ffmpeg(*inputs, "-filter_complex", "hstack=inputs=%d" % len(pngs), *output_args, out_png)


def sway_frames(sway, fps):
    return round(sway["from"] * fps), round(sway["to"] * fps)


def frame_order(total, fps, sway):
    """The frames of a clip of total frames in the order they are shown. With a sway, the frames of its stretch play
    forward, back, forward and so on for its passes (the turning frame shown twice), and the clip goes on from the
    stretch's end."""
    if not sway:
        return list(range(total))
    a, b = sway_frames(sway, fps)
    stretch = list(range(a, b))
    order = list(range(a))
    for n in range(sway["passes"]):
        order += stretch if n % 2 == 0 else stretch[::-1]
    return order + list(range(b, total))


def mapped(mark, fps, sway):
    """A mark's second in the clip after the sway, which moved it by the frames the sway added."""
    if not sway or mark < sway["from"]:
        return mark
    a, b = sway_frames(sway, fps)
    if mark < sway["to"]:
        raise Refusal("a mark at %s s lies inside the swayed stretch" % number(mark))
    return mark + (sway["passes"] - 1) * (b - a) / fps


def clip_seconds(e):
    """The length of the clip as made, after its sway."""
    total = round((e["to"] - e["from"]) * FPS)
    return len(frame_order(total, FPS, e.get("sway"))) / FPS


def check_sway(e):
    sway = e.get("sway")
    name = e["name"]
    if sway is None:
        if e.get("marks"):
            raise Refusal("%s has marks but no sway to move them" % name)
        return
    try:
        a, b, passes = sway["from"], sway["to"], sway["passes"]
    except (KeyError, TypeError):
        raise Refusal("%s: sway is {\"from\", \"to\", \"passes\"}" % name)
    if not (isinstance(passes, int) and passes >= 1 and passes % 2 == 1):
        raise Refusal("%s: the sway's passes must be an odd whole number, to end where the clip goes on" % name)
    if not (0 <= a < b <= e["to"] - e["from"]):
        raise Refusal("%s: the sway must lie within the clip, from before to" % name)
    for k in (a, b):
        if abs(k * FPS - round(k * FPS)) > 1e-3:
            raise Refusal("%s: the sway's ends must fall on whole frames" % name)
    for mark, second in (e.get("marks") or {}).items():
        if a <= second < b:
            raise Refusal("%s: the mark %s at %s s lies inside the swayed stretch" % (name, mark, number(second)))


def parse_size(text, what):
    try:
        w, h = [int(v) for v in str(text).split("x")]
        if w > 0 and h > 0 and text == "%dx%d" % (w, h):
            return w, h
    except ValueError:
        pass
    raise Refusal("%s is not a size w x h: %s" % (what, text))


def phone_size(e):
    """The phone's own window as (w, h), or None when the phone is a crop box or there is none."""
    p = e.get("phone")
    if isinstance(p, dict):
        return parse_size(p.get("size"), e["name"] + " phone size")
    return None


def parse_box(text, what):
    try:
        x, y, w, h = [int(v) for v in text.split(",")]
    except ValueError:
        raise Refusal("%s is not a box x,y,w,h: %s" % (what, text))
    return x, y, w, h


# ---- the work copy ----------------------------------------------------------------------------------------------

def make_work_copy(theme_dir, moments_file, work):
    """Copies a theme without reference/ and its baked files, adds the site's moments, and returns the digest of the
    sources as they were copied (taken before the studio bakes anything in the copy)."""
    if os.path.isdir(work):
        shutil.rmtree(work)
    shutil.copytree(theme_dir, work, ignore=shutil.ignore_patterns("reference", *BAKED))
    extra = []
    if os.path.exists(moments_file):
        with open(moments_file) as f:
            extra = json.load(f)["moments"]
    mpath = os.path.join(work, "moments.json")
    with open(mpath) as f:
        doc = json.load(f)
    doc["moments"] = doc["moments"] + extra
    with open(mpath, "w") as f:
        json.dump(doc, f, indent=1)
    h = hashlib.sha256()
    for root, dirs, files in os.walk(work):
        dirs.sort()
        for name in sorted(files):
            p = os.path.join(root, name)
            h.update(os.path.relpath(p, work).encode() + b"\0")
            with open(p, "rb") as f:
                h.update(f.read() + b"\0")
    return h.hexdigest(), [m["name"] for m in doc["moments"]]


def engine_version(theme_tool):
    root = os.path.dirname(os.path.dirname(os.path.abspath(theme_tool)))
    r = run(["git", "-C", root, "rev-parse", "HEAD:Sources"])
    if r.returncode != 0:
        return ""
    # The studio renders with the engine as it stands, so an engine change not yet committed counts too.
    d = run(["git", "-C", root, "diff", "HEAD", "--", "Sources"])
    new = run(["git", "-C", root, "ls-files", "--others", "--exclude-standard", "--", "Sources"]).stdout.split()
    h = hashlib.sha256(d.stdout.encode())
    for name in sorted(new):
        h.update(name.encode())
        with open(os.path.join(root, name), "rb") as f:
            h.update(f.read())
    extra = h.hexdigest() if d.stdout or new else ""
    return r.stdout.strip() + extra


# ---- rendering and encoding -------------------------------------------------------------------------------------

def render_segments(entry, work, theme_tool, raw, frames_dir, size, region):
    """Renders the entry's window (size, w x h) and region in segments of at most SEGMENT_SECONDS and writes each
    one's frames into frames_dir, numbered over the whole clip. A region wider than the studio's cap is filmed in
    tiles whose frames are joined before they are numbered. A segment from a to b holds one frame more than it
    contributes: the next one's first."""
    if re.fullmatch(r"\d+,\d+,\d+,\d+", region):
        rx, ry, rw, rh = parse_box(region, entry["name"] + " region")
        boxes = [",".join(str(v) for v in (rx + x, ry + y, w, h)) for x, y, w, h in tiles(rw, rh)]
    else:
        boxes = [region]    # a region the studio names itself (right:, up:, place:) is filmed whole
    total = round((entry["to"] - entry["from"]) * FPS)
    per = SEGMENT_SECONDS * FPS
    os.makedirs(frames_dir, exist_ok=True)
    done = 0
    n = 0
    while done < total:
        count = min(per, total - done)
        a = entry["from"] + done / FPS
        b = a + count / FPS
        pngs = []
        for t, box in enumerate(boxes):
            out = os.path.join(raw, str(n) if len(boxes) == 1 else "%d-%d" % (n, t))
            cmd = [theme_tool, "clip", work, "--moment", entry["moment"], "--from", number(a), "--to", number(b),
                   "--every", str(count), "--sheets", "1", "--size", size, "--region", box,
                   "--out", out, "--json"]
            r = run(cmd)
            if r.returncode != 0:
                raise Refusal("%s: the studio failed on %s to %s s: %s" % (
                    entry["name"], number(a), number(b), (r.stderr or r.stdout).strip()[-600:]))
            png = os.path.join(out, "clip.png")
            if not os.path.exists(png):
                raise Refusal("%s: the studio made no clip.png for %s to %s s; it was over the 256 MB cap, so the "
                              "region or the segment must be smaller" % (entry["name"], number(a), number(b)))
            pngs.append(png)
        join(pngs, os.path.join(frames_dir, "%06d.png"), "-fps_mode", "passthrough", "-frames:v", str(count),
             "-start_number", str(done))
        done += count
        n += 1


def order_frames(frames_dir, e):
    """Returns the folder to encode: frames_dir itself, or for a swayed clip a folder of links to its frames numbered
    in the order they are shown."""
    sway = e.get("sway")
    if not sway:
        return frames_dir
    total = round((e["to"] - e["from"]) * FPS)
    shown = frames_dir + "-shown"
    os.makedirs(shown, exist_ok=True)
    for n, f in enumerate(frame_order(total, FPS, sway)):
        os.symlink(os.path.abspath(os.path.join(frames_dir, "%06d.png" % f)), os.path.join(shown, "%06d.png" % n))
    return shown


def encode(frames_dir, mp4, crf, crop=None):
    vf = COLOUR if crop is None else "crop=%d:%d:%d:%d,%s" % (crop[2], crop[3], crop[0], crop[1], COLOUR)
    ffmpeg("-framerate", str(FPS), "-i", os.path.join(frames_dir, "%06d.png"), "-r", str(FPS), "-vf", vf,
           *ENCODE, "-crf", str(crf), mp4)


def still_from(mp4, jpg, seconds):
    ffmpeg("-ss", number(seconds), "-i", mp4, "-frames:v", "1", "-update", "1", "-q:v", "2", jpg)


def picture_size(path):
    r = run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of",
             "csv=p=0:s=x", path])
    if r.returncode != 0:
        raise Refusal("ffprobe failed on %s: %s" % (path, r.stderr.strip()))
    w, h = r.stdout.strip().split("x")
    return int(w), int(h)


def sky(jpg):
    """Five colours at the picture's left edge: the 4 x 4 px block whose corner is x 4, at 1, 25.5, 50, 74.5 and 99 %
    of the height, top first."""
    w, h = picture_size(jpg)
    colours = []
    for p in SKY_STOPS:
        y = min(int(p * h), h - 4)
        r = subprocess.run(["ffmpeg", "-v", "error", "-i", jpg, "-vf", "crop=4:4:4:%d" % y, "-f", "rawvideo",
                            "-pix_fmt", "rgb24", "-"], capture_output=True)
        if r.returncode != 0 or len(r.stdout) != 48:
            raise Refusal("the sky of %s could not be read" % jpg)
        px = r.stdout
        colours.append("#%02x%02x%02x" % tuple(round(sum(px[c::3]) / 16) for c in range(3)))
    return colours


# ---- the run ----------------------------------------------------------------------------------------------------

def main(argv):
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.dirname(os.path.dirname(here))
    ap = argparse.ArgumentParser(prog="clips.py")
    ap.add_argument("--only", help="comma-separated names")
    ap.add_argument("--force", action="store_true", help="make all again")
    ap.add_argument("--keep-raw", action="store_true", help="keep the studio's segments")
    ap.add_argument("--recipe", default=os.path.join(root, "site", "clips.json"))
    ap.add_argument("--themes", default=os.path.join(root, "Themes"))
    ap.add_argument("--moments", default=os.path.join(root, "site", "moments"))
    ap.add_argument("--theme-tool", default=os.path.join(root, "scripts", "theme"))
    ap.add_argument("--out", default=os.path.join(root, "build", "site"))
    args = ap.parse_args(argv)

    for tool in ("ffmpeg", "ffprobe"):
        if shutil.which(tool) is None:
            raise Refusal("%s was not found; it is needed to make the clips" % tool)
    entries = load_recipe(args.recipe)
    wanted = entries
    if args.only:
        names = args.only.split(",")
        unknown = [n for n in names if n not in {e["name"] for e in entries}]
        if unknown:
            raise Refusal("the recipe has no clip named %s" % ", ".join(unknown))
        wanted = [e for e in entries if e["name"] in names]

    media = os.path.join(args.out, "media")
    work_root = os.path.join(args.out, "work")
    os.makedirs(media, exist_ok=True)
    engine = engine_version(args.theme_tool)

    digests = {}
    moment_names = {}
    extra_by_theme = {}
    for theme in sorted({e["theme"] for e in wanted}):
        src = os.path.join(args.themes, theme)
        if not os.path.isdir(src):
            raise Refusal("the theme %s is not in %s" % (theme, args.themes))
        mfile = os.path.join(args.moments, theme + ".json")
        digests[theme], moment_names[theme] = make_work_copy(src, mfile, os.path.join(work_root, theme), )
        extra_by_theme[theme] = open(mfile).read() if os.path.exists(mfile) else ""
    for e in wanted:
        if e["kind"] != "still" and e["moment"] not in moment_names[e["theme"]]:
            raise Refusal("%s: the moment %s is not among the moments of the theme %s" % (
                e["name"], e["moment"], e["theme"]))
        if isinstance(e.get("phone"), str):
            parse_box(e["phone"], e["name"] + " phone")

    for e in wanted:
        make_one(e, args, media, work_root, sha(
            json.dumps(e, sort_keys=True), digests[e["theme"]], extra_by_theme[e["theme"]], engine,
            " ".join(ENCODE) + COLOUR))
    write_listing(entries, media)


def outputs(e, media):
    n = e["name"]
    if e["kind"] == "still":
        return [os.path.join(media, n + ".png")]
    files = [os.path.join(media, n + ".mp4"), os.path.join(media, n + ".jpg")]
    if e.get("phone"):
        files += [os.path.join(media, n + "-phone.mp4"), os.path.join(media, n + "-phone.jpg")]
    return files


def make_one(e, args, media, work_root, key):
    name = e["name"]
    keyfile = os.path.join(media, name + ".key")
    files = outputs(e, media)
    kept = (not args.force and os.path.exists(keyfile) and open(keyfile).read().strip() == key
            and all(os.path.exists(f) for f in files))
    if not kept:
        for f in files + [keyfile]:
            if os.path.exists(f):
                os.remove(f)
        work = os.path.join(work_root, e["theme"])
        if e["kind"] == "still":
            make_still(e, args, work, files[0])
        else:
            make_clip(e, args, work, media)
        with open(keyfile, "w") as f:
            f.write(key + "\n")
    if e["kind"] == "still":
        say("%s still %d B %s" % (name, os.path.getsize(files[0]), "kept" if kept else "made"))
    else:
        seconds = clip_seconds(e)
        size = os.path.getsize(files[0])
        say("%s %s s %d B %d B/s %s" % (name, number(seconds), size, size / seconds, "kept" if kept else "made"))


def make_still(e, args, work, png):
    x, y, w, h = parse_box(e["region"], e["name"] + " region")
    raw = os.path.join(args.out, "raw", e["name"])
    os.makedirs(raw, exist_ok=True)
    full = os.path.join(raw, "shot.png")
    r = run([args.theme_tool, "shot", work, "--out", full, "--at", e["at"], "--size", e.get("size", DEFAULT_SIZE)])
    if r.returncode != 0 or not os.path.exists(full):
        raise Refusal("%s: the studio's shot failed: %s" % (e["name"], (r.stderr or r.stdout).strip()[-600:]))
    ffmpeg("-i", full, "-vf", "crop=%d:%d:%d:%d" % (w * 2, h * 2, x * 2, y * 2), "-frames:v", "1", "-update", "1", png)
    if not args.keep_raw:
        shutil.rmtree(raw)


def make_clip(e, args, work, media):
    name = e["name"]
    raw = os.path.join(args.out, "raw", name)
    if os.path.isdir(raw):
        shutil.rmtree(raw)
    frames_dir = os.path.join(raw, "frames")
    render_segments(e, work, args.theme_tool, raw, frames_dir, e.get("size", DEFAULT_SIZE), e["region"])
    crf = e.get("crf", 18)
    mp4 = os.path.join(media, name + ".mp4")
    at = e.get("still", clip_seconds(e) / 2)
    encode(order_frames(frames_dir, e), mp4, crf)
    still_from(mp4, os.path.join(media, name + ".jpg"), at)
    if e.get("phone"):
        phone = os.path.join(media, name + "-phone.mp4")
        own = phone_size(e)
        if own:
            phone_frames = os.path.join(raw, "phone-frames")
            render_segments(e, work, args.theme_tool, os.path.join(raw, "phone"), phone_frames, "%dx%d" % own,
                            "0,0,%d,%d" % own)
            encode(order_frames(phone_frames, e), phone, crf)
        else:
            x, y, w, h = parse_box(e["phone"], name + " phone")
            encode(order_frames(frames_dir, e), phone, crf, (x * 2, y * 2, w * 2, h * 2))
        still_from(phone, os.path.join(media, name + "-phone.jpg"), at)
    if args.keep_raw:
        for d in ("frames", "frames-shown", "phone-frames", "phone-frames-shown"):
            shutil.rmtree(os.path.join(raw, d), True)
    else:
        shutil.rmtree(raw)


def write_listing(entries, media):
    listing = {}
    for e in entries:
        files = outputs(e, media)
        if not all(os.path.exists(f) for f in files):
            continue
        n = e["name"]
        if e["kind"] == "still":
            w, h = picture_size(files[0])
            listing[n] = {"src": "media/%s.png" % n, "w": w, "h": h, "bytes": os.path.getsize(files[0])}
            continue
        w, h = picture_size(files[0])
        item = {"src": "media/%s.mp4" % n, "poster": "media/%s.jpg" % n, "seconds": clip_seconds(e),
                "w": w, "h": h, "bytes": os.path.getsize(files[0]), "sky": sky(files[1])}
        if e.get("ink"):
            item["ink"] = e["ink"]
        if e.get("marks"):
            item["marks"] = {k: mapped(v, FPS, e.get("sway")) for k, v in e["marks"].items()}
        if e.get("phone"):
            pw, ph = picture_size(files[2])
            item["phone"] = {"src": "media/%s-phone.mp4" % n, "poster": "media/%s-phone.jpg" % n, "w": pw, "h": ph,
                             "bytes": os.path.getsize(files[2])}
        listing[n] = item
    with open(os.path.join(media, "clips.js"), "w") as f:
        f.write("window.CLIPS = %s;\n" % json.dumps(listing, indent=1))


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Refusal as why:
        sys.stderr.write("clips: %s\n" % why)
        sys.exit(1)

# Worst-case contrast of the colours a recorded Claude Code session used, over
# shots of the scene, under each readability variant. Stdlib only.
#
#   python3 -I contrast.py out.txt --list
#   python3 -I contrast.py out.txt --specimen 46 > specimen.txt   (each pair as rows of its own text)
#   python3 -I contrast.py out.txt day.png cloudy.png --region 36,92,2020,1676 \
#       --variant A0,#0e1430,0,0 --variant G,#0e1430,0.35,0.45 [--palette 4=#5c5cff]
#
# out.txt is the session's plain output (`script -q -d -p rec > out.txt`).
# A variant is name, window colour, window alpha (Ghostty's background-opacity
# plus the scene's own dim, which is the same mix toward the same ink) and
# the alpha of cells that have a background of their own. A pair passes when
# it reaches 4.9:1, or, for colours Claude Code itself draws below that, 95 %
# of what it gets in a plain dark terminal. Faint text (SGR 2) is not modelled:
# the spike runs Ghostty with faint-opacity = 1. --ignore-bg drops pairs on those
# backgrounds (solar-clawd's band, which cozydev does not have).
import functools
import re
import struct
import sys
import zlib
from collections import namedtuple

Variant = namedtuple("Variant", "name win_bg win_alpha cell_alpha")
DEFAULT_FG = (244, 241, 234)
TARGET = 4.9


@functools.lru_cache(maxsize=None)
def luminance(rgb):
    def lin(c):
        c = c / 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(a, b):
    la, lb = luminance(a), luminance(b)
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)


def over(top, alpha, under):
    return tuple(int(t * alpha + u * (1 - alpha) + 0.5) for t, u in zip(top, under))


def xterm_default(i):
    base = [(0, 0, 0), (205, 0, 0), (0, 205, 0), (205, 205, 0), (0, 0, 238), (205, 0, 205), (0, 205, 205), (229, 229, 229),
            (127, 127, 127), (255, 0, 0), (0, 255, 0), (255, 255, 0), (92, 92, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255)]
    if i < 16:
        return base[i]
    if i < 232:
        steps = (0, 95, 135, 175, 215, 255)
        i -= 16
        return (steps[i // 36], steps[i // 6 % 6], steps[i % 6])
    g = 8 + 10 * (i - 232)
    return (g, g, g)


def read_png(path):
    """Width, height and rows of RGB bytes, for 8-bit RGB or RGBA PNGs without interlacing."""
    with open(path, "rb") as fh:
        data = fh.read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", path
    pos, idat = 8, b""
    while pos < len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            assert depth == 8 and ctype in (2, 6) and interlace == 0, (depth, ctype, interlace)
        elif kind == b"IDAT":
            idat += body
        pos += 12 + n
    bpp = 4 if ctype == 6 else 3
    raw = zlib.decompress(idat)
    stride = w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        cur = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = cur[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if f == 1:
                cur[i] = (cur[i] + a) & 255
            elif f == 2:
                cur[i] = (cur[i] + b) & 255
            elif f == 3:
                cur[i] = (cur[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                cur[i] = (cur[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(bytes(cur) if bpp == 3 else bytes(v for k, v in enumerate(cur) if k % 4 != 3))
        prev = cur
    return w, h, rows


CSI = re.compile(r"\x1b\[([0-9;:?<>=]*)([ -/]*)([@-~])")
# OSC, DCS, SOS, PM and APC strings (kitty graphics among them) draw nothing.
STRING = re.compile(r"\x1b[\]P_^X][\s\S]*?(?:\x07|\x1b\\)")


def is_art(ch):
    """Box drawing and block elements: rules and pixel art, not text to read."""
    return "\u2500" <= ch <= "\u259f"


def pairs(out, palette):
    """One (fg, bg or None, sample, count) per colour pair that drew a visible character."""
    def col(i):
        return palette.get(i, xterm_default(i))

    fg, bg, inverse = None, None, False
    seen = {}
    order = []
    i, n = 0, len(out)
    while i < n:
        ch = out[i]
        if ch == "\x1b":
            m = STRING.match(out, i)
            if m:
                i = m.end()
                continue
            m = CSI.match(out, i)
            if not m:
                i += 2
                continue
            i = m.end()
            # Private sequences (CSI ? … m, CSI > … m) are modes, not colours.
            if m.group(3) != "m" or m.group(2) or m.group(1)[:1] in ("?", ">", "<", "="):
                continue
            ps = [int(p) if p else 0 for p in re.split("[;:]", m.group(1))] if m.group(1) else [0]
            k = 0
            while k < len(ps):
                p = ps[k]
                if p == 0:
                    fg, bg, inverse = None, None, False
                elif p == 7:
                    inverse = True
                elif p == 27:
                    inverse = False
                elif p in (38, 48) and k + 1 < len(ps):
                    if ps[k + 1] == 2 and k + 4 < len(ps):
                        c = tuple(ps[k + 2:k + 5])
                        k += 4
                    elif ps[k + 1] == 5 and k + 2 < len(ps):
                        c = col(ps[k + 2])
                        k += 2
                    else:
                        c = None
                    if p == 38:
                        fg = c
                    else:
                        bg = c
                elif p == 39:
                    fg = None
                elif p == 49:
                    bg = None
                elif 30 <= p <= 37:
                    fg = col(p - 30)
                elif 90 <= p <= 97:
                    fg = col(p - 90 + 8)
                elif 40 <= p <= 47:
                    bg = col(p - 40)
                elif 100 <= p <= 107:
                    bg = col(p - 100 + 8)
                k += 1
            continue
        i += 1
        if ch < " " or ch == "\x7f" or is_art(ch):
            continue
        f, b = fg or DEFAULT_FG, bg
        if inverse:
            # Inverse cells are drawn opaque by Ghostty; the swap is what matters here.
            f, b = (bg or (14, 20, 48)), (fg or DEFAULT_FG)
        key = (f, b)
        if key not in seen:
            seen[key] = ["", 0]
            order.append(key)
        entry = seen[key]
        if len(entry[0]) < 20:
            entry[0] += ch
        if ch != " ":
            entry[1] += 1
    return [(k[0], k[1], seen[k][0].strip(), seen[k][1]) for k in order if seen[k][1] > 0]


# A pair Claude Code draws below the cap is held to this share of what it gets
# in a plain dark terminal: exactly its plain ratio would leave no room for
# any scene at all behind it.
PLAIN_SHARE = 0.95


def target(pair, ink, cap=TARGET):
    """What a pair must reach: the cap, or 95 % of what it gets in a plain dark terminal if that is less."""
    fg, bg = pair[0], pair[1]
    plain = ratio(fg, bg if bg is not None else ink)
    return cap if plain >= cap else PLAIN_SHARE * plain


def specimen(ps, rows):
    """Rows of text, each pair in its own colours with its own sample, the pairs repeating down the rows."""
    lines = []
    for r in range(rows):
        fg, bg, sample, _ = ps[r % len(ps)]
        sgr = f"38;2;{fg[0]};{fg[1]};{fg[2]};" + (f"48;2;{bg[0]};{bg[1]};{bg[2]}" if bg is not None else "49")
        lines.append(f"\x1b[{sgr}m {sample:<22} {sample:<22} {sample:<22}\x1b[0m")
    return "\n".join(lines)


def _under(px, pair, v):
    window = over(v.win_bg, v.win_alpha, px)
    return over(pair[1], v.cell_alpha, window) if pair[1] is not None else window


_samples = {}


def _sample(scene, region, stride):
    """The region's pixels at the stride, counted by colour (the scene repeats a lot)."""
    key = (id(scene), region, stride)
    if key not in _samples:
        _, _, rows = scene
        x0, y0, x1, y1 = region
        counts = {}
        for y in range(y0, y1, stride):
            row = rows[y]
            for x in range(x0, x1, stride):
                px = tuple(row[3 * x:3 * x + 3])
                counts[px] = counts.get(px, 0) + 1
        _samples[key] = (scene, counts)
    return _samples[key][1]


def worst(scene, region, pair, v, stride=4):
    """The 5th percentile of the pair's contrast over the region's pixels."""
    counts = _sample(scene, region, stride)
    rs = sorted((ratio(pair[0], _under(px, pair, v)), n) for px, n in counts.items())
    total = sum(counts.values())
    k = int(0.05 * (total - 1))
    seen = 0
    for r, n in rs:
        seen += n
        if seen > k:
            return r
    return rs[-1][0]


def min_alpha(scene, region, ps, target=TARGET, win_bg=(14, 20, 48), stride=4):
    """The least window alpha, to 0.01, at which every pair without a background of its own reaches its target."""
    plain = [(p, globals()["target"](p, win_bg, target)) for p in ps if p[1] is None]

    def ok(a):
        v = Variant("probe", win_bg, a, 0.45)
        return all(worst(scene, region, p, v, stride) >= goal - 1e-9 for p, goal in plain)

    if not ok(1.0):
        return None
    lo, hi = 0.0, 1.0
    if ok(lo):
        return 0.0
    while hi - lo > 0.01:
        mid = (lo + hi) / 2
        if ok(mid):
            hi = mid
        else:
            lo = mid
    return round(hi, 2)


def _hex(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def main(argv):
    with open(argv[0], encoding="utf-8", errors="replace") as fh:
        out = fh.read()
    palette, variants, scenes, region, listing, ignore = {}, [], [], None, False, set()
    it = iter(argv[1:])
    for a in it:
        if a == "--list":
            listing = True
        elif a == "--specimen":
            listing = int(next(it))
        elif a == "--palette":
            k, v = next(it).split("=")
            palette[int(k)] = _hex(v)
        elif a == "--variant":
            name, bg, wa, ca = next(it).split(",")
            variants.append(Variant(name, _hex(bg), float(wa), float(ca)))
        elif a == "--ignore-bg":
            ignore = {_hex(x) for x in next(it).split(",")}
        elif a == "--region":
            region = tuple(int(x) for x in next(it).split(","))
        else:
            scenes.append(a)
    ps = [p for p in pairs(out, palette) if p[1] not in ignore]
    if listing is not True and listing:
        print(specimen(sorted(ps, key=lambda p: -p[3]), listing), end="")
        return 0
    if listing:
        for f, b, sample, count in sorted(ps, key=lambda p: -p[3]):
            print(f"{count:6d}  fg #{'%02x%02x%02x' % f}  bg {'#%02x%02x%02x' % b if b else 'none   '}  {sample!r}")
        return 0
    loaded = [(s, read_png(s)) for s in scenes]
    verdict = {}
    for v in variants:
        verdict[v.name] = True
        for name, scene in loaded:
            for p in ps:
                r = worst(scene, region, p, v)
                goal = target(p, v.win_bg)
                good = r >= goal - 1e-9
                verdict[v.name] &= good
                print(f"{v.name}\t{name}\t{r:5.2f}\t{'ok ' if good else 'LOW'}\t#{'%02x%02x%02x' % p[0]}\t{'#%02x%02x%02x' % p[1] if p[1] else 'none'}\t{p[2]!r}")
    for name, scene in loaded:
        print(f"min_alpha\t{name}\t{min_alpha(scene, region, ps)}")
    for name, good in verdict.items():
        print(f"{'PASS' if good else 'FAIL'}\t{name}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

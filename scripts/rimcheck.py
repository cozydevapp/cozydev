# The lowest WCAG luminance along one pixel row of a shot. Stdlib only.
#
#   python3 -I scripts/rimcheck.py <png> --row <y> --x0 <a> --x1 <b>
#
# It checks that the glyph rim leaves box-drawing whole: a row of `─` drawn
# over the scene's day sky should read light from end to end, and a
# dark gap where two cells meet would show as a value near 0. For the shot
#
#   COZYDEV_SCENE_HOUR=13 COZYDEV_SHOT=build/rim.png COZYDEV_SHOT_AFTER=3 \
#     build/cozydev.app/Contents/MacOS/cozydev \
#     --command="/bin/sh -c 'printf \"\\n\"; printf \"─%.0s\" \$(seq 80); printf \"\\n\"; sleep 30'"
#
# on a Retina display at the default 13 pt (a 1920x1256 window shot, title
# bar included), the `─` line is rows 168 and 169 and runs from x 36 to
# x 1315, with the rim one pixel beyond on every side:
#
#   python3 -I scripts/rimcheck.py build/rim.png --row 168 --x0 36 --x1 1315
#
# Above 0.6 means the line is whole; a dark gap would read below 0.1, as the
# rim itself does at x 35. x0 and x1 are both included. The PNG reader is copied from
# spike/readability/contrast.py, which the spike keeps to itself.
import argparse
import struct
import sys
import zlib


def luminance(rgb):
    def lin(c):
        c = c / 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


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


def min_luminance(path, row, x0, x1):
    """The lowest luminance, 0 to 1, of the pixels x0..x1 (both included) on the row."""
    w, h, rows = read_png(path)
    if not (0 <= row < h and 0 <= x0 <= x1 < w):
        raise ValueError(f"row {row}, x {x0}..{x1} is outside the {w}x{h} image")
    line = rows[row]
    return min(luminance(tuple(line[x * 3:x * 3 + 3])) for x in range(x0, x1 + 1))


def main(argv):
    parser = argparse.ArgumentParser(description="The lowest WCAG luminance along one pixel row of a PNG.")
    parser.add_argument("png")
    parser.add_argument("--row", type=int, required=True)
    parser.add_argument("--x0", type=int, required=True)
    parser.add_argument("--x1", type=int, required=True)
    args = parser.parse_args(argv)
    try:
        print(f"{min_luminance(args.png, args.row, args.x0, args.x1):.3f}")
    except ValueError as err:
        print(f"rimcheck: {err}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

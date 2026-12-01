#!/usr/bin/env python3
"""icon: writes the image sets of cozydev's icons from their drawings, for actool to compile.

  icon.py <folder> <Assets.xcassets>

<folder> holds master.png (one square drawing, every pixel of it a cell of the art) and small-<n>.png drawings of
their own for the sizes that need them. AppIcon.appiconset gets the ten files of a macOS icon (16, 32, 128, 256 and
512 points, each at 1x and 2x) and its Contents.json. A pixel size with a small-<n>.png uses it; every other is the
master scaled up by a whole factor, nearest neighbour, so no pixel is ever blurred; a size with neither stops the
script naming the drawing that is missing. When <folder>/badge exists (laid out the same way) it makes
ThemeBadge.iconset beside it, the badge the theme file's icon carries.

The PNG reader and writer are this file's own (stdlib zlib), 8-bit RGB or RGBA without interlacing.
"""
import json
import os
import struct
import sys
import zlib

# (points, scale) of each image of a macOS icon set; the file is icon_<points>x<points>[@2x].png.
SLOTS = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]


class Refusal(Exception):
    pass


def read_png(path):
    """Rows of (r, g, b, a) tuples."""
    with open(path, "rb") as fh:
        data = fh.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise Refusal(f"{path} is not a PNG")
    pos, idat, ctype = 8, b"", None
    while pos < len(data):
        n, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if depth != 8 or ctype not in (2, 6) or interlace != 0:
                raise Refusal(f"{path} is not an 8-bit RGB or RGBA PNG without interlacing")
        elif kind == b"IDAT":
            idat += body
        pos += 12 + n
    if ctype is None:
        raise Refusal(f"{path} has no IHDR chunk")
    bpp = 4 if ctype == 6 else 3
    raw = zlib.decompress(idat)
    stride = w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        f = raw[y * (stride + 1)]
        if f > 4:
            raise Refusal(f"{path} has a row with an unknown filter ({f})")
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
        rows.append([tuple(cur[x * bpp:x * bpp + bpp]) + ((255,) if bpp == 3 else ()) for x in range(w)])
        prev = cur
    return rows


def write_png(path, pixels):
    h, w = len(pixels), len(pixels[0])
    raw = b"".join(b"\x00" + bytes(c for px in row for c in px) for row in pixels)

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    with open(path, "wb") as fh:
        fh.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                 + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def scale(pixels, size):
    """The drawing scaled up to size by a whole factor, every pixel a square of its colour."""
    n = len(pixels)
    if n == 0:
        raise Refusal("the master is empty")
    uneven = next((y for y, row in enumerate(pixels) if len(row) != n), None)
    if uneven is not None:
        raise Refusal(f"the master is not square: row {uneven} is {len(pixels[uneven])} wide, the master {n} high")
    if size < n or size % n:
        raise Refusal(f"{size} is not a whole multiple of the master's {n}")
    factor = size // n
    return [[pixels[y // factor][x // factor] for x in range(size)] for y in range(size)]


def write_set(folder, target):
    """The ten images and Contents.json of one icon set, from the drawings in folder, into target."""
    master_path = os.path.join(folder, "master.png")
    if not os.path.isfile(master_path):
        raise Refusal(f"{master_path} is missing")
    master = read_png(master_path)
    os.makedirs(target, exist_ok=True)
    images = []
    for points, factor in SLOTS:
        size = points * factor
        name = f"icon_{points}x{points}{'@2x' if factor == 2 else ''}.png"
        small = os.path.join(folder, f"small-{size}.png")
        if os.path.isfile(small):
            pixels = read_png(small)
            if len(pixels) != size or len(pixels[0]) != size:
                raise Refusal(f"{small} is not {size} x {size}")
        else:
            try:
                pixels = scale(master, size)
            except Refusal:
                raise Refusal(f"{size} px: no {os.path.basename(small)} and the master does not scale to it by a "
                              f"whole factor; draw {small}") from None
        write_png(os.path.join(target, name), pixels)
        images.append({"filename": name, "idiom": "mac", "scale": f"{factor}x", "size": f"{points}x{points}"})
    with open(os.path.join(target, "Contents.json"), "w") as fh:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, fh, indent=2)
        fh.write("\n")


def main(argv):
    if len(argv) != 3:
        sys.stderr.write(__doc__)
        return 2
    folder, catalog = argv[1], argv[2]
    try:
        write_set(folder, os.path.join(catalog, "AppIcon.appiconset"))
        if os.path.isdir(os.path.join(folder, "badge")):
            write_set(os.path.join(folder, "badge"), os.path.join(catalog, "ThemeBadge.iconset"))
    except Refusal as why:
        sys.stderr.write(f"icon: {why}\n")
        return 1
    with open(os.path.join(catalog, "Contents.json"), "w") as fh:
        json.dump({"info": {"author": "xcode", "version": 1}}, fh, indent=2)
        fh.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

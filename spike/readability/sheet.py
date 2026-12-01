# The contact sheet: one row per variant, one column per scene preset, each
# shot at half size and linking to its full size, with the worst pair under it.
# Prints PASS or FAIL per variant (every pair at least 4.9:1 in every preset).
#
#   python3 -I sheet.py spike/build/readability
import html
import os
import sys

TARGET = 4.9
PRESETS = ["day", "cloudy", "night"]
NOTES = {
    "A0": "the spike as it was: clear window, opaque coloured rows",
    "B25": "Ghostty unpatched: background-opacity 0.25 for window and cells",
    "B40": "Ghostty unpatched: background-opacity 0.40 for window and cells",
    "B55": "Ghostty unpatched: background-opacity 0.55 for window and cells",
    "G": "glass: clear window, coloured rows at 0.45 (patch 0001), scene dimmed 0.35 behind the text",
    "G-min": "glass, with the least scene dim that passes for that preset",
    "E": "B40 plus minimum-contrast 4.9 (numbers are B40's: judge by eye)",
    "T": "G plus font-thicken 128 (numbers are G's: judge by eye)",
}


def main(out):
    worst, lows = {}, {}
    for line in open(os.path.join(out, "numbers.txt"), encoding="utf-8"):
        f = line.rstrip("\n").split("\t")
        if len(f) < 7 or f[0] in ("min_alpha", "PASS", "FAIL"):
            continue
        name, scene, r, low, sample = f[0], os.path.basename(f[1])[len("scene-"):-len(".png")], float(f[2]), f[3].strip() == "LOW", f[6]
        key = (name, scene)
        # The pair shown is the lowest one that misses its target, else the lowest one.
        rank = (not low, r)
        if key not in worst or rank < worst[key][4]:
            worst[key] = (r, sample, f[4], f[5], rank)
        lows[key] = lows.get(key, 0) + low
    dims = {}
    for line in open(os.path.join(out, "numbers.txt"), encoding="utf-8"):
        f = line.split("\t")
        if f[0] == "min_alpha":
            dims[os.path.basename(f[1])[len("scene-"):-len(".png")]] = f[2].strip()
    names = list(NOTES)
    rows = []
    for name in names:
        cells = []
        for p in PRESETS:
            r, sample, fg, bg, _ = worst.get((name, p), (0, "", "", "", None))
            missed = lows.get((name, p), 0)
            colour = "#e05a4a" if missed else "inherit"
            extra = f" (dim {dims.get(p)})" if name == "G-min" else ""
            cells.append(
                f'<td><a href="{name}-{p}.png"><img src="{name}-{p}.png" width="650"></a>'
                f'<div style="color:{colour}">{missed} pairs below target; shown {r:.2f}:1{extra} — {html.escape(sample)} '
                f'<code>{fg} on {bg}</code></div></td>')
        rows.append(f"<tr><th>{name}<br><small>{html.escape(NOTES[name])}</small></th>{''.join(cells)}</tr>")
    page = (
        "<!doctype html><meta charset=utf-8><title>Readability</title>"
        "<style>body{font:14px system-ui;margin:16px;background:#1b1a22;color:#eee}"
        "th{text-align:left;vertical-align:top;width:180px;padding:8px}td{padding:8px;vertical-align:top}"
        "img{display:block;border-radius:6px}small{color:#aaa;font-weight:normal}code{color:#9ab}</style>"
        f"<h1>Readability variants</h1><p>Worst-case (5th percentile) contrast of every colour pair in the recorded session. "
        f"Each pair must reach {TARGET}:1, or what it gets in a plain dark terminal if Claude Code draws it below that. "
        f"Red means some pair missed.</p>"
        f"<table><tr><th></th>{''.join(f'<th>{p}</th>' for p in PRESETS)}</tr>{''.join(rows)}</table>")
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(page)
    for name in names:
        seen = [p for p in PRESETS if (name, p) in worst]
        missed = sum(lows.get((name, p), 0) for p in seen)
        print(f"{'PASS' if seen and not missed else 'FAIL'}\t{name}\t{missed} pair-scenes below target")


if __name__ == "__main__":
    main(sys.argv[1])

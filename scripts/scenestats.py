# A summary of the scene's stats, one JSON line per window and second, as
# cozydev writes them to COZYDEV_SCENE_STATS (CozyCore's SceneStats). Stdlib only.
#
#   python3 -I scripts/scenestats.py <stats.jsonl> [--skip S] [--window N]
#
# The lines after the first S seconds (3 by default, counted from when the
# scene engine was made) are summed up: frames per second, the GPU time
# per second and per frame, how evenly frames reached the screen, the
# dropped frames, and how many seconds each guard level and motion was
# seen. Each line is one window's second, so without --window two windows
# give two values a second. Windows are numbered 1, 2, 3… in the order
# they were made. A still window has no present intervals; its nulls are
# left out of the present figures, not counted as 0.
import argparse
import json
import statistics
import sys


def summarize(path, skip=3.0, window=None):
    """The figures for the lines with t past `skip`, of one window or all."""
    lines = []
    with open(path) as fh:
        for raw in fh:
            raw = raw.strip()
            if not raw:
                continue
            entry = json.loads(raw)
            if entry["t"] <= skip:
                continue
            if window is not None and entry["window"] != window:
                continue
            lines.append(entry)

    def values(key):
        return [e[key] for e in lines if e.get(key) is not None]

    def median(xs):
        return statistics.median(xs) if xs else None

    def highest(xs):
        return max(xs) if xs else None

    def seconds_each(key):
        counts = {}
        for e in lines:
            counts[e[key]] = counts.get(e[key], 0) + 1
        return counts

    frames = values("frames")
    gpu = values("gpu_ms")
    return {
        "seconds": len(lines),
        "fps_median": median(frames),
        "frames_max": highest(frames),
        "frames_total": sum(frames),
        "gpu_ms_median": median(gpu),
        "gpu_ms_max": highest(gpu),
        "gpu_max_ms": highest(values("gpu_max_ms")),
        "present_p95_median": median(values("present_p95_ms")),
        "present_max_ms": highest(values("present_max_ms")),
        "dropped": sum(values("dropped")),
        "levels": seconds_each("level"),
        "motions": seconds_each("motion"),
    }


def show(value):
    if value is None:
        return "-"
    if isinstance(value, float):
        return f"{value:.3f}".rstrip("0").rstrip(".")
    return str(value)


def counts(seen):
    return ", ".join(f"{name} {n} s" for name, n in sorted(seen.items())) or "-"


def main():
    parser = argparse.ArgumentParser(description="Summarise cozydev's scene stats.")
    parser.add_argument("path")
    parser.add_argument("--skip", type=float, default=3.0, help="seconds to leave out at the start (3)")
    parser.add_argument("--window", type=int, help="only this window's lines")
    args = parser.parse_args()

    s = summarize(args.path, skip=args.skip, window=args.window)
    if s["seconds"] == 0:
        print(f"scenestats: no lines after the first {show(args.skip)} s in {args.path}")
        return 1
    print(f"seconds          {s['seconds']} (after the first {show(args.skip)} s)")
    print(f"frames/s         median {show(s['fps_median'])}, highest {show(s['frames_max'])}, "
          f"total {show(s['frames_total'])}")
    print(f"gpu_ms/s         median {show(s['gpu_ms_median'])}, highest {show(s['gpu_ms_max'])}")
    print(f"gpu_max_ms       {show(s['gpu_max_ms'])}")
    print(f"present_p95_ms   median {show(s['present_p95_median'])}")
    print(f"present_max_ms   {show(s['present_max_ms'])}")
    print(f"dropped          {s['dropped']}")
    print(f"level            {counts(s['levels'])}")
    print(f"motion           {counts(s['motions'])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

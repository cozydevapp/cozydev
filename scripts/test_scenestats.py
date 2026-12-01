# Tests for scenestats.py: python3 -I scripts/test_scenestats.py -v
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from scenestats import summarize  # noqa: E402


def line(t, window, frames, gpu_ms, gpu_max_ms, p95, pmax, dropped, motion, level):
    return {
        "t": t, "window": window, "frames": frames, "dropped": dropped,
        "gpu_ms": gpu_ms, "gpu_max_ms": gpu_max_ms,
        "present_p50_ms": p95, "present_p95_ms": p95, "present_max_ms": pmax,
        "motion": motion, "level": level,
    }


# Two windows, three seconds each: window 1 moves, window 2 stands still
# and so has no present intervals. The lines at t 1 fall in the skipped part.
LINES = [
    line(1.0, 1, 5, 2.0, 0.4, 41.0, 45.0, 0, "moving", "full"),
    line(1.0, 2, 3, 1.5, 0.5, None, None, 0, "still", "coarse"),
    line(4.0, 1, 24, 12.0, 0.6, 42.0, 50.0, 1, "moving", "full"),
    line(4.0, 2, 1, 0.5, 0.5, None, None, 0, "still", "coarse"),
    line(5.0, 1, 22, 10.0, 0.8, 44.0, 60.0, 0, "moving", "full"),
    line(5.0, 2, 0, 0.0, 0.0, None, None, 0, "still", "coarse"),
]


class SummarizeTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.dir.name, "stats.jsonl")
        with open(self.path, "w") as fh:
            for entry in LINES:
                fh.write(json.dumps(entry) + "\n")

    def tearDown(self):
        self.dir.cleanup()

    def test_skips_the_first_seconds(self):
        self.assertEqual(summarize(self.path)["seconds"], 4)
        everything = summarize(self.path, skip=0)
        self.assertEqual(everything["seconds"], 6)
        self.assertEqual(everything["frames_total"], 55)

    def test_reports_medians_and_maxima(self):
        s = summarize(self.path)
        self.assertEqual(s["fps_median"], 11.5)
        self.assertEqual(s["frames_max"], 24)
        self.assertEqual(s["frames_total"], 47)
        self.assertEqual(s["gpu_ms_median"], 5.25)
        self.assertEqual(s["gpu_ms_max"], 12.0)
        self.assertEqual(s["gpu_max_ms"], 0.8)
        # The still window's nulls are left out, not counted as 0.
        self.assertEqual(s["present_p95_median"], 43.0)
        self.assertEqual(s["present_max_ms"], 60.0)
        self.assertEqual(s["dropped"], 1)

    def test_filters_by_window(self):
        s = summarize(self.path, window=1)
        self.assertEqual(s["seconds"], 2)
        self.assertEqual(s["fps_median"], 23)
        self.assertEqual(s["gpu_max_ms"], 0.8)
        still = summarize(self.path, window=2)
        self.assertEqual(still["frames_total"], 1)
        self.assertIsNone(still["present_p95_median"])
        self.assertIsNone(still["present_max_ms"])

    def test_counts_levels_and_motion(self):
        s = summarize(self.path)
        self.assertEqual(s["levels"], {"full": 2, "coarse": 2})
        self.assertEqual(s["motions"], {"moving": 2, "still": 2})


if __name__ == "__main__":
    unittest.main()

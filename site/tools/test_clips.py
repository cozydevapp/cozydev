# Tests for clips.py: python3 -I site/tools/test_clips.py -v
#
# Each test makes a throwaway folder with a theme of two small sources, a recipe, and a stand-in for the studio that
# logs what it was asked and writes a small lossless clip.png, and runs the script on it. What is protected is that a
# refusal comes before the studio runs, that a clip longer than one render holds every frame once, and that a clip is
# made again only when what it was made from changed. A stand-in's clip.png is the region it was asked for at twice
# the pixels, as the studio's is, so a window wider than the studio's cap shows as the tiles it was filmed in.
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "clips.py")
sys.path.insert(0, HERE)
import clips  # noqa: E402

STAND_IN = """#!/usr/bin/env python3
import json, os, subprocess, sys
args = sys.argv[1:]
opts = {}
rest = args[2:]
i = 0
while i < len(rest):
    if rest[i].startswith("--"):
        if i + 1 < len(rest) and not rest[i + 1].startswith("--"):
            opts[rest[i][2:]] = rest[i + 1]
            i += 2
            continue
        opts[rest[i][2:]] = True
    i += 1
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "calls.log"), "a") as f:
    f.write(json.dumps(dict(cmd=args[0], theme=args[1], opts=opts)) + "\\n")
out = opts["out"]
if args[0] == "clip":
    os.makedirs(out, exist_ok=True)
    n = round((float(opts["to"]) - float(opts["from"])) * 24) + 1
    size = "x".join(str(2 * int(v)) for v in opts["region"].split(",")[2:])
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=%s:rate=24" % size,
                    "-frames:v", str(n), "-f", "apng", "-plays", "0", os.path.join(out, "clip.png")], check=True)
elif args[0] == "shot":
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=32x20", "-frames:v", "1", out],
                   check=True)
"""


def have(tool):
    return shutil.which(tool) is not None


def frames(path):
    r = subprocess.run(["ffprobe", "-v", "error", "-count_frames", "-select_streams", "v:0",
                        "-show_entries", "stream=nb_read_frames", "-of", "csv=p=0", path],
                       capture_output=True, text=True, check=True)
    return int(r.stdout.strip())


def entry(name, theme, moment, start, end, **more):
    e = {"name": name, "kind": "card", "theme": theme, "moment": moment, "from": start, "to": end,
         "region": "0,0,16,10"}
    e.update(more)
    return e


@unittest.skipUnless(have("ffmpeg") and have("ffprobe"), "needs ffmpeg and ffprobe")
class ClipsTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.write("Themes/lighthouse/lighthouse.js", "// lighthouse\n")
        self.write("Themes/lighthouse/things.js", "// things\n")
        self.write("Themes/lighthouse/moments.json", json.dumps({"moments": [{"name": "m", "about": "a moment"}]}))
        tool = self.path("tool/theme")
        self.write("tool/theme", STAND_IN)
        os.chmod(tool, 0o755)

    def path(self, *parts):
        return os.path.join(self.tmp, *parts)

    def out(self, *parts):
        return self.path("build", *parts)

    def write(self, rel, text):
        p = self.path(rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(text)

    def calls(self):
        p = self.path("tool/calls.log")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            lines = [json.loads(line) for line in f if line.strip()]
        out = []
        for c in lines:
            if "opts" not in c:
                continue
            o = c["opts"]
            o["from"] = float(o["from"]) if "from" in o else None
            o["to"] = float(o["to"]) if "to" in o else None
            o["cmd"] = c["cmd"]
            out.append(o)
        return out

    def clips(self, entries, *extra):
        self.write("recipe.json", json.dumps({"clips": entries}))
        return subprocess.run(
            [sys.executable, "-I", SCRIPT, "--recipe", self.path("recipe.json"), "--themes", self.path("Themes"),
             "--moments", self.path("moments"), "--theme-tool", self.path("tool/theme"), "--out", self.out(), *extra],
            capture_output=True, text=True, cwd=self.tmp)

    def test_a_moment_that_is_not_the_themes_is_refused_by_name(self):
        r = self.clips([entry(name="x", theme="lighthouse", moment="no-such-moment", start=0, end=2)])
        self.assertEqual(r.returncode, 1)
        self.assertIn("no-such-moment", r.stderr)
        self.assertIn("lighthouse", r.stderr)
        self.assertEqual(self.calls(), [])

    def test_a_clip_too_long_for_one_render_has_every_frame_once(self):
        r = self.clips([entry(name="long", theme="lighthouse", moment="m", start=4, end=17)])
        self.assertEqual(r.returncode, 0, r.stderr)
        spans = [(c["from"], c["to"]) for c in self.calls()]
        self.assertGreater(len(spans), 1)
        self.assertEqual(spans[0][0], 4)
        self.assertEqual(spans[-1][1], 17)
        self.assertTrue(all(a[1] == b[0] for a, b in zip(spans, spans[1:])))
        self.assertEqual(frames(self.out("media/long.mp4")), 13 * 24)

    def test_a_clip_is_made_again_when_its_themes_source_changed_and_kept_otherwise(self):
        one = [entry(name="a", theme="lighthouse", moment="m", start=0, end=2)]
        self.clips(one)
        made = len(self.calls())
        self.clips(one)
        self.assertEqual(len(self.calls()), made)
        self.write("Themes/lighthouse/things.js", "// changed\n")
        self.clips(one)
        self.assertGreater(len(self.calls()), made)

    def test_a_window_wider_than_the_studios_cap_is_filmed_in_tiles_that_cover_it_once(self):
        r = self.clips([entry(name="wide", theme="lighthouse", moment="m", start=0, end=1, size="1440x810",
                              region="0,0,1440,810")])
        self.assertEqual(r.returncode, 0, r.stderr)
        calls = self.calls()
        boxes = sorted({tuple(int(v) for v in c["region"].split(",")) for c in calls})
        self.assertGreater(len(boxes), 1)
        self.assertTrue(all(c["size"] == "1440x810" for c in calls))
        self.assertTrue(all(w <= 1000 and h <= 1000 for _, _, w, h in boxes))
        covered = [0] * 1440
        for x, y, w, h in boxes:
            self.assertEqual((y, h), (0, 810))
            for col in range(x, x + w):
                covered[col] += 1
        self.assertEqual(covered, [1] * 1440)
        self.assertEqual(frames(self.out("media/wide.mp4")), 24)
        self.assertEqual(clips.picture_size(self.out("media/wide.mp4")), (2880, 1620))

    def test_tiles_cut_from_one_picture_join_back_to_it_pixel_for_pixel(self):
        whole = self.path("whole.png")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=1440x810", "-frames:v", "1",
                        whole], check=True)
        pieces = []
        for n, (x, y, w, h) in enumerate(clips.tiles(1440, 810)):
            piece = self.path("piece%d.png" % n)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", whole, "-vf", "crop=%d:%d:%d:%d" % (w, h, x, y),
                            piece], check=True)
            pieces.append(piece)
        self.assertGreater(len(pieces), 1)
        joined = self.path("joined.png")
        clips.join(pieces, joined)
        r = subprocess.run(["ffmpeg", "-i", joined, "-i", whole, "-lavfi", "psnr", "-f", "null", "-"],
                           capture_output=True, text=True)
        self.assertIn("average:inf", r.stderr)

    def test_a_phones_own_window_is_its_own_render(self):
        r = self.clips([entry(name="p", theme="lighthouse", moment="m", start=0, end=1, phone={"size": "400x780"})])
        self.assertEqual(r.returncode, 0, r.stderr)
        own = [c for c in self.calls() if c["size"] == "400x780"]
        self.assertEqual([c["region"] for c in own], ["0,0,400,780"])
        self.assertEqual((own[0]["from"], own[0]["to"]), (0, 1))
        self.assertEqual(clips.picture_size(self.out("media/p-phone.mp4")), (800, 1560))
        with open(self.out("media/clips.js")) as f:
            listing = json.loads(f.read().split("=", 1)[1].rstrip().rstrip(";"))
        self.assertEqual((listing["p"]["phone"]["w"], listing["p"]["phone"]["h"]), (800, 1560))

    def test_a_size_that_is_not_w_x_h_is_refused_before_the_studio_runs(self):
        for more in ({"size": "big"}, {"size": "960x"}, {"phone": {"size": "400 by 780"}}):
            with self.subTest(more=more):
                r = self.clips([entry(name="x", theme="lighthouse", moment="m", start=0, end=1, **more)])
                self.assertEqual(r.returncode, 1)
                self.assertIn("x", r.stderr)
                self.assertIn(list(more.values())[0] if "size" in more else "400 by 780", r.stderr)
                self.assertEqual(self.calls(), [])

    def test_a_swayed_stretch_plays_forward_back_and_forward_and_the_clip_goes_on(self):
        self.assertEqual(clips.frame_order(6, 1, {"from": 0, "to": 2, "passes": 3}), [0, 1, 1, 0, 0, 1, 2, 3, 4, 5])
        self.assertEqual(clips.frame_order(5, 1, {"from": 1, "to": 3, "passes": 1}), [0, 1, 2, 3, 4])

    def test_a_mark_after_the_sway_is_later_by_the_frames_the_sway_added(self):
        for sway in ({"from": 0, "to": 1.25, "passes": 5}, {"from": 0.5, "to": 2, "passes": 3}):
            with self.subTest(sway=sway):
                total = 10 * 24
                added = (len(clips.frame_order(total, 24, sway)) - total) / 24
                self.assertGreater(added, 0)
                for mark in (sway["to"], sway["to"] + 0.5, 6.25):
                    self.assertAlmostEqual(clips.mapped(mark, 24, sway) - mark, added, places=9)
        self.assertEqual(clips.mapped(0.25, 24, {"from": 0.5, "to": 2, "passes": 3}), 0.25)

    def test_an_even_number_of_passes_is_refused_before_the_studio_runs(self):
        r = self.clips([entry(name="s", theme="lighthouse", moment="m", start=0, end=4,
                              sway={"from": 0, "to": 1, "passes": 4})])
        self.assertEqual(r.returncode, 1)
        self.assertIn("passes", r.stderr)
        self.assertEqual(self.calls(), [])

    def test_a_mark_inside_the_swayed_stretch_is_refused_before_the_studio_runs(self):
        r = self.clips([entry(name="s", theme="lighthouse", moment="m", start=0, end=4,
                              sway={"from": 0, "to": 1, "passes": 3}, marks={"door": 0.5})])
        self.assertEqual(r.returncode, 1)
        self.assertIn("door", r.stderr)
        self.assertEqual(self.calls(), [])

    def test_a_swayed_clip_holds_the_swayed_frames_and_is_listed_with_its_length_and_marks_after_the_sway(self):
        r = self.clips([entry(name="s", theme="lighthouse", moment="m", start=0, end=4, kind="opening", still=1,
                              phone={"size": "40x78"}, sway={"from": 0, "to": 1, "passes": 3}, marks={"door": 2})])
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(frames(self.out("media/s.mp4")), 6 * 24)
        self.assertEqual(frames(self.out("media/s-phone.mp4")), 6 * 24)
        with open(self.out("media/clips.js")) as f:
            listing = json.loads(f.read().split("=", 1)[1].rstrip().rstrip(";"))
        self.assertEqual(listing["s"]["seconds"], 6)
        self.assertEqual(listing["s"]["marks"], {"door": 4})
        self.assertEqual([c["to"] for c in self.calls() if c["size"] != "40x78"][-1], 4)

    def test_a_region_the_studio_names_itself_is_filmed_whole_as_it_was_given(self):
        r = self.clips([entry(name="c", theme="lighthouse", moment="m", start=0, end=1, region="right:300,up:260,300x300")])
        self.assertIn("right:300,up:260,300x300", [c["region"] for c in self.calls()])


if __name__ == "__main__":
    unittest.main()

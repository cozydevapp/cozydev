# Tests for check.py: python3 -I site/tools/test_check.py -v
#
# Each test writes a small site into a throwaway folder from a dict of path to text and runs the script on it. What is
# protected is that a page never reaches another host, that a link which leads nowhere is found, that the built page
# stands without script and does not hide from search, that the launch's blank page says only its name, and that
# contrast is judged by the rule: text on glass fails under its limit, text free on the sky only says so.
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
SCRIPT = os.path.join(HERE, "check.py")
import check  # noqa: E402

WHOLE = ('<a href="https://github.com/cozydevapp/cozydev/releases/latest/download/cozydev.dmg">Download for macOS</a>'
         '<img src="media/another-tab.jpg">')


BLANK = '<!doctype html><meta name="robots" content="noindex"><title>cozydev</title><p>cozydev</p>'


class CheckTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.n = 0
        self.words = os.path.join(self.tmp.name, "words.txt")
        with open(self.words, "w") as f:
            f.write("zzzunlistedzzz\n")

    def run_check(self, mode, files, *extra):
        self.n += 1
        folder = os.path.join(self.tmp.name, "site%d" % self.n)
        for path, text in files.items():
            full = os.path.join(folder, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w") as f:
                f.write(text)
        return subprocess.run([sys.executable, "-I", SCRIPT, mode, folder, *extra], capture_output=True, text=True)

    def source(self, files):
        return self.run_check("source", files)

    def built(self, files):
        return self.run_check("built", files, "--words", self.words)

    def blank(self, files):
        return self.run_check("blank", files, "--words", self.words)

    def test_an_address_at_another_host_fails_wherever_it_stands(self):
        for name, text in [("index.html", '<img src="https://example.com/a.png">'),
                           ("index.html", '<link rel="stylesheet" href="//fonts.example.com/f.css">'),
                           ("index.html", '<img src="https://github.com/cozydevapp/cozydev/raw/main/a.png">'),
                           ("css/page.css", "body{background:url(https://example.com/a.png)}"),
                           ("js/main.js", 'const u = "https://example.com/x.js";')]:
            r = self.source({name: text})
            self.assertEqual(r.returncode, 1, text)
            self.assertIn(name, r.stdout)

    def test_a_link_to_the_projects_github_the_sites_own_address_and_the_svg_namespace_pass(self):
        r = self.source({"index.html": '<a href="https://github.com/cozydevapp/cozydev">GitHub</a>'
                                       '<meta property="og:url" content="https://cozydev.io/">'
                                       '<svg xmlns="http://www.w3.org/2000/svg"></svg>',
                         "js/main.js": 'document.createElementNS("http://www.w3.org/2000/svg", "g");'})
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_a_local_link_or_anchor_that_leads_nowhere_fails(self):
        r = self.source({"index.html": '<a href="#themes">a</a><a href="LICENSE.txt">b</a><img src="img/none.png">'})
        self.assertEqual(r.returncode, 1)
        for gone in ("#themes", "LICENSE.txt", "img/none.png"):
            self.assertIn(gone, r.stdout)

    def test_a_built_page_whose_button_or_first_picture_needs_script_fails(self):
        self.assertEqual(self.built({"index.html": WHOLE, "media/another-tab.jpg": "x"}).returncode, 0)
        self.assertEqual(self.built({"index.html": '<img src="media/another-tab.jpg">',
                                     "media/another-tab.jpg": "x"}).returncode, 1)
        self.assertEqual(self.built({"index.html": WHOLE.replace('<img src="media/another-tab.jpg">', "")}).returncode, 1)

    def test_the_page_that_goes_out_at_the_launch_does_not_hide_from_search(self):
        r = self.built({"index.html": '<meta name="robots" content="noindex">' + WHOLE, "media/another-tab.jpg": "x"})
        self.assertEqual(r.returncode, 1)
        self.assertIn("noindex", r.stdout)

    def test_the_blank_page_says_nothing_but_its_name(self):
        blank = '<!doctype html><meta name="robots" content="noindex"><title>cozydev</title><p>cozydev</p>'
        self.assertEqual(self.blank({"index.html": blank}).returncode, 0)
        for more in ('<a href="https://github.com/cozydevapp/cozydev">x</a>', '<img src="a.png">', "<script>1</script>"):
            self.assertEqual(self.blank({"index.html": blank + more}).returncode, 1, more)
        self.assertEqual(self.blank({"index.html": blank.replace('<meta name="robots" content="noindex">', "")}).returncode, 1)

    def test_contrast_is_the_wcag_ratio(self):
        self.assertAlmostEqual(check.contrast("#ffffff", "#000000"), 21.0, places=1)
        self.assertAlmostEqual(check.contrast("#777777", "#777777"), 1.0, places=2)
        self.assertAlmostEqual(check.contrast("#ffffff", "#467bf0"), 3.92, places=2)

    def test_text_on_glass_under_its_limit_fails_and_text_free_on_the_sky_only_says_so(self):
        skies = {"pale": ["#eeeeee"] * 5}
        colours = {"--text": "#ffffff", "--glass": "#eeeeee", "--glass-alpha": "0.1"}
        role = {"token": "--text", "large": False, "skies": ["pale"], "stops": [0]}
        verdicts = {r[0]: r[4] for r in check.judge([dict(role, name="free", on="sky"), dict(role, name="glass", on="glass")],
                                                    colours, skies)}
        self.assertEqual(verdicts, {"free": "under", "glass": "fail"})

    def test_text_over_the_scrolls_way_between_two_skies_is_judged_on_the_sky_between_them(self):
        skies = {"black": ["#000000"] * 5, "white": ["#ffffff"] * 5}
        colours = {"--text": "#ffffff"}
        role = {"name": "free", "token": "--text", "large": True, "on": "sky", "skies": ["black>white@0.25"], "stops": [4]}
        (_, ratio, sky, _, _), = check.judge([role], colours, skies)
        self.assertEqual(sky, "black>white@0.25")
        # A quarter of the way from black: 0x40, not 0xbf as a swapped way or share would give.
        self.assertAlmostEqual(ratio, check.contrast("#ffffff", "#404040"), places=3)

    def test_the_pages_copy_of_a_light_sky_holds_the_headline_and_a_dark_one_is_left_as_it_is(self):
        light = ["#6eaee6", "#6eaee6", "#a2d0ec", "#83bde4", "#50a0db"]
        dark = ["#1f2e83", "#503890", "#82409e", "#b44c98", "#e8558d"]
        copy = check.page_copy(light)
        for stop in (0, 1):
            self.assertGreaterEqual(check.contrast("#ffffff", copy[stop]), 3.0)
            self.assertLess(check.contrast("#ffffff", copy[stop]), 3.15)   # deepened only as far as it needs
        self.assertEqual(copy[2:], light[2:])
        self.assertEqual(check.page_copy(dark), dark)

    def first_sheet_rows(self, light):
        """The contrast table of the page's own tokens over clips whose skies are all black but the welcome's, which is
        `light` from top to bottom: {role: (ratio, sky, verdict)}."""
        folder = os.path.join(self.tmp.name, "table%d" % self.n)
        self.n += 1
        os.makedirs(os.path.join(folder, "css"))
        os.makedirs(os.path.join(folder, "js"))
        with open(os.path.join(HERE, "..", "src", "css", "tokens.css")) as f, \
                open(os.path.join(folder, "css", "tokens.css"), "w") as g:
            g.write(f.read())
        clips = {n: {"sky": ["#000000"] * 5} for n in check.HIGHLIGHTS}
        clips["welcome"] = {"sky": [light] * 5}
        with open(os.path.join(folder, "js", "clips.js"), "w") as f:
            f.write("window.CLIPS = %s;" % json.dumps(clips))
        findings = check.Findings()
        check.contrast_table(folder, findings)
        rows = {}
        for line in findings.lines:
            m = re.match(r"contrast: (.+) ([\d.]+) : 1 worst at (\S+) stop \d: (\w+)$", line)
            if m:
                rows[m.group(1)] = (float(m.group(2)), m.group(3), m.group(4))
        return rows

    def test_a_greeting_on_a_light_sky_is_judged_on_its_band_and_passes_and_on_a_dark_sky_stands_free_and_passes(self):
        with open(os.path.join(HERE, "..", "src", "css", "tokens.css")) as f:
            colours = check.token_colours(f.read())
        light = "#6eaee6"
        ratio, sky, verdict = self.first_sheet_rows(light)["greeting and comment line"]
        # The welcome's own sky, not the page's deepened copy of it, under the band.
        self.assertEqual((sky, verdict), ("welcome", "ok"))
        on_band = check.over(*check.paint(colours["--band-fill"]), light)
        self.assertAlmostEqual(ratio, check.contrast(colours["--text-on-sky"], on_band), places=2)
        ratio, _, verdict = self.first_sheet_rows("#000000")["greeting and comment line"]
        self.assertEqual(verdict, "ok")
        self.assertAlmostEqual(ratio, check.contrast(colours["--text-on-sky"], "#000000"), places=2)

    def test_script_comment_or_template_cannot_stand_in_for_the_markup(self):
        btn = '<a href="https://github.com/cozydevapp/cozydev/releases/latest/download/cozydev.dmg">x</a>'
        pic = '<img src="media/another-tab.jpg">'
        for hidden in ("<script>var s='%s';</script>" % btn, "<!-- %s -->" % btn, "<template>%s</template>" % btn):
            r = self.built({"index.html": hidden + pic, "media/another-tab.jpg": "x"})
            self.assertEqual(r.returncode, 1, hidden)
        r = self.built({"index.html": btn + "<script>el.src='media/another-tab.jpg'</script>", "media/another-tab.jpg": "x"})
        self.assertEqual(r.returncode, 1)

    def test_a_comment_opener_inside_a_script_does_not_hide_the_markup_after_it(self):
        r = self.built({"index.html": "<script>var o = '<!--';</script>" + WHOLE + "<!-- x -->", "media/another-tab.jpg": "x"})
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_a_missing_words_file_fails_because_the_guard_alone_would_pass(self):
        gone = os.path.join(self.tmp.name, "nowords.txt")
        r = self.run_check("built", {"index.html": WHOLE, "media/another-tab.jpg": "x"}, "--words", gone)
        self.assertEqual(r.returncode, 1)
        self.assertIn("words file", r.stdout)
        r = self.run_check("blank", {"index.html": BLANK}, "--words", gone)
        self.assertEqual(r.returncode, 1)

    def test_the_placeholder_tree_passes_and_an_extra_file_in_it_fails(self):
        files = {"index.html": BLANK, "CNAME": "cozydev.io\n", ".nojekyll": ""}
        self.assertEqual(self.blank(files).returncode, 0)
        self.assertEqual(self.blank(dict(files, **{"extra.txt": "x"})).returncode, 1)

    def first_screen_tree(self):
        """A built tree whose files each weigh a size of their own, with the first sheet's still as the page lays it
        (by script, and its copy in <noscript>): (folder, page, clips, sizes)."""
        sizes = {"index.html": 0, "css/page.css": 0, "js/main.js": 11, "fonts/fraunces.woff2": 13,
                 "fonts/jetbrains-mono.woff2": 17, "img/opening-man.mp4": 2003, "img/wordmark.svg": 7,
                 "media/another-tab.mp4": 1009, "media/another-tab.jpg": 101, "media/another-tab-phone.mp4": 503,
                 "media/another-tab-phone.jpg": 53, "media/welcome.mp4": 3001, "media/welcome-phone.mp4": 1501,
                 "media/welcome.jpg": 5, "media/welcome-phone.jpg": 3}
        page = ('<link rel="stylesheet" href="css/page.css"><script src="js/main.js"></script>'
                '<picture class="still"><source media="(max-width: 599px)" data-srcset="media/another-tab-phone.jpg">'
                '<img data-src="media/another-tab.jpg" fetchpriority="high"></picture>'
                '<noscript><picture class="still"><source media="(max-width: 599px)" srcset="media/another-tab-phone.jpg">'
                '<img src="media/another-tab.jpg"></picture></noscript>'
                '<a class="word" href="./"><img src="img/wordmark.svg"></a>')
        css = "@font-face { src: url(../fonts/fraunces.woff2) format('woff2'); }"
        folder = os.path.join(self.tmp.name, "first%d" % self.n)
        self.n += 1
        for rel, size in sizes.items():
            full = os.path.join(folder, rel)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w") as f:
                f.write(page if rel == "index.html" else css if rel == "css/page.css" else "x" * size)
        sizes["index.html"] = len(page)
        sizes["css/page.css"] = len(css)
        clips = {"another-tab": {"src": "media/another-tab.mp4", "poster": "media/another-tab.jpg",
                                 "phone": {"src": "media/another-tab-phone.mp4", "poster": "media/another-tab-phone.jpg"}},
                 "welcome": {"src": "media/welcome.mp4", "poster": "media/welcome.jpg",
                             "phone": {"src": "media/welcome-phone.mp4", "poster": "media/welcome-phone.jpg"}}}
        return folder, page, clips, sizes

    def test_the_first_screen_with_the_opening_weighs_the_mans_film_and_the_welcome_clip_and_no_highlight_nor_still(self):
        folder, page, clips, size = self.first_screen_tree()
        for phone, welcome, first in ((False, "media/welcome.mp4", "media/another-tab"),
                                      (True, "media/welcome-phone.mp4", "media/another-tab-phone")):
            plain = check.first_screen(folder, page, phone, clips)
            opening = check.first_screen(folder, page, phone, clips, opening=True)
            gained = size[welcome] + size["img/opening-man.mp4"] + size["fonts/jetbrains-mono.woff2"]
            lost = size[first + ".mp4"] + size[first + ".jpg"]
            self.assertEqual(opening - plain, gained - lost, "phone" if phone else "computer")

    def test_a_phone_counts_the_first_sheets_phone_still_and_not_the_wide_one(self):
        folder, page, clips, size = self.first_screen_tree()
        computer = check.first_screen(folder, page, False, clips)
        phone = check.first_screen(folder, page, True, clips)
        self.assertEqual(computer - phone,
                         size["media/another-tab.mp4"] + size["media/another-tab.jpg"]
                         - size["media/another-tab-phone.mp4"] - size["media/another-tab-phone.jpg"])

    def test_a_fragment_that_resolves_passes_and_the_media_base_may_be_named(self):
        r = self.source({"index.html": '<a href="#themes">a</a><h2 id="themes">t</h2>'})
        self.assertEqual(r.returncode, 0, r.stdout)
        page = {"index.html": '<img src="https://media.example.net/x/a.jpg">'}
        self.assertEqual(self.source(page).returncode, 1)
        self.assertEqual(self.run_check("source", page, "--media-base", "https://media.example.net/x/").returncode, 0)


if __name__ == "__main__":
    unittest.main()

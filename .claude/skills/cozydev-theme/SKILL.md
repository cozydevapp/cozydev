---
name: cozydev-theme
description: Use when making, porting or changing a cozydev theme, the animated scene behind the terminal's text (a theme folder of JavaScript written against cozy.js and baked to a .scene.json), or when drawing, baking, checking, measuring, shooting or judging one with cozydev-theme.
---

# Making a cozydev theme

A cozydev theme is a scene behind the terminal's text: the engine's sky, sun, moon, stars, clouds, weather and
sea, the theme's own scenery as plates and flipbooks of shapes, and cozydev's man, who lives there and runs to the
lantern when Claude asks something. You write it in JavaScript against `cozy.js`; `cozydev-theme bake` runs that
once, in a locked QuickJS, and writes the scene file. Only that data ships: the app never runs theme code.

**When `in-the-repo.md` lies beside this file, you are in cozydev's repository: read it.** It says what holds only
there, the tool's name there first. Without it you are in a work folder of your own, such as `~/cozydev-themes`, and
this skill is all there is. Either way, keep this to yourself.

**Speak to the person in their words, not the engine's.** This skill's files, the tool's flags and options
(`ray: false`, `cadence`, `not-day`) and the checks' rule names are yours to work with; say what they mean for the
scene instead ("he carries an orange lantern with no beam"), or leave them out.

This skill speaks to whoever makes the theme. Where it says what the person whose theme it is chooses or sees, that
is the one you make it with; where it quotes cozydev's owner, who made the first five, those words are why a rule is there.

Lighthouse (`Themes/lighthouse/`) is the first finished theme and Deepwood (`Themes/deepwood/`), the forest, the second, built from a
vision. Read their sources when you want to see how something is done. All five themes that ship with cozydev (Lighthouse,
Deepwood, Mountain Hut, Sea Railway and Lagoon) lie under `Themes/` to be read, here and in the repository alike; a new
theme gets a name of its own, since cozydev refuses a shipped theme's name when a theme is added.

## Your first theme

Someone's first theme is small, and is made in one sitting with them: a subject in the strip, the man by it, the
lantern, day, dusk and night. Make that first. The whole process (`process.md`) is for a theme at Lighthouse's level, and
is offered once this one stands.

1. **Ask two or three questions:** what the theme shows, what stands in the strip right of the text, and the mood.
   Ask them with your question tool where you have one (Claude Code's AskUserQuestion), each with a few ideas to
   pick from and room for their own words, rather than as prose to answer. Ask what the theme shows first, on its
   own; then ask only what their answer left open, with ideas drawn from it, so they never name their subject twice
   (in the trial a space outpost was answered with boathouse and windmill offered beside it). Keep their words. Ask too,
   openly, what name goes in `author`, and let them type it: offer neither the name of their account nor an e-mail
   you see on the computer, and say that the name becomes public if they share the theme with cozydev one day (it then
   stands in cozydev's menu for everyone). Never take one from the five
   (their `author` is the man who made them); with no answer yet, leave the skeleton's placeholder and ask again
   before step 6.
2. **Start from the skeleton below,** in `Themes/<name>/`: a `manifest.json` and the sources it lists. The name is 1
   to 40 of `a-z`, `0-9` and `-`, and none of the five's (Lighthouse, Deepwood, Mountain Hut, Sea Railway, Lagoon); write the
   same name in `cozy.theme({name: …})`, since that is the id cozydev knows it by. Draw their subject in the strip
   where the skeleton's headland stands, keep the lantern (on the subject, or a window in it with `ray: false`), and
   give the man a place by it. Before writing a line, read two things, and draw with them rather than from nothing:
   the sketch kit, `sketch/kit.js` beside this file (a sky for the theme's own stops, inks against it, the land's
   edge toward the text, a home with its wall, roof, door and the alarm's window, rolling ground, spruces, stones),
   copied into `Themes/<name>/` and listed in the manifest; and the sources of the one of the five nearest their
   subject (its sky, its land and its `main.js`: Mountain Hut for fells, a cabin and snow, Deepwood for forest, Lighthouse for
   the sea, and Lighthouse when none is near). One of the five, never a theme of the person's own in `Themes/`: those are
   first versions, and the five are what a theme here is held to. Read the five for how a thing is done; copy none of their drawings. A first version in minutes from
   nothing is the thin one: in the trial the one drawn with the kit and Mountain Hut read far better.
3. **Each round**, after a change: `cozydev-theme bake Themes/<name>`, then `cozydev-theme check Themes/<name>`, with
   no FAIL. Then look at the whole frame by day, at dusk and at night with the text over it, and at the alarm. The
   pictures go in `shots/<name>/` in the work folder, beside `Themes/` (never in `/tmp`, which the person cannot
   find again):
   ```sh
   cozydev-theme shot Themes/<name> --out shots/<name>/day.png   --at 2026-10-26T13:00 --text
   cozydev-theme shot Themes/<name> --out shots/<name>/dusk.png  --at 2026-10-26T16:30 --text
   cozydev-theme shot Themes/<name> --out shots/<name>/night.png --at 2026-10-26T22:00 --text
   cozydev-theme shot Themes/<name> --out shots/<name>/asking.png --at 2026-10-26T16:30 --signals asking   # and urgent, done
   ```
   Asking, urgent and done must read apart in those still frames. (`look` gives the same, from a moment.) A closer
   look is `look --zoom`, or `sips` (part of macOS) for a crop of a still: never an imaging library to install, which
   a fresh Mac does not have.
4. **Show it in the studio window:** `cozydev-theme app start Themes/<name>`, then the alarm staged in it. Write a
   moment in `Themes/<name>/moments.json`, such as
   `{"moments": [{"name": "asking", "at": "2026-10-26T16:30", "steps": [{"at": 1, "do": "signal asking"}], "watch": {"from": 0, "to": 12}, "expect": [{"by": 12, "holds": ["lit"]}]}]}`,
   and run `cozydev-theme stage Themes/<name> asking`. The window must be in sight: `stage` refuses a hidden window
   or a locked screen, and a Mac nobody has touched for a while (touch it first; `--anyway` plays it all the same,
   marked as guiding only). `app start` again on the same theme shows the next round in the same window: the window
   does not follow the sources by itself.
5. **Rounds** until the person whose theme it is says it will do. After each round run `app start` again yourself,
   so the window shows it when you say it is done; never leave the command to the person.
6. **Add it:** `cozydev-theme export Themes/<name> --add`. It stops the studio window itself and says so
   (`export: stopped the studio's window main`), so there is nothing to tell the person to close; should it say it
   stopped none while you started one this sitting, run `cozydev-theme app stop` and export again. cozydev asks the person
   before the theme stands under My Themes. After a later change the same command again: cozydev asks whether to
   replace it, and shows the new one at once. `cozydev-theme app stop` when the sitting ends.
7. **Offer the way on:** a day for the man, weather, the theme's own events; or the visions and the whole process
   (`process.md`) for a theme at Lighthouse's level. Offer too to share the theme with cozydev, so it can come with it for
   everyone: `share.md` is that way, and "Share Your Theme…" in cozydev's Themes menu starts it in a sitting of its own.

The floor for a first theme: a subject in the strip; the man with a place; an alarm where asking, urgent and done
read apart in a still frame; day, dusk and night; the text readable (R1); `check` with no FAIL. Not asked for: a day
beyond his standing, tea, a garden, events, the weather's lands.

## The files of this skill

- `vocabulary.md`: the grid, every `cozy.js` call with an example, the shapes, the screen, the layers and their
  params, the items, the conditions, the caps, and where in the source each of them is defined.
- `mistakes.md`: what went wrong while Lighthouse was drawn, and how it was found. Read it before you draw.
- `perspective.md`: how a scene's depth works, and the measuring to do before anything that touches the ground or
  the water is drawn or briefed. Read it before you draw a path, a jetty, a boat or anything that joins two things.
- `checklist.md`: the 13 lines a theme is judged by, and which of them `check` covers.
- `process.md`: the steps from an idea to a theme the person whose theme it is has seen, with their checkpoints and
  the judge.
- `build.md`: how a chosen vision is built into a theme: the order of the tasks, what every task carries, what holds
  the theme, who does what, where the work stops for the person whose theme it is, and how the cost is measured on
  the way. Read it before the plan for a theme is written.
- `visions.md`: the standard for the two or three visions the person whose theme it is chooses a new theme's
  direction from: the strip right of the text that is the theme's own, Lighthouse's level of detail, the seven frames, the
  terminal's text over them, the kit, the script and the page in `sketch/` that make them, the review a vision passes
  before anyone sees it, and how several are drawn at once by an agent each. Read it before you sketch a theme, and when they ask for
  designs for new themes.
- `eyes.md`: how to see a theme before the person whose theme it is does: the order (stage, measure, look, describe,
  judge, show), the studio's commands, the rules of a picture, what the tool cannot show, and the reviewer. Read it
  before you look.
- `share.md`: how a theme the person made is shared with cozydev: which theme, the honest word about it, the public
  name, the file the tool writes and what it holds, the form they drop it in, and what comes after. Read it when they
  ask to share a theme.
- `reading/`: the files of cozydev this skill points at, copied in as they are: the format's sources
  (`reading/SceneDoc.swift` and the rest, listed in `vocabulary.md`), `reading/cozy.js`, and the tools' own page,
  `reading/theme-tools.md`, with every command's flags.

## A theme folder

```
Themes/<name>/manifest.json      {"name": "<name>", "sources": ["sky.js", "land.js", "main.js"]}
Themes/<name>/*.js               run in the order listed, in one global scope; one of them defines generate
Themes/<name>/<name>.scene.json  what bake writes: the baked data is what the app reads, and what is reviewed
```

The name is lower-case letters, digits, `-` and `_`; a theme to be added to cozydev takes no `_` and at most 40
(`export` says so). `generate(input)` (input is `{seed: 1}`) builds the theme
with `cozy.theme(...)` and returns `t.doc()`. The JavaScript has no RegExp (a regex literal is a syntax error), no
`Date`, no `Math.random` (use `cozy.rand(n)`) and nothing asynchronous. `parseInt`, `Math`, `JSON` and the rest of
plain ES2023 are there.

## The tools

The tool is `cozydev-theme`, on the PATH of every tab of cozydev. Outside a cozydev tab (from Terminal, with cozydev
quit, as a cost run needs) run it by its full path inside the app, `<the app>/Contents/MacOS/cozydev-theme` (for an
app in Applications, `/Applications/cozydev.app/Contents/MacOS/cozydev-theme`; the folder's `.mcp.json` names the
same file). Run it from the folder that holds `Themes/`; its first line says whose engine drew (`eyes.md`).

```sh
cozydev-theme bake Themes/<name>             # writes Themes/<name>/<name>.scene.json, or names each error
cozydev-theme check Themes/<name>            # the engine and the bake first, then one line a finding, "clean" when no FAIL or WARN; the theme's moments too
cozydev-theme check Themes/<name> --moment a,b   # only those moments, no other rule; --value n=v for a variant, --out f.txt
cozydev-theme shot Themes/<name> --out f.png --at 2026-10-26T16:30 --signals asking   # 2 PNG px a point
cozydev-theme sheet Themes/<name> --out <folder>    # every fixed moment and event: 01–38, then events
cozydev-theme cost Themes/<name>/<name>.scene.json --against Themes/lighthouse/lighthouse.cost.json
cozydev-theme reference Themes/<name> [--record]   # the reference frames: judged, or recorded on purpose
cozydev-theme export Themes/<name> [--add]      # <id>.cozytheme, held to check; --add hands it to the app, which asks
```

The studio's commands work on a moment, a recipe in the theme's `moments.json` (`eyes.md` has the order and an
example of each; `reading/theme-tools.md` the flags and the file's form):

```sh
cozydev-theme moments Themes/<name> [--lint]                       # every moment a name can mean, or what is wrong
cozydev-theme measure Themes/<name> --moment <m> [--contact]       # his route, the layers' rates, steps, jumps, runs; contact
cozydev-theme what Themes/<name> --moment <m> --at <x>,<y>         # what lies at a pixel, front to back, with its source rows
cozydev-theme pixels <png> --at <x>,<y>                            # a picture read as text
cozydev-theme look Themes/<name> --moment <m> --out <folder>       # the whole frame first, then ruled zooms
cozydev-theme clip Themes/<name> --moment <m> --out <folder>       # numbered sheets, a slice and a moving PNG
cozydev-theme diff <a> <b> --moment <m> --out <folder>             # what changed between two scenes, and where
cozydev-theme page <spec.json> --out <folder>                      # a page of variants by moments for the person whose theme it is
cozydev-theme review Themes/<name> --out <folder>                  # a packet for a reviewer who did not draw it
cozydev-theme app start Themes/<name> [--app <n>]                  # the studio's window: cozydev on the theme (COZYDEV_DEV=1)
cozydev-theme stage Themes/<name> <m>                              # the moment played in the live app
cozydev-theme moment save Themes/<name> <m>                        # what the live app shows, saved as a moment
cozydev-theme values Themes/<name>                                 # the theme's cozy.value names, defaults and rows
cozydev-theme value keep Themes/<name> <n>=<v>                     # a chosen variant made the theme's own default
cozydev-theme cache [clear]                                        # a glyph theme's kept runs, or emptied
```

Every command that takes a theme takes `--value <name>=<value>`: a variant is the theme with `cozy.value` set, baked
outside the folder, never a copy of the theme (`build.md`).

In a Claude Code session started in the folder that holds `Themes/`, the folder's MCP server (`.mcp.json`,
`cozydev-theme mcp`) gives `look`, `clip`, `measure`, `diff`, `what`, `jobs`, `stage` and `state` as tools (with `values` on
the drawing ones), with the picture straight in the conversation, and for a glyph theme `check` and `events`.

A glyph theme's bake keeps its runs, and the next bake of the same sources fetches them, the same bytes, so only the
first bake after a change takes its time; `--fresh` makes every run anew, and `cozydev-theme cache clear` frees the
space (the app's tool keeps up to 1 GiB). `eyes.md`, "A bake is kept".

- `check` exits 0 when nothing FAILs; that is the gate. It prints `clean` only with no WARN either, and every theme
  so far, Lighthouse too, has R1 warnings for Claude Code's grey `#999999`, so expect them and name them in your report.
  A glyph theme's `check` judges its strip in the panel and its screen form as the background, neither with text, and
  passes R1 and R-strip over with a note; `check --view terminal` judges them in a terminal's window.
- A folder given to `check`, `shot`, `sheet` or `cost` is baked first. Every command prints its usage when called
  wrong; `shot`'s flags: `--at --tz --place --weather code,°C,wind,cover --kp --signals asking|urgent|done,fish=6,grill,catch
  --event kind[,kind] --event-age 0..1 --rained --iss --time <scene seconds> --size 960x600|full --still --coarse --light --text`.
  `--text` lays the prose test over the frame: four paragraphs, foreground `#f4f1ea`, grey `#999999`, dim `#505050`,
  foreground again; the foreground ones must read everywhere, the grey should, the dim one need not.
- `watch`, `remote` and the app's developer view are for drawing live, round after round: see `reading/theme-tools.md`.
- `reference` judges the moments in `Themes/<name>/reference/moments.json` against their PNGs by a perceptual
  measure, so a look that drifts fails `cozydev-theme reference`: run it after every change once the look is
  finished. Record them when the look is finished and again only for a change that is meant;
  `reading/theme-tools.md` has the measure and its tolerance. A faint or small part the whole frame cannot show
  (rain, a thin line) gets a moment of its layer alone, `"layers": ["weather"]`.
- `cost` is held against Lighthouse's baseline, and the baseline is measured on the Mac you draw on: before your theme's
  first `cost`, run `cozydev-theme cost Themes/lighthouse --everyday --at 2026-10-26T13:00 --json > Themes/lighthouse/lighthouse.cost.json`
  on a quiet Mac, as every cost run is (`build.md`, "Measuring the cost on the way": from Terminal with cozydev quit,
  no build and no page playing clips, under `caffeinate -d`, started within a minute of input; a run from a cozydev
  tab is indicative), and keep that file; the folder keeps what you put there. The themes
  that ship with cozydev hold 1.25 × it; for your own theme 1.25 × is a guide, not a gate. An empty scene already
  costs about 0.9 × of it (the overhead is most of it), so the room a theme has for its own drawing is small: watch
  the `ms a second` column.

## The grid, in short

Everything a theme gives is in scene pixels of 1 pt, drawn smooth (antialiased) and shown as 2 × 2 device pixels on
a Retina screen. A place or an anchor counts x from the window's left edge (or, with `fromRight`, from its right
edge to the thing's left edge; for a place used as a point, such as a beam's origin, to the point) and y **up**
from the horizon row; inside a plate or a frame y runs **down** from its top. An item's box hangs from its anchor by
its top left. Under the horizon the sky's gradient goes on unless the theme lays ground (the skeleton below has the
engine's sea strip instead). The man is the only pixel art: 23 wide and 22 tall standing,
one point a pixel (`SceneGrid.manPointsPerPixel`), his own drawing for every pose; a pose's frame may reach outside
that box, which still places and moves him. A place is his left edge and the
row his feet stand on. The scene fills the window, but the terminal's text ends before its right edge (240 pt before it
in a window 960 wide): that strip is where the theme's subject stands. Details and numbers: `vocabulary.md`.

## The rules that are never bent

- He never teleports: he walks, goes through a door, or is out of sight on a hidden edge or a hidden step. On the
  ground anything that moves moves at most a scene pixel a tick (24 a second), and the ground under him always does;
  only a new pose or a flipbook's next drawing jumps. In the air on a ride, his height over the ground carried on the
  ride's keys, his drawn row may move as a fall does, at most 6 a tick; the ground under him falls away only on the
  tick he leaves an edge (his height taking it up), never rises there and never changes at a landing. A flipbook on a
  track still moves a pixel a tick.
- Theme colours are opaque. Only the engine fades by alpha: its light (the beam, the aurora, the halos, the
  lightning, the clouds' bodies and the sea's edges), and what fades toward the text's edge, the rain and a sprites
  item that says `fade` (`vocabulary.md`), whose inks stay opaque and which the engine fades there as it fades the
  rain. A theme fades with a halftone screen or with runs of opaque inks.
- Still things are pixel-identical between frames. What boils boils at a held 4–12 a second (M4); a boil over 6
  frames a second on a large area is tried by the flash gate too. Loops side by side have different lengths.
- Nothing flashes more than three times a second over the standard's area (`check` F1, WCAG 2.3.1). The gate's
  numbers are the standard's and are never tuned to let a theme through.
- The theme's subject stands in the strip right of the text, as Lighthouse's lighthouse does; under the text the scene is
  calm: the engine's sky, and far things that are pale and dissolve (`visions.md`, "The strip").
- The text stays readable over the whole window at every hour (`check` R1). Nothing of the theme glows but the
  lantern; `check` R2 warns for each plate that is lighter than the sky beside it, and a pale thing that has to be
  (Lighthouse's white tower, snow) carries that warning, named with its numbers.
- The lantern is the only urgent thing in the scene: asking, urgent and done read apart in a still frame (A1, A2).
  The beam layer's ray sweeps like a lighthouse's; a theme whose light is a window or a lamp says `ray: false` and
  gives a `lamp` of about 200 visible scene pixels, which glows steadily in the alarm's colour and pulses while urgent.

## A skeleton that bakes and checks clean

A headland at the right with a lantern on a pole, the man by it. Its beam keeps the lighthouse ray; for a window or
a lamp that should only glow, add `ray: false` to the beam's params and make the lamp the glass's size (it then
pulses while urgent). `check` gives only the R1 warnings that every theme has for Claude Code's grey `#999999` and one
R2 warning for the pole at the darkest winter night (its night ink is not dark enough).

```js
const R = 140;          // the pole's middle, from the right edge, in scene pixels (1 pt)
const POLE_H = 60;      // the pole, up from the ground

function generate(input) {
  const t = cozy.theme({name: "probe", title: "Probe", author: "YOUR NAME", version: "0.1.0", license: "MIT", horizon: 0.38});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  t.palette("land", [                                   // inks 1..4 at three sun elevations
    [-12, ["#0b0d1c", "#141733", "#2a2f55", "#3a2a20"]],
    [-3, ["#2a2440", "#463a5e", "#6a5a7e", "#5a3a28"]],
    [8, ["#3d5a3a", "#5f7d4e", "#c9c2a8", "#6b4a30"]],
  ]);
  const land = t.plate("land", "land", 200, 40);        // y runs down inside a plate
  land.poly([[0, 40], [30, 12], [90, 2], [160, 8], [200, 30], [200, 40]], 1);
  land.ellipse(110, 14, 50, 9, 2, cozy.screen(4, 45, 0.5, {x0: 60, y0: 8, x1: 160, y1: 20, to: 0.15}));
  const pole = t.plate("pole", "land", 12, POLE_H + 2);
  pole.box(5, 8, 2, POLE_H - 6, 4);
  pole.box(2, 0, 8, 2, 4);
  pole.box(2, 8, 8, 1, 4);

  t.place("pole", {x: R + 30, y: 28, fromRight: true}); // his left edge and his feet, y up from the horizon
  t.place("lamp", {x: R, y: 28 + POLE_H - 4, fromRight: true});

  t.layer({name: "sky", kind: "sky", cadence: 240});    // back to front
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "sea", kind: "sea", cadence: 1, params: {lights: ["lamp"]}});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "lamp", size: 24, lamp: {x: -3, y: -3, w: 6, h: 5}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    {id: "land", plate: "land", anchor: {x: R + 110, y: 30, fromRight: true}},  // its top 30 over the horizon
    {id: "pole", plate: "pole", anchor: {x: R + 6, y: 28 + POLE_H, fromRight: true}},
  ]});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "events", kind: "eventsFront", cadence: 1});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});

  t.routine([{name: "idle", when: "always", place: "pole", pose: "stand"}]);   // `gaze` leans on a rail: it needs t.spots
  t.path("pole", "lamp", "hidden", 3);
  t.alarm({place: "pole", pose: "lantern", beamLayer: "beam"});
  return t.doc();
}
```

## When something fails

- **bake** names the call and what is wrong, with the line in your file (`at generate (land.js:12:5)`). A call that
  throws leaves nothing behind. The reader's own errors come as `bake: <json path>: <message>`, and nothing is
  written; the last good scene file stays.
- **check**: `FAIL` keeps a theme out of review (and `export` refuses it), `WARN` is for the eye of the person whose
  theme it is, `INFO` is a note. The rule names are in `checklist.md`.
- The reader's messages are the format's documentation in small: when one surprises you, read the rule in
  `reading/SceneDocValidation.swift`.

# The checklist

A theme is done when every line holds. Lines 1–6 are hard: one that fails fails the theme (line 3 for the themes
that ship with cozydev; for your own it is a guide, below). The judge goes down the
list with the contact sheet, `check`'s and `cost`'s output, the design with its reads-as list, and the references,
and asks of each thing besides: does it read as what it is? These are solar-clawd's 13 lines (THEME-GUIDE §14) as
plan 5 adapted them for Lighthouse's judge: the man for Clawd, `cozydev-theme` for solar-clawd's tools.

**check** means `cozydev-theme check` decides it; **eye** means a person or the judge looks; **both** means check
measures part of it and the rest is looked at. Frame numbers are the contact sheet's (`cozydev-theme sheet`).

| # | line | who | how |
|---|---|---|---|
| 1 | **It bakes, and the sheet draws every frame.** | check | `bake` writes the scene file; `sheet` writes every frame and `contact.png`. |
| 2 | **`check` has no FAIL, within the caps.** | check | Every rule below. Warnings are for the eye of the person whose theme it is and are named in the report. Count the budgets yourself (`vocabulary.md`). |
| 3 | **It costs no more than 1.25 × lighthouse.** | check | For the themes that ship with cozydev a gate; for your own a guide, against Lighthouse's baseline measured on your own Mac (`SKILL.md`, "The tools"), named in the report when it is passed. `cost <scene> --against Themes/lighthouse/lighthouse.cost.json` at 960 × 600 exits 0, and the guard does not move at full screen (`--size full`, the 1-pt grid). Every frame's own passes (the time their stages cover together, never more than the span) stay at or under 2 ms; the span beside them (the frames over 2 ms in it) says how disturbed the Mac was and does not fail the line, but for a frame whose passes could not be timed, which is judged on its span. Record the storm and the busiest event too. Rain falls only right of the text, so a run with rain says where the text ends: `--text-right 720` at 960 × 600, `--text-right 1010` at `--size full` (`shot`, `cost` and a reference moment all take it; without it the rain falls over the whole window). `--everyday` shows what the man does of his own and counts it. |
| 4 | **It keeps the text readable.** | both | R1 (the light text's 5th percentile ≥ 4.9 at ten moments, with and without the rim; Claude Code's grey `#999999` warns) and R2 (nothing lighter than the sky beside it). Then by eye: the subject stands in the strip right of the text's column and what lies under the text is calm (`visions.md`); `shot --text` by day, at dusk with the lantern lit and at night. Of its four paragraphs the two in the foreground `#f4f1ea` (first and last) read over everything, the grey `#999999` should, and the dim `#505050` is held to nothing. |
| 5 | **Its waiting light reads.** | both | A1 (asking, done and urgent differ in ≥ 200 pixels in a still: about 200 visible pixels of lit glass), A2 (urgent's ray lights ≥ 1.3 × asking's; for a lamp-only `ray: false`, urgent's lamp pulses once a second), A3 (the light on within 15 s from every routine place). By eye: in 05, 06 and 07 someone who knows the theme sees asking (orange), urgent (redder) and done (white) at a glance, and in 01–04 that nothing waits; in the live app (`remote signal urgent`), urgent catches the corner of the eye, by its faster sweep or, with no ray, by its lamp's pulse. |
| 6 | **It defines nothing of the engine's**, and draws nothing outside its business: not the sky, not the text. | both | The format cannot redefine the engine; the motion rules M1–M8 and `order` (the aurora under the bodies) hold. By eye: no plate paints a sky, a sun or text. |
| 7 | **The man lives there, recognisably**, and the theme reads in five seconds at 1512 × 982 as what its design says first. | eye | `shot --size full` by day: someone who has never seen it finds him within five seconds. |
| 8 | **Its places read.** Where it has an outdoors and an indoors, both show, with the way in clear. | eye | 01, 02 and a frame with him at the door. |
| 9 | **It answers what it reads.** | eye | The context in 15–18 (fish, grill, embers, catch, or whatever the theme counts), the storm in 14 and 32, its own events at 25, 50 and 90 % from 39 on, each noticed in its day frame by someone not told where to look. |
| 10 | **It is printed**, in the house style: flat inks, halftone tones, a key plate off register, no black, the night an indigo plate, the far hazy. | both | M2 (no partial alpha away from edges in theme layers; the man's alpha 0 or 255): the inks are opaque, and a sprites item's `fade` toward the text is the engine's, as the rain's is, so M2 judges it as drawn with no text edge. The rest by eye at 2 px a point. |
| 11 | **Every moment is a still.** | eye | Ten `shot --time` values at random, and every walk between script steps: moments, not glitches; never him in the air or the water. |
| 12 | **Day, night and weather agree.** | eye | 01, 05, 08, 10, 12, 13, 14: the same place at another time; nothing indoors gets wet. In a rain shot with `--text-right`: the splashes stand on the hard things the theme's `lands` name (a roof, a deck, the rocks), not in the air, and no streak, ring or splash is left of the text. |
| 13 | **It is the size it needs**: the scene file well inside 4 MiB, the other caps with room. | check | The file's size and the budgets against the caps. |

## A glyph theme and its window

A glyph theme with a screen form is seen first over the whole screen without text (`--size full --text-right none`),
then in the five crops of it a screen shows: 1 920 × 1 080, 3 440 × 1 440, the halves of a 14-inch screen 756 × 982
and 756 × 874, and the corner window 420 × 280 (`build.md`, "A glyph theme for the whole screen", has the commands).
When it has a strip as well, the strip is seen in the panel (`--size panel`) and in a terminal at its three sizes:
960 × 600, about 1 200 × 900, and full screen (`--size 1512x982`, which keeps the text and draws the strip). A theme
of the strip alone is seen in those four. Each size by day and by night. The question (`asking`, `urgent`, `done`) must read in each; in the strip its
place stays in the core, not the margin, since the grid grows with the window and what read at one size can fall
outside the strip or into the text at another; on the screen it stays round the focus, clear of the desktop's bands.
For each density the strip lists, `check --densities all` judges it in the panel at that density (with `--view
terminal`, in a terminal's window); a screen form is judged in the
views `check` draws (the whole screen and its crops), each at the density it shows, so a density none of them shows
is baked but not judged: try it with `look` at a window that shows it. Every density judged passes its lines, or the
theme does not.

**Every line is told a form.** In a theme with a screen form `check` runs each rule once a form, and each line begins
with the form it was found in (`screen: …`, `strip: …`); a theme of the strip alone is told as it always was.
`check --forms screen` judges one form and says last which it passed over, and `check --rules <rule>,…` some rules
and names the others; only a check of every form and every rule counts.

A1–A3 read the window as drawn, in blocks of 3 pt: a block counts when its mean colour moves by more than 24 in a
channel, and 40 × density² blocks must move. In a terminal's window they count over the core; in a view without text
over the whole view. A screen form's A1 to A3 (and F1) see the whole of a 1 512 × 982 view without text, in the
density the view shows; with `check --view terminal`, for a theme with no strip, whose screen form a terminal shows,
A1 to A3, R1 and R-strip see a 960 × 600 window with the text to 720 as well. A view without text has no text to read,
so R1 is never judged in one: without `--view terminal`, R1 and R-strip are passed over and a note says so. A passing A1 over the whole screen says so in one line (`INFO A1: screen: 1512 × 982 pt without text: in density
1, the question changes at least 138 blocks of the view and the urgency 74 from it, of 40`). Tone counts as cells do,
but a question drawn in fine dithered dots or a lift of a few points may not move a block's mean enough: give it a
body of whole tone, or a lit surface the glow reaches, and see A1 pass in every density.

Two lines are a screen form's alone, and a healthy theme gets no line from either:
- **A4** (fail): A1 in each of the five crops, the question and the urgency each moving 40 × density² blocks of the
  crop, each view in the density it shows and at their weakest ticks in it, since what moves past a crop's edge is weakest there at another tick than over the whole screen. The corner
  window draws the screen at 2/3, so a question that passes over the whole screen may fail there: give it a body
  that still covers 40 blocks of 3 pt at that size.
- **A5** (warn): of the blocks the question changes over the whole 1 512 × 982 view, at least A1's least must lie
  clear of the desktop's bands (the icons' column 120 pt from the right, Stage Manager's strip 140 pt from the left,
  the Dock 53 pt from the bottom, the menu bar 33 pt from the top); the line gives how many lie under each.

## A glyph theme of letters, a hard ground or a flap

What the eye checks besides, by day and by night (`build.md`, "Letters, a hard ground, fine grain and a flap", says
why each matters):

- **The letters beside the text.** `shot --text` at 960 × 600 and in full screen: no run of letters reads as a word,
  no row of one character reads as a band, and no letter stands in a box darker or lighter than the ground beside it.
  Then the same at `--pixels 1`, where a letter is a few pixels: the picture still reads by where its ink lies.
- **No flutter.** A film of each loop that draws letters, and of a whole turn or drift of a cloud in characters, as a
  series of `shot --time` a tick or a few apart: the lit side holds, and no cell changes letter where its light did
  not clearly change. Count the share of cells that change a tick where you can, and write it down.
- **The flap in motion and with the scene still.** A film over the flap's ticks, entering and exiting: the churn stays
  inside its figure and lands within three seconds of the question. Then `shot --still` with the question on: the
  picture the flap leads to shows at once.
- **A hard ground at a scale that is not whole.** A window that shows the theme at, say, 1.5 (1200 × 900): every cell is
  one colour edge to edge, no lattice shows, and no seam where the canvas ends.
- **A cloud in characters in every density.** A denser grid has fewer points a cell: look for holes in it.

## Drawing in tone

- Is every face dithered in the theme's one language, and does a growing form only gain points, never move them?
- Does the subject read at the whole window's size and at every angle it turns through, and does a wait or an urgency show as light and slowness, never as bars?

## Solid things written in materials

What the eye checks in a theme whose solids are clouds in characters, in night, dusk and day (`build.md`, "Solid
things written in materials, light behind them", says why):

- **The materials told apart at a glance.** Each surface (timber, roof, stone, snow, needles, the far plane) is known
  by its stroke and its ink alone, without where it stands.
- **The bodies by day are flat and dark, a silhouette only.** Each darker than the sky, the light in the letters; no
  body is a pale slab the picture rests on. At night, under a near-black sky, a body is a
  dark silhouette just off it.
- **The shadow is written.** A shaded face is dense dim marks, with no empty band inside a solid.
- **The light behind the written.** What stands before the clouds in characters in the stack (an aurora, a sky's wash)
  is cut by them softly, with no stair of boxes at the edge; what stands after them (smoke, glitter, a near mist) lies
  over. Look at it with the camera at both ends of its motion.
- **The whole against the references**, side by side at the same size: does it read as one way of drawing, done with
  care, and how near does it come? Write the share down.

## What `check` runs

| rule | severity | what |
|---|---|---|
| schema | fail | every error the reader finds (a key, a reference, a range, a cap, the man's graph, a track's speed, the weather's `lands`, and the `spots`: a `tea` or a `conjure` place he cannot walk to, a `garden` longer than 56 (`gardenLength`) or steeper than 48 (`gardenRise`)) |
| lively | info | the events' and the man's activities' shares of the time, each against its 8 % (the reader fails a share past it) |
| M1 | fail / warn | ten simulated minutes of signals and weather: the man never moves more than one of his pixels a tick and never appears where he did not walk (fail), save a ride's `jump` key, from the key before's spot to its own on a tick that shows a new pose or frame; a routine track with no `walk` key, so he poses wherever he was left (warn) |
| M2 | fail | no partly covered pixel away from a shape's edge in plates and sprites layers; the man is 0 or 255. Drawn with no text edge, so a sprites item's `fade` (the engine's, as the rain's) is not judged. The finding gives the box around the pixels in the window's pixels |
| M3 | fail | a plates layer is the same a tick later, and redrawn no more often than its cadence |
| M4 | fail | a flipbook with `boil` plays at 4–12 fps |
| M5 | fail | loops in one layer (flipbooks, variants, tracks) have different lengths |
| M6 | fail | a still render equals a moving one at t = 0 |
| M7 | fail | a track's wrap from its last key to its first is no faster than its fastest step |
| M8 | fail | at 960 × 600 and 1512 × 982 no track moves a flipbook faster than 24 scene pixels a second |
| F1 | fail / info | the flash gate, WCAG 2.3.1's three flashes: each item's flipbooks played faster than 6 fps are drawn in every stop of their palettes (and an `alarmLight`'s), and a thing whose pixels change light by 0.10 of relative luminance with the darker under 0.80, or turn to or from a saturated red, more than three times in a second over 21 824 px² of a 341 × 256 block fails; patches that fit a 3 × 3 square are a fine pattern and not counted, and a count's fullest or the things aloft multiply the area (fail). When none fails alone but all together would, a note names them for the eye (info) |
| A1, A2 | fail | the lantern's states differ in ≥ 200 scene pixels of a still (in practice ~200 visible pixels of lamp); urgent's ray lights ≥ 1.3 × asking's, or with `ray: false` urgent's lamp pulses (half a second after its brightest it holds ≤ 0.7 of its light) |
| A3 | fail / info | the light is on within 15 s of a question from every routine place, and from a nest when the question comes on the first tick of its way in (fail); the longest run to the lantern, and the latest light with where it was asked (info) |
| R1 | fail / warn | the text's contrast at ten moments (`#999999` warns) |
| R2 | warn | a plate lighter than the sky beside it |
| R3 | info | how many bright pixels stand in the upper two thirds at night, for the owner's open question |
| order | warn | the aurora above the sun, the moon or the stars |

`check` cannot see what moves badly but within the rules: a cadence that steps a smooth thing, a wave at a few
frames a second, two copies of one thing, him walking on water. Those are found by eye, in motion (`mistakes.md`).

F1 reads the baked doc's flipbooks alone. It cannot see what flashes through tracks, conditions, scripts or a
variant's or a scheduled book's restart at each slot, nor the engine's own light (the beam, the alarm's pulse, the
lightning, blends between palette stops), and it does not lay the things out, so which of them stand together in
one block is the eye's.

The app holds a file against F1 too, once, when it is added: at the question a person's add asks and at the remote's
`theme add`, not at launch, not for a file already in the themes folder and not for one put there by hand. A file that
flashes is refused with "it flashes: a part of it changes N times a second over a large part of the window, which can
harm people with photosensitive epilepsy", and one the gate would take too long to judge with "it is too large to check
for flashing". The gate counts its own work before it does it, the drawing and then the measuring, and a file past either
bound is refused unmeasured; `check` has no such bound. The app's gate sees what F1 sees, and nothing the paragraph above
says it cannot.

## The eye's questions

Benchmarks, not rules: no line fails a theme, and none has a number, because the sources give none that carries
over (the research into calm motion of 2026-11-21, as its review left it). The judge asks them of a
run in motion, seen from the text:

- Does anything pop up on a spot, in the open, instead of coming in?
- Does every place where he sits or lies have a way in and out (a `script` path), so the alarm, the weather or sleep
  never takes him out of it, or puts him in, on one tick?
- Does every thing he carries stand on what is under him wherever along its way the alarm finds him? He sets it
  down where he stands, so look at it down on the way's stretches over sand, deck and water's edge
  (`measure --contact` catches only one over sky or water).
- Is the theme calm: few starts, and the alarm alone in its moment?
- Are starts and appearances kept away from the strip's left edge, next to the text?
- What travels across the strip? Travel disturbs more than motion in place; is each crossing meant?
- What is abrupt that could be slow? Slow is noticed less than sudden.
- What comes back often? The eye gets used to what recurs, so a rare event catches more than a frequent one.
- Has every motion been looked at slowly with `clip` (its cells read tick by tick, with `every` 1 or `around` a
  tick, and its moving picture played slowed), and does nothing step that should sweep? What travels changes every tick, and nothing
  changes place between two frames (`mistakes.md`, Motion).

## The reads-as list

Beside the 13 lines, the judge goes down the design's reads-as list: what each thing must read as at a glance. Lines
marked **bearing** fail the theme when they do not hold; the rest are points for the correction rounds. Lighthouse's list is
in its design (2026-11-05, "Läses som"), and the two judges' verdicts are in plan 5's task 25, its judges 1 and 2,
as examples of the form.

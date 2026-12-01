# Visions: what the person whose theme it is chooses a theme's direction from

Checkpoint 1 of a new theme (`process.md`, step 2) is two or three **visions** on one page, or as many designs for
possible themes as they ask for ("Several at once" below). This is the standard they are held to [the owner, 2026-11-14: "tre detaljrika, alltså med samma detalj som vi har i fyr just nu … samma
kvalité som vi har i cozydev fyr temat … med terminal och hur texten ligger i terminalen"; and, of the first round,
"som i fyr så har vi bara en viss mängd plats för själva huvudtemat … där texten skrivs så lämnar man plats åt
text"]. The forest theme's three are the worked example: their sources are in `sketch/visions/`, and five of their
pictures and the page's `visions.js` are in `sketch/examples/`. Beside them stand four of the five drawn at once on
2026-11-14, which the owner chose to go on with: `banvakten` (a railway halt under a large sky: a low horizon, flipbooks, a
lit pane through the `lights` layer), `husbaten` (a houseboat: the engine's water, a walk along a deck),
`observatoriet` (a white dome on a mesa: pale things at night, a stair, a `moments.json` of its own) and `ballongen`
(no ground at all, shot with `DAY_AT`), and `mountain-hut` (snow and a moonlit night with `sky.pale`, the kit's
`flip`, `pager` and `sky.warm` in use), with a picture of each, `husbaten-walk.png` and their page's
`visions-five.js`. Read the one nearest your idea before you draw.

Their words and their references come first (`process.md`, step 1); the reads-as list is written for the vision
they choose. Read `mistakes.md`, and `perspective.md` for anything that touches ground or water, before drawing one.

## What a vision is

A throwaway theme, baked and drawn by the engine, that shows one idea for the theme as it would look finished.
The visions on a page are different ideas (where one stands, where he lives, what lights), not three variations
of one. Each has, in this order:

1. **Its subject in the strip.** Everything that is the theme's own (his home, the detailed trees, the ground he
   walks on, his things) stands in the right 240 pt of the window, anchored `fromRight`. Under the
   text there is only what Lighthouse has there: the engine's sky, sun, moon, stars and clouds, and far things that are
   pale and dissolve. See "The strip" below.
2. **Lighthouse's level of detail.** A home with its door, its window and his things; surfaces toned from lit to shade
   in runs of whole columns or rows; a key plate a pixel down and right under the solid masses; a halftone where a
   wide surface turns into its shade; the far hazed toward the mist; palettes worked out against the vision's own
   sky at every elevation in `INK_ELEVATIONS`, night included; the engine's smoke, sea or fire where the idea has
   them, and its `lights` layer for the ambient lights (a lit pane, glowing caps), never a halftone of dots that
   light one by one (`mistakes.md`). Flat rough shapes are not a vision.
3. **The man, and the light.** One place where he idles and one where he stands while Claude asks, a walk or a
   hidden edge between them, and the alarm's light: a lamp of about 200 visible pixels, or a lighthouse's ray
   (`vocabulary.md`). No more of him than that: a vision is not the theme.
4. **Its own sky**, when the theme is to have its own gradient: `stops` on the sky layer, and every ink worked out
   against them.
5. **Seven frames and his walk**, all at 2 px a point: day and dusk-asking as four-second clips at 24 frames a
   second; night, night-done, morning, and the full screen by day and at dusk-asking as stills; and his way from
   where he idles to the alarm when he is asked, as a moving picture. The page shows the two clips in place of
   their stills, at least one of the full-screen frames, and the walk (`<name>/walk/clip.png` as a `plain` figure
   at the size `shoot.sh` prints, the PNG's own pixels: twice the windows' scale).
6. **The terminal's text over every frame**, where the app lays it: 720 pt of a window 960 wide, 1010 of a full
   screen, with a full terminal, an empty one and none to switch between.
7. **A name for every picture** (A1, B3), so that they can answer in the chat.
8. **Its numbers**: `check`'s FAILs by name, R1 and the alarm's rules, `cost` against Lighthouse measured twice or more,
   layers and shapes against the caps.
9. **What it does not show**, said on the page: what of the man is not built, the weather not seen, that nothing
   was seen in the live app.

A vision may fail `check` M2 (thin tips that leave partly covered pixels); say how many pixels. No other FAIL is
let through, the cost stays within 1.25 ×, and the warnings every theme has (R1 for the grey `#999999`, R2) are
named as they are for a finished theme.

## The strip

The scene fills the window, but the app makes the terminal narrower than the window, so that the scene keeps room
at the right (`TextWidth` in `reading/TextWidth.swift`): the text is the narrowest of the window, 120
columns, and the window less 240 pt.

| window | the text ends | the theme's own strip |
|---|---|---|
| 960 × 600 | 720 pt from the left | the right 240 pt |
| 1512 × 982 (full screen) | about 1010 pt | the right 500 pt |

Compose for the 240 and let the wider windows have air:

- Count x from the right edge (`fromRight`), so the subject keeps to the edge as the window grows.
- What must reach further in (the ground, a far shore, ranks of forest) ends before the text or dissolves under
  its right end. The ground ends at an edge of its own, a slanted line with a fringe of halftone 80 pt wide
  (`landEdge` and `fadePoly` in the kit); a level dissolve hundreds of points long reads as a dotted rectangle
  under the text. Far ranks dissolve through a screen whose level ramps to nothing (`fadeScreen`), the palest
  reaching furthest.
- Nothing of the theme's own lies further than 640 pt from the right edge of a window 960 wide (the forest's three
  reach 470 to 640), and what does reach in has a broken outline: crests, trunks, a toothed line. A motif that is
  wide by nature (a plain, a sea of roofs, a mountain range) is a pale band behind the subject's shoulder inside
  that reach, never a horizon ruled in dots across the text.
- No ink is the sky's colour. The kit's sky (`makeSky`) follows the stops; the engine adds the evening's pink, the
  sun's glow where the sun stands and the weather's grey, and the sky at a row differs between a window 600 tall and
  a full screen. A foot or an end painted "as the sky" shows as a level line at dusk and in the morning. What ends,
  ends behind something or in a halftone to nothing. `fadeScreen` thins a thing out sideways only, so a rank with a
  flat body (a block of houses, a wall, a plain) ends in a plumb line of dots: give it a broken top, and let its body
  thin out downward as well (`leanScreen` and `fadeDown` in the kit).
- A sky stop's `middle` is the colour 0.55 of the way down the window and its `horizon` the colour at the window's
  foot, not at the horizon's row: with a low horizon the sky at the horizon is halfway between the two.
- An ink's `v` is where the thing stands down a window 600 tall; in a full screen the same thing stands at another
  height, against another part of the sky. Take `v` for the 600 window, and for a thing meant to be darker than the
  sky at night take the darker of the two heights. Look at `full-day.png` and `full-dusk-asking.png` for what it did.
- A thing anchored to the horizon shows more of itself in a taller window: a tree's crown, a shaft of light. Draw
  it on past the top of a full screen (687 rows over a horizon at 0.30), or its flat top shows there.

## Making them

The kit is `sketch/kit.js`: `makeSky(stops, saturation)` (Lighthouse's sky helper for any stops, with `ink`, `key` and
`mist` for inks that stand at a height in the window and a haze from the eye), `inkSet` (a palette from named
inks), `canvas`, `stand` and `sheet` (plates drawn in a theme's own coordinates, x from the right edge and y up
from the horizon), `toned` (Lighthouse's `printToned`), `landEdge`, `fadePoly`, `fadeScreen` and `screened`; `sky.pale` for snow, whitewash
and other pale things, which `ink` leaves glowing at night; `sky.warm` for greens and reds, which `ink` leaves their
day colour under a dusk sky; `flip` (a flipbook drawn as a stand is), `pager` (plates that begin anew before the
cap of 256 shapes) and `runs` (a thin slanted line on whole pixels); `leanScreen` and `fadeDown` for a far thing with a flat
body, which `fadeScreen` alone ends in a plumb line of dots; a home's parts (`wall` with
holes left in it, `roof`, `door`, `windowFrame`, and `windowLamp`, which makes the alarm's light behind a hole: its
place, the unlit glass and the beam layer's params, with the order the layers must lie in); rolling ground (`mounds`,
each band with a `bottom` of its own, `hummock`, `stone`, `tuft`); and the forest's drawings (`spruce`, `pine`,
`boughs`, `giantTrunk`, `farSpruce`, `rank`, `fern`, `fallenLog`, `roundHole`). Another subject draws its own things
with the same helpers: the comment over each says what it takes. Water is the engine's `sea` layer, laid under the
plates: it shows wherever no plate covers it, fades toward the text by itself, and glitters under the places in its
`lights` (Gläntan's tarn in `sketch/visions/glanta/`, the canal in `husbaten`). It begins 0.62 of the way across the
window and is full from 0.78, and it is 0.08 of the window's height deep: it follows the window while plates count
from the right edge, so a thing drawn where the water has faded at 960 stands in full water in a full screen. What turns or plays is a flipbook in a `sprites` layer
(`vocabulary.md`); `canvas(f, ox, oy, W, H)` gives a flipbook's frame `f` the same coordinates as a stand's. A vision is
a folder with a `manifest.json` naming `kit.js` and its own sources (`{"name": "deepwood", "sources": ["kit.js",
"main.js"]}`); write a new one under `visions/<date>-<theme>/sketches/<name>/`, with `<out>` beside
`sketches/`. `shoot.sh` needs `ffmpeg` (the clips and the review's crops), Google Chrome (the review's pictures with
the terminal's text over them) and `python3` (the lamp's crop and the walk's moment); it finds the tool as
the file `COZYDEV_THEME_TOOL` names, else as `cozydev-theme` on the PATH (and never runs a tool that lies in the
folder it is run from). Without them the tool's own `look`, `clip` and `page`
still draw a vision's frames, from a `moments.json` in the vision's folder.

```sh
# bake one vision and shoot its seven frames into a folder outside Themes/
zsh .claude/skills/cozydev-theme/sketch/shoot.sh <out> .claude/skills/cozydev-theme/sketch/visions/deepwood clips
#   quick: only day.png, for the rounds while drawing; no word: the stills; clips: the stills and both clips;
#   review: the stills and the pictures the review below is answered from
cozydev-theme check <out>/src/deepwood/deepwood.scene.json
cozydev-theme cost <out>/src/deepwood/deepwood.scene.json --text-right 720 --against Themes/lighthouse/lighthouse.cost.json
open <out>/index.html          # after writing <out>/visions.js: sketch/examples/visions.js is one, page.html's first lines say its form
```

- Put `<out>` under `visions/<date>-<theme>/`, which outlives the session; a session's scratchpad does not.
- Draw in rounds: `quick`, look at `day.png` whole, correct, again. Then the review below, round after round, and
  the clips last: they take the longest and show nothing a still does not, except the motion.
- Look with `cozydev-theme` and with crops (`ffmpeg -i day.png -vf "crop=w:h:x:y,scale=iw*3:ih*3:flags=neighbor"`).
  The MCP tools `clip` and `measure` put every tick's state into the conversation as JSON; from a vision's agent use
  the command line and read the pictures.
- `cost` also prints whether every frame stayed within 2 ms. That line is a goal, not the gate (the forest's Dimman
  misses it in some runs): say what it read, and go on.
- Measure `cost` when no shoot is running, twice or more, and give the readings' range. `--text-right 720` is where
  the app's text ends in that window: what keeps right of the text (the rain, the fireflies) is counted as the app
  shows it.
- In `visions.js`, a figure's `rim` is `day` for day and morning, `dusk` for dusk and `night` for night. Give `prose`
  that suits the theme; left out, the page's own is about a forest. Write it, with the `tab`, before the first
  `review`, whose pictures with the text over them read it.
- The page lays the text itself, because `shot --text` runs its paragraphs across the whole window whatever
  `--text-right` says. One figure with its text as a PNG, for a report or an example:

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars \
  --window-size=960,600 --force-device-scale-factor=2 --screenshot=<file.png> \
  "file://<out>/index.html?frame=deepwood/day.png&rim=day&text=full"
```

## The review, before anyone sees it

A vision is shown when its review has no "no" left, and not before. The first agent to draw a vision from this
standard looked at its pictures in four rounds and still sent back a dotted rectangle on its hill, a lantern
resting on his cap and junipers that read as crystals: it looked, but nothing asked it for an answer. So the review
is written down, one line a question, in `<out>/<name>/review.md`, and its lines go into the report.

```sh
zsh .claude/skills/cozydev-theme/sketch/shoot.sh <out> <vision folder> review         # the stills again, and <out>/<name>/review/
zsh .claude/skills/cozydev-theme/sketch/shoot.sh <out> <vision folder> review clips   # the last round: the clips too, and line 11's pictures
```

Open each picture named below, whole, and answer from what is in the picture, not from what the source says
should be there. Each answer is what you saw or measured, and yes or no.

| | open | the question | yes when |
|---|---|---|---|
| 1 | `day-text.png`, with `sketch/examples/deepwood-day.png` and `glanta-day.png` beside it | What does a stranger see in the strip, in one sentence? Is it the idea, and does the subject fill the strip as the examples' do? | the sentence is the idea; the home with what belongs to it is half the strip across (120 pt) or more, and with what stands over it (a tree, a mast, a tower) it reaches the strip's upper half, or the idea is a low subject under a large sky and the page says so |
| 2 | `under-text.png`, `dusk-text.png`, `morning.png` | What of the theme's own lies behind the text? | nothing further than 640 pt from the right edge (your source's furthest `gone`, or its furthest shape); no level or plumb row of dots longer than 80 pt; nothing there but pale shapes with a broken outline |
| 3 | `day-strip-top.png`, `day-strip-low.png` | Where are there dots? Does each area of them follow the thing's own shape, and read as a tone? | no area of dots has a plumb or a level side (the land's slanted edge is the one straight line a fringe starts from); where the dots show before the thing does, the surface is toned in runs of inks instead (`toned`) |
| 4 | the same two | Every thing in the strip, by the name a stranger would give it from the picture alone | every name is the one meant; a thing with another name is drawn again or taken out |
| 5 | `day-strip-low.png` | Is what is nearest larger and more worked than what is far, as the examples' ferns, stones and log are? | no band of one ink wider than 100 pt and taller than 40 with nothing in it; the largest things stand lowest |
| 6 | `lamp.png`, and him where he idles in the day's strip pictures | How many pixels of something else lie between the lamp with its frame and him: his cap under a lamp that hangs, his raised hand beside a window (his hands reach 3 pt outside his box)? Does anything cross him, there or where he idles? | 3 or more; nothing over him in either place but a railing or a coping that hides his legs at most; by day the unlit lamp reads as a lamp or a window, and what holds it shows |
| 7 | `dusk-strip-top.png`, `dusk-strip-low.png` | Have the ground and the home taken the dusk's colour? | nothing keeps its day colour under the dusk sky (greens and blues do with `ink` alone: `sky.warm`; a red stays red under an orange dusk) |
| 8 | `night-strip.png`, `night-text.png`, with `sketch/examples/deepwood-night.png` beside them | Is the home found without its lamp, and are its parts told apart? What glows? | the home, the ground and the far are three darknesses that can be told apart, as the example's are, not one; nothing glows but the alarm's lamp, a faint ambient light of the `lights` layer (a lit pane), the moon and the stars. Each R2 warning is named with its numbers: a pale thing may be a little lighter than the night sky, as Lighthouse's white tower is (0.21 against 0.10), and a flipbook is judged by eye, since R2 does not look at one |
| 9 | `day-text.png`, `dusk-text.png`, `full-dusk-asking.png` | Where is the sun, by day and as it sets? | clear of the subject by day, and at dusk not behind the lit lamp, where its glow is taken for the lamp's; if not, shoot with `DAY_AT` or `DUSK_AT` (the script's first lines) and say the hour in the caption, or move the lamp |
| 10 | `full-day.png`, `full-dusk-asking.png` | What ends flat, is cut off, or is lost in the wider window? | nothing; the ground's edge is still slanted and the subject still the first thing seen |
| 11 | after `clips`: `day-ticks.png` and `dusk-ticks.png` (the strip at ticks 0, 1 and 2), `day-seconds.png` and `dusk-seconds.png` (a little over a second apart) | What changed between them? | only what is meant to move, and it moves evenly |
| 12 | after `clips`: `walk/sheet-1.png` | Cell by cell: where is he, and what is he on? When does the light come on? | he is in sight the whole way or goes through a door; his feet are on a surface in every cell; he passes behind or before things, never through them; the light is out until he stands at the alarm |

A no is drawn again and shot again (`review` again), and its line answered again; say in the report how many rounds
it took and what each corrected. The page is written when lines 1 to 10 are yes, and lines 11 and 12 after the clips.

What the first agent wrote where it let a thing through, and what holds:

| the thought | what holds |
|---|---|
| "Whether it is Lighthouse's level is the call of the person whose theme it is." | Whether a vision holds is the review's call, and so yours. Their call is which of the visions that hold they want. |
| "It is more under the text than the standard says, but that is the motif." | The strip comes before the motif: the owner sent back three visions that filled the window. Find the motif's form inside the strip. |
| "The kit's ink does that." | The kit is yours to call differently or to draw past. The picture is what they see. |
| "A last look, with no change." | A look is a line answered. A round that answers no line was not a round. |
| "The standard lets a vision say what was not seen." | The weather and the live app, yes. Nothing that is in the seven frames. |

## Several at once

"Give me five designs for possible new themes" is five visions on one page, drawn by five agents at once, one a
vision. The session that is asked holds the ideas, the looking and the page; it draws nothing itself.

1. **The ideas first, as a table**, one row a vision: what stands in the strip; where one stands (the eye's height
   and the horizon); where he lives; where he goes when Claude asks, and what lights there (a window, a lantern, a
   fire's glow, a ray); the sky's own hues by day and at dusk; what moves; what dissolves under the text. They are
   different ideas: no two share the kind of home, the kind of ground (land, water, rock, roofs, snow) and the kind
   of light all at once, and no two could be told apart by colour alone. A motif there is already a theme of (Lighthouse's
   lighthouse, the forest) is left out unless they ask for it.
2. **Show them the table, with what it will cost** (below), and start on their yes. Five agents are not started on a
   guess.
3. **Make the folders**: `<root>/sketches/` and `<root>/out/` under `visions/<date>-<what>/`.
4. **One agent a vision, all started in one message.** Each is told, and nothing more than this:
   - its row of the table, word for word, its letter and its folder's name;
   - that the skill is `.claude/skills/cozydev-theme/`, that `visions.md` is the standard, and that it follows it to
     a review with no "no" left and then to the clips;
   - where it writes (`<root>/sketches/<name>/`, shot into `<root>/out`), and that it writes no `visions.js` (its
     review's pictures then carry the page's own text, which is fine), does not measure `cost` (the others' shoots
     would be in the numbers), starts no agents and opens nothing in the visible browser;
   - what to send back: its vision's entry for `visions.js` (name, sub, text, points and figures, labelled with its
     letter), `check`'s findings by name, its layers and shapes, the lines of its `review.md` with the rounds, and
     what the vision does not show.
5. **Look yourself as each comes back**, before the next thing: open its `review/day-text.png`, `dusk-text.png`,
   `lamp.png` and the strip pictures, whole, and answer the review's lines from them without reading its answers
   first. A no goes back to the same agent by its line's number and the picture's name. Two rounds back at most; a
   vision that still does not hold is left off the page, and the page says so.
6. **The cost, in turn**, when no agent is running: `cost` twice or more for each scene, with `uptime`'s load said
   beside the numbers. With a browser or another session busy the readings ran from 1.04 to 1.23 for one scene.
7. **One page**: `<root>/out/visions.js` from the entries, the letters in the table's order, the numbers side by
   side, the notes, and one `prose` and `tab` for the whole page; a vision shot with `DAY_AT` or `DUSK_AT` is shot
   again with it. Every picture the page shows lies under the page's own folder: Safari, which may be their browser,
   lets a local page read nothing outside its folder (the pictures come up black), and headless Chrome does not show
   that. Then one screenshot of the page's top to see that it stands, and open it for them.

What it costs, measured 2026-11-14 on Fable 5.2 with eight fresh agents, one vision each: 32 to 48 minutes, 160 000
to 196 000 tokens out, 0.4 to 0.7 million written to the cache and 15 to 21 million read from it; the agent's
context grew to 420 000 to 480 000 tokens. Five at once took 48 minutes from the start to the last report, 872 000
tokens out, 2.9 million written and 93 million read. None of the five was sent back. The review did not change the
cost; it changed what the time went to (four rounds without it, four to thirteen with it). Bringing an older
vision up to the standard from its own source, the chosen pictures held, took one agent 30 minutes and 106 000
tokens out.

## After they have chosen

Their words go into the theme's design, marked with their name, with the pictures' names they answered by. The
chosen vision's sources are where the theme's own files start from; the kit's helpers move into them as they are
needed, since a theme folder ships without the skill. The visions not chosen stay in `<out>`.

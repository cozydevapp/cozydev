# The eyes

How to see a theme before the person whose theme it is does: a moment for what it should show, numbers for how it
moves, pictures by fixed rules, and a reviewer who did not draw it. The design behind it is the studio's foundation
of 2026-11-11; the commands' flags are in `reading/theme-tools.md`.

Of the 32 things the owner found over all the passes, the agents already had the picture for 15, and 3 more were one
command away. Eyes are half of it; the other half is how a picture is read. So follow the order, every time.

## The order

1. **Stage.** Write the moment: a recipe in the theme's `moments.json` that pins the day, the weather and the place
   and gives the remote's own words at their seconds (`reading/theme-tools.md` has its form). For the live app,
   `stage` plays it there.
2. **Measure.** `measure` the moment before you look: it tells you where to look and which tick.
3. **Look.** `look` for the whole frame and its zooms, `clip` for motion, `diff` for a change. A closer look at any
   picture is `look --zoom`, or `sips` (part of macOS) for a crop of a still: never an imaging library to install,
   which a fresh Mac does not have.
4. **Describe.** Say what is in each picture, where the man is and what he does, before any verdict.
5. **Judge.** Hold what you described against the moment's `reads` lines, one by one. Then hand a packet to a
   reviewer who did not draw it (below).
6. **Show.** The person whose theme it is gets a page from `page` and a walkthrough by `stage`, never a folder of PNGs.

**A moment for every new thing the theme does**, and **an `expect` for every fault that was found**, so the fault
cannot come back unseen: `check` holds the theme's moments to their expectations, and `stage` holds the app to them.

## The commands, one example each

Run them as `cozydev-theme`, from the folder that holds `Themes/`. A theme folder given to any of them
is baked first; a `.scene.json` is read as it is. The first line says whose engine drew and whether it baked
(`engine cozydev @ bundle <stamp>; baked <file>` from the app's bundle, `engine <checkout> @ <commit>` from a checkout,
or `the bake was already the sources'`); read it before the rest: an engine you did not mean, or a bake you did not
expect, makes everything after it about another engine or scene.

```sh
# every moment's name, or what is wrong with the theme's own
cozydev-theme moments Themes/lighthouse --lint
# when each schedule shows, Stockholm time, and what it needs of the sky (the real sun at Stockholm decides which
# come, from when and until when; one the sun never holds stands apart with why): pin a moment's at to a listed start
cozydev-theme events Themes/sea-railway --at 2026-10-26T13:00 --days 2
# a glyph theme's own g.event times, each with the scene second it comes at when second 0 is --at (film from 0)
cozydev-theme events Samples/crystal --hours 24
# the theme's moments held to their expect, only those named; --out keeps the printout
cozydev-theme check Themes/lighthouse --moment tea-break,tea-then-asking --out <file>
# his route, the layers' rates, the jumps; exit 1 on a fail
cozydev-theme measure Themes/lighthouse --moment tea-then-asking --pops
# a long moment's pops, pixels or contact read only from --from to --to; the route stays the whole moment's
cozydev-theme measure Themes/sea-railway --moment round-b --pops --from 100 --to 120
# whole.png, a ruled zoom a region, --map for the map; a glyph theme's map.png outlines each layer's box (as layer:<name>
# counts it) and names it in the box's colour, and the text names the layers and fields that have no box
cozydev-theme look Themes/lighthouse --moment tea-break --out <folder>
# numbered sheets, a slice, a moving PNG (an mp4 over 30 s); --around <tick> for a strip
cozydev-theme clip Themes/lighthouse --moment tea-then-asking --out <folder>
# any box of the window as the region, in its pixels as --zoom counts them: here the strip right of the text
cozydev-theme clip Themes/lighthouse --moment tea-then-asking --region 710,0,250,600 --out <folder>
# a glyph theme's regions: canvas, strip, core (the default), focus (a screen form's, its default without text),
# window, layer:<name> (the box a layer draws on the frames shown, a tone layer's too, e.g. layer:visit) or a box in the window's pixels, two a point; man and place:<name> are
# refused, its man being its own layer. Its landed line says what the moment pinned: number:<name>=<v> for each number its
# own `number` steps set (not every number the scene reads), fired:<event>@<s>
cozydev-theme clip Samples/crystal --moment visit --region layer:visit --out <folder>
# many pictures of a glyph theme from a list of jobs, one bake per window's density: stills, a ruled zoom, sheets, a film
# (the file's form is in vocabulary.md, "A glyph theme's jobs"); a line a picture, then "jobs: <n> pictures, <m> failed, <b> bakes"
# a film with a region also writes region/tick-<n>.png: one box over the whole film, so the crops stack into a film
cozydev-theme jobs Samples/crystal <jobs.json> --out <folder>
# which thing lies at a pixel, front to back, with the rows that made it; --row <file>:<line> for what a row draws
cozydev-theme what Themes/lighthouse --moment noon --at 640,420
# what lies under each column of his lowest pixels (or an item's: --rests item:<id>), front to back
cozydev-theme what Themes/sea-railway --moment at-deck --rests man
# a thing's own pixels on a tick as a grid, a sign a colour, its box and lightest pixel: man (with his hand point),
# item:<id> or carried; --tick as look takes it
cozydev-theme what Themes/lagoon --moment stock --tick 960 --pixels carried
# a glyph theme's what: --at lists the stack's layers (and fields) that draw at a point of the window's pixels (two a
# point), front to back, each with its kind, the frame it shows, the colour it draws there and its source row; one a nearer
# layer hides there is named too, as "buried", the others "change the frame here"; the first line says what the frame shows. It is found by drawing the frame with one entry
# alone, a frame for each, so it takes a few seconds. --pixels layer:<name> is that layer's own pixels in its box as a
# grid, or, over 64 a side or 66 colours, as pixels.png in --out (else a fresh folder), magnified to fit 2000 px and the
# line saying by how much; man, --row and --rests are refused (it has no man, items or rows of drawing)
cozydev-theme what Samples/crystal --moment visit --at 560,1710
cozydev-theme what Samples/crystal --moment visit --pixels layer:visit
# a PNG read as text: points (--at again for more), a box (--grid for a sign a colour, --stats for its lightest and
# darkest pixel), a colour's count; --stats alone reads the whole picture
cozydev-theme pixels <folder>/whole.png --at 640,420 --at 700,420
cozydev-theme pixels <folder>/whole.png --box 845,384,34,26 --grid
# two PNGs of one size compared: how many pixels differ and their box, exit 1 when any does; --out lays them side by side
cozydev-theme pixels --diff <a.png> <b.png> --out <file>
# who covers him, what appears in the open, what stands on nothing; the runs table is always there
cozydev-theme measure Themes/mountain-hut --moment run --contact
# a variant without a copy: any command takes --value; diff takes --value-a and --value-b
cozydev-theme look Themes/lighthouse --moment noon --value tea.pot=3 --out <folder>
# what changed, and where; exit 1 for a change outside --inside
cozydev-theme diff Themes/lighthouse <variant folder> --moment noon --inside place:tea:40 --out <folder>
# variants by moments, a page for the person whose theme it is, opened in their browser
cozydev-theme page <spec.json> --out <folder>
# a packet for a reviewer
cozydev-theme review Themes/lighthouse --set tour --out <folder>
# the live app on the theme, under a name (reloads the scene when run again); stop it when done
cozydev-theme app start Themes/lighthouse [--app <name>] [--saving saver]
cozydev-theme app stop [--app <name>]
# the moment played in the live app, held to its expect; --shots sets the app's picture beside the tool's
cozydev-theme stage Themes/lighthouse tea-break --compare --shots 2,6.5 --out <folder>
# the next n frames the app shows, as pictures
cozydev-theme remote frames 48 && cozydev-theme frames <folder the reply names> --out <folder>
# what the app shows now, written as a moment
cozydev-theme moment save Themes/lighthouse balcony-evening
# the glyph runs kept from earlier bakes: how many, how large, of the cap; clear empties them
cozydev-theme cache
cozydev-theme cache clear
```

- `stage` needs a cozydev started with `app start` (`COZYDEV_DEV=1`); `--app <name>` picks one of several. After `app start`, `cozydev-theme stage` reaches that app without `--app`. It refuses a moment that stands him (`start`), which exists
  only in the tool, and a moment of the contact sheet or the references whose flags the remote has no word for. It
  refuses an app that does not answer `state` (an older build), an app with no window, a Mac nobody has touched for
  longer than the app's saving mode allows ("the Mac has been untouched for N min …"; a recipe with its own `motion`
  is played, and `--anyway` plays as guiding only), and a window that is still hidden after it sent `front` (a locked
  screen: "window <k> draws nothing …"); in `saver` a still window is sent `front` too. A window of another size than the moment's is sent `size`; its first line
  says the window's size beside the moment's, and why when the app could not size it. It stops when the window stops drawing during the play,
  when the app reloads its scene file during it, and when the scene's seconds stand still for 10 s of polls; a window
  held still is said in a note. It checks the digest of the scene the app shows against the theme it bakes and says
  "run app start again" when they differ, and it holds the scene while its window is hidden. `--compare` runs the
  moment in the tool too and says where his routes differ; a difference is something only the app has. `--end` sends
  `reset` after any play that ended, a failed one too.
- `stage --shots 2,6.5` (a glyph theme too, with `--app`: the tool draws the moment as the app was given it with its own
  run, at the window's size) gives the app's own picture of the tick the app's director stood at (floor of seconds × 24)
  beside the tool's picture of the same tick, with the outline of what differs; the reply to a word says "taken at
  <s> s · after tick <N>", and the tool's picture is of tick N + 1, since the app computes a frame about one link
  period before it shows it. **What the app's picture lacks**: the terminal's text, and what Core Animation draws
  (the fireflies, the tab's glow, the caption); judge those in the window. Studio pass 2 part 2 compared the two
  after two alignment faults in the tool were found and fixed: noon 4 of 4, tea-break 4 of 4, 48 consecutive frames
  48 of 48 and tea-then-asking with a word in the middle 5 of 5 within tolerance. So a difference in a shot is a
  difference in what is drawn, not in the tool's way of drawing; the run is the app's.
- `remote frames <n> [<view>]` (1 to 720; 720 are about 30 s and 152 MB at 960 × 600) keeps the next frames the app
  shows (its lowest-numbered view, or the one named by its number or kind) in a folder under its state folder, a row of numbers and a picture of each, and `frames <folder> --out <dir>` makes
  them whole frames: a ride or a hand-over seen tick by tick in the app, where `clip` is the tool's. It costs about
  0.04 ms of scene GPU a frame and the app's CPU from 12 % to 35 % while it runs.
- For a glyph theme the tool has its own film: `shot <theme folder> --film --from <s> --to <s> [--every <ticks>] --out <folder>`
  bakes once and writes one PNG a tick shown, `tick-<n>.png`, as each is drawn, counting seconds as `clip` does
  (`--every` is in ticks, 24 a second); `--at` is the world at `--from`, so a film from just before an event plays it.
  A film that fails partway leaves the frames before it on disk. A glyph theme's `shot`, `look`, `clip` and `moments`
  take `--value <name>=<value>`, and its moments may pin a number or fire an event in a step (`number waited 30`,
  `fire meteor`) and expect `in:<number>:<from>:<to>`.
  Its `look` and `clip` with a moment also take `--moments <file>` (the MCP's `moments`): a moments file other than the
  theme's own, to draw a moment kept apart from the theme. With a moment they take `--size` as well, which stands
  before the moment's own `sizes` (the window, its text edge and the density it is baked at follow); with neither, a
  theme with a screen form is drawn as the background (`full`, no text) and one of the strip alone in the panel, and `look`
  takes `--zoom <x>,<y>,<w>,<h>@<scale>` in the window's pixels (two a point) as a second ruled picture, `zoom-2.png`.
- A glyph theme's `jobs` is for a set of pictures of one theme: a work day's stills with `worked` pinned at several values,
  a sheet of a visit, a film. Take it when a builder would otherwise run `look` or `clip` three or more times on one theme,
  since the jobs of one window share a bake; take `look` for one picture, or to find out what a moment draws. Every job is
  checked before anything is baked (an unknown moment, two sizes and no `size`, a tick past a run's ten minutes, a key it
  does not take, a name used twice, in any case), and a job that fails while it is drawn leaves the others drawn. Exit 1
  when a job failed or an expectation did not hold, 2 for a refusal. Through the MCP it is the tool `jobs` (`scene`, `jobs`,
  `moments`, `values`, `out`); a file with several bake groups, or a theme with a long bake (a screen form with long loops), runs from the command line,
  `cozydev-theme jobs`, as a tool call is short. A region as wide as the window at full screen is drawn at half, its line
  saying so. A glyph region is read in the window's pixels (two a point): a still's, zoom's or sheet's line ends by
  naming its region so, the default one too when the job named none, and a film's when it has a region. A `film` with a `region` writes its whole frames and, beside them,
  `region/tick-<n>.png`: one box for the whole film, the region's box over every tick shown, so what moves stays
  inside it and the crops can be compared or played as a film.
- `moment save` writes what the live app shows (its day, weather, place, signals, and where he stands as `start`), so
  the saved moment is for the tool only and `stage` refuses it. It refuses a name or a recipe that `moments --lint`
  refuses, and rewrites `moments.json` with its keys sorted and its own layout: keep a copy of the file before
  (or commit it, in a git folder), so the diff shows what the save changed.
- The remote's `restart` zeroes the scene's seconds and forgets a forced event; `reset` takes every override off.
  `stage` uses both. A `caption` with a control or format character in it is refused.

In a Claude Code session started in the folder that holds `Themes/`, its MCP server `cozydev-theme` (`.mcp.json`) gives
`look`, `clip`, `measure`, `diff`, `what`, `jobs`, `stage` and `state` as tools that take the same flags as an object, without the
`--` (`{"scene": "Themes/lighthouse", "moment": "tea-break"}`), and for a glyph theme `check` (`scene`, `rules`,
`forms`, `densities`, `values`, `fresh`: without `rules` every rule; with it schema, budget and layers and those named) and
`events` (`scene`, `at`, `hours`, `form`, `values`), which draw nothing. They return the command's JSON and, for `look`, `clip`,
`jobs` and `diff`, the first picture straight into the conversation: the whole frame, the first sheet, the first pair;
`what` returns its picture for a row, and for a layer's pixels too large for a grid. The
tools `stage` (with `shots`) and `state` take `app`, the name of an app started with `app start --app <name>`, and
reach the default one without it. The
other pictures are named by their paths. A path is read under the project's root; one that leaves it is refused.
Without an `out` the pictures go to a fresh folder in the system's temporary directory, and the text says where; an
`out` may lie there too. The answer's first line names the engine that drew, and whether the call baked.

A tool call is cut off when it answers nothing for 30 minutes (Claude Code's idle limit for an MCP server). A check
bakes the theme in every form and density it judges whatever its rules, so a whole `check` of a theme whose bake is
long, with its runs not yet kept (below), can pass that: run it from the command line in the background instead
(`build.md`, "Its bake is long"). Fewer forms or densities make a call shorter; fewer rules hardly.

Which door to take: in the main session and for a judge, `look` and `diff` through the tools, since the picture
comes straight into the conversation. An answer over 32 kB (a `clip` of many cells, a `measure` of a long moment) is a
file: the text is its start and the path of `answer.json` beside the pictures, and the lists in it are cut to four and a
count but for the findings. Ask `measure` for `findings` first (`--findings` on the command line): the findings alone,
then the whole report only for what they point at. A relative `scene` or `out` is read from the folder the server
was started in. A page's moving clip is a moving PNG up to 30 s and an
mp4 up to 300 s, at most 256 MB; one it could not make, the page says so at its cell. A ride is still seen best whole
in the app (`stage`).

## A bake is kept

A glyph theme's bake is runs of its source in the sandbox, one a form and density (and `check`'s `pure` its own,
a tick at a time). Every run is kept by its whole input (the sources, what the run is asked, the tool's own bytes, the
macOS build and the machine) in `~/Library/Caches/cozydev-theme/runs/`, and the next bake whose input is the same fetches it instead of
running it again: the same bytes as a run would give, checked as they are read back (an entry that does not read back
whole is removed and the run made again). So only the first bake after a change takes its time, and a `look`, `clip`
or `jobs` after a `bake` of unchanged sources is quick; a `check` also bakes each loop's ticks alone (its rule `pure`),
which only an earlier `check` of the same sources has kept. A theme of format 1 is never kept.

- The origin line says what the runs did: `runs: 7, from the cache 7, run 0 (3 s)`, and `wrote <file> from the run
  cache` for a scene file whose every run was fetched.
- `--fresh` (the MCP's `fresh`) makes every run anew, fetches none, and keeps them again: for a bake whose time is
  measured, and for one to hold byte for byte against a file the cache did not make.
- `cozydev-theme cache` says how many runs are kept and how large they are, of the cap; `cozydev-theme cache clear`
  empties it. The tool inside the app keeps up to 1 GiB, and the runs read least recently go first.
  `COZYDEV_THEME_CACHE=<folder>` keeps them in another folder, and `COZYDEV_THEME_CACHE=off` keeps none.
- Two commands that bake the same run do it once: the second waits and says so (`waiting for process <pid> (<form>
  <density>), which bakes this run`). An MCP call never waits: it is answered at once, `being baked by process <pid>
  (<form> <density>); try again when it is done`, and exits 3.

## A scene outside the terminal

A theme is shown with no text, too: in a window of its own (in a corner, on half the screen or the whole of it), as a
panel beside another app's window, or as the desktop background. A theme with a screen form is composed for those
first (`build.md`, "A glyph theme for the whole screen"), so it is looked at over the whole screen without text before
anything else, and a tall narrow shape shows what a wide window hides (a motif cut at the top, a strip with nothing
in it, a density that turns coarse).

**Which form a window shows.** A glyph theme with two forms draws one of them in each window: a window with text (a
terminal's, at any size) and the panel draw the strip, and any other window without text the screen
form, each when the theme has it, else the form it has. `--form strip|screen` draws the form named instead (a theme
that lacks it is refused, naming the forms it has), and a moment's `"form"` does the same; `--form` stands before the
moment's form, and the moment's before the window's. Every picture's line says what it drew: `the screen form, scale
1, density 1, no text`.

**Only `--text-right none` takes the text away** from a window of the terminal's sizes, `960x600` or a size given as
`<w>x<h>`. `--form screen` with a terminal's size keeps its text and draws the screen form in its strip (`the screen
form, scale 1.5, density 1.5, the text to 1000 pt`); with no size it draws the background (`full`, no text). A
terminal in full screen is `--size 1512x982`, which keeps the
text to 1000 pt and draws the strip. The shapes of a scene outside the terminal are windows without text by
themselves: `full` (the built-in screen), `corner` (420 × 280), `half` (half of `full`'s width by its height, 756 × 982
on a 14-inch screen) and `panel` (320 × 876, which draws the strip); `--text-right <pt>` gives one an edge. With no
`--size` and no `sizes` in the moment, a theme with a screen form is drawn as the background (`full`) and one of the
strip alone in the panel. A moment says it with `"textRight": "none"`, and a job through
its moment.

```bash
cozydev-theme shot Themes/<name> --size full --text-right none --out screen.png
cozydev-theme shot Themes/<name> --size corner --out corner.png
cozydev-theme shot Themes/<name> --size panel --out panel.png
cozydev-theme look Themes/<name> --moment <m> --size full --text-right none --out <folder>
```

**The region `focus`** is a screen form's 480 × 320 of the theme's points round its focus, and the region `look` and
`clip` zoom to by default for a screen form drawn without text, which has no core or strip (those two are refused
there). The strip form has no focus: `look: focus is a screen form's region: the strip form has no focus; give core,
strip or canvas`.

**One form at a time.** `bake --forms strip|screen|all` bakes those forms (all by default; a theme of two forms is one
file holding both), `check --forms strip|screen|all` judges those, passing over the moments drawn in the others and
saying so last, and `events <theme> --form strip|screen` lists the theme's own events in that form (its first form by
default), since an event may belong to one form alone:

```bash
cozydev-theme bake Themes/<name> --forms screen --densities 1
cozydev-theme check Themes/<name> --forms screen --densities 1
cozydev-theme events Themes/<name> --form screen --at 2026-06-21T13:00 --hours 2
```

**A large window's picture.** A still of `look` or `jobs` over 2000 px a side, which any window over 1 000 pt on a side
is at two pixels a point (1 512 × 982 among them), is halved to one pixel a point, and its line says so (`the frame, one pixel a point`). A
`shot` is not, nor a film's frames (`shot --film`, a job's `film`): a picture of the whole screen at two pixels a
point comes from them, and frames are what to compare byte for byte.

**A picture of a screen form can take two bakes.** Over a view without text the screen form is baked first in density
1, and again when the view needs another of its densities: a 3 440 × 1 440 screen draws a canvas of 576 × 376 at scale 2
in density 1.5, and a film there says `2 bakes`. For a theme whose bake is long, that is the time twice; a `jobs` file
bakes once a form and density its windows show, so many pictures of one window cost one bake.

## The rules of a picture

- PNG, at most 2000 px on its longest side, so nothing scales it on the way to you. In a theme of format 1 a frame
  over that gives no whole picture and says so; give a smaller `--size`. A glyph theme's still is halved instead
  ("A large window's picture", above).
- Magnified by a whole number, nearest neighbour, never smoothed.
- Rulers and labels outside the picture: a tick every 10 of the window's pixels, numbered from the frame's left edge
  and its top, the same numbers `--zoom` and a box take. A place's `fromRight` and a height over the horizon are
  counted from the frame's right edge and the horizon's row (`look --map` draws the horizon).
- One line of text with every picture: the moment, the tick, the region's corner and the scale. A picture whose
  moment stands him says it is staged.

**The grid when a few pixels decide.** A hand zone (where his front hand is on a pose and what of the thing it
covers), a hand-over's edge (which pixels the book takes over from the carried thing), a thing's lightest pixel, the
row a thing meets him on: read them as a grid, not from a zoom. `what --pixels man|item:<id>|carried` gives the thing's
own pixels on the tick with nothing behind them, its box in the window's pixels and its lightest pixel, and for `man`
the hand point a carried thing's grip is laid on; `pixels <png> --box … --grid` reads the same of a frame, what lies
behind included, and `--stats` the lightest and darkest pixel of a box or the whole picture. They replace a PNG reader
or a probe in the scratchpad: do not write one. A grid is at most 64 a side and refuses more colours than it has
signs (66): take a smaller box, or `--stats`. A zoom is still the eye for how it reads.

**The whole frame before any crop.** `look` writes `whole.png` first: describe it before you open a zoom. A crop
shows a part true and the whole false; Lighthouse's jetty was drawn level twice while only crops were looked at.
A glyph theme's `look` also writes `whole-lowpass.png`, the frame blurred over a few points: judge tone and value
from it, since fine dither reads as false blocks to a model's eye, and judge marks and edges from `whole.png`.

## Conditions in a recipe

A step may wait for atoms of the format (`at:<place>`, `by:<place>`, `lit`, `day`, `storm` and the rest of
`StateCondition`), his pose (`pose:sit`) and `event:<name>`. **`at:` is false while one of cozydev's own scripts has
him** (the tea, the welcome, the packing, the conjuring, the yawn): the director then says he is on his way from
there. So a recipe asks `by:<place>` with a pose: `{"when": ["by:tea", "pose:sit"], "do": "signal asking"}`.

An `expect` may also promise what is drawn: `shown:<item>`, `over:<front>:<behind>`, `clear:<a>:<b>`,
`meets:<a>:<b>`, `rests:<a>` and `rests:<a>:<b>`, a side `man`, `down` (the thing he set down when the alarm found him carrying it), an item id or `@<place>` (no place in a `rests`). They are read from what each layer drew at
the tick, by the engine one thing at a time; `check` draws the moment for them. `clear` is false when either side is
not drawn, so `not-clear:flag:man` holds while the flag is hidden. `rests:<a>` holds on any item in the row under a's
lowest pixels, also what is drawn behind what it stands on; `rests:<a>:<b>` holds only where b is the front-most
there, so write that one when it matters what he stands on (`rests:man:deck`), and read the row with `what --rests`. The app cannot see them: `stage` says "not judged
in the app" for each and does not count it. A step's `when` may wait on one in the tool's run, which draws for it,
and `stage` refuses that moment. Write a fault of contact (a mug in
the air, him drawn over what should cover him, boots on nothing) as one of these, not as a picture to look at.

**Which form an `expect` takes.** A moment's run starts at the scene's second 0, and so does every track's clock (an
item on a schedule's track runs from its event's start): a track's key at `t: 102` is at the run's 102 s. `by` means
"held on some tick up to and including that second", so a `by` whose atoms already hold at 0 (`not-shown:carA` before
the train comes, `at:rod` where he starts) passes from the first frame and never tells you whether the second was
right; `check` names every such `by` over 0 in a note. Write `at` when the moment says a thing stands so at a second
(the train gone at 102.9 s, him at his rod at 1 s): it is judged on that one tick, the one `look --time`
lands on, so the expectation and its picture show the same frame. Keep `by` for what he gets to, from somewhere else,
by a deadline, and `after` for what a step brings within a while. The dear one is a `never` with a sight atom: it
asks the drawing on every tick of the run, so keep it to the fault it guards (a mug in the air, boots on nothing).

## What the measures cannot see and the run cannot draw

The tool runs the scene as the app would draw it, tick by tick, but not in the app's window. It cannot show:

- what Core Animation draws in the window: the overlays and where they sit, and when a frame actually reached the
  screen;
- the alarm's way of drawing (`SceneMotion.alarm`), where the picture stands still and only he moves: his run and
  the lantern are in the state, not how the window draws them;
- what goes wrong only on an agent's own path is not in a recipe that goes the remote's way: a real agent's signals
  come through the hooks, the tab's agent and the window. An **agent moment** (`agent` steps `{at, hook|context|report,
  tool?}`, `hours`; `reading/theme-tools.md`) is played as an agent by the player in the app's tab, on the wall clock
  (no day pin, no sight atoms), and the tool refuses to draw it; `stage --shots` of one gives the app's pictures
  only. Hooks alone never make a tab wait: the app's waiting and the alarm come only from an OSC 7501 report
  (`state=blocked:kind=question:app=claude-code`), and with `--saving saver` and another app in front the alarm
  reached `motion alarm`; `motion: full` keeps an idle Mac's scene moving. It reached Deepwood's
  `agent-tenth-mid-chop` and `agent-compaction-without-its-end`, which fail as meant, and Mountain Hut's
  `agent-compaction-ends-while-they-roll`, which passes on its atoms while only its shots say what the balls do (no
  state atom sees them): for what no atom sees, read the shots. One fault of the agent's path (R14) has no moment:
  its grill starts midway only after a switch of tab or window during a compaction, which one tab cannot play.
- a window being dragged or resized;
- where the terminal's text is: `shot --text` lays its paragraphs across the whole window whatever `--text-right`
  says, and the app's text ends at its column, 720 pt of a window 960 wide (`visions.md`). A picture that is to show
  how a scene sits beside the text gets the text from the visions' page (`sketch/page.html`). `shot` and `sheet`
  without `--text-right` have no text strip at all, so nothing fades under the text and the rain falls everywhere:
  give `--text-right 720` (1010 at full) to see the app's window. A moment's `"textRight": "none"` is the same
  window without a strip; a moment that says nothing has 720 at 960 × 600 in a format-1 scene, and in a glyph theme
  is drawn where the theme is shown, as the background or in the panel, without text.

`clip`'s `man` region leaves out the cells where he is wholly outside the frame and lists them; `review` follows him,
and `look` says when he is outside and shows his last place in it. A clip holds 4 sheets of 12 cells unless
`--sheets` asks for up to 16 (a refusal names the `--sheets` it needs), `--around` needs `--from` and `--to`. The moving
picture is `clip.png` up to 30 s and `clip.mp4` up to 300 s; a longer clip, or one whose file passes 256 MB, gets
none, and its first sheet's line says why and what fits. A
clip shorter than its subject's period says so: watch at least one round.

`measure --pops` judges only him and the frame, not an item. It also prints `light steps (no threshold yet)`: the three
largest changes in mean light in a 12 × 12 point cell from one tick to the next, with second and cell. It is for the one
thing the pops miss, a small fleck of light that lights in a tick (Lagoon's lantern) and changes too few pixels to pop.
It has no threshold and is no finding: read the figure, look at the cell with `clip`, and do not take a large number alone
for a fault (a fade over several ticks is a small step each). Calibrated only when a second theme gives known cases. `measure --contact` sees items: who covers him, what is
shown or hidden in the open, and what is set down on nothing. It judges him only standing or sitting; still in another
pose its `rests` row says `not judged`. A showing is judged on the frame's pixels: of the thing's own pixels (this
tick's when it begins, the tick before's when it stops) not under things in front, the only ones the frame can show,
it counts those whose colour changed since the tick before. Over the floor (more than 0.69 of them, set on known
cases) it is an `item-pop`; at or under it, a
hand-over on the same pixels (a lantern's book taking over from the one before, a book whose last drawing is empty),
it stays in the `showings` as `handover` with no note. Its own pixels include where his drawing changes over the
thing, so a hand-over in his hands as he changes pose counts some changed pixels; and a carried thing is rasterised
by the pixels' centres while plates and books are antialiased, so a hand-over between them changes edge pixels. Read
the note's numbers (changed, share, light step) before calling a pop a fault. It still notes what a script shows in
the open on new pixels, so a ride or a chop gives spray, chips and flies by the ten; read past them to the ones that
matter, and promise the ones that matter in `expect`. It draws every tick and is slow.

The `runs` section in `measure` is motion as numbers for an agent that cannot play a moving picture, but in the eye
trial of studio pass 2 judges found no planted motion fault from it and two of three from `clip`'s sheets, so judge
motion from the sheets and use the runs to count what you saw. It lists the first 24 runs from tick 0, so on a long
moment it ends before the watch, and it counts drawings, not places, so a layer held at the wrong cadence does not
show in it (the layers' rates do). his drawings and
each changing item's as runs (`ski/3 × 4, ski/4 × 2`), the longest hold, changes a second, returns and the period. A
drawing held four ticks in a ride, or one that comes straight back, shows there as a number. `review --runs` puts it
in the packet; it is left out by default.

For these, the person whose theme it is looks at the live app, and `stage` sets it up for them. A layer held for several ticks shows in no
picture either (below): there the measure's rates are the only eye.

## A `fail` and a `note`

A finding of `measure` is a **note** until it has a floor. A note says where to look: open its tick and say what
you see there; it is not a verdict either way. A **fail** breaks a floor: the format's own rules (he moves at most a
pixel a tick as drawn, or 12 pt on a way, and his drawn row 6 while he is in the air on a ride, so a jump is a fail; his klump in sight while he is inside, `klump-alone`, or more
than 16 pt from his cap's top on a way, `klump-far`; him showing or going whole on a spot with no door open and no way,
`appears`, which the table's `klump in sight alone` section and the man's state (`onWay`, `wayPlace`, `inside`, `door`)
help you see; a layer whose colour in a fast day drifts from its colour at the day's own pace
by more than ΔE 1, `--drift`; an item that does not keep its distance to the edge and the horizon when the window
grows to full screen, `--sizes`) or the moment's `expect`. A fail is fixed, or the person whose theme it is is told why it stays. Floors
for "too choppy" are the owner's to set, later.

## The reviewer

A fresh agent that did not draw the theme, given the packet `review` writes, never your own opinion of the theme or
what you hope it shows. Give it `PACKET.md` and the pictures beside it, not `review.json`: that file says which pair
is the unchanged control and in which order the variants stand. `PACKET.md` tells it to describe first and judge
after, to judge each of a pair's two showings (left and right swapped) on its own, and to say "I cannot tell" where
it cannot. A difference it finds in the control pair is a false alarm, and tells you how far to trust the rest.

## What the eye chart found

Five planted faults, each shown in every kind of picture, with and without the fault, to one fresh agent a packet
(34 packets, 2026-11-12; the studio foundation's write-up). Found, and false alarms in the clean ones:

| Fault | sheet | cells | small cells | path | slice | pair |
|---|---|---|---|---|---|---|
| uneven steps | found | found | found | missed | missed | |
| a layer held | missed | missed | | | missed | |
| a stepped blink | found | missed | | | found | |
| a jump | found | found | found | missed | found | |
| a change outside the meant region | | | | | | found |
| **found** | 3 of 4 | 2 of 4 | 2 of 2 | 0 of 2 | 2 of 4 | 1 of 1 |
| **false alarms** | 1 weak | 1 weak | 0 | 2 of 2 | 0 | 1 weak |

So `clip` gives the sheet first, keeps the slice (as good as the best other kind for the jump and the blink, with no
false alarm) and has no path picture (nothing found, two false alarms). A layer held for several ticks was seen by no
picture: every answer described the hold exactly and called it meant. For that, read `measure`'s rates. The numbers
are small, one agent a packet: trust the measures first and the pictures second.

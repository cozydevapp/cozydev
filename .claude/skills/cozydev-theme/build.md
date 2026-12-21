# Building a theme

How a theme goes from the vision the person whose theme it is chose to a theme in `Themes/<name>/` that they have
seen and that is done: the order of the tasks, what every task carries, what holds the theme, who does what, where
the work stops for them, and how the cost is measured on the way. Read it once a vision is chosen (`process.md`,
step 2), before the plan is written. It is how Deepwood's first pass was built (2026-11-14 to 11-15, ten tasks, two
checkpoints), from its plan and its write-up of those days.

## Before the first task

- **The design decides what his day is**, not the build: which of cozydev's own doings the theme gives him (the tea
  and where, the garden and the conjuring, where he is in rain, in a storm and asleep, the rain's lands), each
  checked against what the format can do (below). A first pass gives him a whole day; what waits for a later pass is
  named.
- **A theme has its own events, and takes none of Lighthouse's** [the owner, 2026-11-18: "Jag tänker att alla teman har sina
  egna unika events … att saker från fyr temat inte påverkar nya teman"]. The engine's sky events (the kite, the
  balloon, the plane, the UFO, the birds, the comet and the rest, `eventsBehind`/`eventsFront`) are Lighthouse's: a new
  theme leaves both layers out, and the design names the theme's own events instead (Sea Railway's train, Mountain Hut's
  skiers), each a schedule with its own items. Whatever else a sketch carries over from Lighthouse (its weather's lands, its
  flag, its ways of doing a thing) is weighed the same way: kept only where the new theme's design asks for it.

## The order of the tasks

| # | Task | Why here |
|---|---|---|
| 1 | **Move.** The vision's source into `Themes/<name>/`, split into part files, the sketch's switches folded in as constants, the kit's unused functions dropped, what goes to a later pass taken out. Count what the sketch already uses: layers, each palette's inks (31 a palette; a full one takes no new ink, so a new thing gets a palette of its own), frames, places, and which layers lie after the man's (a rail or a cot's lip in front of him needs a plates layer there). | Everything after it is held against this picture. `diff` against the sketch's own bake shows no region but what was taken out. A sketch at 16 layers has none left for a door: a door's sprite shares a sprites layer at cadence 1 with the small books. |
| 2 | **Cost**, by night and by day, against Lighthouse, before anything is added. | A theme's sketch can already be over; finding it after the details costs the details. A miss stops the work (below). |
| 3 | **Places.** Measure the places from the baked scene, then draw what they need (a seat, a table, a rail, room under a roof, a hatch). | `perspective.md`: nothing that touches the ground is drawn before its rows are measured. |
| 4 | **Ways and day.** The graph, the doors, the routine, the alarm, the spots, a moment for each part of his day, each with its `expect`, held by `check --moment`. | The ways are a build's biggest unknown, and the checkpoint after it is about them. |
| 5 | **Checkpoint B.** A page, and the moments staged in the app. Stop for the person whose theme it is. | `process.md` step 3: a no now costs an hour. |
| 6 | **Detail.** The reads-as lines that fail, `check`'s FAILs, and what the person whose theme it is said at B. Nothing else. | A detail round corrects; it does not improve what reads. |
| 7… | **The theme's own life**, one thing a task (a neighbour, a creature, a pile that grows). | Each is a new drawing they have not seen: a `review.md` each. |
| n−1 | **Weather, night, references, baseline.** Moments for snow, rain, storm, dawn and still motion; `sheet`; the reference frames recorded; the cost baseline. | The references freeze the look, so they come last. |
| n | **Checkpoint C.** The whole `check`, `reference`, a page, the stagings. Stop for the person whose theme it is; the theme is done on their word, and `export --add` hands it to cozydev. | The checks see the whole theme once it is whole. |

## What every task carries

- **The regions it may change**, named. Keep the theme as it was before the task as a folder (a copy made then,
  `cp -R Themes/<name> <folder>`; `git archive <commit> Themes/<name> | tar -x -C <folder>` where the folder is a git
  repository; or a copy of the scene file with `moments.json` beside it: `diff` finds the moment among its first
  argument's), and keep such a copy at every checkpoint too, for the page of before and after; and `diff` it against
  the new one at a day and a night moment; a region outside the named ones is fixed or explained in the report. A correction of one thing is held with `diff --inside
  item:<id>` (exit 0).
- **Its moments first**, each with `reads` lines from the design and an `expect` for what must hold (`eyes.md`). Then
  the drawing or the ways.
- **A look to be chosen is a value from the start**, `cozy.value("tea.pot", 3)` at the one call it changes, never a
  copy of the theme: every command takes `--value`, a page's column takes `"values"`, and the chosen one becomes the
  theme's own with `value keep <theme> tea.pot=5`. The theme is tested, measured and costed at its defaults.
- **The pictures, in order**: `measure --pops` (no `appears`, no `jump`), `look` (the whole frame before any zoom),
  `clip` for what moves, all at 2 px a point, described before they are judged. A way is clipped tick by tick
  (`--every 1 --around <tick>`) where he crosses its edge.
- **`check` exits 0.** A FAIL the plan leaves to a later task is named with that task (Deepwood's M2 waited for the
  detail round); any other FAIL is this task's.
- **A bake says the caps the theme stands at.** After its bytes line, `bake` (and `watch`) print
  `caps: shapes 15843 of 16384, frames in a flipbook 64 of 128 (wash), …`: each counted cap of the reader at 90 % or
  more, the whole scene's caps first and then each container's, the fullest first, at most six, with the fullest
  container's name. Read it before you draw more: a cap
  reached is refused at the next frame, colour or shape, in the middle of a task. No line means none is near. `check`'s
  `budget` note lists all of them, and the three largest flipbooks' bytes.
- **A refactor is proven byte for byte**: bake, then `cmp` the scene file with the one before. A cleanup that changes
  no pixel but the file (an ink removed shifts every ink's index) is not a cleanup. A glyph bake fetches the runs it
  kept (`eyes.md`, "A bake is kept"); a bake held against a file the cache did not make, or one whose time you
  write down, runs with `--fresh`.
- **A report** with the measured numbers, each tool's line as it printed it, the pictures' paths, and a list of what
  changed that the person whose theme it is has already seen, for the next checkpoint's before and after.

## What holds the theme

The tool holds a theme from the first task on; nothing else does.

- **A moment's `expect`** is held by `cozydev-theme check Themes/<name> --moment <a>,<b>`, and every moment's by the
  whole `check`. Run the moments a task touched when it ends, and the whole `check` at each checkpoint. A task that
  adds a part of his day adds its moments with their `expect` (task 4 on), and a moment that passes through a door
  is measured with `measure --pops` for `appears` and `jump`.
  A glyph theme's `check` takes the same `--moment`, `--moments` and `--value`: the moments rule runs only those, and the
  theme is baked with the values. It also lists each layer's decoded bytes and largest frame (rule `layers`).
- **A finished look** is held by `cozydev-theme reference Themes/<name>`: record the frames when the look is finished
  (task n−1), run it after every change from then on, and record again only for a change that is meant.
- **The scene file is the bake of its sources** only when the last bake worked: a bake that fails leaves the old file
  in place, so read the bake's last line every time. A folder given to `check` is baked first.

What Deepwood's second pass found, as it holds for the tool:

- **An expectation that cannot fail.** `at:<place>` in a moment staged at that place holds on any scene, since `at`
  compares the place's name; `not-day` or `dark` in a moment set at a fixed time checks only the clock. Leave such
  a moment for the look, with no expectation, rather than count it.
- **No atom sees an item.** An armful, a basket, smoke or a glow shown and hidden by a script is held only by
  pictures. Give that behaviour a reference frame of its held state (the stove lit, the basket full) in task n−1.
- **A moment runs at least its watch**, so a moment watched 45 s for an expectation by 2 s costs 45 s of every
  `check`. Keep each watch to what its look needs.

What the skis pass added, as it holds for the tool:

- **A hand-over is seen in pixels.** Where a plate stands in for what he holds (the pair at the wall, on the snow, his
  poles), compare the window's pixels over the plate's box on the tick before and after each hand-over (`look
  --tick`, then `pixels --diff --box`); no atom sees it, and a plate one pixel off shows there. Do it again after
  every change to the plate or to his sheet (the plate is a copy of his frame, so it breaks silently when either
  changes): write the two ticks, the box and the commands beside the theme, so it is the same commands each time. A
  reference frame will not do it: its perceptual tolerance passes one pixel.
- **A judge's count is held, not remembered.** What a judge counted in motion (ticks of the deepest lean at each
  gate, a drawing that comes back within 12 ticks) becomes an `expect` where an atom can hold it, else a `measure`
  run with the judge's threshold written beside it, seen failing on the bake it judged and run again after each fix.
  One the theme cannot reach yet is named in the report, not dropped.
- **A ride at every height.** Look at a rigid ride at every size from 360 × 200 to full (a moment's `sizes`): a ride
  on places alone drifts up to 55 pt between them.

A reference's name is not one of the theme's own moments' (`reference` refuses it): `ref-asleep`, not `asleep`.

- **A moment can wait.** `"pending": "<why, and which task rewrites it>"` on a moment that a later task rewrites keeps
  it out of the whole `check` and `moments --lint` (listed as `waits: …`, not run, not red); asked for by name it is
  run and drawn and says it waits. Take the mark away before the theme is done.

## Who does what

One agent runs the tasks in order, and before each checkpoint a fresh agent that did not build it reads the work,
never told your own opinion of it. It looks hardest at: a region changed outside the named ones; a drawing the
person whose theme it is has seen redrawn without a reads-as line that asks for it; a walk line that crosses
something raised in the whole frame; a claim made against the plan's own text (an expected atom that cannot hold, a
"before sunrise" that is not `dark`); and how a cost was measured.

- **The plan's text can be wrong**: an expectation that the spots make impossible, a time of day that is not what the
  plan says. Use the nearest form that holds and say so; the reader judges it from the theme's sources.
- **The one who made it does not judge a "limit of the engine".** Ask the fresh reader to check such a claim against
  the code (`reading/Director.swift`), not the one who made it: twice in Lagoon most of it was the theme's choice.

## Where the work stops for the person whose theme it is

- **The cost passes what the design names** (task 2): the table, the layer that carries the difference and why, and
  the choices, each with what it costs. Deepwood's night was 1.14 × Lighthouse's against its design's 1.05; the owner chose to
  set the gate at the theme's own night.
- **Checkpoints B and C**: the page opened in their browser, their words written into the design under the
  checkpoint's heading, verbatim, marked with their name. What they change is built in the session, then the next
  task starts.
- **The engine or the format would have to change.** Neither can, in a theme of your own: the engine is the one in
  cozydev. Say what the format lacks, and take the nearest form it gives.
- **A change to what they chose that no reads-as line asks for**, such as the layers' order (Deepwood's moon was laid
  over the far ranks, so that their dots no longer cross its disc): build it if it is the smallest way, keep it apart
  in the report, and show it at the next checkpoint with before and after; if they say no, it is taken out.

Everything else the agent decides, writes down with what it costs if wrong, and goes on.

### Staging in the app

Start the app on the theme with `cozydev-theme app start Themes/<name> --app <short name>`; it bakes into the app's
own state folder, which a bake in `Themes/` never reloads, so run it again after each change. Stage with
`cozydev-theme stage … --app <short name>` (the MCP tool `stage` takes `app` too), and `cozydev-theme app stop --app
<short name>` when done. A fault only the agent's path shows is a moment with `agent` steps, played in the same app by
`stage`; a fault no state atom sees is read from `stage --shots` (`eyes.md`). Show a new drawing of his, or anything
he holds, staged in the app with the page beside it: at the skis pass's stop the owner looked at the page, then asked
for the app, and changed two things the four judges had not named. Show it before any task builds on it: a judge on
the board cannot see what a thing he holds looks like in use (Mountain Hut's skis passed three judges' rounds and were
the first thing the owner changed on seeing them move).

## Measuring the cost on the way

- **The guides are the design's**: by day 1.25 × `Themes/lighthouse/lighthouse.cost.json` (Lighthouse measured on the Mac you draw on
  first: `SKILL.md`, "The tools") unless it says less; by night a ratio to Lighthouse's night that it names (Deepwood's design
  said 1.05; the owner then set the gate at the theme's own night, about 1.11). A design that names no night guide gets
  one before the plan is written. For a theme of your own they are guides to hold it to, not gates.
- **A ratio is measured in one sitting**: the theme's runs and Lighthouse's alternated, five each the first time, three after.
  Sittings drift by about 2 ms/s, so a theme held to an absolute number from another day is held to the day. By day
  the theme is run with `--everyday --text-right 720 --against Themes/lighthouse/lighthouse.cost.json`; at night both with `--at <a
  night> --text-right 720`.
- **A sitting counts only on a quiet machine**: no page in a browser playing clips (with a checkpoint page open in
  Safari, Deepwood's night came out 1.07, 1.19 and 1.26 × Lighthouse's in one sitting's three pairs), no cozydev running, no
  build, under `caffeinate -d`, started within a minute of input (cozydev's measuring notes: an untouched Mac locks its
  screen and stills the scene). So the tool is run from Terminal by its full path, with cozydev quit (`SKILL.md`,
  "The tools"); a run from a cozydev tab, with its scene drawing behind the text, is indicative. That needs someone
  at the machine; a sitting without anyone is called indicative where its numbers are written.
- **Where the night goes**: the compositor lays every layer that drew onto the frame, within the layer's box (the
  union of its items), every frame. At night the stars move at cadence 1 near the stack's bottom, so nothing above
  them is cached, and a plates layer whose box is the whole window costs its whole box every frame. Ranks of forest
  that run in under the text do that.
- **Cutting a plate to what it draws** shrinks its box without changing a pixel only when the plate has no screen: a
  screen's dots are laid from the plate's own corner, so moving the corner moves the dots (prove it with `diff`). A
  cut by a whole number of the screen's repeat keeps them (3√2 for pitch 3 at 45°, so 594 pt is 140 repeats).
  Deepwood's cut of its unscreened plates saved nothing measurable.
- **A sprites layer at cadence 1** with doors and small books in it costs only when a drawing changes; Deepwood's
  `props` measured the same at cadence 1 as at 4.
- **The baseline** is recorded last, as Lighthouse's was: `cost <scene> --everyday --at 2026-10-26T13:00 --json >
  Themes/<name>/<name>.cost.json`, without `--text-right`, on a quiet machine. A baseline over the 2 ms frame budget
  is recorded as it is and said where the baselines are listed. In `cost --json`, each run's `live.msPerSecond` is
  the ms/s the table writes, its overhead included (`run`, and at full also `coarseRun`).

## What his day can and cannot do

The format's rules that decide a build's ways (`vocabulary.md` has each in full):

- **No place hides him.** He is out of sight only on a door edge, a hidden edge, or a hidden step of at most 60 s. A
  home he would go into in rain is a shelter in sight (Deepwood: a seat under the balcony).
- **The tea** starts only when he stands in a calm pose (`stand`, `look`, `gaze`, `fish`), after work; storm and
  sleep end it, rain does not. A routine that has him sit from dusk has no tea in the evening; one that has him stand
  in the rain sends him out to the rail in it. `by:tea` with `pose:cup` holds only if `tea` is one of `spots.rail`.
- **The rail's floor is closed**: no routine place, track key, alarm or conjure place on the places walk-joined to
  `tea`. A balcony that is the tea's is not also his day's.
- **`dark` is the night's share over 0.6.** At six on a late-October morning it is about 0.5: not dark, though the
  sun is down. Work out a time's state before an expectation leans on it.
- **A walk is a straight line** between two contact points. Look at what it crosses in the whole frame; where it
  would go through a raised root or a stone, route it through a place of its own in front.
- **The engine draws some things one way**: a `when` turns at once (smoke stops on the second it is told to), `lands`
  place splashes but every streak still falls over everything, and no atom tells snow on the ground. Write these down
  as the engine's; they are not the build's to work round.
- **A script's items** (Deepwood's chop and carrying, pass 2):
  - Every step that shows or hides something names its place. With the window's motion still, a step at a place
    goes unseen while a step without one plays where he stands, so a placeless `show` left the armful in his arms
    at the door for a whole compaction.
  - When the alarm drops a script, the engine puts back what it showed and hid on one tick, but for the items
    marked `playsOut`: the round on the block vanishes, the log returns to the pile. A compaction never takes him
    from a script of the theme's: `grill` is owed, starts from its first step once he is free, and is let go only
    when its steps have gone and the compaction and its embers are over, so a short compaction holds him for the
    grill's whole length (time a compaction moment by the grill's steps, not by the compaction). Where the alarm
    has no script it does not end `grill`, so he lights the lantern with whatever the step showed still in his
    arms; an alarm's script lets `grill` go, and it plays again from its first step afterwards.
  - A `followsMan` item is never mirrored, and no atom tells which way he faces: a thing carried both ways is two
    books, one shown by the step that turns him.
  - A book on a schedule only adds pixels. A head that lifts over a plate that already has a head gives two heads;
    draw the body without the head and give the head as `variants` of two books.
  - No pose reaches the ground. What he takes up from the ground goes into his arms 7–11 rows higher on the tick
    he straightens; say so on the sketch page.
- **What he uses away from home is kept at home and carried there.** Mountain Hut's skis first stood in the snow at
  the crest; the owner moved them: "skidorna och skidstavarna borde stå lutade mellan dörren och fönstret, samt att det
  borde vara kanske 30% kortare", and "låt han bära skidorna till toppet av backen (stavarna kan sitta där han ska
  börja åka ifrån)". Ask where a person would keep a thing and what he would leave where he starts. The skis lean on
  the wall, he takes them (`hide` the plate, `show` the carried book), carries them under his arm to the crest
  (`carry: "skis"`, below), lays them on the snow, steps in, and carries them home.
- **A script's seconds count no walking.** The bake refuses a script whose steps last longer than its shortest
  schedule's event (`script "ski" lasts 55.38 s, longer than its shortest schedule's event, 53 s`), but his walks
  between steps are not in those seconds. Give the schedule the real length, walks included, and widen its slot to
  keep the share: Mountain Hut's run with the carrying is about 85 s, once in 25 minutes, 5.7 %.
- **A step without a place right after a ride** was skipped in Mountain Hut's probe: he went from the ride straight to
  `stand`. Give every step after a ride a place.
- **A ride that keeps its shape: `t.carve` on a rigid track** (the skis pass, 2026-11-17). A
  ride whose keys name places is pulled out of shape between window heights, since the engine holds every place
  inside the window. `t.track(name, loop, keys, {rigid: true})` clamps only the first key's place and lays the rest
  from it, so the ride may go under the lower edge and keeps its line at every height; `t.carve` writes such a track
  from control points, one point a tick, his drawing from the curve's heading and lean; a point's `fly` has him leave
  the ground there, the ground under him going on at a pixel a tick or slower (falling away only on the tick he
  leaves an edge) while he is drawn falling as a thing does, at most 6 a tick, and he lands on the ground again (`vocabulary.md`). Lay a place exactly on the
  first point, declare `t.carve`'s `places` and the doc's `t.place` from one object, and time sprays, tracks and the
  lift to the `feet`, `frames` and `marks` it returns. The alarm while he is under the edge sets
  him down inside the window on one tick (`reading/Walker.swift`): a known `appears`, said in a moment with no `expect`; a
  compaction waits for the ride's script instead.
- **What he carries is a pose of his, not a book beside him.** `carry: "skis"` on a step shows `skiCarry` while the
  step is in charge; a plate he takes or lays (the wall pair, the pair on the snow, his poles) is copied from his
  sheet's frame at the hand-over, so nothing jumps on that tick. Copy it again whenever the sheet is baked again.
- **An "or" is items of its own.** A condition is at most 8 atoms, all of which hold. The raven's perch on the
  snowman's cap at nine or ten tenths is two entries, one `tenths:9` and one `tenths:10`, not one of nine `not-`
  atoms.
- **`by` holds from the first time.** An expectation `{"by": t, "holds": […]}` is met by any sample up to t, so a
  second `by` at a place he has already been is true without testing anything (six of the round's ten were). Give a
  place one `by`, and test a later visit with `after` and `within`.
- **A place named in the plan has one definition.** Deepwood's plan gave `stack` both a coordinate and "before the
  woodpile's middle"; the builder took the second and the walk grazed the garden bed. Name it once, with its numbers.

## The checkpoint's page

- Look at every picture yourself before the page is opened.
- `page` works on a theme's moments. Copy the theme folder to a folder of its own outside `Themes/` and add
  `page-<name>` moments there: narrow windows out of long moments (a 600 s round as three walks of about 12 s; a clip has at most 48 cells,
  so a longer span takes `--every`).
- `page` takes at most 16 rows of one picture each. Deepwood's pass 2 needed a close clip beside each whole one, so a
  script added them after `page` ran, and the page grew to 400 MB of moving pictures; keep that script with the page
  and rebuild with it, not with `page` alone.
- A second page of before and after: two columns, the scene at the last checkpoint (the copy made then, or `git
  archive <commit> Themes/<name>` into the folder where it is a git repository) and now, rows the two share. Everything they have seen that changed is on it.
- Under the page, each question that is theirs, with your recommendation and its reason. Their answer goes into the
  design verbatim before anything is built from it.
- **He must be found on the page.** "Jag kan inte se när han åker skidorna?" [the owner, Mountain Hut]: the run's whole
  window showed him 22 pt in 960, under the lower edge a third of the time, his skis in his own blue. Every activity
  gets a close view that follows him the whole way: the `man` region loses him where he leaves the frame, so watch a
  place on his route (`place:<name>:<margin>`), and say beside the view where he is out of sight and for how long.
- **A choice of look is shown in use**, in clips of him doing the thing in the scene (the four ski colours), not on
  the board or a still alone.
- **A look they are to choose is rendered by the studio.** Draw each alternative in the theme's own drawing language,
  in a copy of the theme (or as a `cozy.value` variant), and render it with the studio in every light it will be
  seen in: day, dusk and night, and the alarm's light where it falls on it. A sketch drawn by hand, a canvas laid over
  a still, is only for finding out whether an idea holds at all, or for what the engine cannot draw yet (a pose it
  does not have); the page then says what on it is drawn by hand. Mountain Hut's three jumps were first drawn by hand
  on a flat patch of snow, which showed nothing of the theme's inks, of dusk and night, or of its caps.
- **Staging** in the app (`stage --compare`) needs a Mac in use: an idle Mac draws a window once a minute, and
  `stage` begins with `reset`, which undoes `remote motion full`. `stage` refuses a Mac untouched past the app's limit
  and brings its window front and to the moment's size itself. Stage while they are there.

## Drawing a glyph theme: what the probe scenes showed

Six rules, each found in a scene that broke it or kept it. The scenes named here (the gorge, the moss, the tree, the
path, the heron, the koi, the rain b and the glade) come from the trial of this step and do not ship with the app, so
do not look for them; the tree and the path were redrawn afterwards as point clouds, and those two do not ship either.
The calls are in `vocabulary.md`, "A glyph theme's free marks and light" and "A glyph theme's point clouds".

- **The largest surface is the calmest.** Dark, sparse, light only where it is caught; a third to half of the frame
  is quiet, and no shape is evenly bright (the glade's pool and bank, the rain b scene's water).
- **One job a channel.** The mark's kind and direction say form and flow, the ink says the light here, the ground
  carries the slow light (depth, shadow, a lantern's reach), and size says almost nothing (the glade).
- **One material, one kind of mark.** Rock is squares on tile, water strokes with dots only as light, grass free
  lenses, mist soft free dots; everything as dots read as snow (the glade, the gorge's letters).
- **Form from light, not from outline.** Give a body a height, light it from one side, and let a lit side, a body and
  a shaded side tell it; an outline round a large body read as a low-resolution display (the glade's rock, the
  moss's fine cells).
- **Deep dark and few bright things.** Most of every frame is near black and a few things glow; a clouded wood of
  thousands of dim points needs its one pale light (the tree and the path as point clouds).
- **Things touch the world they stand in.** A shadow under it, a reflection below it, its light on the neighbour:
  the heron's shade and broken reflection, the koi's shadow, the rain's rings where it lands (the heron, the koi,
  the rain b scene).

Two more were learnt on the way:

- **A pulse keeps a floor.** Urgency has to show in a still picture, so the check judges a loop bound to `asking` or
  `urgent` at its weakest frame, not at second 0; a pulse that goes down to almost nothing fails, and one with a
  floor passes (the glade's urgency failed at the trough of its pulse).
- **A reach is where the light has gone to nothing.** At the reach the light is about 1 % of its peak. It falls off
  as a Gaussian whose spread is a third of the reach: about 60 % of the peak at a third of the reach, about 15 % at
  two thirds. Choose a reach for where the light should end, not where it should be seen.

What the two point-cloud scenes (the tree and the path) taught, in `vocabulary.md`'s terms:

- **A cloud's question shows in cells.** The check's A1 to A3 read the core's cells, and a cloud's small points do not
  count. Put the question where the camera's motion leaves it standing: a light on a turning axis, or at the point a
  drift looks at, lands on one column and stays put. A star of bare light cells changed 17 to 28 cells; a soft halo
  of light laid on the sky round it took it past 40. The path's first oval of light cells at 0.3 + 0.2 strength carried it,
  one at 0.78 read as a solid egg; the finished scene has a graded oval (0.12·e^(−2.2q) + 0.36·e^(−0.42q) in q, the squared
  distance from its middle in half-widths and half-heights) breathing 0.6 to 1.0 over 4 s. The cloud's own lights may stand on top, but the cells carry the check.
- **Light marks, not dots, for a lamp of cells.** Dots on lit cells read as hollow rings and loose specks at 2 px/pt.
- **A light's edge is round and goes to nothing.** The path's question light, cut off at the edge of its square of
  cells while still at 0.04, read as a darker veil behind it; let the fall reach zero inside the square.
- **`back` and the fog are what stand in for occlusion.** A low side light with a large sideways part and little up
  (`[-0.9, 0.25, -0.35]`) divides a turning tree's lit side from its shaded side far more than one from above, and a
  point turned away from the eye keeps `back` of its light. Because `back` is per cloud, a far lamp wants two clouds,
  its heart with a `back` of 0.12 and its halo with 0 (0.02 in the first build), or the far side shows a ghost of every halo. The fog
  fades what is far; it does not hide it.
- **What made foliage read as varied.** Each kind of growth its own build and its own mark: the tree's boughs as
  fronds with needles thick at the tip and thin and shaded toward the trunk, in four inks, with snow caps; the path's
  broadleaf crowns as lobes' skins with noise holes, its spruces as falling strokes with a needle curtain, its ferns as
  arching fronds with paired leaflets. A third kind that read as nothing (bushes) was better taken out. Short boughs
  read as dashes until the twigs along the spine sat closer toward the top; more droop moved the tiers and left the
  dashes. Day is in the inks' colours, not in a brighter ground: the dark the cloud stands in is ink 0, and a day
  that is lit sky wants a layer of cells.
- **A narrow strip is a long lens.** At depth z a 240 pt strip shows only about a quarter of z to each side. Place what
  frames the scene by where it lands on screen, not by metres from the path, thin it toward the strip's edge with a
  ragged edge rather than a cut, and fade a cloud's ground out well before the strip's edges.
- **In a cloud of dots the scarce thing is points, not area.** A cloud of dots holds 32 768 points and a theme's
  65 536, and the path's first build reached 65 458 points while using 335 000 of the 576 000 pt², and the finished one
  holds 52 570 and 310 733; a cap is hit by a cloud per cloud, so a ground or a halo gets a cloud of its own. Draw small
  shining points with a large `sizeAt` and spend the points on what has to read. Points in characters are counted
  apart, 262 144 a theme, and cover no area unless they shine: there the scarce things are the cells a form gets and
  the 32 materials (`vocabulary.md`, "A glyph theme's point clouds"). Cull at bake what the
  camera can never show: a drift toward `look` moves things outward only, so culling at the authored pose is safe; a
  sway is not.
- **Bake the light when the eye never turns.** Without normals the direction's light does not shape a point, and
  `back` has nothing to do; a drift along the line of sight needs neither.

## A glyph theme for the whole screen

**A theme is composed for the whole screen first.** cozydev shows a theme in a window of its own, in a corner, on half
the screen, over the whole of it and as the desktop's background, and in none of them is there text: the scene has the
whole view. That view is the theme's main composition, its **screen form**. The strip right of a terminal's text is a
second composition, which a theme has when its maker chooses to make one (below). The keys and caps are in
`vocabulary.md`, "A glyph theme's forms".

**The screen form and its focus.** A screen form is a canvas of its own, `screen: {columns, rows, focus}` in
`cozy.glyphs`, larger than the screens it covers: 576 × 376 cells of 3 pt (1 728 × 1 128 pt) covers a 14-inch
MacBook Pro's 1 512 × 982 at scale 1, a 1 920 × 1 080 screen at 1.167 and a 3 440 × 1 440 one at 2. Its `focus`, two
shares of the canvas from its top-left, is where the eye rests and where the question stands: lay it near the middle
across, and above the middle down, so that the Dock never covers it and every crop shows it. Compose round it: a
centre of weight there, still or open ground beside it, and the edges quieter. A screen of things strewn evenly, with
no centre, is a wallpaper, not a scene.

**Where the desktop's things stand.** As the background, the theme lies under the desktop's own things, which cover
bands along its edges. On a 14-inch desktop of 1 512 × 982 pt: the icons' column, 120 pt in from the right edge; Stage
Manager's strip, 140 pt in from the left; the Dock, 53 pt up from the bottom; the menu bar, 33 pt down from the top.
The question stands clear of all four, and nothing that carries the scene lies under them. The menu bar and the Dock
were measured; the icons' column is worked out from Finder's icon grid and Stage Manager's strip is an estimate, so
keep a margin beyond both. `check`'s A5 holds the question to these bands (`checklist.md`).

**Cropped by its focus, never squeezed.** A screen form is drawn as a background picture fills: the canvas is scaled
the same across and down, never stretched. The scale rises in steps, so that the cells land on whole pixels, to the
least step at which the canvas covers the view, and never falls under a floor where the cell's shorter side is 2 pt on
the screen (2/3 for a 3 pt cell); what is left over is cut away so that the focus stands at the
same share of the view as of the canvas. A wide screen cuts the top and the bottom, a half of the screen cuts the
sides, and the corner window draws the canvas at 2/3 and shows little more than the focus's surroundings. So what
matters lies round the focus, and an edge of the canvas is where a crop may end: let ground, shores and growth run on
past it rather than stop at it. Try the whole screen and the five crops `check`'s A4 judges, each with the question,
by day and by night:

```sh
cozydev-theme shot Themes/<name> --size full --text-right none --signals asking --out shots/<name>/screen.png
cozydev-theme shot Themes/<name> --size 1920x1080 --text-right none --signals asking --out shots/<name>/1920.png
cozydev-theme shot Themes/<name> --size 3440x1440 --text-right none --signals asking --out shots/<name>/3440.png
cozydev-theme shot Themes/<name> --size 756x982 --text-right none --signals asking --out shots/<name>/half.png
cozydev-theme shot Themes/<name> --size 756x874 --text-right none --signals asking --out shots/<name>/half-visible.png
cozydev-theme shot Themes/<name> --size corner --signals asking --out shots/<name>/corner.png
```

Each line says what it drew (`the screen form, scale 1, density 1, no text`). `--text-right none` is what takes the
terminal's text away from a size in points; `full` has none by itself, and a terminal in full screen is `--size
1512x982`, which keeps the text and draws the strip. The halves are a
14-inch screen's, whole and within its visible area; the corner window is 420 × 280 and has no text by itself.

**The corner and the half are not designed.** They show the screen form's crop, and nothing is composed for them
alone; A4 holds the question in them, and the eye looks that the crop does not cut a motif in an ugly place.

**The strip, a second composition.** A theme may have a strip beside its screen form, `canvas` beside `screen`: what a
terminal shows right of its text, and the panel beside another app's window. It is a composition of its own, not the
screen cut down or squeezed: its subject keeps to the core, the right 240 pt of the window and at most 260 pt from its
right edge, under the text the scene is calm, and the next section speaks of it. Making one is the
maker's choice; a theme without a strip shows its screen form in a terminal too, its focus in the middle of the core.

**One source, two forms.** The bake runs the source once a form and, in each form, once a density; `g.form` says which
form the run builds, `"strip"` or `"screen"`. Keep one set of drawing functions, each taking where a thing lies and
its size in points, and a layout a form: its canvas, where its things lie and how many there are. A motif is the same
size in points and the same inks in both forms, drawn by the same function; the forms differ in where their things
stand and how many there are, never in how a thing is drawn. What the two must agree on, and what a value must do to
be read in both, is in `vocabulary.md`. A layer may belong to one form alone (a small event of the whole screen, say),
since each run makes its own stack; give the layers both forms have the same names, so that a moment's `shows:` and
`playing:` read alike in either.

A skeleton of both forms, which bakes and checks clean (`check` gives its budgets and one A1 line for the screen):
two sources in the manifest, `{"name": "cove", "kind": "glyphs", "sources": ["layout.js", "main.js"]}`.

```js
// layout.js: where things lie, a layout a form, in the theme's points from the canvas's top-left (x right, y down).
const LAYOUTS = {
  // The strip: 384 × 1 200 pt; its core, where the subject and the question stand, is the right 240 pt of the top 600.
  strip: {
    canvas: {columns: 128, rows: 400, anchor: "top"},
    lamp: [264, 300],
    stones: [[200, 360, 16], [318, 420, 12], [170, 240, 10]],
  },
  // The screen: 1 728 × 1 128 pt, composed round its focus, where the eye rests: near the middle, above the Dock.
  screen: {
    canvas: {columns: 576, rows: 376, focus: [0.4, 0.45]},
    lamp: null,  // at the focus
    stones: [[560, 560, 22], [780, 600, 16], [640, 420, 12], [420, 640, 18], [900, 470, 10], [1180, 760, 20],
      [300, 300, 14]],
  },
};
```

```js
// main.js: one set of drawing functions, which both forms call; a form differs only in its layout.
function disc(f, x, y, r, each) {
  for (let row = f.row(y - r); row <= f.row(y + r); row++) {
    for (let column = f.column(x - r); column <= f.column(x + r); column++) {
      const d = Math.hypot(f.x(column) - x, f.y(row) - y);
      if (d < r) each(column, row, d);
    }
  }
}
function stone(f, x, y, r, ink) {
  disc(f, x, y, r, (c, w, d) => f.put(c, w, {mark: "dot", size: 0.4 + 0.5 * (1 - d / r), ink}));
}
function ring(f, x, y, r, ink, size) {
  const half = f.cell.width / 2;
  disc(f, x, y, r + half, (c, w, d) => { if (d > r - half) f.put(c, w, {mark: "dot", size, ink}); });
}

function generate() {
  const g = cozy.glyphs({
    name: "cove", title: "Cove", author: "YOUR NAME", version: "0.1.0", license: "MIT",
    canvas: LAYOUTS.strip.canvas, screen: LAYOUTS.screen.canvas,
  });
  const L = LAYOUTS[g.form];  // the layout of the form this run builds
  const width = g.columns * g.cell.width, height = g.rows * g.cell.height;
  const lamp = L.lamp || [g.focus[0] * width, g.focus[1] * height];

  g.rim([[-10, 0], [0, 0.6], [15, 0.9]]);
  g.stops([
    {elevation: -12, side: "both", light: "#5a6a9a"}, {elevation: -4, side: "both", light: "#c08a70"},
    {elevation: 12, side: "both", light: "#ffffff"},
  ]);
  g.ink(["#0a0d16", "#2a2230", "#7fa6c8"]);  // ink 0, under everything
  const deep = g.ink(["#0c1a26", "#24303a", "#2a5a78"]), middle = g.ink(["#14283a", "#34404a", "#3c7090"]);
  const shallow = g.ink(["#1e3a4e", "#4a525a", "#5a90b0"]), glint = g.ink(["#8aa6c8", "#e0c0a0", "#f0f8ff"]);
  const rock = g.ink(["#3a3a48", "#5a4a50", "#8a8a80"]), warm = g.ink("#ffb45a"), hot = g.ink("#ff5a3c");

  g.waves({
    name: "water",
    waves: [{kx: 0.25, ky: 0.0625, speed: 0.625, slope: 0.5, phase: 0}, {kx: -0.125, ky: 0.125, speed: 0.375, slope: 0.375, phase: 1.25}],
    caustic: [0.3, 0.45, 0.9, 1.3], live: 0.6, inks: {shallow, middle, deep, glint}, spark: 0.4, dashBelow: 0.5,
  });
  g.still("stones", (f) => { for (const [x, y, r] of L.stones) stone(f, x, y, r, rock); });
  // The question and the urgency stand where the eye rests: the core's middle, or the screen's focus.
  g.still("asking", (f) => {
    disc(f, lamp[0], lamp[1], 20, (c, w, d) => f.put(c, w, {mark: "dot", size: 1 - 0.4 * d / 20, ink: warm}));
  }).when("asking");
  g.loop("urgent", {seconds: 1, every: 2}, (f, k, t) => {
    for (const lead of [0, 0.5]) {
      const u = (t + lead) % 1;
      ring(f, lamp[0], lamp[1], 22 + 30 * u, hot, 0.9 - 0.6 * u);
    }
  }).when("urgent");
  return g.doc();
}
```

The question's disc has a radius of 20 pt in both forms because the corner window draws the screen at 2/3: a disc of
15 pt did not move the 40 blocks of 3 pt A4 asks there, one of 18 did. A theme without a strip leaves out `canvas` and its layout; one of the
strip alone leaves out `screen`, and its file is what a strip theme's always was.

**What a screen form may hold:** cell layers (stills, loops, clips and parts), fields (waves and particles on the grid)
and the theme's own events. Free layers, free grains, tone and point clouds are refused there for now, with the
reader's line (`vocabulary.md`); a theme that needs them draws them in its strip alone. A loop may play 300 s in a screen
form, where a strip's plays 120, so a slow thing goes once round a long path; a clip plays 30 s in either.

**Its bake is long.** A large canvas and long loops make many cells, so a whole bake of a large screen form and its
whole `check` (which bakes again for its `pure` line) take tens of minutes the first time after a change. The runs are
kept (`eyes.md`, "A bake is kept"), so a bake or check of the same sources after it fetches them and is quick; a
change to one source runs every form and density again. While you draw, bake and check the one form
in the one density, and run the whole bake and check once a round, in the background under `caffeinate -i` (a
command in the foreground is cut at ten minutes, and an MCP call that answers nothing at thirty):

```sh
cozydev-theme bake Themes/<name> --forms screen --densities 1
cozydev-theme check Themes/<name> --forms screen --densities 1
caffeinate -i cozydev-theme check Themes/<name> --out shots/<name>/check.txt
```

A check of one form says so last (`only the screen form judged: the strip form passed over, and 4 moments drawn in
it`); only the whole check counts. `check --rules A1,A2` judges only those rules (schema, budget and layers always
run) and names the ones passed over; it still bakes every form and density it judges, so it saves the judging, not
the bake. `--json` gives the findings as one object, each with its rule, severity and detail.

## A glyph theme grows with its window

This section speaks of the strip's form, the composition a terminal shows. A glyph theme is drawn in **the theme's
points**. The strip's core is 240 × 600 of them, the strip right of the text: draw for the core, and put nothing that
matters outside it. What lies beyond is margin for a window of another shape, which shows more of the canvas as it
grows (down from the anchor, left of the strip). Look at the strip in the panel (`--size panel`, where a theme of the
strip alone is drawn with no size), at 960 × 600 and in a terminal in full screen (`--size 1512x982`, which keeps the
text): there nothing that carries the question or the subject may be in the margin. A theme with a screen form is
looked at over the whole screen without text as well (`--size full`, or no size), and in its crops (above).

- **What grows without loss:** clouds, free marks and fields. They count in points (or, for a field, its two units,
  `vocabulary.md`, "A glyph theme's cell and densities"), so a larger window draws them larger and as fine.
- **What needs densities:** cells. A cell is one mark, so on a larger screen it is a larger mark; a theme whose cells
  make fine shapes lists a finer grid in `canvas.densities` and the engine draws the densest the window can show.
- **A source counts in points.** Write the shapes in points and turn them to cells by `g.cell` and `g.column`/`g.row`;
  a number of cells in the source is right in one density only. Set the cell, the columns and the rows once a run
  (`g.cell.width`, `g.columns`, `g.rows`) in a few helpers that turn points and cells into one another, as the
  skeleton's `disc` does through `f.column`, `f.row`, `f.x` and `f.y`, and count everything else in points; what is
  the grain (a mark's size in its cell, a stem one cell wide) stays in the density's cells.
- **A theme with densities makes all its inks before drawing.** The bake runs the source once a form and density and
  refuses runs whose ink lists differ, so ink 5 is the same colour in each. Make every ink the theme will use, in each
  density's grid, before anything is drawn (a function that makes them all into a frame that keeps nothing, then seals
  the list, so that an ink asked for after that throws).
- **A shape in cells, drawn denser, is filled at the denser grid.** The same marks stretched over a larger box read as
  a spindly sketch (a dragonfly of cells, at 1.5, was dashes apart); draw it again at the density's own cells, at 2
  steps a cell.
- **What a density costs.** Cells, file, memory and bake time grow by *d*² (density 2 is four times density 1's cells),
  and the caps rise with it (the frame's 8 000 cells are 8 000 × *d*²; the file's 6 MiB is that times the sum of the
  densities' *d*²). What weighs is a long baked loop: a theme of three long-looped fish took about two and a quarter
  times as long to bake in 1.5 as in density 1. A still, a short clip or a light costs little. Add a density only where the look is worth that, and give the
  theme only the densities it needs.
- **The cell's size.** 3 pt is the default; a finer cell (down to 2 pt) draws finer shapes at density 1 and costs the
  engine more glow work (a 2 pt cell in density 4 is half a point, and takes six times the taps of a 3 pt cell in
  density 1). The scale never falls to where the theme's cell (density 1's) has its shorter side under 2 pt on the
  screen; a window that small has the canvas cut from the edge farthest from its anchor.
- **The steps.** A density needs whole columns and rows, so the canvas's sides decide which densities exist: 1.5 needs
  both sides even, 1.25 both divisible by 4, 4/3 by 3, a whole density any. Sides that share a factor give finer
  steps (128 × 400 takes 1.25, 1.5 and 2; 127 × 400 only whole ones).

## Letters, a hard ground, fine grain and a flap

What three sample scenes taught, each drawn for the engine and judged by fresh eyes in two rounds: the gorge (a rock
wall in strokes of the font picked by the shape of its light, a heron in fine grain, a question that flips in), the
moss (an old trunk in 2 pt cells on a hard ground, lit by its own plants) and the spruce (a turning cloud of points
gathered into letters). Like the probe scenes above, they do not ship with the app. The calls are in
`vocabulary.md`, "A glyph theme's characters".

**Only the spruce held at the step's stop.** The gorge and the moss passed their judges, who looked at each picture's
details, and failed as a whole: they looked low in effort, poor in their edges and textures. The gorge painted its rock
and its fall in grounds of shaded cells with letters strewn over them, which reads as a coarse photograph under noise;
the moss is a filled cell a pixel, which reads as coarse pixel art. The spruce is letters on the dark and reads as what
it is, ASCII art. So:
- **In a theme of letters the letters carry the form.** An edge is drawn in the strokes that lie along it
  (`/ \ | _ ( )`), a texture in how close the letters stand; a painted ground under them is used sparingly, never as
  the picture itself (a material's body is a dark silhouette, which is not that: see "Bodies" below). The
  spruce's snow was first a mound of pale ground with specks on it and read as a grey blur; it
  is now strokes and specks alone on the dark.
- **Judge the style as a whole**, not only each picture's faults: does it read as one way of drawing, done with care?
- The gorge and the moss below are kept as tests of the engine, not as models of a look.

**Whether letters at all.**
- **Letters are a choice, not the default.** Marks, dots and free grain read as a picture; letters beside the
  terminal's text are read as text wherever they can be. Choose them when the scene is about being written: a wall
  whose strokes are its light, a tree that turns in letters. Then draw with them as with any mark: each material
  its own kind of stroke.
- **No letters that read as words.** The gorge's first wall, picked from 60 characters with letters among them, read as
  "vucaaww###" and "&&K" beside the text. Its wall is now 25 strokes and no letter and no digit
  (`` .,'`:-_~=+*^!|/\()[]<>#%``), and the spruce's 18 the same kind. The standard set has letters and digits; a scene
  beside the text takes its own. Round lowercase letters (`o e a s`) are allowed in a material where they carry a
  texture better than a symbol (an `o` for a log's cut end), never a set that spells or reads as words: lowercase
  written on a 4 × 8 stone face in full rows read as paragraphs of text, and was taken out.
- **A long run of one character reads as a band.** Rows of `-----` across the snow and stacked `^^#  ___  ___` ledges
  read as lines of text. Break a run past three to five alike by picking again without that character (`among`
  without it), and draw what lies along a row with noise in it, so its crest steps a row every few cells.

**The cell and the window.**
- **The smallest cell for letters is 4 × 6 pt.** Below it a letter is a speck.
- **Sides that share a factor give finer steps of the scale.** The scale steps where a cell is whole pixels on the
  screen, by one over the pixels a point times the largest factor the sides share: on a Retina screen in density 1
  that is quarters for 4 × 6 and 6 × 8, eighths for 4 × 8, and halves for 5 × 7, which then jumps between window
  sizes.
- **A theme of letters with densities gets more letters in a larger window**, as the terminal's own text does, and
  a density is drawn from the same source in points (above). Letters at one pixel a point are 4 × 6 pixels, blobs in
  which `#` and `A` read alike: the picture must still hold there by where its ink lies, not by which letter it is.

**Letters that keep still.**
- **A letter must not flutter.** It changes when its light clearly does: pick with `keep` set to the letter the cell
  had and a `by` that suits the scene (the gorge's pool keeps its lying strokes by 0.18 while the ripples' light still
  fits them). In a loop, work the letters out ahead, in order and twice round, so the draw stays pure and frame 0
  keeps the last frame's letter.
- **Count the flutter.** The share of lit cells that change letter from one tick to the next, over a whole loop or
  turn, says how calm letters are; a turning cloud in the sketch's way was 7.9 % (about two changes a cell a second),
  and the spruce 8.4 %, counted by a
  script that does the gather as the engine does.

**Picking by shape.**
- **For a picture whose light the source knows exactly**, worked out in six boxes a cell and given to
  `g.chars.nearest`, a letter carries the light's shape: a lit slab top in strokes with their ink at the top, a crack's
  lit lip in a standing stroke. The gorge's wall is a height field lit by a moon and a lantern, its light worked out on
  a lattice of 2/3 pt, four points to a box. Keep the strokes that lie along an edge for edges: `among` the edge
  strokes and one or two fills. A ramp by mean light alone (`g.chars.shade`) draws the same wall flatter.
- **Not for a few scattered points.** A cloud's points are too few in a cell to say its shape: summed into six boxes
  and picked by shape they changed 14.6 % of the lit cells a tick against 7.9 % for a ramp from the nearest point, and
  a still was a clutter of strokes where the ramp's was a lit cone. A cloud in characters takes a ramp.

**A letter's ground and the dark box.**
- **A put's letter with no ground stands on what lies under it**; one with a ground stands on a share of its own ink,
  and a share that does not match the tone beside it punches a box into it, which on a soft ground spreads into a
  blot. Where a surface is laid in cells, match the grounds: every cell of it one share and an ink that is the
  surface's tone over that share (the gorge's rock: 3/7, an ink of the tone ÷ 3/7). In a theme of letters a solid's
  tone is better a material's body (below).
- **One share cannot match both a dim ground and a pale one.** Where a surface is dim at night and pale by day, draw
  it as two stills split on `dark`, a share each.
- **A tone's or a particles field's letters** leave the ground as it lies and need no match.

**A hard ground and a pixel a cell.**
- **On a hard ground each cell keeps its own ground** edge to edge. With 2 pt cells a cell is a pixel of a painting
  (the moss): a `dot` of size 0 on `ground` 1 draws the cell its ink edge to edge, the same pixels as a `square` of
  size 1, by the plain path.
- **When 2 pt cells are worth their cells**: when the picture is painted with light, form from light worked out at the
  bake and laid in fine steps of each material's inks (the moss: 26 steps of moss, 18 of bark, 18 of air), and
  nothing in cells moves, since a moving cell steps 2 pt. Life is then in free grains and lights: the moss's spores,
  its wisps and its breathing halo. The canvas is at most 128 columns, so 256 pt wide in 2 pt cells, and the glow's
  work grows as the cell shrinks (above). A scene of letters or marks wants larger cells.
- **Let the painting dissolve into ink 0** pixel by pixel toward the canvas's edges, or carry its subject past the
  top, so a larger window shows no seam where the canvas ends.

**Fine grain: the heron.**
- **The model for a fine subject in a world of letters** is the gorge's heron: free marks on a lattice of about 1.5 pt
  of its own, every other row offset and turned with the body; dots on the breast, lenses on the wings darker toward
  the flight feathers, an S-neck three dots across lit as a tube. Each mark is lit by the moon from the upper left and
  the lantern from the right, with a rim, so the body is modelled by light and not drawn round. Under it a shadow on
  the water (a still of cell shades, longest away from the lantern), and below it its reflection where it stands in
  water: its marks turned about the waterline, squeezed, broken into lying strokes with rows missing, swaying, fainter
  with depth. Once a loop it looks down at the water and lifts and sets down a foot.
- **It belongs among letters**, where its fine grain stands against the 4 × 6 cells around it. Among 3 pt dots it is
  the same grain as everything else and reads as nothing. Free marks grow with the window without densities; look at
  it at full screen too, where its dots can read as beads.

**A cloud in characters.**
- **One picture a theme, one point a cell.** All of a theme's clouds in characters are gathered into one picture, and a
  cell shows one point's letter however many land in it, so lay the points for the cells: the spruce's 9 470 points give about three
  near points a cell at density 1. A cloud is the same in every density, so a denser grid has fewer points a cell (1.6
  at 1.5): holes open and close as the boughs turn, and the flutter rises (12.1 % against 8.4 %).
- **A point's light smooth round a turning thing.** No noise in a point's light, and a colour fixed for each bough,
  not each point: every time a cell's nearest point changes, noise makes it a new letter.
- **The ramp, dark to full.** `" .:-=+*#%@"` with a space at its head leaves the shaded side and a skirt's underside
  empty, yet hiding what is behind; `ambient` keeps the far side at `.` and `:` rather than gone. `gain` lifts the light
  until the brightest lit needles reach the last character (1.04 in the spruce); `dim` is the share of its ink a dark
  point keeps (0.22). A light that must vanish on the far side is a second cloud in the same material with a `back` of 0.
- **The question is not drawn by it.** Its letters change as it turns. Draw the question in cells where the motion
  leaves it standing, as the spruce's star of strokes on the axis it turns about.
- **Baked marks cannot sit on a turning cloud.** A baked fleck of snow would slide off its bough within seconds and
  hang in the gaps between tiers; snow on the tree is the cloud's own points.

**The flap.**
- **For a change of state only**, the question coming and being answered, never as idle motion: a flap is the
  loudest motion a scene of letters has, and the eye is pulled to it each time.
- **An enter flap shorter than three seconds**, since the question waits for it: the check asks the question to show
  in the core within 72 ticks of arriving. The gorge's is every 2, flips 10, stagger 0.9: 20 frames, 40 ticks.
- **Flip a figure, not a region.** Let only the cells under a shape that reads flip (the gorge's rays round its
  lantern), so the churn stays inside it; a box of flipping wall read as noise. The wheel is the theme's characters by
  cover, so a set without letters churns no letters. The scramble before a cell lands still reads as noise to a judge;
  an ordered roll is not something a flap does today.
- **Its two pictures count toward a frame's cells**: every frame holds the places of both.

**What else the samples found.**
- **A small area of particles that wraps pops.** A grain that leaves its area comes back at the other end at whatever
  brightness it has, so a short area round a plant showed spores popping into the open. Give a field a column as tall
  as the canvas, its grains rising straight, so its wrap lies out of sight. In a tiny area the grains never leave the
  spot at all: a chimney's smoke in an area of 3 × 1 cells piled up at the mouth into a white blob that read as a lamp;
  a column taller than a grain rises in its life made it a thin plume.
- **A region drawn again under a light ends where the light does.** A light that falls as 1/(1 + d²) still has a tail
  at the region's edge and leaves its box standing; one that falls as a Gaussian is gone before it.

## Solid things written in materials, light behind them

What two probes and a sample scene taught, drawn after scenes from videos of ASCII art and judged as a whole against
them: a waterfall over dark rock, a house and garden seen from above, and a log hut on a crag under the northern
lights, in letters of 4 × 8 pt. The probes reached about two thirds of their references; the hut, after two rounds of
a fresh judge, about half to two thirds. The calls are in `vocabulary.md`: `g.material`, "A cloud in characters" and
"Light behind the written".

**The style.**
- **The solid is written**: letters in a cloud lit from the side, each surface in a material of its own. A form gets
  about 12 cells across at least, or it reads as a speck. Lines along a surface come from lighter points along its
  lines, not from a drawn outline.
- **What is not solid is light**: a sky, a mist, a fall's sheet or a pool's sheen is a wash of soft free marks with no
  letters, spray and snow and smoke are particles. Never a grey patch or a painted field of whole cells.
- **Still water is rows of strokes; rushing water is light.**
- **Three layers**: solids in letters on their bodies, washes without letters, and particles and free marks.
- **One main subject in three planes** (near, the subject, far), a camera a little askew, warm light against the cold
  night.
- **Judge the whole against the references**, side by side, not only each picture's faults. A judge's line "materials
  told apart" can pass while the picture is still well under its reference.

**Letters.**
- **Letters of the reference's size.** The references' letters are about 4.3 × 7.2 pt in a strip of about 80 columns;
  a 4 × 8 pt cell at density 1 matched them. A 4 × 6 cell at density 1.5 is a letter of 2.7 × 4 pt in full screen, a
  speck. Choose the cell and the densities so every window draws a letter about the reference's size.
- **Every cell of a solid is written.** No space in a solid's ramp: its darkest is a dim `.` or `:`, and a shaded face
  is dense dim marks (`: ; \`), never empty. A space suits a thing of light on the dark (the spruce), not a solid.
- **Brightness on the ink, not the character.** Give each colour several tone inks (the hut: 8), let the light your
  source works out for a point pick its tone ink, and run the material at `gain` 1 and `dim` 1. The character then never depends on the camera, and a
  swaying cloud changes 0.3 % of its written cells a tick (the turning spruce, whose light picks the letter, 8.4 %).
- **A character by the direction of what a point draws.** Work out each point's grain (a log's course, a board, the
  roof snow's fall line, a bough from trunk to tip, a crag's fall line), project it to the screen and read it as
  `- / | \` in the cell's own proportion (in a 4 × 8 cell a `/` stands at about 63°). One stroke a material, with a
  dim mark for its dark points: each kind of surface times each direction is a material on its own body, which fills
  the 32 fast (the hut has 23). A sparse second mark breaks a field that is too even (`, '` at a fifth of the snow, `! '`
  at a fifth of the lit stone).
- **Materials told apart at a glance**, each by its own stroke and ink. A far fell's grey strokes beside a crag's grey
  strokes read as one stone.

**Bodies.**
- **A body is the surface's own dark colour, darker than the sky wherever the sky is not near black: by day and at
  dusk.** At night it is a dark silhouette just off the black sky. The light is in the
  letters. The hut's first day gave snow and stone light bodies, a white slab and a grey slab under faint letters,
  and read as a painted picture; with dark bodies and lit letters the day reads as the night does. A snow body a
  little lighter than the stone's keeps the two apart.
- **A shining point always draws a halo**, whatever its ink. Windows that are dark glass by day are a cloud of their
  own that shows only when it is not day; the hut's day windows were pink blurs until they were.

**Form.**
- **Lit volumes, not an even sheet of one stroke.** The hut's first crag was a barcode of `|` over two thirds of the
  strip. Light it from the side, as ribs with a broad face to the light and a short one in shade, the shade its own
  material; joints across a lit face every few rows (`-`), a brighter crest line on each rib, ledges with snow tops.
  Where the light must carry the form, work it out in the source and give the cloud `ambient` 1 and no `light`.
- **Far planes recede**: a body only a little off the sky in each light (by day lighter than the near snow and
  stone), sparser letters (`^` on the crest, `_` on snow, `.` on bare rock), colder and fainter inks, and a crest that
  rises and falls over 6 to 12 cells, written on the sky's own ground. In near tones and with notches of 2 or 3 cells
  the fells read as a wall right behind the roof.
- **Fray toward the text by tone, not by dropping cells.** Cells dropped at the edge read as torn dark squares on a
  day sky. A veil of soft free dots in the sky's ink over the edge, after the clouds in the stack, fades it.
- **Dusk is its own light**: the afterglow on the faces turned to it (rose on lit snow and stone) and the shade cold.
  Without it dusk reads as night with a warm hem.

**The stack.**
- **Light behind, light before.** An aurora, a sky's wash and a far mist stand before the clouds in characters in the
  stack, so the written hides them and the ridge and the roof cut the aurora softly; smoke, snow's glitter and a low
  near mist stand after them and lie over.

**What the engine does not do yet.** Limits the probes and the hut met; a theme works within them, and none of the ways
round them is a model:
- The flash check refuses dense fast falling particles: a fall of 6 000 grains at 200 pt a second failed, and the
  quarter that passed looked thin. Rushing water cannot yet be dense.
- The free marks' area counts a lens as its size squared however thin, so strokes across cells as free marks (needles,
  blades of grass) run out at a few thousand.
- Free marks follow neither the camera's motion nor the gather: on a swaying camera a mist stands still while the fells
  move under it. Soft light can bear it; strokes laid over a cloud slide off it.
- A cloud is a still: grass and leaves do not stir.
- A letter's weight is fixed: a `|` is about a fifth of its cell wide, the references' about a third.
- 32 materials: kinds times directions fill them, and soft areas then band.

## Drawing in tone

- **One drawing language.** In a theme drawn in dots, a face drawn flat reads as a second picture laid over the first:
  the crystal's faces looked cut out until each got a ramp of its own in dither and a dithered lit edge.
- **A cloud of points is added to, never moved.** A form that grows (the crystal's druse) places new points and
  leaves the old ones where they stand, so every step is a whole form; points that slide read as a swarm.
- **Size is judged at the window's size.** The crystal sat small and low and only the whole 960 x 600 frame showed it;
  a form must read at every angle it turns through (a new day's seed: 25 pt at each) and a fine stroke, such as frost
  needles, at the frame's size and not in a crop.
- **A figure reads by contrast and form, not by size.** The crystal's man was lifted by lighter clothes and a lit
  edge, not made larger.
- **Light goes through the dots.** A source lights the tone of what it reaches (`takes`); a second drawn light beside
  it reads as another source.
- **Worry stays out of the window.** The tarn's and the crystal's wait and urgency never became bars, stripes or a
  flaring edge: hard red strips read as an alarm. The red goes into the source's own halo, and a wait is a slowing.
- **Count the caps while drawing.** The crystal filled 32 surfaces, a 24-deep stack and a file near 6 MiB; give each
  form the fewest surfaces it can do with.

## Learned in Sea Railway

- **The first theme built straight through with the studio's tools** (Sea Railway's write-up, 2026-11-18): two judges
  and two rounds each were enough for 19 of 20 lines; every fault a judge or reviewer found that an `expect` could
  hold got one, seen red, before it was fixed. Write the friction with the tools as it comes, in a file of its own
  beside the theme, to send to cozydev's maker for the pass that fixes them.

## Learned in Lagoon

- **Sixteen tasks straight through, two judges, two rounds each** (Lagoon's write-up, 2026-11-21): what still failed
  after the rounds was all the engine's or a new pose, so the end's list was short and named its fix.
- **A fix in a round can regress what it fixed** (the crown lines no longer met): read the fix's own diff again
  before the round is closed.

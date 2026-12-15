# The process

A first theme takes the small way in `SKILL.md` ("Your first theme"): the skeleton, a subject in the strip, the
alarm, rounds in the studio window, then My Themes. This process begins where that one ends: for a theme at Lighthouse's
level, chosen from visions, or a small theme that is to grow into one.

How a theme comes to be, as plan 5 made Lighthouse (Tasks 20–25), written as steps any theme can follow. solar-clawd's
theme process is where it comes from. "The person whose theme it is" is whoever you make the theme with; cozydev's owner, who
made Lighthouse, is quoted where those words are why a step is there. A change to a theme runs the same steps at its own size: the frames that show the part to change, taken
first as "before"; reads-as lines for what is new; before and after side by side.

solar-clawd's process has two checkpoints, after the rough shapes and after the details; plan 5 put one before
them, where the owner chose among rough alternatives, so Lighthouse had three (A, B and C, below), with a look at the lantern
top in detail between B and C. Since the forest theme (2026-11-14) that first checkpoint is chosen from detailed
visions, not rough alternatives (`visions.md`). Taste is decided with the person whose theme it is, at the
checkpoints. Everything a script can check is checked by the script before they see it. Record what they say
verbatim in the theme's design, marked with their name in brackets as cozydev's designs mark the owner's ([the owner]),
in the order they said it; your own choices are marked as yours ([mitt] in cozydev's), and what comes from a
reference names its source.

## 1. The vision and the reads-as list

- **Their words first**, quoted as they said them, not tidied up: what the theme is, how it should feel, what it is not.
  For Lighthouse: "försöka att undvika någon typ av teleport", and that it should look like solar-clawd's, not pixel art.
- **The references**: their pictures, a reference theme, earlier renders. When something is hard to say (an angle, a
  light, a mood), a reference says it better.
- **The vision**, a paragraph in your words from theirs, and **what it is not**.
- **The reads-as list**: each thing in the picture and what it must read as at a glance, grouped as the whole
  picture, then place by place, then evening and night. Mark a handful **bearing**: one that fails fails the theme.
  Lighthouse's had 24 lines, 13 of them bearing ("the top is a working lantern: a gallery to stand on, glass with
  astragals, a roof and a spire; not a pot, a hat or a lump").
- The design goes in a file of its own beside the themes, `designs/<date>-<name>-design.md`, in the language of the
  person whose theme it is.

## 2. The visions, and the big choices

- **A new theme's direction is chosen from two or three visions**: different ideas for the theme, each drawn at
  Lighthouse's level of detail inside the strip right of the text, shown by day, at dusk with the lantern lit and at night,
  in motion, with the terminal's text over them, on one page. `visions.md` is the standard they are held to and says
  how they are made (the kit, the script and the page in `sketch/`), the review each passes before the person whose
  theme it is sees it, and
  how several are drawn at once. The forest theme's first round filled the whole
  window with scenery, and the owner sent all three back.
- **The big choices inside the chosen vision**: the scenery's size against the man, where it stands in the strip
  (lighthouse: its middle 115 pt from the right edge), the horizon, how light it may be beside the text, and any design
  with real alternatives (Lighthouse's lantern top: four designs).
- Draw each such choice as **two to four alternatives side by side**, from small throwaway themes baked with
  `cozy.js` outside `Themes/` (in a folder such as `sketches/<date>-<theme>/`), shot at real size and at 2 px a point, by
  day and at dusk with the lantern lit. Say each one's cost against the caps (shapes a plate, layers) and what
  `check` says of it.
- Give your recommendation under each, with its reason.
- Ask what the format lacks for the design (Lighthouse's: a lamp the beam lights, a place for the ground's events, a
  condition for the lit lantern) and list it as questions. For a theme of cozydev's own, an engine or format change comes
  first, on its own, in cozydev's repository, test-first through the whole chain (reader, validation, `cozy.js`,
  check, engine); for a theme of your own, take the nearest form the format gives and say what it lacks (`build.md`,
  "Where the work stops").

**Checkpoint 1 (Lighthouse's A): the person whose theme it is chooses.** Show the visions on their page, opened in their
browser. For the one they pick, write the reads-as list (step 1) and show the alternatives for the choices inside it.
Their choices go into the design, marked with their name, and the design is kept.

## 3. The build, from the chosen vision

- **A theme chosen from a vision is built from the vision's own source, and the picture they chose holds.** The first
  task moves the sketch's source into `Themes/<name>/` and shows with `diff` that no region differs; what the build
  adds is the places, the ways, the routine, the alarm and the theme's own life. From there every task of the plan
  names the regions it may change (`diff --inside`), and a `diff` against the scene before it is empty outside them.
  A detail round corrects what is wrong or missing (a `check` finding, a reads-as line that fails, a thing the man's
  poses need at another height); it does not improve what already reads. Whatever changes something the person
  whose theme it is has seen is shown before and after at the next checkpoint, and a thing taken out for a later pass is said there too.
  [the owner, 2026-11-14, of Deepwood: "låter bra, kör på det, kanske också borde läggas till som best practice?"]
- **`build.md` has the build**: the order of its tasks (the move, the cost, the places, the ways, checkpoint B, the
  detail, the theme's own life, the weather and the references, checkpoint C), what every task carries, what
  holds the theme, who does what, where the work stops for the person whose theme it is and how the cost is measured
  on the way. Write the plan from it. The 16 layers are planned back to front in the plan, and a count of frames, places and shapes kept from
  the move on.
- What cozydev's own doings need of the theme, all optional (`vocabulary.md`): a place where he drinks his tea
  (with room for him and a seat 3 tall), the ground his garden of mushrooms grows on
  (at most 56 long and 48 in rise) and a place beside it where he stands to conjure the mushrooms that wait, facing
  the garden (`t.spots`), and up to 8 lines where the rain lands hard and splashes (`lands` on the weather layer).
  He sits, packs, yawns and conjures in poses of his own (`sit`, `pack`, `yawn`, `conjure`) with the book, the cup
  and the jar drawn into them, and the sparks of his conjuring are cozydev's, so the theme draws only the
  furniture. The way to the garden is ground like any other: measure it first (`perspective.md`).
  For a rail spot (`spots.rail`, where he drinks his tea standing) the theme draws a railing 6 tall in front of him,
  so that whatever rests on it lies in the rows over its top rail, and a table behind him: its top 10 over the floor
  and its middle about 16 pt in front of his middle at `spots.tea`. The pot stands on it, 3 wide with its spout
  toward him, as an item with `when: ["not-pouring"]`, so that it leaves the table while it is in his hand.
- Bake, check and cost after each part. Give each part a moment in `moments.json` (`eyes.md`), and look at it with
  `look` (the whole frame first) and, for what moves, `clip`.
- **Look in the live app, not only in the tool's pictures.** Start the studio's window with `cozydev-theme app start
  Themes/<name>` (it bakes into the app's own state folder, so run it again after each change, and `app stop` when
  done; `reading/theme-tools.md` has `watch` and the live preview, with which every save shows within about a
  second), and put it in the same moments with `cozydev-theme stage Themes/<name> <moment>`, which holds the app to
  the moment's `expect` and with `--compare` says where the app and the tool's run differ. Between stagings, drive it
  by hand with `remote at 16:30`, `remote signal asking`, `remote weather 95 22`, `remote event <kind>`, `remote speed
  1800`, and for a glyph theme `remote number <name> <value|off>` (pins one of `waited`, `worked`, `activity`,
  `weekday` and the moon's four numbers, or gives it back) and `remote fire <event>` (`meteor`, `newDay` or the
  theme's own), the same words a moment's step takes (`{"at": 0, "do": "number moonlight 1"}`); a picture you find there is kept for the tool with `moment save`. For drawing round after round, the live
  preview is quicker: `cozydev-theme watch Themes/<name>` in one terminal bakes at every save, and the installed app
  started from another with `COZYDEV_DEV=1 COZYDEV_STATE_DIR=$(mktemp -d) COZYDEV_THEME=$PWD/Themes/<name>/<name>.scene.json
  <the app>/Contents/MacOS/cozydev` shows each save within about a second; the state folder of its own keeps it off
  the person's own cozydev, whose saved tabs and session it would otherwise open and write over.

**Checkpoint 2 (Lighthouse's B): is this the picture they meant?** Day and evening frames beside the sketch or reference at
the same size, and the real app by day and in the evening. Only the masses, the light and dark and where things stand
count here. A no now costs an hour; after the details it costs a day. At Lighthouse's checkpoint B the owner changed the
size ("jag vill helst ha fyren exakt samma storlek som solar-clawd"), the horizon, and the sky's softness, all of
which only the app showed him.

## 4. Detail, round by round

- After checkpoint B, in the order `build.md` gives: the reads-as lines that fail and what the person whose theme it is said at B, then
  the theme's own life one thing a task (Lighthouse's catch and grill; Deepwood's owl, squirrel and woodpile), then the
  weather and the night.
- **After each round**: bake, `check` clean (it holds every moment to its `expect`), `cost` within budget, the
  touched moments measured with `measure` and looked at with `look`, and staged in the live app with `stage`. A change
  is held against the scene before it with `diff --inside` where the change was meant.
- **Look at motion every round** with `clip`: walks, flipbooks, tracks, what blinks at night, a day at `speed 1800`
  in the moment. What only moves wrong is found only in motion (`mistakes.md`), and a fault found gets an `expect`.
- Stop and show the person whose theme it is a part whose look is a matter of taste before going on (Lighthouse's lantern
  top was shown in detail by day, at dusk asking and at night done, cropped at 2 × beside its earlier forms). Their
  answer can move the work: "gubben är fast i fängelset" moved the man outside the glass.
- When a cap or a rule stands in the way, stop and say so with the options and what each costs; do not raise a cap
  or bend a rule yourself.

## 5. The whole sheet, check and cost

- `cozydev-theme sheet Themes/<name> --out <folder>`: every fixed moment and every event at 25, 50 and 90 %.
- `check` clean (warnings named), `cost` at 960 × 600 against Lighthouse's baseline and at full screen (the 1-pt grid),
  with the storm and the busiest events forced; the budgets against the caps. The rain falls only right of the
  text, so the runs with rain carry `--text-right` (720 at 960 × 600, 1010 at full screen), as the app shows it.
- Text over the world: `shot --text` by day, at dusk with the lantern lit and at night.

## 6. The judge

A fresh agent that was not there while you drew, given the packet `cozydev-theme review Themes/<name> --out
<folder>` writes (the moments with their reads-as lines, what held of their `expect`, the measures' findings, the
pictures and the checklist; `PACKET.md` and the pictures, not `review.json`, as `eyes.md` says), with the sheet, the
design with the words of the person whose theme it is, the references, and `check`'s and `cost`'s output; never your own opinion of it. It
describes each picture before it judges. It answers for each
of the 13 lines whether it holds, with the frames it looked at, then "does it read as what it is?" for each part,
then the corrections it wants, heaviest first. It is told which decisions are settled and not to re-litigate them.

## 7. At most two rounds of corrections

- The judge's corrections, in order of weight, each with **before and after** frames side by side (or clips, for
  motion), then judged again by a fresh judge.
- At most two rounds. What is still wrong after the second goes to the person whose theme it is, not into a third.
- The judge after the last round need not judge everything again: given the corrections and their before and after,
  it says for each whether it landed, partly or not, and what it broke, with ticks (the skis pass's fourth judge, about
  half of a full judge's time). Its open lines go to the top of their list.
- A judge may mock a redraw before it asks for one. The skis pass's first judge drew three versions of the skis
  pointing at you and saw that none stopped them reading as legs, so it asked for the skis to be turned instead of a
  round spent on the drawing.
- A round with corrections in different places (the ride's course and the picker, the drawings and the script) may
  be built by one builder after another, each with its own before and after; the next judge sees both.
- Lighthouse's rounds: round 1 took on nine findings (among them the doc at 97 % of its cap, the sheet forcing events
  without their weather, the man not blown out past the railing in a gust, the board drifting off him, the key line
  on the saucer, the door's ink); round 2 found one more (him walking on water in the surf) and the board was made to follow him.

## 8. Checkpoint 3 (Lighthouse's C): the person whose theme it is sees it

A page from `cozydev-theme page <spec.json> --out <folder>`, which opens in their browser: the variants or the
corrections' before and after as columns, the moments as rows, with the contact sheet and the judges' verdicts beside
it. Variants are columns with `"values"` beside a baseline; a row can ask its own question with text options, and
each row carries your proposal. They pick a row's option, write a note, click a thing in a still to name it (a second
click goes behind it), flip a still between columns with `f`, and paste one answer from "Kopiera svaret": the page's
checksum, their picks, notes and references, and the rows they left. Read the answer's `unanswered` before you build, and
ask in the chat about what it does not say; the page collects the picks, the chat carries the rest. The labels
(A1, B3) name pictures, not what they answer with. Then the **real app** at day, dusk and night as a
walkthrough by `stage`: you stage each moment in turn (a set like Lighthouse's `tour`), and a caption in the window names
the moment and what is forced, so they can tell the demo from the scene. The owner asked "vad ska jag skriva, och
i vilken ordning?"; with `stage` they type nothing.
Write their answer into the design, marked with their name; what they reject is corrected in this step and shown to
them again.
A ride or anything that lasts longer than a page's moving PNG (30 s) they see whole in the app: at the skis pass's
stop the owner asked "Är det inte lättare att visa i cozydev appen?", and after the run staged there, "ser bra ut!". Stage
the long things first and keep the page for the parts close and the before and after.
At Lighthouse's checkpoint C, nearly everything the owner found was motion: two rods, a distracting flash, a wave at a low frame
rate, stepped twinkles, colours drifting apart at speed.

## 9. After

The theme's baked scene file is kept with its sources, and its reference frames (`cozydev-theme reference
Themes/<name> --record`, a few moments in `reference/moments.json`) with them, so that `cozydev-theme reference`
holds the look from then on. `cozydev-theme export Themes/<name> --add` hands the theme to cozydev, which asks before
it adds it under My Themes. What the theme taught is written down beside it, a stumble and a missing step a line each,
in the same file as the friction with the tools (`build.md`, "Learned in Sea Railway"): the skill in a work folder is
cozydev's, written anew when cozydev is.

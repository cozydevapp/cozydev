# The mistakes

What went wrong while Lighthouse was drawn in plan 5 (2026-11-05 to 11-07), what goes wrong in themes generally, and how
each was found. Read it before you draw, not after. Where cozydev's owner, who made the first five themes, said it, the words are quoted, marked [the owner].
Sources: Lighthouse's design (2026-11-05), plan 5's ledger and task reports (local only), solar-clawd's theme guide
(§ "Animating in fyr's style", § "What goes wrong") and the `visual` project's authoring guide ("The twelve ways a
plate fails").

## The lesson under all the others

**Much of what the owner found was motion, or the live app, and much of the rest the agents had already seen.** At
plan 5's checkpoint C five of his six finds were motion or the live app: two rods when he fished, a night lightning
that lit nearly the whole sky, a wave at 3 frames a second, stars that twinkled in steps, and colours that drifted
apart when the day ran fast; at checkpoint B before it, clouds that moved choppily. None of them shows in a still.
Over all the passes it is 14 of his 32, and 18 show in one still frame; for 15 of the 32 the agents had the picture
already, and 3 more were one command away (the studio's research of 2026-11-11, its project evidence). So the eyes
are half of it, and how a picture is read is the other half (`eyes.md`). A still at 1× hides even more. So:

- Look at the theme at 2 PNG pixels a point (what `shot` and `sheet` write, a pixel per Retina pixel): open the PNG
  at full size, and crop what matters.
- Look at it moving. `clip` gives a moment's ticks as numbered sheets and a slice, and `measure` its steps, jumps and
  rates (`eyes.md`); `shot --time` at a few scene seconds a tick apart (1/24 s) gives a sequence; in cozydev's repository
  `compare --frames 48 --fps 24` measures motion where a reference exists; the app with `COZYDEV_DEV=1` and `remote`
  shows it live (see `reading/theme-tools.md`). "It stands still in a quarter of the frames" was the number that showed the clouds were
  choppy.
- Measure where you can: luma steps from frame to frame, how often a pixel changes, the share of the sky a flash
  lights, against the reference.
- Ask the person whose theme it is to look at the live app at each checkpoint, with a list of moments to try.

## Composing for the window

What went wrong in the forest theme's visions (2026-11-14), before any detail was at fault.

- **A map from above with a small house.** A garden drawn with the horizon at 0.38, all its ground gravel and its
  buildings 60 tall read as a plan. A lower horizon (0.32), the buildings a third taller, grass for a floor and a
  tree over the roof made it a place one stands in. The home is the tallest thing but what grows over it.
- **Scenery under the text.** Three visions were composed over the whole window: a glade, a canopy across the top,
  ridges from edge to edge. "Som i fyr så har vi bara en viss mängd plats för själva huvudtemat … där texten skrivs
  så lämnar man plats åt text" [the owner]. The app's text ends 240 pt before the right edge of a window 960 wide, and
  the theme's subject stands in that strip (`visions.md`). Open Lighthouse in the app, or a screenshot of it, before
  composing anything.
- **The text checked with `shot --text` alone.** It lays its paragraphs across the whole window, so every vision
  looked as if the text ran over the scenery by design. The visions' page lays the text where the app does.
- **A dissolve as a rectangle of dots.** Ground that faded level toward the text over 350 pt was a dotted box
  under the text with a visible end. It now ends at a slanted edge of its own with a fringe 80 pt wide (`landEdge`,
  `fadePoly`).
- **Ground as a striped lawn.** Mounds with a lit rim from edge to edge are stripes. Light the crests in lenses
  here and there, let the lines between mounds wander by more than their spacing, and stand hummocks on them.
- **A fade in bands.** Five tones from a ridge's crown to the mist showed as five steps. A palette may hold 31
  inks and there may be 32 palettes: give each rank its own palette and a dozen tones.
- **A gap between two ranks.** Where a far rank's plate ended above the next one's lowest valley, the sky showed
  through, orange at dusk. Let each rank's body reach down to the next one's solid part.
- **A key plate over a window's hole.** The key's copy of a whole wall, drawn first, filled the hole the lamp
  shines through, and the window stayed dark while Claude asked. A wall with a hole gets its key only where it shows.
- **A plate past 256 shapes.** Ferns, tufts and hummocks over a whole ground fill a plate at once: give them
  plates of their own, and draw a tuft as one shape.
- **A wide thing in two plates with a seam.** Plates anchored from different edges meet at a place that moves with
  the window. Anchor both `fromRight` (the second at 2048) and draw both from one function of x.
- **A thing that ends at its plate's top.** Shafts of light drawn to the top of a window 600 tall ended in a flat
  block at full screen, where 687 rows show over the horizon.
- **Cost measured while frames were being shot.** The numbers rose with the load. Measure when nothing else of
  yours runs.

## Drawing on the grid

- **A place in the wrong spot.** A place is the man's **left edge** and **his feet's row**, not his middle: a place
  meant for the middle of a room 24 wide is 12 left of its middle. Places lie on whole multiples of
  `SceneGrid.manScale`; it is 1 now (he is 24 × 16 pt), but it was 2 until Checkpoint B, and plan 6 may change it
  again, so do not lean on its value: work places out from the scenery and round them to `COZY_MAN_GRID`.
- **The man's feet off the ground.** The surface he stands on must be the row of his place. Work out both from one
  number (Lighthouse: `FYR.DECK`, the deck's walking surface, is used by the plate and by the places).
- **y the wrong way.** Places and anchors count y up from the horizon; inside a plate y runs down. An item's box
  hangs from its anchor by its top left, so a plate standing on the horizon has anchor y = its height.
- **A line thinner than a pixel.** `line` takes 1...64; thinner is refused. Even at 1, a diagonal line is a band of
  partly covered pixels.
- **A line's round ends.** A line's ends grow by half its width, and the box must hold them: `line(8, 0, 8, 2, 1, i)`
  in a box whose top is 0 is refused. Start it at 0.5.
- **Thin diagonals close together.** Two slanted 1-pt strokes a pixel apart leave a band where every pixel is partly
  covered, and `check` M2 fails it (top C's crosses in its railing, Checkpoint A). Keep 1-pt lines plumb or level on
  the grid, or far apart, and let a key plate's copy follow straight edges only.
- **Fields thinner than a pixel, side by side.** Rows of fields that narrow toward a vanishing point shared their
  antialiased edges, and where each was under a pixel wide no pixel was ever fully covered: 171 of them in one plate
  (`check` M2, which counts every pixel a plate leaves partly covered, not only thin diagonals). Lay a solid band of
  one ink under such rows first.
- **Toning by stacking near-identical inks.** Many shapes in inks a hair apart, laid over each other, make muddy
  edges, waste the 256 shapes a plate and the 31 colours a palette, and still band. Tone with a screen
  (`cozy.screen` with a ramp), or with runs of whole columns or rows, each run one opaque ink (below).
- **A halftone where a smooth tone was wanted.** On the 1-pt grid a fine screen reads as a coarse checker or a net
  beside solar-clawd, which draws at device pixels: Lighthouse's tower and rocks were a halftone and read as "a coarse
  checker" [the owner, Task 22]. They are now cut into runs of whole pixel columns (rows for the rocks), each run one
  of eight opaque inks from lit to shade, meeting on whole pixels so no seam shows (`printToned` in
  `Themes/lighthouse/lighthouse.js`). The top kept its halftone. Lighthouse's screens have a pitch of 3 to 4 (solar-clawd's max(3, 0.24 u));
  3 is the finest the reader takes, and a turned screen lands its dots at odd offsets on the grid and speckles, so
  look at every screen at 2 px a point.
- **Small things read as tags.** At 1 pt a pixel, a fish 6 pt long is a few pixels and reads as a label, not a fish
  (Lighthouse's fish, open for Checkpoint D). Draw small things larger than feels right, from a few clear pieces, and look
  at them at 2 px a point.
- **Ground that stops short.** Under the horizon the sky's gradient goes on to the window's bottom; only the
  engine's sea strip, at the right, is water. A land theme lays its own ground, and one plate (1024 at most) does not
  cover a 1512-pt full screen: lay two, one from each edge, overlapping. A wide even fill there reads as a striped
  floor (the trial's weak spot): give it what the eye expects of ground, a path, a field's edge, a darker foreground.
- **A thing that recedes drawn as a level profile.** The jetty from Lighthouse's rock to its islet was drawn twice as a
  level deck seen from the side, and `check` passed both: "perspektivet är fortfarande fel" [the owner, 2026-11-11].
  The islet lies lower in the picture, so nearer, and what joins the two runs down the picture and shows its top.
  Measure the contact rows before drawing anything that touches the ground or the water (`perspective.md`).
- **A moving thing drawn as a plate.** Plates stand still: they take no track and no count. What moves, plays or
  boils is a flipbook in a sprites layer.
- **A drawing left outside its box.** Every shape stays inside its plate or frame (the reader refuses it). Make a
  flipbook's box as large as the motion it draws (Lighthouse's UFO glides in inside a box 1024 tall).

## Light and colour

- **Alpha on theme colours.** Theme inks are opaque; only the engine fades by alpha: its light, and toward the text's
  edge the rain and a sprites item that says `fade`, drawn there by the engine as the rain is. A fade in a theme is a
  screen's dots growing and shrinking, or a run of opaque inks, never a half-transparent ink; a thing that should
  dissolve toward the text asks the engine with `fade`.
- **Night as bright as day.** A palette with one stop never darkens. Give every palette night stops, and make the
  night inks darker than the sky at the darkest winter night (`check` R2 warns for any plate lighter than the sky
  beside it; Lighthouse's first night silhouettes warned for every plate). Lighthouse darkens its inks by 1 − 0.6 × the night, as
  solar-clawd does, at the elevations in `INK_ELEVATIONS` (`Themes/lighthouse/sky.js`).
- **A lantern that does not read in a still.** A standing beam's flash is small; without a beam `lamp` over the
  lantern's glass, asking, done and urgent differ in no pixels and `check` A1 fails. The lamp is the glass, lit in
  the alarm's colour, whichever way the beam points. A plate cannot know the lantern is lit; `when: "not-lit"` on the
  dark glass lets the lamp show through.
- **A lantern on his cap.** Hung so that its frame's foot met the top of his cap, the lit lantern read as a hat. He
  is 22 tall and raises his arms beside his cap, his hands 3 pt outside his box on each side; leave 3 pixels or more
  between the frame and him, over his cap or beside his hand, and look at him there at five times the size
  (`shoot.sh review` cuts `lamp.png`).
- **The sun behind the lamp.** At the dusk hour the engine's sun set right behind a stern lantern, and its orange
  glow was taken for the lantern's. The sun's arc runs from 0.56 to 0.95 of the window's width, so it sets inside
  the strip, on one thing at 960 and on another in a full screen. Hang the lamp at the strip's other end, or shoot
  with `DUSK_AT`; one agent turned its whole gondola round.
- **A path the night sky's colour.** Gravel given a night ink exactly as light as the sky read as holes in the
  ground. A floor is a little under the sky or a little over it, never the same.
- **A lamp too small for A1.** A1 wants about 200 scene pixels that differ between the states, and those are nearly
  all the lamp's **visible** pixels: a 12 × 10 window with a 2-pt cross over it showed 152 and failed (the theme trial,
  2026-11-07). Give the glass about 200 pixels that show past its bars (15 × 15, or more where bars cross it).
- **A lighthouse ray out of a window.** The beam layer's ray sweeps like a lighthouse's while Claude asks; a hut's
  window with the ray on shows a beam sweeping out of it (the theme trial). For anything that is not a lighthouse,
  give the beam layer `ray: false` and a lamp the size of the glass: it then glows steadily in the alarm's colour,
  and pulses once a second while urgent, so urgent still catches the corner of the eye (look at it live with
  `remote signal urgent`).
  The window is a hole in the house's plate (or a dark glass item `when: "not-lit"`), with the beam layer under the
  house's layer, so the lamp shows through the hole and the bars lie over it.
- **A glow drawn as dots that light one by one.** A theme's own halftone of light round a lamp or a cap, swelling
  dot by dot, reads as pixels coming out, not as light (Deepwood's sketches L2 and L3; the owner: "om det går att få
  ljuset så det inte är pixlar som kommer ut"). Ask the engine's `lights` layer for a glow: soft, added to what is
  under it, breathing slowly (vocabulary.md, Layers). Keep a theme's own dots for things that are dots, such as
  fireflies, and keep a light under the alarm's (`check` L1).
- **A light with no lit source.** Mountain Hut's soft lights round a lantern with dark glass, a candle, a string under
  the eave and a lamp on the lift read as "random grejer som bara lyser" [the owner]. What held is Deepwood's: the
  source is drawn lit, a plate of warm glass (two inks, a core and its rim) with `when: ["not-day", "not-asleep"]`,
  and the engine's soft light sits on it, with a wider and fainter one where it falls on the floor and the snow under
  it. "Kolla hur vi gjorde med ljuset i djupet, där ljusen kommer från fönstret" [the owner]. A light whose source is
  not drawn lit is not drawn.
- **Cozy light comes at sunset.** `dark` is the night's share over 0.6, an hour and more after the sun is down; the
  evening's lights take `not-day` ("lite mer mysbelysning på kvällen och natten"; the window lit from sunset, "Som
  nu" [the owner]).
- **A window dark but for the alarm.** Mountain Hut's design kept the big window for the alarm alone; the owner chose
  it lit warm in the evening, like Deepwood's panes, with `not-lit` on the warm glass so the alarm's lamp takes over
  while Claude asks and stays the brightest light (`check` L1).
- **A flash that lights the whole sky.** Lighthouse's lightning lit 99.9 % of the sky where solar-clawd's lights 35 %, in
  the columns that carry rain; the owner found it distracting and then wanted none (`weather: {lightning: false}`).
  Measure anything bright against the reference: how often, how long, how much of the sky.
- **Halftone dots over the moon.** Far ranks that dissolve in a screen toward the text stood in front of the moon,
  and its disc showed through them as dots (Deepwood). What held: the moon's layer after the ranks', and night copies of
  the ranks in front of it with a screen of their own on the ranks' grid, solid where the rank is solid and gone
  sooner. Look at the moon at several hours (02, 04, 23): where whole trees met dissolving ones the first try left a
  white shard of moon at four in the night. It changes the layers' order, which is for the person whose theme it is to accept.
- **Text over the world.** Nobody looked at the text over Lighthouse's frames until the first judge asked. Shoot `--text` by
  day, at dusk with the lantern lit and at night. It lays four paragraphs from the top: cozydev's foreground
  `#f4f1ea`, Claude Code's grey `#999999`, a dim `#505050`, and the foreground again. The two foreground paragraphs
  must read over everything, the scenery too (R1 holds them to 4.9:1); the grey should read (R1 warns where it does
  not, as it does for every theme so far); the dim one shows how faint text fares and is held to no ratio: it is
  expected to sink into dark scenery, and that is no finding.

## Motion

Lighthouse's rules, from solar-clawd's THEME-GUIDE, as they hold in cozydev:

- **A bounded step a frame; only a pose jumps.** On the ground a thing moves at most a scene pixel a tick, and the
  ground under him always does (the reader refuses a track faster than 24 a second, and `check` M1 and M8 run it).
  Give every part of a motion a length that keeps it under that. In the air on a ride (`t.carve`'s `fly`, his
  height over the ground on the ride's keys) his drawn row may move as a fall does, at most 6 a tick, and the ground
  under him falls away only on the tick he leaves an edge, by at most 96 in a ride, and never changes where he lands;
  a flipbook on a track still moves a pixel a tick. Any other motion
  too fast for a track goes into a flipbook's drawings (Lighthouse's dolphin leap, 47 pt a second).
- **He never teleports.** Out of sight is a door, a hidden edge or a hidden step, nothing else; a hidden step waits
  until he is at rest. "Försöka att undvika någon typ av teleport" [the owner].
- **Whole pixels.** Draw a moving thing's drawings at whole-pixel offsets, or keep the drawing still and move it with
  a track; a shape whose edge slides by fractions shimmers.
- **Now and then is a slot.** Events come in seeded slots (`t.schedule`, `variants`), so every frame of one agrees.
- **A fade is dots, not alpha.** Storm things grow in by their count (`stormAmount`), never by alpha.
- **Still things stay still.** A plates layer is identical tick to tick (`check` M3); no screen crawls over it.
- **What boils boils at a held rate**, 4–12 a second (`check` M4 fails `boil` outside it).
- **Things fall; machines ease.** A thing dropped falls on a parabola; a machine eases in and out.
- **Nothing pops past what stands in front.** Hide him behind something with a door or an edge that sweeps, never in
  a frame.
- **Loops side by side differ** (`check` M5): flipbooks and tracks in one layer get different lengths.

How a motion is drawn, so that nothing steps that should sweep:

- **What travels is drawn at the scene's rate, 24 a second.** A rod that sweeps, a thing that flies, falls or is
  swung, a line that is cast or reeled in: whatever changes place in the scene changes it every tick. Drawn at 8 or
  12 a second it stands still for two or three ticks and then jumps, and the eye sees the steps, from the text too.
- **What goes slowly rides a track; what goes faster is frames.** A thing that moves at most a scene pixel a tick may
  keep one drawing and ride a track, which costs no frames and moves it every tick. What moves faster is drawn in a
  flipbook's frames at 24 a second, as the rule about a track's speed above already says. The one exception is the
  man in the air on a ride, whose height may change as a fall does while the ground under him keeps to a pixel a
  tick.
- **A low rate is for what ticks in place.** A flame, a flicker, a wave that boils, a twinkle: what changes where it stands, and does not cross the scene, may play at 4 to 12 a second (and a boil must,
  M4). A thing that travels and also changes as it goes (a bird's wings over its flight) is drawn at 24, and its
  wings may keep one drawing for a few of those frames.
- **A thing never changes place between two frames.** A thing he sets down is drawn being set down, and one he takes
  up is drawn being taken; a prop that is in his hands on one tick and against the post on the next has teleported,
  however short the gap. Hand it over from his frames' own pixels (`cozy.manPoint`), so the two drawings meet.

What the eye sees from the text (the research round of 2026-11-21, track 11, as its review left it):

- **The strip is seen from the side.** Its middle lies 8–11° from the text's middle at 960 × 600 and 12–17° at full
  screen. There a detail blurs into texture, a halftone or a single pixel costs no calm, but a change still shows:
  a blink, a boil or a twinkle in steps is seen from the text.
- **The sudden and the rare catch.** A thing that appears on a tick catches (`appears`, `item-pop`), and so does a
  local jump in light on a thing already there; a change of colour with no jump in light catches weakly. Lagoon's wet
  sand (ΔE 5–10 over a patch, read as a flash, unseen by `--pops`) and the crab's two eye pixels on dry sand are the
  same finding from this side. Where the line lies in ΔE a tick no source says.

What went wrong in motion in lighthouse:

- **Choppy clouds** (Checkpoint B): they moved by whole points, two device pixels every half to one and a half
  seconds. Found by the owner in the app beside solar-clawd in Ghostty, measured by `compare` as stalls in a quarter of
  the frames. The engine now moves them by fractions of a point every tick.
- **Stars that twinkled in steps** (Checkpoint C, "väldigt hackigt" [the owner]): the stars' layer had cadence 24, so
  its smooth twinkle was drawn once a second. A layer's cadence caps how often what it draws can change: a flipbook at
  fps f needs a layer of cadence ≤ 24 / f, and a thing that should change smoothly needs cadence 1.
- **A wave at 3 frames a second** (Checkpoint C): the surf's wave rose 38 pt in nine jumps. It now plays 24 a second
  through 38 drawings, one per whole point of height, stored once and replayed.
- **The lantern's glint boiled at random six times a second**, where solar-clawd's drifts smoothly; it now drifts a
  point at a time at 24 a second.
- **A thing that should change and does not.** A cadence-0 layer was once never looked at again after its first
  draw, so the laid rod stayed while he held his own (two rods) and the tower's colours froze through dusk. The engine
  now checks on-change layers every frame, but the symptom is worth knowing: if something stays when it should change,
  suspect the layer's cadence first.
- **Colours drifting apart under `remote speed`.** At speed 1800, layers at cadence 240 were drawn every 10 s of
  wall clock, five hours of the sped-up day. The engine now keeps cadences to the day; if layers disagree in a
  fast day, suspect that again.
- **A creature round a trunk cut on the wrong side.** The squirrel's drawings kept what lay on the trunk's face and
  cut what stood out past its edge, so it went into thin air: "det ser ut som han clippar när han försvinnar bakom
  träder och fram igen" [the owner]. On the far side of a round trunk a body is hidden but for what sticks out past the
  edge; then it lies in profile on the edge; then it is on the near face. Cut away the trunk's side while it is behind,
  and nothing once it is round.
- **A climber with its back to the bark.** Drawn with its back always on one side of its heading, the squirrel ran
  down with its feet in the air: "hans kropp är vänd åt fel håll" [the owner]. Going up or down, its back and tail are
  outward and its feet on the bark; in a turn it rolls over where it lies level.

- **A ride judged from stills passes and reads stiff in motion** (the skis pass). Each of four judges found something
  stiff in the run after rounds that stills had passed: a lean held 4 ticks a turn, a drawing that came back after one tick, an
  arm thrown out and taken back on a straight. Count what the eye sees moving (`measure`'s runs section counts it now):
  how many ticks each lean holds at each turn, how often a drawing changes, which drawings come back within a few ticks. Those counts became the pass's
  tests (`heLeansIntoEachGateAndNeverStandsUprightThroughATurn`, `heNeitherNodsNorStraightensForAMomentInATurn`), and
  the last look was the app.
- **A course with many points per turn makes straights.** A curve through three or four points a gate is straight
  beside each cross and bends only at the corners, so the lean lands on the corners and he stands upright through
  the turn. One point a gate, beside it.
- **A measure normalised to the whole ride moves every turn.** `t.carve`'s lean is scaled to the ride's tightest
  bend: rounding the crest's lip made the lip the tightest, and every gate lost its deepest lean. After any change to
  a course, count every turn again, not only the one you changed.
- **A table without the drawings the motion asks for.** With headings ±1 drawn only at lean ±2, a straight stretch at
  heading 1 flashed a deep lean for four ticks and a turn leaned the wrong way. Count which entries the picker wanted
  and did not find; add the missing pair rather than tune around it.
- **A thing hidden while its drawing still shows.** The lift's released rod, rising round the wheel, was hidden by
  the next script step half a second in, still opaque: taken away whole. Let a book end on an empty drawing it holds
  (`hold: true`) and hide its item at a step after that, and test the last tick it is shown draws nothing.

## The man and his things

- **A second copy of a thing.** He took his own rod while the laid rod stayed on the rocks: two rods [the owner,
  Checkpoint C]. A thing he picks up is two items, one `when: "not-at:fish"` where it lies and one `when: "at:fish"`
  in his hand; check every moment it can show (storm, catch, grill, an event that takes him) for exactly one.
- **Things he holds placed by hand.** The rod, the binoculars, the tongs and the z were first drawn round the
  placeholder and floated off him when he got his own shape. Place what he holds from `cozy.manPoint` (his hands and
  eyes for the pose and frame), not from offsets guessed against his box.
- **A stair in profile, run in the air.** On a stair drawn from the side, his place on the line through the steps'
  noses left one foot over air in every cell of the walk's sheet. What held: a low side wall on the stair, drawn in
  a layer before him, and a route that never passes in front of that wall afterwards.
- **Him behind glass.** At the lantern he stood inside the glazing: "ser lite ut som att gubben är fast i
  fängelset" [the owner, Task 22]. He now waits outside the lantern room on the gallery, the lit glass behind him.
- **A thing that should ride with him drifting off.** The surfboard stood at each spot only while he was there, so a
  quarter of the surf showed him walking on water (judge 2). `followsMan` keeps an item under him every frame;
  `byMan` puts it where he was as the step began, and leaves it there.
- **Him somewhere he cannot be.** "Always somewhere he can be: never in the air or in the water" was a bearing
  reads-as line. Look at every walk between script steps: he walks in his walk pose between places, whatever the
  step around it says.
- **Scripts that wait.** A step that names a place does not begin until he is there; a scheduled script lasts at most
  its event, and the alarm ends it. Time a script by his walks (`COZY_WALK_SPEED`, 12 pt a second).
- **An arm across his front.** A forearm along a railing in front of him vanishes against his dark face and reads
  as a nose. Put the elbow out past his outline, the hand on the rail.
- **A white mug at his face.** A light thing at eye height in front of his face reads as a third eye. Keep the mug
  outside the face's outline and bring it to the face's edge only in the sip.
- **What stands on a table at his chest is beside his head.** He is 23 wide and reaches short; a table top at his
  chest is level with his chin, and a pot on it rises past his cap's brim (at 11 over the floor it touches it, so
  10 is the most). Put the pot out on the far half of the top, past his hand, and draw it as the theme's own item.
- **A round arch against a straight clip.** A way's clip is a rectangle; a round arch is narrower at his cap's height
  than at its foot, so his cap's corner shows over the arch's shoulder. Move the clip's edge in to where the arch
  stands at his cap's height. (The klump is under his cap on every way now, `tucked` or not, so it no longer shows
  over the wall above; the first key still needs its room unless the way is `tucked`.)
- **A spot at the end of a floor.** A rail spot where his mug or hand reaches past the railing's end stands it in
  the air; one where he is still half behind a wall when a way gives him up shows part of him in one tick. Check
  both with drawn pixels at each spot, not boxes (Lighthouse's `hisMugIsOverTheRailingAtEverySpot` and
  `nothingOfHimPopsAtTheBalconysWall`).
- **Two rings side by side read as eyes.** A door's two handles at the same height make a face at real size, even
  apart and low. Look at the shut door at 2 px/pt before calling it done.
- **A walk through a root.** A walk edge is a straight line between two contact points; Deepwood's from the door to the
  shelter ran along the foot row across a root's raised toe, through it. Look at what each walk crosses in the whole
  frame, and route it by a place of its own in front of what is raised.
- **A way behind what he works at.** The plan's walks to Deepwood's chopping block ran behind it, so he was drawn over
  its top and the axe in it. He reaches a thing he stands before by a place behind it and then straight down to it.
- **A thing he uses and the same thing at rest drawn apart.** Mountain Hut's skis on his feet (his sheet) and at the
  wall (the theme's plate) differed: "Skidorna han använder och dem som är designade är också annorlunda? Jag gillar
  hur dem ser ut när dem ligger mot huset, men kanske att det måste vara dem som sitter på också?" [the owner]. Draw
  them as one design, and let the theme's thing at rest be his frame's own pixels (`HELD` in
  `Themes/mountain-hut/things.js`, copied from the frames where he takes and lays it), not a second drawing; pin each
  hand-over by comparing the window's pixels over the plate's box on the tick before and after it
  (`theSkisDoNotJumpWhenHisHandOrFootHandsThemOver`), and copy again whenever his sheet is baked again. The 35 × 30
  frame still makes the pair on his feet half as long as at the wall (13–15 against 28 px, judge 3 of the skis pass):
  decide in the design whether "one design" holds for the length.
- **A prop in his own colours.** Skis in his body's blue merged with his legs, and the ride read as a man gliding
  standing: "skidorna måste vara en annan färg så det inte clashar med hans ben" [the owner]. A thing under him or in
  his hand takes a colour he does not wear; the skis got a ramp of their own in his palette (red, indices 21–23, after
  the cap's five).
- **What lies under him at 22 pt.** Skis drawn as bars pointing at you read as two thick legs (three judges); skis
  lying across the snow under a figure that faces you read as a sled; skis over his lower body "sitter på hans kropp"
  [the owner]. What read best was a narrow parallel pair slanting forward from his boots to the snow, apart from his
  legs. The skis pass settled it: on his feet a bare pair, 2 px of red with a key under it and no line round it,
  turned by heading under a body that faces you; laid or held at the crest, down and across the slope, never straight
  at you, since there no drawing kept it from reading as legs (judge 1 mocked three and none did). Judge a new prop in
  the theme's own scene, in motion, not on the board.
- **Down a raised floor drawn in profile.** Mountain Hut's walks off the terrace went plumb down its face, about 20
  ticks a way with his boots on no surface (judge 2). A doorstep of two treads drawn as tops, the lower wider, held.
- **A floor that ends before its door.** The balcony's floor stopped 4 pt short of the balcony door, which then opened
  onto air. A door he goes through opens onto the floor he stands on.
- **A pose whose feet stand on another row.** The redrawn `ski` had his boots 9 rows up in its box while every other
  pose stands on the box's bottom row, so the step from carrying the pair to laying it down would have lifted him 9 pt
  (found by a check across poses, not within one). Every pose's feet are on the box's lowest row; what reaches under
  it (skis pointing at you) needs room in his overlay (`ManSprites.reachBelow`), and the bake refuses more.
- **Thin things drawn with his line.** Poles, the lift's rod and skis drawn as rig parts got his navy outline and read
  as limbs, as thick as his arm. A thin thing he holds is a pixel or two of its own ink with no line round it (the
  rig's one-pixel parts and its `bare` props); the line is for his body.
- **What he carries held out before him.** "armen han håller skidorna ska vara lite längre bak, ser lite konstigt ut
  just nu när armern håller skidorna med armen så långt fram" and "att han liksom kollar framåt med blicken"
  [the owner, the skis pass]. A thing carried under the arm is clamped at his side, the hand at or behind his middle,
  and he looks where he walks. A new pose he walks in has to be one of the poses whose eyes look ahead
  (`Director`'s gaze); the carry's was not, so he stared at you while he walked.

## Budgets

- **The caps fill up.** Lighthouse hit 16 of 16 layers in Task 23 and 1012 of what were then 1024 frames in Task 25; both
  stopped work until a ruling. The doc holds 1536 frames now, and Lighthouse, its fishing redrawn at 24 a second, uses 1370
  of them. Plan the layers back to front before drawing (Lighthouse's one sprites layer holds 71 items, from the fish on the line to the UFO; its 16 layers are in
  `generate`, `Themes/lighthouse/routine.js`), and count
  frames as you add flipbooks (the one-liner in `vocabulary.md`). Save frames by moving what is slow with a track
  (one drawing, no frames), by `variants.mirror` instead of a second flipbook, by sharing one flipbook between items
  that show the same thing, and by letting repeated drawings be stored once (identical frames are, automatically).
  Lower a flipbook's fps only for what does not travel (a flame, a boil, a flicker): never for a thing that sweeps,
  flies or is swung, which then steps (Motion, above).
- **A wire of single pixels.** A string of lights drawn as a box a pixel took the hut's plate past its 256 shapes;
  a line is a few thin polygons.
- **The file.** Lighthouse reached 97 % of the 4 MiB cap once, before the bake wrote compact JSON. A polygon point costs
  about 45 bytes.
- **The cost.** An empty scene costs about 0.9 × Lighthouse's baseline, so the 1.25 × gate leaves little. Every layer at
  cadence 1 costs every tick; a sprites layer holding one tracked item is drawn every tick whole. At full screen,
  `cost` prints the 1-pt grid first: read that one (an agent once read the 2-pt rows for a whole task). Runs vary:
  measure twice before you believe one.

- **An event measured where it is quiet.** `cost --event <kind>` measures at the event's default age, 0.5: for
  Mountain Hut's run that is the lift and the walk home, 1.09 × Lighthouse, where the slalom with its spray is 1.16 (the
  skis pass). Measure an event also at the age of its busiest part (`--event-age`), and say which age a number is.
- **A sitting run with other flags than the skill's.** The skis pass's end sitting ran the gate without `--everyday`
  and recorded the baseline with `--text-right` and without `--everyday`, unlike `build.md` says; its ratios hold
  within the sitting, but the baseline was not comparable to the earlier one and was recorded again with the skill's flags. Read `build.md`, "Measuring the cost
  on the way", before a sitting, and write the exact command beside every number.

## The tools

- **A sheet frame that forces an event without its weather** showed Lighthouse's shark and gusts in fair weather, where
  they never come. The sheet now gives a forced schedule the wind it asks; when you force an event yourself (`shot
  --event`, `remote event`), give it its weather too.
- **Sheet frames 37 and 38 force Lighthouse's own `surf` and `abduction`**; in another theme they show its plain day.
- **A stale build** (in cozydev's repository, where the tool is built from its sources). `check` once ran on an old
  `cozydev-theme` after the Swift sources had changed. Build again.
- **A locked screen.** The app, and in cozydev's repository `compare --app` and smoke, draw nothing while the screen
  is locked ("the scene wrote no stats"); `shot`, `sheet`, `check` and `cost` do not need the screen.
- **A bake whose output was thrown away.** A bake piped to `/dev/null` hid a refused flipbook box, and the scene file
  from before passed `check` until `theShippedMountainHutIsABakeOfItsSources` failed. Read the bake's last line every
  time: `bake: <bytes> …` or the error.
- **A test that reads the director.** `run.items(layer:)` says what the director wants drawn, not what the layer
  drew: the lift's wheel, shown by the script in a sprites layer at cadence 4, came a tick or more after the plate it
  replaced was hidden, and only a test of pixels caught it. What a script shows to replace something goes in a layer
  of cadence 1.
- **Slow motion judged from a few ticks.** Judge 1 measured the snow's sway at ±1 px from a short window of stills;
  it is ±7 pt over a period of about 5 s. `measure`'s runs give the period, and `clip` says when it is shorter.
- **`clip`'s item region** follows the item's drawn box tick by tick, so it cannot show whether the item keeps to
  its route; for that watch a place on the route, `place:<name>:<margin>`, or a box.
- **A video of a moment.** `shot --event <kind> --time <s>` does not start the event at second 0 (it sits at
  `--event-age`), so frames from it showed the run already at the crest. For every tick of a moment, `look <scene
  file> --moment <m> --time <s>` from the baked scene file takes about 0.6 s, and 4.9 s from the theme folder, which
  bakes first; crop and join them with `ffmpeg`. A page's clip lasts at most 300 s (an mp4 past 30 s) and 256 MB, and a
  ride is shown in the app (`stage`), which is what the owner asked for: "Är det inte lättare att visa i cozydev
  appen?".
- **`caffeinate -d cozydev-theme cost …` wrote nothing** in the skis pass's sitting (the cause was not found). Run
  the whole sitting inside one `caffeinate -d sh -c '…'`, and check each JSON is there before reading it.
- **A guess where the skill was silent.** The trial's agent guessed what lies under the horizon without a sea, and
  what x a `fromRight` point means; both are in `vocabulary.md`'s grid now. When the skill is silent, read the
  comment on the key in `reading/SceneDoc.swift` or `reading/EngineParams.swift` before guessing, and say in your report what you
  had to look up, so it becomes a line here.

## How a picture fails to read (from `visual`'s twelve, as they apply here)

1. **The subject does not read** (a third of all findings there). Build a thing from several simple pieces, never
   one clever outline. Its distinguishing feature is usually one detail (a door is a door by its frame and handle; a
   lighthouse top by its gallery, glass and roof, not "a pot, a hat or a lump"); find it and exaggerate it. Check at
   thumbnail size (the contact sheet): if it fails there, it has failed.
2. **A pale shape with an outline becomes a second face.** A highlight with a contour of its own competes with the
   subject: dissolve it in the ink's own screen instead.
   An owl in a trunk drawn as an oval with shut lids, a beak and specks read as a face carved in the bark; a dark
   hole with a lip of bark, and the bird in it with its tufts against the dark, read as an owl in a hole.
3. **A knockout that overruns its shape** leaves a hard hole: keep a window or a door inside the shape it is cut in.
4. **Regular texture reads as pattern, not surface.** Even bands, even posts, even scallops become a dartboard:
   vary spacing and width, or break the run.
5. **Value contrast that is really hue contrast.** Yellow on light blue vanishes at a glance; check light against
   dark, not only colour against colour (the night especially).
6. **Arcs that read as something else.** Constant-width arcs in a narrow channel read as rain or reeds.

The others there (overprint mud, the centre dot, registration slivers) belong to that project's printing model;
cozydev's inks are opaque and knock out what is under them.

## Compiles and still goes wrong (from solar-clawd's THEME-GUIDE, as they apply here)

- **A wall that is not solid.** A screen at level 0.9 lets a tenth of what is behind it through; a solid mass is a
  plain ink, or level 1.
- **Clouds over the furniture.** A clouds or weather layer above a plates layer draws over it: lay the sky's layers
  under the scenery and the weather where it should fall.
- **An event that never shows.** An `eventsBehind` layer under a plate that covers it, or a `ground` given to the
  behind layer, which never draws ground events (`check` notes it).
- **A night as bright as the day.** Palettes without night stops (above).
- **Text across your world** unseen: shoot `--text`.
- **A character that shimmers.** Drawings at fractional offsets (above).
- **A slow theme.** Too many layers at cadence 1, or everything in layers drawn every tick; measure with `cost`
  after each round, not at the end.

## From studio pass 2, part 1

- **A place, and he, stand inside the frame.** The director clamps a place's spot and his box into the window, so a
  test that wants him outside the frame needs a ride (Mountain Hut's run goes under the lower edge), not a place far
  to the side.
- **`measure --contact` notes what is meant to appear.** In the three themes it gave 1,213 item-pops, nearly all
  spray, chips, flies and lights. Do not read its notes as faults; write what must hold as `meets`, `over`, `rests`
  in `expect`, and let `check` fail on those.
- **A page's proposal by letter is the author's letter.** When a value column puts a baseline first, the letters on
  the page move one on; write the proposal by the columns you wrote. The baseline is proposed as `"baseline"`, not by a letter.
- **A variant left in the temporary folder.** Every `--value` and `value keep` bakes into
  `<tmp>/cozydev-theme-variants/`; nothing cleans it.


## From Sea Railway

- **A fade is per shape, not per item.** The engine multiplies each shape's coverage by the ramp, and a sprite's
  shapes are laid over each other, so where three shapes overlap a car at a fade of 0.4 is about 78 % opaque and
  the inks underneath show through. A fading item reads in patches unless its shapes barely overlap; draw it with
  few, side-by-side shapes, and look at it mid-fade at 2 px/pt.
- **A train's way ends at a fixed distance from the right edge, but the fade follows the text.** The text keeps to
  120 columns, so in any wide window its edge stays near 1010 and the fade is nought near 909: a track that ends
  "off the left edge at full screen" still ends in sight at 1728 or 1920. Test the end at the widest windows you
  mean to hold, with the text's edge as `TextWidth` gives it.
- **A reference's `--event-age` is a share of the event.** Lengthen the event and the picture moves; give the age
  again as the same seconds over the new length.
- **A step that names a place begins only once he stands there.** A script that must hide a thing before he walks
  (the newest goods, until he sets them down) hides it in a first step with no place, as Mountain Hut's snowman does;
  `withheld` holds back only a count's copies, not an item a later step shows.
- **A plain schedule's script wakes him and cuts his routine's scripts.** The director skips a scheduled script
  while he sleeps only for an activity's schedule, and lets any schedule's script cut in on a script a routine key
  started (the director's code, `reading/Director.swift`): a train at summer dawn gets him off the bench, and a train mid-cast takes
  the rod out of his hands on one tick. A script has no `when`, and a schedule's `when` sees only the sky.
- **The moment cap comes fast.** A theme with a day, a train, goods and a compaction reached the old 64 at the lights;
  the cap is 128 now, but every moment costs `check` its run: keep inspection moments out of `moments.json` once
  their task is done, or fold them into one.
- **A long round costs every test.** A track's clock starts at second 0, so a moment of the afternoon half runs
  about 480 s; Sea Railway's own group went from 1 s to 226 s. Put the round's second half where a short moment can
  reach it, or judge it in one test.
- **A carried thing behind him does not show.** His body fills most of his box's width, so a thing drawn behind him
  is a sliver at his hip; the engine draws it over him with his hand over it, and its grip should sit it at his front
  side above his feet row (Sea Railway's churn: grip (7,6), columns 18–25 of his box).
- **Goods drawn on `tenths:` stand there before he carries them.** With a waiting tenth's script draw the pile on
  `laid:`, and give each thing a `setDown` place where his held thing lands within a few pixels of its deck box,
  then a step back so he does not stand in front of it.
- **A door way's clip wider than the opening shows what he carries on the frame.** Clip to the dark opening, and
  start the way out with the door already a little open.

## From Lagoon (pass 2)

- **A place where he sits or lies reached by a walk edge.** Whoever takes him from it (the alarm, rain, the dark, a
  tenth) cuts him out of it: he and the cloth change form on one tick. Give such a place a way in and out, a `script`
  path from a foot at the same pixel (`vocabulary.md`), and test in every moment that takes him from it or to it that
  his pose and the thing he rests on never change on the same tick (Lagoon's `hisPoseAndTheClothNeverChangeOnOneTick`).

- **A carried thing is rastered by pixel middles; plates and books are antialiased.** A hand-over of a slanted-edged
  plate is off by its edge pixels: paint the resting plate and the book from the carried thing's own pixels (Lagoon's
  `pixelsOf` in `castle.js`), and test the hand-over outside his painted pixels.
- **A posed step draws nothing carried, and the first showing step lays the trip's thing out.** So a gesture with
  the carried thing (filling a bucket, bending to the water) cannot be a pose: it needs a book shown by a step, which
  lays the part out early. Plan the gesture as the engine's, or as the thing's own drawing at his hands.
- **One book at one fixed spot leaves most of a growing thing's parts in the open.** A part laid on a step must be
  covered from its first drawn tick: one hidden book per part (`when: laid:n`), each going down over its own part,
  within his hand's reach (a place per side, not a throw through the air).
- **A light's ink that L1 cannot see can still outshine the alarm.** `check` L1 measures the light layers; a lit
  plate (the palm's paper) is a plate. Hold it under the alarm's lit lantern by pixels in a test.
- **The engine gives a lantern lit in his own round the same clocks as one that stood lit.** A glow that climbs
  through the paper as he lifts turns a lantern that stood lit dark on the tick he takes it; light it where it stands.
- **A creature that comes out of the sand must come out of the wet rim, and its first drawing is judged by pixels.**
  Two eye pixels on dry sand are a pop no frame-count bound sees; test where its first and last drawn pixels lie.
- **Pinned pixels in a swaying crown stand alone in the sky on other frames.** A fix for M2 has to follow the fronds'
  frames (a shade book in step) or the geometry; judge it over the whole period, not `check`'s sample.
- **Damp sand, a damp patch, a shade: change it by rows or fronts, never the whole patch on a tick.** ΔE 5–10 over a
  patch reads as a flash in motion and `--pops` does not flag it.
- **A theme's test group grows past its ceiling by small shares.** Budget it per task from the start (Lagoon: 22 s
  to 307 s over 14 tasks); a moment's watch is a step's `within` plus the largest `after` `within`, so tight windows
  are the cheapest lever, then judging an item's own pixels instead of a second drawn run.
- **A staircase outline in a flipbook is split into several polygons, and a rectangle drawn a column at a time soon reaches 64 shapes a
  frame.** A polygon holds 64 points, so a stepped edge becomes a polygon for each stretch of steps, and a frame is held to 64
  shapes: Lagoon's frames reached 60. Draw a stair as a few lines or as boxes in a plate, and read the bake's `caps:`
  line (shapes in a frame) before adding a column.

## From the fishing drawn at eight a second

- **A rod that swept at 8 a second.** Sea Railway's rod, its cast, its bite and its reeling, was drawn at 8 drawings a
  second. Lighthouse's fishing was drawn under 24 too: its rod at 8, its cast at 10, the landing at 12, and the swing of
  the catch at 8, which had been lowered to keep frames for its storm. The owner saw Sea Railway's fishing in the app
  and called it "hackigt" (choppy): the rod held each drawing for three ticks and jumped, and a still shows nothing
  of it. Both are drawn at 24 a second now, every motion as long in seconds as before. Sea Railway's rod angle goes
  between its keys on a monotone cubic, which keeps its speed through a key and slows only where the rod turns or
  rests (on straight lines between its keys it had set off and stopped at full speed and turned on a corner at each
  key), and the rod is drawn being set against the post and taken up again, where before it went from his hands to
  the post between two frames. Lighthouse's frames went from 1010 to 1370, which the cap of 1536 holds.
- **What the rule would still redraw.** Lighthouse has books under 24 a second, and the travelling ones among them would be
  redrawn: the dolphin's splash and the storm's breakers at 12 (the breakers ported in the twelfths of the theme they
  came from), and the UFO's hover, its inside and its hatch at 8 (the saucer's bob in place may stay). They were drawn before the rule; a theme drawn after it draws such things at 24 from the
  start.

## From what he carries

- **A carried thing is set down wherever the alarm finds him.** It stands with its bottom row on his feet's row
  until he fetches it, so on a plank, a ledge or a deck's edge halfway there a thing wider than his footing
  hangs over the water or the air beside it. Draw it, or give it a `down` plate, so that it stands on what is under him along its whole way,
  and ask a moment `rests:down` on the stretches where the ground changes: `measure --contact` finds one over sky or
  water, not one a few rows over the ground.
- **The alarm's script carries nothing.** A `carry` on any of its steps is refused: it needs his hands for the light.
- **Only a run's first carrying step's things need a `setDown`.** The run's thing, and the place `carried` walks
  to, are chosen from that step; a later step may carry a thing with none.

## From the roof line

- **A fall drawn a pixel a tick floats.** The ride's one rule was that nothing moves faster than a scene pixel a
  tick, and a jump drawn under it hung in the air: 2.7 s from a roof and 3.2 s over a jump, where the real fall is a
  second or less. What changed is where the rule holds. The ground under him still moves at most a pixel a tick, and
  his drawn row, in the air, by a fall's step (`Caps.airStep`, 6); his height is a track's own `lift`, and `fly` bakes
  the parabola. Judge a flight in motion at real speed before its tricks, not by its stills.
- **A rule loosened to let a flight through has loopholes: read it as a ride that wants to cheat.** Letting the
  ground change level "on the tick he leaves an edge or lands" let a hand-written track chain one-tick edges and glide
  up the screen at 6 a tick, a hop that floats on purpose. The rule that holds: the ground changes level only at a
  take-off, only downward, and by at most `Caps.airHeight` in all in a track; a landing changes none. A reviewer who
  did not write the rule found it by writing the track that breaks it; ask for that.
- **A ride step must begin on a whole tick if its track drops.** The ground's fall at a take-off is one tick; a step
  that starts off the tick grid spreads it over two, which reads as a ground moving 76 pixels in two ticks and is
  refused. The reader does not catch this: round the step's seconds to whole ticks, and run `measure --pops`.
- **The tick he lands on is the ride's.** When a drop waited for the landing (an alarm in the air), the script was
  let go on the landing tick and the walker moved him a row in the same update: 7 pixels and `run` instead of the
  landing's frame. Let go the tick after; `measure` on a moment that asks in the air finds it, a still does not.
- **Every frame on skis holds the poles in his hands.** A prop drawn into a frame is a part of the frame: a round that
  has him ride, fly and land without them needs a twin of each, so the tricks are drawn with them (a grab with a pole
  in the back hand, a spin with the poles out at his sides) and the poles are in his hands from the push to the stop.
  It was the design's reader who found that the first sketch had none, the writer had drawn the skis alone.
- **Pair, poles and the load on his back are in one place at a time.** A hand-over (a wall, his back, the snow, his
  feet) is one tick and one frame in which the item is drawn by the man and not by the theme, or by the theme and not
  the man. A plate the theme draws and a pose the man draws must be copied from each other's pixels, and baked again
  when his sheet is.
- **Check the map before you place a new place.** The places in front of the main building were taken; the first
  ladder and the first line crossed them. `look --map` shows what lies where,
  and a ladder, an eave and a jump are measured on it before any is drawn.
- **A round of several rides can be joined only above the lowest window's edge.** A rigid track keeps its first key's
  place in the window and every other key its distance from it, and a ride that ends sets him inside the window; so
  a join between two rides below the window's bottom row, at the lowest height asked, would move him and the whole
  next ride. Join them where the line lies above the rows under your horizon at the window's lowest height, or carry the
  whole round in one track.
- **A tidy set of tricks is a set of different silhouettes.** Count tricks you can tell apart in a still at 2 px a
  point (a grab with crossed skis, a spread eagle, a full spin, a flip, a cork, a held grab), not names; the spin and
  the cork read worst, and the cork and the flip are close. Claim no more than the frames show.

## From the crystal and the tarn

- **A smooth face beside dots reads as a second drawing.** Dither every face, and keep what is flat for what the theme draws flat everywhere.
- **Urgency drawn as hard red bars reads as alarm, a fire or a second light.** Put the red in the light source's halo.
- **Judging a form from a crop.** The crystal looked right close up and small and low at 960 x 600; look at the whole frame first.

# Sample scenes

Scenes drawn for the tests, the theme studio and the cost cases, not themes of the app: none of them is on
`Themes/bundled.json`, and `scripts/bundle.sh` leaves this folder out. Each is a glyph theme folder (`manifest.json`,
its sources and a `moments.json` with the question and the urgency), baked, checked and shot with `scripts/theme` as
a theme is.

Each was drawn anew for the real engine, in the step that built what it shows, from a throwaway probe of the same
scene: the probe's calls were changed, not copied, and the weaknesses its builder wrote down were drawn better. A
scene belongs to its step; a later step redraws its own.

- `glade/`: a night glade by a small fall (step 1, free marks and light). A rock face with a thin fall of free grains,
  a pool the rock goes down into wet and mirrored, a grass bank of free swaying blades, a lantern whose light the glow
  lays on the stone, the grass and the water, and fireflies. Night is its home; the golden hour and the day are kept
  from breaking, no more. `SampleTests` holds it to its caps and its check.
- `tree/`: a conifer of light on a dark ground, turning once in 40 s (step 2, point clouds). Drooping boughs in tiers
  with snow on their upper sides, a trunk, warm lights that shine into the glow and lie on the needles about them, and
  faint rings of snow round its foot, clouds on one camera that turns them under a light from the upper left that
  does not turn, so its lit side stays put and its far side stays dark. The question is a star of light cells at its
  top, on the axis it turns about, with more lights in a cloud of their own; the urgency makes the star beat with its
  arms out and lays a ring of warm lights round the foot. The ground is dark by day as by night; the day is in the
  inks' colours. `SampleTests` holds it to its caps and its check.
- `path/`: a trodden path into a wood with a pale light at its end (step 2, point clouds). Three kinds of growth,
  each its own kind of mark: broadleaf trees whose trunks fork into crowns of uneven clumps, spruces whose boughs
  sweep down in tiers, and ferns and grass along the verges; every plant's size, lean and place come from the seeded
  randomness, so nothing stands in a row. The fog takes the far wood to the dark, and the light at the end shines
  into the wide glow and is caught by what stands near it. Its clouds share one camera, which walks a little way up
  the path and back in 40 s, so the light stays put and the wood opens round it; the canvas is anchored at the
  bottom, so a taller window shows more of the wood over the path. The question grows the light at the end in whole
  cells, with more shining points in a cloud of their own; the urgency makes it beat, warmer and wider. The day is in
  the inks' colours. `SampleTests` holds it to its caps and its check.
- `gorge/`: a narrow gorge at night in cells of 4 × 6 pt (step 3b, characters and fine grain), drawn in strokes of
  the font and no letters, which would read as words beside the text. A jointed rock wall whose strokes are picked by
  the shape of the light in each cell: the rock is a height field lit by the moon from the upper left, which casts
  the slabs' shadows, by a lantern on a shelf at its foot and by a thin fall, and each cell's six boxes of light go to
  `g.chars.nearest` among the edge strokes and two dense fills, so a lit slab top is written in strokes with their ink
  at the top and a lit lip of a crack in a standing one; the value `wall` set to `ramp` draws the same wall by each
  cell's mean light alone. Each stroke's ground is the share of its ink that comes nearest the rock's tone without
  the light's edges, so no lit stroke stands in a box. A pool whose lying strokes are kept from frame to frame while
  the ripples' light still fits them, ferns and a heron in free marks on a lattice of about 1.5 pt, modelled by the
  moon and the lantern, its shadow and its broken reflection on the water. The question turns the lantern up, and the
  wall's cells under a figure of rays round it flip into the rays like a departure board (`g.flap`), and back when it
  is answered; the urgency beats a ring of stars between the rays once a second. `SampleTests` holds its density 1 to
  its caps and its check.
- `moss/`: an old trunk in a dark wood at night, seen from near, in cells of 2 × 2 pt on a hard ground (step 3b), a
  cell one pixel of the painting, of one colour edge to edge, so no lattice shows. Moss climbs the trunk's left flank
  in cushions; glowing shelf fungi grow on it in tiers from its foot to high up, with blue pinheads in the moss and a
  branch stub hung with beards; a fallen log lies at its foot with small glowing caps on its back, and crooked far
  trunks stand in the dark behind. The plants' light on the moss, the bark and the air is worked out at the bake from
  where each grows and how each surface turns toward it, and laid in fine steps of each material's inks; the plants'
  cells emit, one cell each, the glow's wide reach carries the shine of the air and a near reach their slowly
  breathing halo. Spores and pale lights rise as free grains. The question opens the bud of the plant on the
  trunk's flank into a star of a flower whose light falls on what stands round it; the urgency flushes it red and
  beats a warm ring of light round it once a second. The value `ground` set to `soft` draws the same scene on a soft
  ground. `SampleTests` holds its density 1 to its caps and its check.
- `spruce/`: a spruce of points at night in letters of 4 × 6 pt (step 3b, a cloud gathered into characters), turning
  once in 40 s under a light from the upper left that does not turn. Each cell shows the character its nearest point's
  light has on a ramp from a space to `@`, so the lit side is written in full letters, the shaded side in sparse ones,
  and a dark point leaves its cell empty yet hides what is behind it. Its boughs hang in seven deep tiers drooping at
  their tips, snow lies in patches on their upper sides, warm lights on the boughs shine into the near glow, which lies
  on the letters about them, and its foot stands in a mound of snow between two drifts: their ragged crests in low
  strokes picked by the shape of the light they catch, their bodies a faint pale ground with specks, the tree's shadow
  over them. The ground is dark by day as by night; the day is in the inks' colours. The question brings out a star of
  strokes at the top, on the axis the tree turns about, so it stands still as the tree turns under it; the urgency
  burns it red and beats it once a second. `SampleTests` holds its density 1 to its caps and its check. Since
  materials (the cliff hut's step) its source is as it was: its cloud's `chars` written in place makes its one
  material. What changed is a put without a ground, which now stands on what lies under it: the strokes of its snow,
  laid with no ground, lost the dark boxes they stood in on the drifts' pale ground.
- `caps-1/`: the scene at step 1's caps, made for measuring and not for looking at: the full stack, 8 000 free marks a
  frame, two fields of 4 096 free grains, the free area near its cap, lights feeding both reaches of the glow at their
  widest, and a waves field under drops at the highest rate the reader takes. `SampleTests` holds it at its caps; its
  cases in `gates.json` hold it to the heavy theme's 4 ms a frame. Its dots put with no ground stand on the ground
  under them since the cliff hut's step, so the black under them lifted, by at most 13 of 255 a channel; its source
  is as it was.
- `cliffhut/`: a log hut on a ledge of a snowy crag under the northern lights, in letters of 4 × 8 pt in densities
  1 and 1.5 (the step of materials, bodies and light behind the written), and the model for a theme whose solids
  are written. Every solid is a cloud in characters, gathered into one picture, every cell of it written on the
  surface's own dark body, darker than the sky by day too, its brightness in tone inks and its character a stroke
  along the direction its grain runs on the screen: 23 materials, each a kind of surface and a direction. The crag
  is four buttresses lit from the upper right, with a shade of their own, joints, crests and snow ledges; the far
  fells recede in rounded swells near the sky's tone, in sparse `^ _ .`; the crag frays toward the text under a
  veil of sky. The aurora, the afterglow and the valley mist are free light before the clouds in the stack, so the
  ridge and the roof cut them; the smoke, the snow's glitter and a low mist lie over. The windows shine at night and
  by dusk, in a cloud of their own; dusk lights the lit faces rose. The question lights the lantern by the door
  amber in whole cells, its light breathing on the wall and the snow; the urgency burns it red and beats it once a
  second. The camera sways 1.2° over 48 s. `SampleTests` holds its density 1 to its caps and its check.
- `caps-chars/`: the scene at the gather's cap, made for measuring and not for looking at: one cloud of 262 144 points
  in characters, every point a theme's clouds in characters may hold, turning slowly on a canvas of 4 × 6 pt cells that
  fills the strip in full screen, in densities 1 and 1.5, its points in three materials with grounds, and a free field
  of grains feeding the near reach before it in the stack. `SampleTests` holds it at its cap; its cases in
  `gates.json` give the gather's own time a scene to be read on.
- `caps-tone/`: the scene at the tone's caps, made for measuring and not for looking at: four tone loops in step 1
  that together lay the tone cells a frame may hold (32 000 in density 1, 72 000 in 1.5), each changing every tick,
  one sweeping through surfaces past the 32nd, one sinking into what lies under it, one lifting it and one feeding the
  near reach, over a toned ground in step 2 that covers the whole tone grid and takes the glow; a canvas of 4 × 4 pt
  cells with a tone of 4, so its tone cell is 1 pt and its tone grid fills the strip of a full screen, in densities 1
  and 1.5; and one cloud in tone of 524 288 points, every point a theme's gathered clouds may hold, turning slowly
  with a gloss, whose points follow `worked` (none at 0 hours, all at 6) and whose front feeds the near reach. Its
  theme holds all 64 surfaces, 59 of them bands up the cloud's shell. Since the earth's engine raised the caps its
  points lie on a lattice, laid column by column, so that they pack well enough for the file's 6 MiB to hold all of
  them; points at random, as before, would pass it. The question and the urgency lay stills of glowing tone cells
  that feed the wide reach. `SampleTests` holds it at its caps and to its check in density 1; its cases in
  `gates.json` give the tone grid's pass, the gather to tone and the toned image a scene to be read on, the full
  screen's with `worked=6` so the whole cloud is gathered.

- `tarn/`: a small dark lake among boulders under a low mist, the sample of drawing in tone (the crystal engine's
  step), in cells of 2 pt with a tone of 2, so a tone cell is a point, in densities 1 and 1.5, anchored at the bottom
  right and keeping to the strip, with the calm dark of the sky and the water under the text. The sky and the water are
  one toned field in fine blue-noise dots that goes on past the canvas, so the far shore's line runs on under the text
  and sinks away with the fade; over the canvas the water is a still of its own surface, which takes the lantern's
  light where the sky hardly does. The far shore, a wooded fell, is a still in steps of 4 between two inks far apart,
  coming out of the sky in dots at its edges; the mist is a loop in steps of 4 that sinks into the shore along its foot,
  rises higher over the open water and thins upward, its cover following the weather's `cover`. The water runs in a
  slow loop of horizontal streaks, and the moon's path on it shimmers in a loop of its own; both are lifts masked by
  the boulders. The boulders are smooth on top where the sky lights them, edged in single points, cracked, and sink
  into dots at the waterline over their broken reflections. The moon and its path follow `moonlight` and are gone at a
  new moon. The question lights the lantern on the largest boulder: its glass feeds the glow's wide reach and its iron
  the near one, the stone and the water take that light warm through `takes` and `lit`, and a warm broken column lies
  in the water under it; the urgency burns it red, flares a ring of red sparks round it that beats once a second, sends
  sparks up and turns the column red. Its moments: night, dusk and day, the question and the urgency in each, and a
  full and a new moon (`number moonlight`). `SampleTests` holds its density 1 to its caps and its check.

- `crystal/`: a mossy stone in a dark wood with a crystal druse on it that grows with the day's work (`worked`, and
  `weekday` for which day's growth), a lantern hung in a tree, frost that spreads over the stone while the agent waits
  (`waited`), a visitor who walks in with a mug, looks up, sips and goes (an event of its own, fired by name), and a gap
  in the canopy where the real moon stands, at its own bearing, elevation and phase (`moonBearing`, `moonElevation`,
  `moonPhase`, `moonlight`), cut by the needles around it. It shows how far the glyph engine's signals reach into one
  scene: numbers that grow a form, wait on a stone and place a moon, and an event that plays under a question without
  breaking it. Its case, `crystal-night` in `gates.json`, is a clear night with the druse grown whole, the moon in the
  gap and the visit fired at 1 s and then asked at 12 s, so the grown form, the moon and the visitor are all in the
  window that is measured.

- `signals/`: a board that shows every signal a glyph theme can read about its agents, each by itself, a test piece
  and no theme (the step of signals without the terminal). In the strip, over the calm sky that lies under the text:
  six lanterns, one a state, each its own colour and mark (the question amber, its urgency red and beating, a finish
  white, a failed turn a red cross, the usage limit blue bars, a quiet session dim green and steady); under the
  limit's lantern a reset that is known counted in quarter hours, and one nobody knows as a still dashed line; the
  plan's steps, those done lit, and a bar of the share done; the sessions as rings with those asking filled, and rows
  under them for those failed, at work and finished; a mark a background task; and a short flash for a turn
  interrupted, a step done and a session that goes on after the limit. Its moments set each signal with the studio's
  words, and `fails-in-a-tab` is an agent's moment for the app, whose turn fails in a tab. `SampleTests` holds it to
  its caps, its check and its moments.

- `forms/`: a bench of the screen form, not a theme (the screen form's step): one source of both forms, the strip's
  canvas of 128 × 400 cells and the screen's of 576 × 376 resting on [0.5, 0.45], each in densities 1 and 1.5, its
  motifs drawn by functions both forms call. In each form: water under slow waves, a still of a dozen discs, a small
  disc going once round the canvas's edge in 40 s (through every tile of the screen in both densities), rain while it
  rains as dense in points in either form (240 drops and 1 015), and the question as a warm disc where the eye rests
  (in the strip, in the core) with rings spreading from it when urgent. `GlyphFormBakeTests` bakes it into one file of
  both forms.

- `globe/`: the earth's engine's test case, not a theme (plan B draws the theme): a globe of points in tone that
  turns by the sun, carries riders and rests, in a strip form (128 × 150 cells of 4 pt with a tone of 4, anchored at
  the bottom) and a screen form (480 × 270 cells, its focus on the globe's centre), both drawn by the same functions.
  A sphere of 100 pt radius seen from 8 of its radii at 25° north: its sea a Fibonacci lattice of 280 000 points that
  fills every tone cell of the disc to the limb, its graticule every 15° in lines of points just over the sea, the
  prime meridian and the equator wider and warm. It turns by `sunLongitude` so that the meridian where it is five in
  the afternoon faces the eye, and its light's elevation follows `sunLatitude`, so the terminator tips with the
  season. The place rides it (`placeLatitude`, `placeLongitude`) and so does the station at its height
  (`issLatitude`, `issLongitude`, while `iss` holds). A still ring in tone and four free marks stand round it; the
  question is a ring of light cells beside it whose head goes round, the urgency a red one twice as fast with a
  second ring, and a meteor seen from above (`meteorBelow`) a short streak over its face. Each moment is written
  for both forms, the screen's as a background (`full` and `960x600` without text) and the strip's in the panel
  (`-panel`): the solstices and the equinox at noon UTC, the station, the question, the urgency, the meteor, a day
  in twenty seconds (`lapse` 4 320) and a month in a minute (43 200). A moment's world has no satellites, so the
  station shows only in a shot with `--signals iss` or in the app with `COZYDEV_SCENE_SATELLITES=1`. `SampleTests`
  holds it to its caps and its check in both forms, to resting while nothing asks, to drawing every tick while the
  question plays, to turning once in a day and to its place riding where `g.project` puts it; its cases are in
  `gates-globe.json`, each as the background, a full-screen window and a panel.

`gates.json` holds the step's cost cases, for `scripts/theme gates --file Samples/gates.json`: the lighthouse and the
pond as yardsticks, and the sample scenes, whose cases are `thisOnly` since `main` has none of them.

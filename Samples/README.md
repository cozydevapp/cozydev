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
  faint rings of snow round its foot, all one cloud on a camera that turns it under a light from the upper left that
  does not turn, so its lit side stays put and its far side stays dark. The question is a star of light cells at its
  top, on the axis it turns about, with more lights in a cloud of their own; the urgency makes the star beat with its
  arms out and lays a ring of warm lights round the foot. The ground is dark by day as by night; the day is in the
  inks' colours. `SampleTests` holds it to its caps and its check.
- `caps-1/`: the scene at step 1's caps, made for measuring and not for looking at: the full stack, 8 000 free marks a
  frame, two fields of 4 096 free grains, the free area near its cap, lights feeding both reaches of the glow at their
  widest, and a waves field under drops at the highest rate the reader takes. `SampleTests` holds it at its caps; its
  cases in `gates.json` hold it to the heavy theme's 4 ms a frame.

`gates.json` holds the step's cost cases, for `scripts/theme gates --file Samples/gates.json`: the lighthouse and the
pond as yardsticks, and the sample scenes, whose cases are `thisOnly` since `main` has none of them.

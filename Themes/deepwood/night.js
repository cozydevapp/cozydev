// The night: the two small panes that are lit while he is up, and glow warmer while the stove is lit at a compaction,
// the engine's six soft lights (the pale caps and the two panes), and the fireflies that come by a quiet schedule. The
// fireflies stand in the air and drift on a small loop of their own, six drawings a second.

const FLY_FPS = 6;
// The engine's soft lights: [place, x, y, colour, radius, strength, breath seconds, depth, late, when]. x and y are the
// place's point from the right edge and over the horizon; late is the distance to his door over 110 points for the
// four caps, so the breath walks home; the two panes at home share 0.75, as in the proof the owner chose.
const LIGHTS = [
  ["capsByTheBlock", 190, -78, "#6bf2d1", 22, 0.36, 18, 0.5, 0.65, ["dark"]],
  ["capsByThePath", 161, -62, "#6bf2d1", 22, 0.36, 18, 0.5, 0.35, ["dark"]],
  ["capsByTheRoot", 66, -44, "#6bf2d1", 22, 0.36, 18, 0.5, 0.60, ["dark"]],
  ["capsFurtherForward", 134, -98, "#6bf2d1", 22, 0.36, 18, 0.5, 0.56, ["dark"]],
  ["doorPane", 141, 62, "#ff9938", 20, 0.34, 13.5, 0.4, 0.75, ["dark", "not-asleep"]],
  ["smallWindow", 104, 64, "#ff9938", 20, 0.34, 17.4, 0.4, 0.75, ["dark", "not-asleep"]],
];

function nightParts(t, ctx) {
  const {HOME} = ctx;
  const {N} = ctx.I;

  // What lights at home in the evening, while he is up: the two small panes in a warm amber. Shown while it is dark
  // and he is not asleep.
  const homeLight = stand(t, "homeLight", "night", 80, 50, 40, 40);
  {
    const c = homeLight.c;   // x from the trunk's middle, y up from the balcony's floor less 10
    c.box(-23, 22, -15, 31, N.warm);
    c.box(-21, 24, -17, 29, N.warmCore);
    c.box(-19.5, 22, -18.5, 31, N.frame);
    c.box(13.5, 24.5, 21.5, 32.5, N.warm);
    c.box(15, 26, 20, 31, N.warmCore);
    c.box(17, 24.5, 18, 32.5, N.frame);
    c.box(13.5, 28, 21.5, 29, N.frame);
  }
  // The stove lit while the conversation compacts: the same two panes in an ember's orange with a bright core, warmer
  // than the evening's amber and smaller than the round window's light, over it. The carrying's last step shows it
  // (wood.js, `grill`), and it goes out with the compaction.
  const stoveGlow = stand(t, "stoveGlow", "night", 80, 50, 40, 40);
  {
    const c = stoveGlow.c;
    c.box(-23, 22, -15, 31, N.ember);
    c.box(-22, 23, -16, 30, N.emberCore);
    c.box(-19.5, 22, -18.5, 31, N.frame);
    c.box(13.5, 24.5, 21.5, 32.5, N.ember);
    c.box(14.5, 25.5, 20.5, 31.5, N.emberCore);
    c.box(17, 24.5, 18, 32.5, N.frame);
    c.box(13.5, 28, 21.5, 29, N.frame);
  }

  // The flies: each drifts round a small loop of its own, a point at a time, and its light comes and goes. They come by
  // a quiet schedule, two minutes in ten at night. A scheduled item's book plays once from the event's start and holds
  // its last frame, so each book is the event's 120 s at FLY_FPS, the same loop over and over; a book stores at most 64
  // drawings, so no loop is longer than 64. hold says so to check.
  const props = [];
  const FLY = [[-244, 40], [-200, 96], [-150, -52], [-64, 70], [-30, 6], [-108, 128]];
  FLY.forEach(([x, y], i) => {
    const frames = [52, 56, 62, 64, 58, 50][i], BW = 30, BH = 20, play = 120 * FLY_FPS;
    t.flipbook("fly" + i, "night", BW, BH, play, (n, f) => {
      const k = n % frames, a = 2 * Math.PI * k / frames;
      const px = Math.round(BW / 2 + 9 * Math.sin(a + i)), py = Math.round(BH / 2 + 4 * Math.sin(2 * a + 0.7 * i));
      const b = Math.sin(a * 2 + 1.3 * i);
      if (b < -0.25) return;
      f.box(px, py, 1, 1, b > 0 ? N.fly : N.flyDim);
      if (b > 0.3) for (const [dx, dy] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) f.box(px + dx, py + dy, 1, 1, N.flyDim);
      if (b > 0.75) for (const [dx, dy] of [[-2, 0], [2, 0], [0, -2], [0, 2]]) f.box(px + dx, py + dy, 1, 1, N.flyDim);
    }, {fps: FLY_FPS, hold: true});
    props.push({id: "fly" + i, sprite: "fly" + i, schedule: "flies", anchor: {x: Math.round(-x + BW / 2), y: Math.round(y + BH / 2), fromRight: true}});
  });
  t.schedule("flies", {salt: 21, slotSeconds: 600, chance: 1, seconds: 120, quiet: true, when: {sun: "night"}});

  for (const [place, x, y] of LIGHTS) t.place(place, {x, y, fromRight: true});
  const lights = LIGHTS.map(
    ([at, , , color, radius, strength, seconds, depth, late, when]) => ({at, color, radius, strength, breath: {seconds, depth, late}, when}));

  return {
    homeLight: homeLight.item("homeLight", HOME.x, HOME.foot + 72, {when: ["dark", "not-asleep"]}),
    stoveGlow: stoveGlow.item("stoveGlow", HOME.x, HOME.foot + 72, {hidden: true, when: ["compacting"]}),
    lights: {fade: 4, lights},
    props,
  };
}

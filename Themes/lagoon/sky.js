// Lagoon's sky, its ink helpers, its inks and the numbers its drawings share. x counts from the window's RIGHT
// edge, negative leftward; y is up from the horizon row (the eye's height). Every plate is drawn in those
// coordinates (`patch` and `book`, in main.js).

const SKY_STOPS = [
  {elevation: -90, top: "#030716", middle: "#081430", horizon: "#0e2a4a"},
  {elevation: -18, top: "#040a1e", middle: "#0a1a3c", horizon: "#123456"},
  {elevation: -12, top: "#100f40", middle: "#2c2268", horizon: "#54407e"},
  {elevation: -6, top: "#2a1a66", middle: "#8a3090", horizon: "#f0707c"},
  {elevation: -3, top: "#38227a", middle: "#cc4488", horizon: "#ff9a54"},
  {elevation: 0, top: "#40288a", middle: "#ee5a80", horizon: "#ffb450"},
  {elevation: 3, top: "#3048a8", middle: "#f0949c", horizon: "#ffd88c"},
  {elevation: 8, top: "#1458c4", middle: "#84cee0", horizon: "#d8f4e0"},
  {elevation: 15, top: "#0c50c4", middle: "#62c8da", horizon: "#b8f0dc"},
  {elevation: 30, top: "#0a4cc0", middle: "#58c2da", horizon: "#b0eedc"},
  {elevation: 90, top: "#0848bc", middle: "#52bcd8", horizon: "#a8ecdc"},
];
const SAT = 1.3;
const sky = makeSky(SKY_STOPS, SAT);

const HORIZON = 0.34;
// How far down a window 600 tall a thing stands that is y over the horizon.
const V = (y) => (1 - HORIZON) - y / 600;
// Scene coordinates at 960 × 600: the window's width and the horizon's row there (600 · (1 − HORIZON)). A pixel of
// that frame, x from its left and y down from its top, is the scene's box from (x − width, horizon − y − 1) to
// (x − width + 1, horizon − y), x counted from the right edge and y up from the horizon.
const AT960 = {width: 960, horizon: 396};
// A box of whole pixels given in scene coordinates at 960 × 600 (x, y its top left, w × h), in a canvas that draws
// in the scene's own coordinates.
const pixelBox = (c, x, y, w, h, ink) => c.box(x - AT960.width, AT960.horizon - y - h, x - AT960.width + w, AT960.horizon - y, ink);
// The row his feet stand on along the spit, and the row a little behind it where the hut's stilts, the palm and the
// boulders meet the sand.
const WALK = -12, GROUND = -9;
// The hut: its platform's left end, from the right edge. Its own coordinates count x from there and y up from GROUND.
// The evening's lights, the window and the palm's lantern, burn from sunset until he sleeps.
const EVENING = ["not-day", "not-asleep"];
const HUT = {x: -88, floor: 9, wall: 40, eave: 39, ridge: 68};
// The palm: its foot, and its crown's heart where the trunk ends.
const PALM = {bx: -130, tx: -180, h: 158};
// The hammock, from the palm's trunk to the hut's corner post.
const HAM = {x0: -131, x1: -87, y: GROUND + 23, c0: -125, c1: -93, sag: 8};
// The theme's water and the near beach end toward the text at this edge, in a fringe.
const EDGE = landEdge([-262, -8], [-380, -340], 26, 84, 0.42);

// The spit's two shores: the far one against the sea and the near one against the lagoon. They meet at its tip.
const TIP = -258;
function spitFar(x) {
  const w = sky.smoothstep(TIP + 20, TIP, x);
  return (-5 + 1.0 * Math.sin(x / 41 + 0.6) - 3 * sky.smoothstep(TIP + 64, TIP + 14, x)) * (1 - w) + -10.5 * w;
}
function spitNear(x) {
  const w = sky.smoothstep(TIP + 20, TIP, x);
  const y = -31 + 2.2 * Math.sin(x / 31 + 1.2) + 1.1 * Math.sin(x / 13) + 18 * Math.pow(sky.smoothstep(TIP + 124, TIP, x), 1.2);
  return Math.min(spitFar(x) - 0.5, y * (1 - w) + -11 * w);
}

// The lines along the lagoon and the near beach: a wandering line at y, sloping and dropping as `slope` and `drop`
// say.
const wavy = (y, amp, len, seed, slope, drop) => {
  const r = rng(seed), p0 = r() * 6.28, p1 = r() * 6.28;
  return (x) => y + amp * (0.65 * Math.sin(x / len + p0) + 0.35 * Math.sin(x / (len * 0.37) + p1)) + slope * x - (drop ? drop(x) : 0);
};
// The near beach's lines: the wet rim, the dry sand, and the sand down toward the eye.
const SHORE = [
  wavy(-117, 2.0, 66, 311, 0.3),
  wavy(-122, 2.2, 66, 311, 0.3),
  wavy(-144, 4, 70, 313, 0.27),
  wavy(-176, 6, 84, 314, 0.22),
  wavy(-222, 8, 100, 315, 0.16),
  wavy(-282, 9, 120, 316, 0.1),
];

// ---- the inks' helpers ----
const smooth = sky.smoothstep;
// `dusk`: the kit's ink, taken further at dusk: from a low sun down every ink is a little darker and leans toward the
// sky overhead, so that the greens do not keep their day colour under an orange and violet sky.
const dusk = (c, v, haze) => {
  const f = sky.ink(c, v, haze || 0);
  return (e) => {
    const d = smooth(8, -2, e);
    // In the night a strong colour (the door's red, the creeper's flowers) is held down further, toward the sky.
    return d <= 0 ? f(e) : sky.mix(sky.scale(f(e), (1 - 0.2 * d) * (1 - 0.45 * sky.night(e))), sky.scale(sky.at(e, 0.3), 0.8), 0.28 * d);
  };
};
// `pale`: pale things that are solid (bamboo, thatch, granite, the trunk), the kit's `pale` held under the night sky,
// so that they are silhouettes at night with their tones kept apart.
const pale = (c, v, haze, lift) => sky.pale(c, v, haze || 0, lift === undefined ? 0.84 : lift);
// `sand`: a little over the night sky, more as the night deepens (moonlit), so the spit is a pale band at night.
const sand = (c, v, haze) => {
  const a = sky.pale(c, v, haze || 0, 1.12), b = sky.pale(c, v, haze || 0, 2.0);
  return (e) => sky.mix(a(e), b(e), sky.night(e));
};
// `water`, the lagoon's: its own turquoise by day; as the sun sinks it mirrors the sky overhead, and at night it is
// a little under the sky beside it. k is how light the zone is (deep 0.8, shallow 1.05).
const water = (c, v, k) => {
  const day = sky.ink(c, v, 0);
  return (e) => {
    const d = smooth(12, -1, e), n = sky.night(e);
    // Shallow water mirrors the sky near the horizon, deep water the sky higher up.
    const up = k >= 1 ? 0.64 : k > 0.9 ? 0.52 : 0.36;
    return sky.mix(sky.mix(day(e), sky.scale(sky.at(e, up), Math.min(1, 0.96 * k)), 0.9 * d), sky.scale(sky.at(e, v), 0.72 * k), n);
  };
};
// Whether a point lies inside the land's edge toward the text, `margin` in from it.
const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);

// An ink that goes over to the colour `c` as the night deepens.
const byNight = (f, c) => (e) => sky.mix(f(e), c, sky.night(e));

// A canvas moved, so that a thing is drawn in coordinates of its own.
const offset = (c, dx, dy) => ({
  poly: (pts, i, s) => c.poly(pts.map(([x, y]) => [x + dx, y + dy]), i, s),
  box: (x0, y0, x1, y1, i, s) => c.box(x0 + dx, y0 + dy, x1 + dx, y1 + dy, i, s),
  ellipse: (x, y, rx, ry, i, s) => c.ellipse(x + dx, y + dy, rx, ry, i, s),
  line: (x0, y0, x1, y1, w, i) => c.line(x0 + dx, y0 + dy, x1 + dx, y1 + dy, w, i),
  X: (x) => c.X(x + dx), Y: (y) => c.Y(y + dy),
});

// ---- the inks: every palette but the lanterns' glow, which lanterns.js makes ----
function lagoonInks(t) {
  const {key, mix, scale, tone, warm} = sky;
  // The far island, pale in the haze over the sea.
  const Is = inkSet(t, sky, "isle", [
    ["lit", sky.ink([0.50, 0.66, 0.60], V(8), 0.72)], ["shade", sky.ink([0.32, 0.46, 0.60], V(8), 0.66)], ["palm", sky.ink([0.22, 0.42, 0.46], V(8), 0.6)],
    ["far", sky.ink([0.46, 0.60, 0.64], V(4), 0.82)],
  ]);

  // The spit's sand, from its lit top to the wet rim at the water; the shade under things.
  const Sa = inkSet(t, sky, "sand", [
    ["s0", sand([1.0, 0.95, 0.80], V(-16))], ["s1", sand([0.96, 0.89, 0.72], V(-16))], ["s2", sand([0.90, 0.81, 0.64], V(-10), 0.06)],
    ["damp", sand([0.84, 0.72, 0.55], V(-26))], ["wet", sand([0.68, 0.60, 0.50], V(-28))],
    ["shade", sand([0.62, 0.56, 0.62], V(-14))], ["dent", sand([0.78, 0.69, 0.58], V(-16))],
    ["grass", warm(dusk([0.36, 0.56, 0.28], V(-8)), 0.4)], ["grassLit", warm(dusk([0.62, 0.74, 0.34], V(-8)), 0.4)],
    ["shell", sand([1.0, 0.84, 0.80], V(-18))], ["nut", pale([0.46, 0.33, 0.24], V(-14))], ["nutLit", pale([0.66, 0.50, 0.34], V(-14))],
    // The sand the wave left damp, as it dries: a shade under the dry sand.
    ["drying", sand([0.93, 0.86, 0.68], V(-16))],
  ]);

  // The lagoon's water, in zones from the spit to the near beach, with the light on its ripples and the dark of
  // seagrass under it.
  const WATER = [[0.60, 0.93, 0.84, 1.05], [0.26, 0.80, 0.78, 0.98], [0.08, 0.60, 0.76, 0.84], [0.22, 0.78, 0.78, 0.96], [0.56, 0.92, 0.84, 1.05]];
  const WATER_Y = [-22, -50, -76, -110, -140];
  const waterDefs = [];
  WATER.forEach(([r, g, b, k], q) => waterDefs.push(["w" + q, water([r, g, b], V(WATER_Y[q]), k)]));
  waterDefs.push(
    ["light", water([0.84, 0.99, 0.93], V(-60), 1.16)], ["lightNear", water([0.80, 0.98, 0.92], V(-130), 1.16)],
    ["grass0", water([0.07, 0.44, 0.60], V(-76), 0.7)], ["grass1", water([0.05, 0.36, 0.52], V(-76), 0.62)],
    ["shoal", water([0.80, 0.95, 0.80], V(-110), 1.1)],
    ["mirror", water([0.50, 0.66, 0.66], V(-30), 0.8)], ["mirrorSoft", water([0.42, 0.68, 0.70], V(-34), 0.86)],
  );
  const Wa = inkSet(t, sky, "water", waterDefs);

  // The wash: white by day; at night the sea-fire is in it and it is a cold blue light of its own.
  const FIRE = [0.15, 0.52, 0.82];
  const foamInk = (v) => {
    const day = sky.pale([1.0, 1.0, 0.98], v, 0, 1.5);
    return (e) => mix(day(e), FIRE, sky.night(e));
  };
  const Fo = inkSet(t, sky, "foam", [
    ["foam", foamInk(V(-30))], ["sheet", water([0.74, 0.96, 0.90], V(-30), 1.12)],
    ["foamNear", foamInk(V(-124))], ["sheetNear", water([0.74, 0.96, 0.90], V(-124), 1.12)],
    ["spark", (e) => mix(scale(sky.at(e, V(-30)), 0.72), [0.62, 0.95, 1.0], sky.night(e))],
    // The wave's backwash: thin darker rows of water in its sheet, following its front. The sea-fire going out: a
    // stirred speck of the shoal's trail in the last of its life.
    ["backwash", water([0.56, 0.88, 0.84], V(-30), 1.0)],
    ["fireDim", (e) => mix(sky.pale([1.0, 1.0, 0.98], V(-30), 0, 1.5)(e), scale(FIRE, 0.62), sky.night(e))],
  ]);

  // Granite: eight tones from its lit side to its shade, the dark of its grooves, the wet foot.
  const rockDefs = [];
  for (let q = 0; q < 8; q++) rockDefs.push(["g" + q, pale(mixc([0.95, 0.86, 0.78], [0.42, 0.37, 0.46], Math.pow(q / 7, 0.9)), V(6), 0.02, 1.3)]);
  rockDefs.push(["groove", pale([0.33, 0.29, 0.38], V(6), 0.02, 0.8)], ["grooveLit", pale([1.0, 0.92, 0.84], V(6), 0.02, 1.3)],
    ["top", pale([1.0, 0.95, 0.88], V(10), 0.02, 1.4)], ["foot", pale([0.26, 0.24, 0.30], V(-12), 0, 0.72)], ["key", key(V(0))]);
  const Ro = inkSet(t, sky, "rock", rockDefs);

  // The palm: its trunk in six tones, its rings, the fronds in a lit tier, a shaded one and one behind.
  const palmDefs = [];
  for (let q = 0; q < 6; q++) palmDefs.push(["t" + q, pale(mixc([0.84, 0.74, 0.60], [0.36, 0.29, 0.30], q / 5), V(60), 0.02, 0.8)]);
  const leaf = (c, haze) => warm(dusk(c, V(130), haze || 0.02), 0.35);
  palmDefs.push(["ring", pale([0.30, 0.24, 0.27], V(60), 0.02, 0.7)],
    ["lit", leaf([0.66, 0.82, 0.26])], ["mid", leaf([0.32, 0.64, 0.24])], ["shade", leaf([0.14, 0.46, 0.27])], ["deep", leaf([0.07, 0.31, 0.25])],
    ["bLit", leaf([0.30, 0.58, 0.28], 0.1)], ["bMid", leaf([0.14, 0.42, 0.28], 0.1)], ["bDeep", leaf([0.07, 0.29, 0.26], 0.1)],
    ["rib", leaf([0.80, 0.84, 0.40])], ["boot", pale([0.62, 0.50, 0.34], V(125), 0.02, 0.8)],
    ["nut", dusk([0.50, 0.44, 0.20], V(125), 0.02)], ["nutLit", dusk([0.76, 0.70, 0.30], V(125), 0.02)], ["nutDark", dusk([0.30, 0.24, 0.16], V(125), 0.02)],
    ["key", key(V(110))], ["keyLow", key(V(20))]);
  const Pa = inkSet(t, sky, "palm", palmDefs);

  // The hut: bamboo walls in five tones and the gaps between the canes, the timber, the coral door, the window.
  const hutDefs = [];
  for (let q = 0; q < 5; q++) hutDefs.push(["b" + q, pale(mixc([0.96, 0.82, 0.50], [0.60, 0.44, 0.30], q / 4), V(16), 0.02)]);
  for (let q = 0; q < 5; q++) hutDefs.push(["gap" + q, pale(mixc([0.70, 0.54, 0.32], [0.40, 0.28, 0.24], q / 4), V(16), 0.02, 0.78)]);
  hutDefs.push(
    ["lash", pale([0.50, 0.36, 0.26], V(16), 0.02, 0.76)], ["post", pale([0.52, 0.38, 0.28], V(10), 0.02, 0.76)], ["postLit", pale([0.76, 0.60, 0.42], V(10), 0.02, 0.8)],
    ["postShade", pale([0.34, 0.25, 0.24], V(10), 0.02, 0.7)],
    ["deck", pale([0.80, 0.66, 0.46], V(2), 0.02)], ["deckLit", pale([0.96, 0.84, 0.60], V(2), 0.02)], ["deckShade", pale([0.46, 0.34, 0.28], V(2), 0.02, 0.74)],
    ["door", dusk([0.94, 0.42, 0.34], V(16), 0.02)], ["doorDark", dusk([0.66, 0.25, 0.26], V(16), 0.02)], ["frame", pale([0.98, 0.93, 0.80], V(16), 0.02, 0.9)],
    ["frameShade", pale([0.74, 0.66, 0.58], V(16), 0.02, 0.84)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", (e) => sky.nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["warm", (e) => [1.0, 0.72, 0.34]], ["warmCore", (e) => [1.0, 0.88, 0.56]],
    ["under", pale([0.36, 0.30, 0.34], V(-6), 0.02, 0.7)],
    ["key", key(V(16))],
  );
  const Hu = inkSet(t, sky, "hut", hutDefs);
  // The door as it swings (hut.js, hutDoors), a palette of its own since the hut's is full: the hut's inks it is
  // drawn in.
  const fromHut = (names) => names.map((n) => hutDefs.find((d) => d[0] === n));
  const Do = inkSet(t, sky, "door", fromHut(["under", "doorDark", "frameShade", "brass"]));

  // The palm-leaf roof: eight tones across it, the dark under each course, its pale straws.
  const thatchDefs = [];
  for (let q = 0; q < 8; q++) thatchDefs.push(["h" + q, pale(mixc([0.90, 0.80, 0.56], [0.44, 0.36, 0.32], Math.pow(q / 7, 0.9)), V(45), 0.02)]);
  thatchDefs.push(["course", pale([0.36, 0.29, 0.28], V(45), 0.02, 0.72)], ["straw", pale([1.0, 0.92, 0.66], V(45), 0.02, 0.92)], ["strawShade", pale([0.56, 0.46, 0.36], V(45), 0.02, 0.8)],
    ["pole", pale([0.44, 0.32, 0.26], V(60), 0.02, 0.72)], ["poleLit", pale([0.72, 0.56, 0.40], V(60), 0.02, 0.8)], ["key", key(V(45))]);
  const Th = inkSet(t, sky, "thatch", thatchDefs);

  // His things, the hammock and the lantern.
  const Tg = inkSet(t, sky, "things", [
    ["jar", dusk([0.80, 0.46, 0.30], V(8), 0.02)], ["jarLit", dusk([0.94, 0.64, 0.42], V(8), 0.02)], ["jarShade", dusk([0.52, 0.28, 0.24], V(8), 0.02)],
    ["banana", dusk([0.94, 0.80, 0.26], V(24), 0.02)], ["bananaLit", dusk([1.0, 0.92, 0.44], V(24), 0.02)], ["bananaDark", warm(dusk([0.36, 0.46, 0.18], V(24), 0.02), 0.3)],
    ["hat", pale([0.96, 0.86, 0.56], V(18), 0.02)], ["hatShade", pale([0.70, 0.58, 0.38], V(18), 0.02, 0.8)], ["band", dusk([0.86, 0.30, 0.30], V(18), 0.02)],
    ["wood", pale([0.70, 0.54, 0.38], V(-10), 0.02, 0.8)], ["woodLit", pale([0.92, 0.78, 0.56], V(-10), 0.02, 0.86)], ["woodShade", pale([0.42, 0.31, 0.27], V(-10), 0.02, 0.72)],
    ["red", dusk([0.90, 0.30, 0.26], V(4), 0.02)], ["yellow", dusk([0.98, 0.80, 0.30], V(4), 0.02)], ["teal", warm(dusk([0.10, 0.56, 0.60], V(4), 0.02), 0.4)],
    ["cream", pale([0.98, 0.94, 0.82], V(4), 0.02, 0.94)], ["clothShade", dusk([0.56, 0.18, 0.22], V(4), 0.02)],
    ["rope", pale([0.90, 0.82, 0.62], V(6), 0.02, 0.9)], ["ropeShade", pale([0.60, 0.50, 0.38], V(6), 0.02, 0.8)],
    ["paper", dusk([0.84, 0.72, 0.46], V(28), 0.02)], ["paperLit", dusk([0.94, 0.84, 0.58], V(28), 0.02)], ["paperShade", dusk([0.60, 0.50, 0.32], V(28), 0.02)],
    ["cap", dusk([0.20, 0.15, 0.18], V(28), 0.02)], ["capLit", dusk([0.44, 0.34, 0.30], V(28), 0.02)],
    ["tassel", (e) => sky.nightInk(mixc(INK.orange, INK.yellow, 0.6), e)],
    ["bamboo", pale([0.74, 0.70, 0.36], V(46), 0.02, 0.8)], ["bambooLit", pale([0.94, 0.90, 0.54], V(46), 0.02, 0.86)], ["bambooShade", pale([0.44, 0.42, 0.26], V(46), 0.02, 0.72)],
    ["key", key(V(10))],
    // The palm lantern's lit paper: the window's warm yellow at a lower value, so that the evening's two lights are
    // one family and the alarm's lantern the only orange, and so low that with its own glow over it the paper stays
    // under the lantern he lights; it does not change with the sky, as the window's warm inks.
    ["lamp", (e) => [0.54, 0.375, 0.16]], ["lampLit", (e) => [0.62, 0.44, 0.19]],
  ]);

  // The near beach: sand in bands from its wet rim down to the eye, and what lies on it.
  const BEACH = [[0.70, 0.62, 0.52], [1.0, 0.95, 0.80], [0.97, 0.90, 0.73], [0.93, 0.84, 0.66], [0.88, 0.77, 0.60], [0.82, 0.70, 0.55]];
  const BEACH_Y = [-120, -128, -150, -180, -230, -290];
  const beachDefs = [];
  BEACH.forEach((c, q) => beachDefs.push(["m" + q, sand(c, V(BEACH_Y[q]))]));
  beachDefs.push(
    ["lit", sand([1.0, 0.98, 0.86], V(-150))], ["dent", sand([0.80, 0.70, 0.58], V(-170))], ["dentDeep", sand([0.66, 0.57, 0.52], V(-190))],
    ["wood", pale([0.74, 0.66, 0.58], V(-170), 0, 0.8)], ["woodLit", pale([0.94, 0.89, 0.80], V(-170), 0, 0.9)], ["woodShade", pale([0.46, 0.38, 0.38], V(-170), 0, 0.7)],
    ["woodEnd", pale([0.60, 0.50, 0.44], V(-170), 0, 0.76)],
    // The creeper's leaves go to a dark blue-green at night, a step over the moonlit sand's shadow, so that they
    // stay plants in the moonlight and never turn to black beads.
    ["vine", byNight(warm(dusk([0.24, 0.52, 0.26], V(-190)), 0.45), [0.05, 0.30, 0.31])],
    ["vineLit", byNight(warm(dusk([0.50, 0.72, 0.30], V(-190)), 0.45), [0.07, 0.35, 0.35])],
    ["vineDark", byNight(warm(dusk([0.12, 0.36, 0.24], V(-190)), 0.45), [0.03, 0.23, 0.25])],
    ["bloom", dusk([0.96, 0.50, 0.74], V(-190))], ["bloomHeart", dusk([0.99, 0.86, 0.50], V(-190))],
    ["husk", pale([0.52, 0.38, 0.26], V(-160), 0, 0.72)], ["huskLit", pale([0.74, 0.58, 0.38], V(-160), 0, 0.8)], ["huskDark", pale([0.30, 0.21, 0.18], V(-160), 0, 0.62)],
    ["conch", sand([1.0, 0.80, 0.74], V(-160))], ["conchPink", dusk([0.96, 0.52, 0.56], V(-160))], ["conchShade", pale([0.74, 0.56, 0.52], V(-160), 0, 0.84)],
    ["star", dusk([0.96, 0.46, 0.26], V(-150))], ["starLit", dusk([1.0, 0.68, 0.40], V(-150))],
    ["frond", warm(dusk([0.40, 0.56, 0.26], V(-200)), 0.5)], ["frondDry", pale([0.78, 0.66, 0.38], V(-200), 0, 0.8)], ["frondDark", warm(dusk([0.20, 0.36, 0.22], V(-200)), 0.5)],
    ["key", key(V(-170))],
  );
  const Be = inkSet(t, sky, "beach", beachDefs);
  return {Is, Sa, Wa, Fo, Ro, Pa, Hu, Do, Th, Tg, Be};
}

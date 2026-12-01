// Sea Railway's sky, its inks and the numbers its drawings share. x counts from the window's RIGHT edge, negative
// leftward; y is up from the horizon row. Every plate is drawn in those coordinates (`area`, in main.js).

// The sky: `middle` is the pale band 0.55 of the way down, 90 rows over the horizon in a window 600 tall; `horizon`
// is the colour at the window's foot, which here is the water nearest the eye: the sky overhead again, a little
// paler.
const SKY_STOPS = [
  {elevation: -90, top: "#060a1e", middle: "#16244a", horizon: "#121e44"},
  {elevation: -18, top: "#070c24", middle: "#1a2850", horizon: "#15224a"},
  {elevation: -12, top: "#11163c", middle: "#30305f", horizon: "#222456"},
  {elevation: -6, top: "#2a2a66", middle: "#8a5e86", horizon: "#46397a"},
  {elevation: -3, top: "#44438a", middle: "#d48c88", horizon: "#70599c"},
  {elevation: 0, top: "#5a5aa8", middle: "#f2aa88", horizon: "#9178b2"},
  {elevation: 3, top: "#6578c2", middle: "#f6c6a0", horizon: "#8f8ec8"},
  {elevation: 8, top: "#4c86d2", middle: "#d2dee6", horizon: "#6c9cd4"},
  {elevation: 15, top: "#3c84d8", middle: "#b2d6ee", horizon: "#549ad6"},
  {elevation: 30, top: "#3482da", middle: "#a8d2ee", horizon: "#4c96d6"},
  {elevation: 90, top: "#3080da", middle: "#a2ceec", horizon: "#4892d4"},
];
const SAT = 1.2;
const sky = makeSky(SKY_STOPS, SAT);

const HORIZON = 0.30;

// ---- the numbers the drawings share ----
// The islet: a lens of grass from XL to XR; the house's foot stands on the row G, the bench on BENCH.y.
const ISLE = {xl: -214, xr: -4, mid: -16};
const G = -11;
const HX = -163;                    // the house's middle
const HOUSE = {hw: 41, wall: 62, eave: 62, ridge: 82, over: 4, hip: 14};
const TREE = {x: -44, foot: -12};
const BENCH = {x0: -80, x1: -52, y: -15};
const LINE = {x0: -122, x1: -88, y: 8};   // the clothesline, from the wall's hook to its post
// The halt: its deck's top from `back` down to `lip`, he walks on the row `walk`; its face down to `foot`.
const PL = {x0: -238, x1: -62, back: -52, walk: -58, lip: -62, foot: -68};
const WALKWAY = {x0: -150, x1: -136, top: -20};   // the boardwalk from the islet's shore down to the deck
const SHELTER = {x0: -124, x1: -88};
const POST = -224;                  // the lamp's post
const LAMP = {x0: POST - 8, x1: POST + 9, y0: -6, y1: 11};
const RAIL = {far: -73, near: -81};
// The windsock at the deck's right end, where the train comes in: its mast's left column, its foot on the shelter's
// row, and the swivel at its head the sock blows from (halt.js).
const WINDSOCK = {x: -66, foot: PL.back - 2, top: -27};
// The shelter's seat along its back wall: his feet's row as he sits on it, the seat's top 3 over it.
const SEAT = {feet: -56, x0: SHELTER.x0 + 4, x1: SHELTER.x1 - 4};
// The tea table at the bench's left end, where he faces as he sits: its top's ends and its foot, a row nearer than
// the bench's, its top cozy.reach.teaTable over its foot. Its near edge stands 10.5 from his middle on the bench.
const TEA_TABLE = {x0: -85, x1: -77, foot: BENCH.y - 1};
// The garden's ground under the clothesline, between the house's right wall and the line's post: the bed's ends and
// rows (drawn as its top), and the row the mushrooms stand on, between the garden's two ends.
const GARDEN = {left: -118, right: -90, row: -13, x0: -121, x1: -88, far: -11, near: -15};
// The train: two cars, its nose stops TRAIN.stop from the right edge, and leaves until its nose is TRAIN.gone from it.
// The text is never wider than 120 columns (TextWidth), so in a wide window its edge stays near 1010 and the fade is
// nought near 909: a nose 1160 from the right edge puts the box wholly left of that in every window up to 1920 wide,
// and off the left edge of every window up to about 1000 wide that has no strip. Its fade toward the text's edge is
// the owner's [Blicken: "1. Ja"]: opaque 110 pt right of the edge, nought 10 % of the text's width left of it; both
// trains, the timetable's and the compaction's, carry it.
const TRAIN = {car: 68, gap: 4, tall: 29, stop: -128, gone: 1160, fade: {solid: 110, gone: 0.1}};

// ---- the inks' helpers: the kit's, with the low sun's hue taken from the sky's pale band, since this sky's foot is
// water and not the glow ----
const clamp01 = (v) => Math.max(0, Math.min(1, v));
const smooth = sky.smoothstep;
const glowHue = (e) => {
  const h = sky.at(e, 0.55), m = Math.max(h[0], h[1], h[2], 0.001);
  const low = smooth(14, 2, e) * (1 - sky.night(e));
  return sky.mix([1, 1, 1], sky.scale(h, 1 / m), 0.6 * low);
};
// A thing's ink where it stands `v` down the window, with `haze` of the sky behind it folded in. From a low sun
// down it is a little darker and leans toward the lilac overhead, so that nothing keeps its day colour at dusk.
const ink = (c, v, haze) => (e) => {
  const g = glowHue(e), d = smooth(9, -2, e) * (1 - sky.night(e));
  let out = sky.scale(sky.tone(c, e), sky.dark(e)).map((x, i) => x * g[i]);
  if (d > 0) out = sky.mix(sky.scale(out, 1 - 0.12 * d), sky.scale(sky.at(e, 0.2), 0.85), 0.16 * d);
  return sky.mix(out, sky.at(e, v), haze || 0);
};
// More of the low sun on an ink: greens and blues lose what the glow has little of.
const warm = (f, a) => (e) => {
  const h = sky.at(e, 0.55), m = Math.max(h[0], h[1], h[2], 0.001);
  const low = smooth(14, 2, e) * (1 - sky.night(e)), dim = 1 - 0.35 * sky.night(e);
  return f(e).map((x, i) => clamp01(x * dim * (1 + (h[i] / m - 1) * a * low)));
};
// A pale thing's ink (whitewash, a cloud): `ink` by day; from sunset down it turns into the night sky at its own
// height times `lift`, its tones kept apart by how light they are by day.
const pale = (c, v, haze, lift) => {
  const day = ink(c, v, haze || 0);
  const L = Math.min(1, sky.luminance(c)), hue = c.map((x) => 1 + 0.5 * (x - L));
  const f = (lift === undefined ? 1.6 : lift) * (0.45 + 0.55 * L);
  return (e) => {
    const n = smooth(1, -7, e);
    if (n <= 0) return day(e);
    const s = sky.at(e, v);
    return sky.mix(day(e), sky.mix(s.map((x, i) => clamp01(x * f * hue[i])), s, haze || 0), n);
  };
};
// The water where a thing's mirror lies: the thing's ink, `m` of the way to the water's own colour there.
const mirrored = (f, v, m) => (e) => sky.mix(f(e), sky.scale(sky.at(e, v), 0.92), m);
const keyInk = (v) => sky.key(v);
const glassInk = (e) => sky.scale(sky.tone(INK.indigo, e), 0.5 * sky.dark(e));
const glassLitInk = (e) => sky.scale(sky.tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e));
const brassInk = (e) => sky.nightInk(mixc(INK.orange, INK.yellow, 0.55), e);
// A train's pane: the dark glass by day, `glint` of the way to its lit glint; lit from a low sun down, a warm lamp's
// colour behind the glass, at full from the sun's setting (the train does not run at night).
const paneInk = (glint) => (e) => {
  const glass = sky.mix(glassInk(e), glassLitInk(e), glint), lit = sky.mix([0.98, 0.72, 0.38], [1.0, 0.90, 0.66], glint);
  return sky.mix(glass, lit, smooth(8, 0, e));
};

// A canvas moved, so that a thing is drawn in coordinates of its own.
const offset = (c, dx, dy) => ({
  poly: (pts, i, s) => c.poly(pts.map(([x, y]) => [x + dx, y + dy]), i, s),
  box: (x0, y0, x1, y1, i, s) => c.box(x0 + dx, y0 + dy, x1 + dx, y1 + dy, i, s),
  ellipse: (x, y, rx, ry, i, s) => c.ellipse(x + dx, y + dy, rx, ry, i, s),
  line: (x0, y0, x1, y1, w, i) => c.line(x0 + dx, y0 + dy, x1 + dx, y1 + dy, w, i),
  X: (x) => c.X(x + dx), Y: (y) => c.Y(y + dy),
});

// ---- the palettes: one a part of the scene, inks worked out against the sky ----
function havsInks(t) {
  const P = {};
  const set = (name, defs) => { P[name] = inkSet(t, sky, name, defs); return P[name]; };

  // The clouds: cream where the light falls, lilac grey in their own shade. At night a little lighter than the sky
  // where they are lit and a little darker under.
  const CL = {lit: [0.99, 0.97, 0.93], body: [0.93, 0.92, 0.93], shade: [0.77, 0.80, 0.89], deep: [0.63, 0.69, 0.83]};
  const cloud = (name, v, haze) => set(name, [
    ["lit", pale(CL.lit, v, haze, 1.32)], ["body", pale(CL.body, v, haze, 1.2)], ["shade", pale(CL.shade, v, haze, 1.04)], ["deep", pale(CL.deep, v, haze, 0.92)]]);
  cloud("tower", 0.45, 0.03);
  FAR_CLOUDS.forEach(([haze], k) => cloud("far" + k, 0.62, haze));

  // The islet.
  const GRASS = [[0.66, 0.76, 0.38], [0.27, 0.52, 0.26]];
  const isle = [];
  for (let q = 0; q < 6; q++) isle.push(["g" + q, warm(ink(mixc(GRASS[0], GRASS[1], Math.pow(q / 5, 0.85)), 0.72, 0.1 * (1 - q / 5)), 0.5)]);
  isle.push(
    ["gLit", warm(ink([0.78, 0.84, 0.42], 0.72, 0.04), 0.5)], ["gDeep", warm(ink([0.18, 0.40, 0.24], 0.72, 0.02), 0.5)],
    ["sand", ink([0.88, 0.80, 0.62], 0.74, 0.04)], ["sandShade", ink([0.62, 0.55, 0.48], 0.74, 0.04)], ["wet", ink([0.24, 0.30, 0.34], 0.74, 0.1)],
    ["path", ink([0.84, 0.76, 0.58], 0.72, 0.05)],
    ["stone", ink([0.58, 0.59, 0.63], 0.74, 0.04)], ["stoneShade", ink([0.35, 0.36, 0.47], 0.74, 0.04)], ["stoneLit", ink([0.80, 0.80, 0.77], 0.74, 0.04)],
    ["moss", warm(ink([0.36, 0.56, 0.28], 0.74, 0.04), 0.5)], ["mossLit", warm(ink([0.66, 0.76, 0.34], 0.74, 0.04), 0.5)],
    ["fWhite", pale([0.98, 0.97, 0.92], 0.72, 0.02, 1.3)], ["fYellow", ink([0.99, 0.86, 0.32], 0.72, 0.02)], ["fPink", ink([0.94, 0.52, 0.66], 0.72, 0.02)],
    ["soil", ink([0.46, 0.34, 0.27], 0.72, 0.03)], ["soilDark", ink([0.30, 0.22, 0.21], 0.72, 0.03)], ["soilLit", ink([0.62, 0.50, 0.38], 0.72, 0.03)],
    ["key", keyInk(0.72)],
  );
  set("isle", isle);

  // The house: whitewash toned from its lit end to its shade, sea-blue woodwork.
  const WHITE = [[0.99, 0.97, 0.90], [0.70, 0.72, 0.85]];
  const house = [];
  for (let q = 0; q < 8; q++) house.push(["w" + q, pale(mixc(WHITE[0], WHITE[1], q / 7), 0.66, 0.02, 1.5)]);
  house.push(
    ["wallShadow", pale([0.58, 0.60, 0.78], 0.66, 0.02, 1.3)], ["worn", pale([0.86, 0.83, 0.78], 0.66, 0.02, 1.4)], ["plinth", ink([0.52, 0.52, 0.57], 0.68, 0.03)],
    ["frame", ink([0.24, 0.48, 0.66], 0.66, 0.02)], ["frameShade", ink([0.14, 0.32, 0.52], 0.66, 0.02)], ["shutter", ink([0.30, 0.58, 0.72], 0.66, 0.02)],
    ["leaf", ink([0.22, 0.46, 0.64], 0.67, 0.02)], ["leafDark", ink([0.13, 0.31, 0.50], 0.67, 0.02)],
    ["glass", glassInk], ["glassLit", glassLitInk], ["brass", brassInk],
    ["step", ink([0.66, 0.66, 0.68], 0.69, 0.03)], ["stepLit", ink([0.84, 0.84, 0.82], 0.69, 0.03)],
    ["box", ink([0.50, 0.36, 0.28], 0.68, 0.02)], ["green", warm(ink([0.28, 0.52, 0.26], 0.68, 0.02), 0.4)], ["bloom", ink([0.94, 0.30, 0.28], 0.68, 0.02)],
    // The lit window and the door's pane: a lamp's amber deep enough to stay under the lit lantern (R13).
    ["warm", () => [0.72, 0.37, 0.16]], ["warmRim", () => [0.54, 0.26, 0.14]], ["warmBar", () => [0.36, 0.20, 0.16]],
    ["key", keyInk(0.66)],
  );
  set("house", house);
  const TILE = [[0.92, 0.52, 0.33], [0.56, 0.26, 0.25]];
  const roofDefs = [];
  for (let q = 0; q < 6; q++) roofDefs.push(["s" + q, ink(mixc(TILE[0], TILE[1], q / 5), 0.6, 0.03)]);
  roofDefs.push(
    ["course", ink(scaleC(TILE[1], 0.8), 0.6, 0.03)], ["tileLit", ink([0.98, 0.64, 0.40], 0.6, 0.03)],
    ["eave", ink([0.30, 0.20, 0.22], 0.62, 0.03)], ["board", ink([0.60, 0.40, 0.32], 0.62, 0.03)],
    ["white", pale(WHITE[0], 0.58, 0.02, 1.5)], ["whiteShade", pale(WHITE[1], 0.58, 0.02, 1.5)],
    ["cap", ink([0.26, 0.23, 0.30], 0.57, 0.03)], ["capLit", ink([0.70, 0.42, 0.32], 0.57, 0.03)], ["key", keyInk(0.6)],
  );
  set("roof", roofDefs);

  // The tree, the bench, the clothesline and its washing.
  set("garden", [
    ["lit", warm(ink([0.66, 0.80, 0.32], 0.6, 0.03), 0.45)], ["mid", warm(ink([0.38, 0.62, 0.27], 0.6, 0.03), 0.45)],
    ["shade", warm(ink([0.21, 0.46, 0.27], 0.6, 0.03), 0.45)], ["deep", warm(ink([0.12, 0.31, 0.25], 0.6, 0.03), 0.45)],
    ["fleck", warm(ink([0.84, 0.88, 0.42], 0.6, 0.03), 0.45)],
    ["bark0", ink([0.70, 0.58, 0.45], 0.66, 0.03)], ["bark1", ink([0.50, 0.40, 0.34], 0.66, 0.03)], ["bark2", ink([0.33, 0.26, 0.27], 0.66, 0.03)],
    ["furrow", ink([0.20, 0.17, 0.22], 0.66, 0.03)],
    ["wood", ink([0.50, 0.37, 0.30], 0.72, 0.02)], ["woodLit", ink([0.76, 0.62, 0.44], 0.72, 0.02)], ["woodDark", ink([0.30, 0.22, 0.24], 0.72, 0.02)],
    ["post", ink([0.66, 0.56, 0.44], 0.7, 0.02)], ["postShade", ink([0.40, 0.33, 0.31], 0.7, 0.02)], ["cord", ink([0.26, 0.25, 0.32], 0.69, 0.04)],
    ["sheet", pale([0.98, 0.97, 0.94], 0.69, 0.02, 1.45)], ["sheetShade", pale([0.76, 0.79, 0.90], 0.69, 0.02, 1.45)],
    ["blue", ink([0.28, 0.50, 0.82], 0.69, 0.02)], ["blueDark", ink([0.18, 0.34, 0.62], 0.69, 0.02)],
    ["red", ink([0.88, 0.30, 0.26], 0.69, 0.02)], ["redDark", ink([0.62, 0.20, 0.22], 0.69, 0.02)],
    ["yellow", ink([0.97, 0.80, 0.34], 0.69, 0.02)], ["yellowDark", ink([0.78, 0.58, 0.26], 0.69, 0.02)],
    ["key", keyInk(0.62)], ["keyLow", keyInk(0.72)],
  ]);

  // The halt: the deck's planks, its edge and its piles; the boardwalk.
  const PLANK = [[0.88, 0.78, 0.60], [0.50, 0.42, 0.38]];
  const halt = [];
  const dimmed = (f) => (e) => sky.scale(f(e), 1 - 0.3 * sky.night(e));
  for (let q = 0; q < 6; q++) halt.push(["k" + q, dimmed(ink(mixc(PLANK[0], PLANK[1], 0.7 * q / 5), 0.78, 0.02))]);
  halt.push(
    ["joint", ink([0.52, 0.43, 0.37], 0.78, 0.02)], ["edge", pale([0.96, 0.95, 0.88], 0.79, 0.02, 1.4)], ["lip", dimmed(ink([0.72, 0.62, 0.48], 0.79, 0.02))],
    ["face", ink([0.27, 0.23, 0.26], 0.8, 0.02)], ["pile", ink([0.46, 0.38, 0.34], 0.8, 0.02)], ["pileLit", ink([0.68, 0.58, 0.46], 0.8, 0.02)],
    ["pileDark", ink([0.21, 0.19, 0.24], 0.8, 0.02)], ["weed", warm(ink([0.26, 0.42, 0.30], 0.8, 0.04), 0.4)],
    ["board0", dimmed(ink([0.82, 0.72, 0.56], 0.76, 0.02))], ["board1", dimmed(ink([0.68, 0.58, 0.46], 0.76, 0.02))], ["boardSide", ink([0.36, 0.30, 0.30], 0.76, 0.02)],
    ["key", keyInk(0.78)],
  );
  set("halt", halt);
  // The shelter and the name board.
  const SHED = [[0.70, 0.84, 0.76], [0.36, 0.54, 0.56]];
  const shed = [];
  for (let q = 0; q < 4; q++) shed.push(["s" + q, warm(ink(mixc(SHED[0], SHED[1], q / 3), 0.76, 0.02), 0.3)]);
  shed.push(
    ["inner", ink([0.22, 0.27, 0.36], 0.76, 0.02)], ["innerLit", ink([0.32, 0.40, 0.48], 0.76, 0.02)],
    ["tin", ink([0.56, 0.62, 0.68], 0.74, 0.02)], ["tinLit", ink([0.82, 0.86, 0.87], 0.74, 0.02)], ["tinShade", ink([0.33, 0.37, 0.50], 0.74, 0.02)],
    ["seat", ink([0.74, 0.60, 0.42], 0.77, 0.02)], ["seatDark", ink([0.40, 0.31, 0.28], 0.77, 0.02)],
    ["white", pale([0.97, 0.96, 0.90], 0.76, 0.02, 1.4)], ["whiteShade", pale([0.74, 0.76, 0.84], 0.76, 0.02, 1.4)], ["letter", ink([0.15, 0.17, 0.27], 0.76, 0.02)],
    ["buoy", ink([0.92, 0.32, 0.22], 0.76, 0.02)], ["buoyDark", ink([0.64, 0.20, 0.20], 0.76, 0.02)],
    ["postWood", ink([0.52, 0.42, 0.36], 0.76, 0.02)], ["key", keyInk(0.76)],
  );
  set("shed", shed);
  set("iron", [
    ["iron", ink([0.15, 0.18, 0.26], 0.7, 0.02)], ["ironLit", ink([0.42, 0.47, 0.58], 0.7, 0.02)], ["ironMid", ink([0.26, 0.30, 0.40], 0.7, 0.02)],
    ["glass", glassInk], ["glassLit", glassLitInk], ["brass", brassInk], ["key", keyInk(0.7)],
    // The windsock's cloth: red and white hoops, each with its underside in shade.
    ["sockRed", ink([0.84, 0.20, 0.17], 0.7, 0.02)], ["sockShade", ink([0.52, 0.13, 0.16], 0.7, 0.02)],
    ["sockWhite", pale([0.96, 0.95, 0.91], 0.7, 0.02, 1.35)], ["sockWhiteShade", pale([0.72, 0.72, 0.78], 0.7, 0.02, 1.35)],
  ]);

  // The water: the rails and the sleepers under the surface, and the mirrors.
  const RAILC = [0.88, 0.90, 0.93], CREAM = WHITE[0];
  const water = [
    ["railTop", pale(RAILC, 0.8, 0.04, 1.35)], ["railWeb", ink([0.24, 0.22, 0.29], 0.8, 0.04)],
    ["sleeper", mirrored(ink([0.34, 0.26, 0.26], 0.8, 0), 0.8, 0.5)], ["sleeperLit", mirrored(ink([0.56, 0.44, 0.38], 0.8, 0), 0.8, 0.55)],
  ];
  for (let q = 0; q < 5; q++) water.push(["sink" + q, mirrored(pale(RAILC, 0.8, 0.04, 1.35), 0.8, 0.3 + 0.14 * q)]);
  water.push(
    ["mWall", mirrored(pale(CREAM, 0.76, 0, 1.4), 0.76, 0.42)], ["mWallShade", mirrored(pale(WHITE[1], 0.76, 0, 1.4), 0.76, 0.42)],
    ["mBlue", mirrored(ink([0.20, 0.40, 0.58], 0.76, 0), 0.76, 0.45)],
    ["mRoof", mirrored(ink(TILE[0], 0.84, 0), 0.84, 0.5)], ["mRoofShade", mirrored(ink(TILE[1], 0.84, 0), 0.84, 0.5)],
    ["mGrass", mirrored(warm(ink([0.30, 0.50, 0.28], 0.75, 0), 0.5), 0.75, 0.3)], ["mGrassDark", mirrored(warm(ink([0.14, 0.30, 0.24], 0.75, 0), 0.5), 0.75, 0.2)],
    ["mLeaf", mirrored(warm(ink([0.38, 0.62, 0.27], 0.86, 0), 0.45), 0.86, 0.5)], ["mLeafDark", mirrored(warm(ink([0.16, 0.38, 0.26], 0.86, 0), 0.45), 0.86, 0.5)],
    ["mTrunk", mirrored(ink([0.40, 0.31, 0.29], 0.78, 0), 0.78, 0.45)],
    ["mPile", mirrored(ink([0.21, 0.19, 0.24], 0.82, 0), 0.82, 0.3)], ["mDeck", mirrored(ink([0.30, 0.26, 0.28], 0.82, 0), 0.82, 0.45)],
    ["mCloud", mirrored(pale(CL.lit, 0.86, 0, 1.3), 0.86, 0.5)], ["mCloudShade", mirrored(pale(CL.deep, 0.86, 0, 0.9), 0.86, 0.45)],
    ["mCloudLow", mirrored(pale(CL.lit, 0.96, 0, 1.3), 0.96, 0.58)], ["mCloudLowShade", mirrored(pale(CL.deep, 0.96, 0, 0.9), 0.96, 0.52)],
    // The lit window's mirror: its amber taken toward the water's own colour, as the wall's mirror is, more so further
    // down. Opaque runs, no light: it is the water's, not a second lamp.
    ["mPane", mirrored(() => [0.72, 0.37, 0.16], 0.76, 0.4)], ["mPaneDim", mirrored(() => [0.72, 0.37, 0.16], 0.76, 0.6)],
    ["ripple", (e) => sky.scale(sky.at(e, 0.86), 0.8)], ["rippleLow", (e) => sky.scale(sky.at(e, 0.96), 0.78)],
    // The lapping in the shallows (fore.js): the sky's light a little lighter on a ripple's lit side.
    ["glint", (e) => sky.at(e, 0.86).map((v) => Math.min(1, v * 1.13))], ["glintLow", (e) => sky.at(e, 0.96).map((v) => Math.min(1, v * 1.12))],
  );
  set("water", water);

  // What stands nearest in the shallows.
  set("fore", [
    ["stone", ink([0.56, 0.57, 0.62], 0.92, 0.03)], ["stoneShade", ink([0.32, 0.33, 0.45], 0.92, 0.03)], ["stoneLit", ink([0.80, 0.80, 0.77], 0.92, 0.03)],
    ["moss", warm(ink([0.30, 0.50, 0.28], 0.92, 0.03), 0.5)], ["mossLit", warm(ink([0.60, 0.72, 0.32], 0.92, 0.03), 0.5)],
    ["mStone", mirrored(ink([0.26, 0.27, 0.38], 0.93, 0), 0.93, 0.35)],
    ["reed", warm(ink([0.20, 0.42, 0.27], 0.9, 0.03), 0.5)], ["reedLit", warm(ink([0.52, 0.70, 0.32], 0.9, 0.03), 0.5)], ["reedHead", ink([0.44, 0.28, 0.22], 0.9, 0.03)],
    ["mReed", mirrored(warm(ink([0.20, 0.42, 0.27], 0.92, 0), 0.5), 0.92, 0.5)],
    ["hull", pale([0.95, 0.94, 0.88], 0.86, 0.02, 1.4)], ["hullShade", pale([0.70, 0.73, 0.83], 0.86, 0.02, 1.4)],
    ["gunwale", ink([0.84, 0.30, 0.22], 0.86, 0.02)], ["inside", ink([0.74, 0.58, 0.40], 0.86, 0.02)], ["insideDark", ink([0.46, 0.34, 0.29], 0.86, 0.02)],
    ["mHull", mirrored(pale([0.90, 0.90, 0.88], 0.88, 0, 1.4), 0.88, 0.45)], ["rope", ink([0.80, 0.72, 0.54], 0.86, 0.03)],
    ["pile", ink([0.46, 0.38, 0.34], 0.9, 0.02)], ["pileLit", ink([0.70, 0.60, 0.47], 0.9, 0.02)], ["pileDark", ink([0.22, 0.19, 0.24], 0.9, 0.02)],
    ["gull", pale([0.98, 0.98, 0.96], 0.88, 0.02, 1.4)], ["gullGrey", ink([0.60, 0.64, 0.72], 0.88, 0.02)], ["gullDark", ink([0.14, 0.14, 0.20], 0.88, 0.02)],
    ["beak", ink([0.96, 0.74, 0.24], 0.88, 0.02)], ["key", keyInk(0.9)],
  ]);

  // The train: bottle green under a cream band, a grey roof.
  const GREEN = [[0.22, 0.54, 0.40], [0.10, 0.30, 0.29]];
  set("train", [
    ["g0", warm(ink(GREEN[0], 0.78, 0.02), 0.25)], ["g1", warm(ink(mixc(GREEN[0], GREEN[1], 0.5), 0.78, 0.02), 0.25)], ["g2", warm(ink(GREEN[1], 0.78, 0.02), 0.25)],
    ["cream", pale([0.97, 0.92, 0.76], 0.77, 0.02, 1.35)], ["creamShade", pale([0.78, 0.75, 0.72], 0.77, 0.02, 1.35)],
    ["roof", ink([0.60, 0.64, 0.70], 0.76, 0.02)], ["roofLit", ink([0.84, 0.87, 0.89], 0.76, 0.02)], ["roofShade", ink([0.37, 0.41, 0.52], 0.76, 0.02)],
    ["glass", glassInk], ["glassLit", glassLitInk],
    // The panes: dark glass by day; from a low sun down the lamps inside are lit, warm, at full from the sun's setting.
    ["pane", paneInk(0)], ["paneLit", paneInk(0.35)],
    ["under", ink([0.16, 0.16, 0.23], 0.8, 0.02)], ["wheel", ink([0.34, 0.35, 0.44], 0.8, 0.02)],
    ["red", ink([0.86, 0.28, 0.20], 0.79, 0.02)], ["lampC", pale([0.99, 0.96, 0.84], 0.78, 0.02, 1.5)], ["brass", brassInk],
    ["mGreen", mirrored(warm(ink(GREEN[1], 0.83, 0), 0.25), 0.83, 0.35)], ["mCream", mirrored(pale([0.97, 0.92, 0.76], 0.83, 0, 1.35), 0.83, 0.45)],
    ["mRoof", mirrored(ink([0.50, 0.54, 0.62], 0.84, 0), 0.84, 0.55)], ["mPane", mirrored(paneInk(0), 0.83, 0.35)], ["foam", pale([0.97, 0.98, 0.99], 0.82, 0.1, 1.4)],
    ["key", keyInk(0.79)],
  ]);
  return P;
}
const scaleC = (c, k) => c.map((v) => v * k);

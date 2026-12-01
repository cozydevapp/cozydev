// Vision D, "Observatoriet": a small whitewashed observatory on a sandstone mesa in the desert, seen from below the
// mesa's rim. An adobe base with a door, a dome with its slit, an outside stair to a landing, a water tank, a yucca
// and a weather mast; far mesas and buttes go off in pale ranks under the text.
// x counts from the window's RIGHT edge, negative leftward; y is up from the horizon row.

const SKY_STOPS = [
  {elevation: -90, top: "#03030e", middle: "#07071c", horizon: "#0d0e2c"},
  {elevation: -18, top: "#040418", middle: "#0a0a28", horizon: "#15133c"},
  {elevation: -12, top: "#0b0830", middle: "#1e124e", horizon: "#40205e"},
  {elevation: -6, top: "#1e1058", middle: "#6a2080", horizon: "#c84468"},
  {elevation: -3, top: "#34187a", middle: "#a42c8c", horizon: "#f26444"},
  {elevation: 0, top: "#482a92", middle: "#d2408a", horizon: "#ff8a3c"},
  {elevation: 3, top: "#3a5aa8", middle: "#e074a0", horizon: "#ffb262"},
  {elevation: 8, top: "#1a8cb0", middle: "#7cc8c4", horizon: "#ffe0a8"},
  {elevation: 15, top: "#0c98ac", middle: "#58c4c0", horizon: "#f6e2bc"},
  {elevation: 30, top: "#00a0a8", middle: "#3cc0c0", horizon: "#f0dfc0"},
  {elevation: 90, top: "#009ca6", middle: "#30bcc0", horizon: "#eedcc0"},
];
const sky = makeSky(SKY_STOPS, 1.35);

const HORIZON = 0.24;
// The mesa's top, the row he walks on, over the horizon; its rim's left end.
const MESA = 156;
const RIM = -230;
// The observatory's own origin: the middle of its adobe base, on the mesa's top.
const B = {x: -108};
// The far ranks are solid right of FADE.full and gone at GONE, the palest reaching furthest in.
const FADE = {full: -246};
const GONE = [-640, -560, -480];
// The land's edge toward the text: from the far floor at the horizon down to the window's lower edge.
const EDGE = landEdge([-276, 2], [-356, -250], 26, 84, 0.42);

// The observatory, in its own coordinates: x from the base's middle, y up from the mesa's top.
// The landing is the top of a block at the base's left end; the stair runs down from it to the right, along the
// base's wall, to the door.
const BASE = {x0: -40, x1: 48, h: 40};
const DOME = {cx: 16, y: 45, r: 28};
const SLIT = {x0: 5, x1: 15, y0: 47, y1: 69};
const LAND = {x0: -84, x1: -40, h: 40};
const STEP = {run: 5, rise: 5, n: 8, wall: 4};
const DOOR = {x0: 2, x1: 26, y1: 24, arch: 6};

function generate(input) {
  const t = cozy.theme({name: "observatoriet", title: "Observatoriet", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {ink, pale, key, mix, scale, tone, nightInk} = sky;
  const smooth = sky.smoothstep;
  const clampi = (v, a, b) => Math.max(a, Math.min(b, Math.round(v)));
  // The night here is a very dark indigo, and the kit's inks keep a quarter of their light under it: rock and sand
  // would glow. `dim` takes an ink down by `k` more in the night and a little toward the sky at its height `v`;
  // `dimmed` does it to every ink of a palette but those named in `keep`.
  const dim = (f, k, v) => (e) => {
    const n = sky.night(e), c = scale(f(e), 1 - k * n);
    return v === undefined ? c : mix(c, sky.at(e, v), 0.22 * n);
  };
  // What is green keeps too much of its day under the dusk: `warm` lays more of the low sun's hue on an ink.
  const warm = (f, a) => (e) => {
    const h = sky.at(e, 1), m = Math.max(h[0], h[1], h[2], 0.001);
    const low = smooth(14, 2, e) * (1 - sky.night(e));
    return f(e).map((x, i) => x * (1 + (h[i] / m - 1) * a * low));
  };
  const dimmed = (defs, k, v, keep) => defs.map(([name, f]) => [name, keep && keep.indexOf(name) >= 0 ? f : dim(f, k, v)]);
  // Whitewash and white paint: the kit's `pale` by day and at dusk, and in the night a moonlit grey-blue that is the
  // lightest thing on the mesa, its tones kept apart by how light they are by day.
  const wash = (c, v, lift) => {
    const p = pale(c, v, 0.02, lift), L = Math.min(1, sky.luminance(c));
    const moonlit = [0.15, 0.165, 0.29].map((x) => x * (0.36 + 0.64 * L));
    return (e) => mix(p(e), moonlit, 0.92 * sky.night(e));
  };

  // ---- inks ----
  // The far ranks: red rock hazed toward the sky behind it, a crown ink and five tones for the body that thins out
  // downward.
  const ROCK_FAR = [0.80, 0.40, 0.32];
  const RANK_HAZE = [0.72, 0.58, 0.42];
  const rankInks = [];
  for (let r = 0; r < 3; r++) {
    const defs = [["crown", ink(ROCK_FAR, 0.74, RANK_HAZE[r])], ["lit", ink([0.98, 0.62, 0.42], 0.74, RANK_HAZE[r])]];
    for (let k = 0; k < 5; k++) defs.push(["t" + k, ink(ROCK_FAR, 0.76, RANK_HAZE[r] + (0.94 - RANK_HAZE[r]) * (k + 1) / 7)]);
    rankInks.push(inkSet(t, sky, "far" + r, defs));
  }

  // The mesa: eight tones of sandstone from its lit face to its shade, the cream stratum, the stains and the scrub.
  const ROCK = [[0.97, 0.60, 0.38], [0.46, 0.19, 0.25]];
  const mesaDefs = [];
  for (let q = 0; q < 8; q++) mesaDefs.push(["k" + q, ink(mixc(ROCK[0], ROCK[1], Math.pow(q / 7, 0.9)), 0.62, 0.04)]);
  mesaDefs.push(
    ["cream0", ink([1.0, 0.84, 0.62], 0.62, 0.04)], ["cream1", ink([0.92, 0.70, 0.52], 0.62, 0.04)], ["cream2", ink([0.70, 0.46, 0.42], 0.62, 0.04)],
    ["crack", ink([0.34, 0.13, 0.21], 0.62, 0.03)], ["ledge", ink([1.0, 0.76, 0.52], 0.62, 0.04)],
    ["varnish", ink([0.40, 0.17, 0.23], 0.62, 0.04)],
    ["sage", warm(ink([0.40, 0.52, 0.42], 0.6, 0.04), 0.55)], ["sageLit", warm(ink([0.68, 0.74, 0.52], 0.6, 0.04), 0.55)], ["sageShade", warm(ink([0.22, 0.32, 0.34], 0.6, 0.04), 0.55)],
    ["grass", ink([0.92, 0.76, 0.42], 0.5, 0.04)],
    ["key", ink([0.30, 0.11, 0.20], 0.62, 0.02)],
  );
  const K = inkSet(t, sky, "mesa", dimmed(mesaDefs, 0.5, 0.62));

  // The desert floor: five bands of sand from the far floor to the near, their lit crests, stones and dry grass.
  const BANDS = 5;
  const floorDefs = [];
  for (let j = 0; j < BANDS; j++) {
    const f = j / (BANDS - 1);
    const base = mixc([0.97, 0.74, 0.54], [0.66, 0.34, 0.28], Math.pow(f, 0.85));
    const haze = 0.3 * (1 - f) * (1 - f);
    floorDefs.push(["m" + j, ink(base, 0.9, haze)]);
    floorDefs.push(["c" + j, ink(mixc(base, [1.0, 0.90, 0.66], 0.5), 0.9, haze * 0.8)]);
  }
  floorDefs.push(
    ["rut", ink([0.50, 0.24, 0.25], 0.92, 0.02)],
    ["stone", ink([0.84, 0.50, 0.36], 0.9, 0.03)], ["stoneShade", ink([0.48, 0.22, 0.26], 0.9, 0.03)], ["stoneLit", ink([1.0, 0.74, 0.52], 0.9, 0.03)],
    ["grass", ink([0.94, 0.80, 0.44], 0.9, 0.03)], ["grassShade", ink([0.68, 0.48, 0.30], 0.9, 0.03)],
    ["sage", warm(ink([0.40, 0.52, 0.42], 0.9, 0.03), 0.55)], ["sageLit", warm(ink([0.68, 0.74, 0.52], 0.9, 0.03), 0.55)], ["sageShade", warm(ink([0.22, 0.32, 0.34], 0.9, 0.03), 0.55)],
    ["key", ink([0.36, 0.14, 0.20], 0.9, 0.02)],
  );
  const F = inkSet(t, sky, "floor", dimmed(floorDefs, 0.56, 0.9));

  // What grows: the yuccas and the prickly pear.
  const P = inkSet(t, sky, "flora", dimmed([
    ["leaf", ink([0.34, 0.52, 0.40], 0.85, 0.02)], ["leafLit", ink([0.66, 0.76, 0.48], 0.85, 0.02)], ["leafShade", ink([0.15, 0.30, 0.32], 0.85, 0.02)],
    ["thatch", ink([0.74, 0.56, 0.36], 0.85, 0.02)], ["thatchShade", ink([0.42, 0.27, 0.26], 0.85, 0.02)],
    ["stalk", ink([0.62, 0.56, 0.36], 0.8, 0.02)], ["bloom", dim(wash([0.99, 0.95, 0.80], 0.8, 1.3), 0.45)], ["bloomShade", dim(wash([0.84, 0.80, 0.62], 0.8, 1.1), 0.45)],
    ["pad", ink([0.36, 0.58, 0.44], 0.9, 0.02)], ["padLit", ink([0.62, 0.78, 0.52], 0.9, 0.02)], ["padShade", ink([0.18, 0.36, 0.36], 0.9, 0.02)],
    ["fruit", ink([0.90, 0.26, 0.46], 0.9, 0.02)],
    ["stone", ink([0.84, 0.50, 0.36], 0.9, 0.03)], ["stoneShade", ink([0.48, 0.22, 0.26], 0.9, 0.03)], ["stoneLit", ink([1.0, 0.74, 0.52], 0.9, 0.03)],
    ["grass", ink([0.94, 0.80, 0.44], 0.9, 0.03)],
    ["key", ink([0.30, 0.13, 0.22], 0.88, 0.02)],
  ].map(([name, f]) => [name, warm(f, 0.55)]), 0.5, 0.88, ["bloom", "bloomShade"]));

  // The observatory: whitewash from lit to shade, the dome's painted metal, the turquoise woodwork.
  const WASH = [[1.0, 0.98, 0.92], [0.60, 0.63, 0.84]];
  const METAL = [[1.0, 1.0, 0.99], [0.46, 0.55, 0.80]];
  const obsDefs = [];
  const obsOther = [];
  for (let q = 0; q < 6; q++) obsDefs.push(["w" + q, wash(mixc(WASH[0], WASH[1], q / 5), 0.42, 1.5)]);
  for (let q = 0; q < 7; q++) obsDefs.push(["d" + q, wash(mixc(METAL[0], METAL[1], Math.pow(q / 6, 1.1)), 0.36, 1.55)]);
  obsDefs.push(["shadow", wash([0.50, 0.54, 0.80], 0.42, 1.0)]);
  obsOther.push(
    ["dark", ink([0.10, 0.09, 0.22], 0.42, 0.02)],
    ["viga", ink([0.46, 0.27, 0.22], 0.42, 0.02)],
    ["turq", ink([0.06, 0.62, 0.64], 0.44, 0.02)], ["turqDark", ink([0.04, 0.38, 0.48], 0.44, 0.02)], ["turqLit", ink([0.42, 0.84, 0.78], 0.44, 0.02)],
    ["frame", ink([0.56, 0.33, 0.22], 0.44, 0.02)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["iron", ink([0.22, 0.23, 0.36], 0.4, 0.02)], ["ironLit", ink([0.48, 0.52, 0.66], 0.4, 0.02)],
    ["pot", ink([0.84, 0.42, 0.26], 0.46, 0.02)], ["potShade", ink([0.52, 0.23, 0.22], 0.46, 0.02)],
    ["adobe", ink([0.86, 0.60, 0.40], 0.46, 0.02)],
    ["chili", ink([0.86, 0.16, 0.16], 0.44, 0.02)],
    ["key", ink([0.34, 0.36, 0.62], 0.42, 0.02)],
  );
  const W = inkSet(t, sky, "obs", [...obsDefs, ...dimmed(obsOther, 0.45, 0.42, ["glass", "glassLit"])]);

  // The gear on the mesa: the tank's steel and its timber stand, the mast, the telescope, the windsock.
  const G = inkSet(t, sky, "gear", dimmed([
    ["steel0", ink([0.80, 0.86, 0.86], 0.4, 0.03)], ["steel1", ink([0.62, 0.70, 0.74], 0.4, 0.03)], ["steel2", ink([0.44, 0.50, 0.62], 0.4, 0.03)], ["steel3", ink([0.28, 0.32, 0.48], 0.4, 0.03)],
    ["rust", ink([0.72, 0.38, 0.24], 0.4, 0.03)],
    ["timber", ink([0.66, 0.44, 0.30], 0.44, 0.03)], ["timberLit", ink([0.88, 0.64, 0.42], 0.44, 0.03)], ["timberShade", ink([0.36, 0.22, 0.24], 0.44, 0.03)],
    ["iron", ink([0.22, 0.23, 0.36], 0.36, 0.02)], ["ironLit", ink([0.48, 0.52, 0.66], 0.36, 0.02)],
    ["brass", ink([1.0, 0.70, 0.16], 0.4, 0.02)], ["brassShade", ink([0.56, 0.36, 0.20], 0.4, 0.02)],
    ["white", pale([1.0, 0.99, 0.95], 0.36, 0.02, 1.5)], ["whiteShade", pale([0.66, 0.70, 0.86], 0.36, 0.02, 1.2)],
    ["sock", ink([1.0, 0.42, 0.16], 0.3, 0.02)], ["sockShade", ink([0.74, 0.24, 0.16], 0.3, 0.02)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))],
    ["key", ink([0.20, 0.20, 0.36], 0.4, 0.02)],
  ], 0.6, 0.4, ["glass"]));

  // A bush of sage: twigs from one foot, each with a tuft of leaves at its end, the ground showing between them;
  // lit to the left.
  const bush = (c, x, y, s, seed, I) => {
    const r = rng(seed * 13 + 5), n = s < 6 ? 4 : 6;
    const tufts = [];
    for (let k = 0; k < n; k++) {
      const a = Math.PI * (0.14 + 0.72 * (k + 0.2 + 0.6 * r()) / n), len = s * (0.95 + 0.5 * r());
      tufts.push([x + Math.cos(a) * len * 1.25, y + Math.sin(a) * len, s * (0.34 + 0.14 * r()), Math.cos(a)]);
    }
    c.ellipse(x + 1, y, s * 1.2, Math.max(1, s * 0.16), I.key);
    for (const [tx, ty] of tufts) c.poly([[x - 0.6, y], [x + 0.6, y], [tx + 0.5, ty], [tx - 0.5, ty]], I.key);
    for (const [tx, ty, tr, side] of tufts) {
      c.ellipse(tx, ty, tr * 1.25, tr, side > 0.3 ? I.shade : I.body);
      if (side <= 0.3) c.ellipse(tx - tr * 0.3, ty + tr * 0.3, tr * 0.7, tr * 0.5, I.lit);
      else c.ellipse(tx - tr * 0.3, ty + tr * 0.3, tr * 0.6, tr * 0.45, I.body);
    }
  };

  // ---- the far ranks: mesas, buttes and spires under the text ----
  // A landform's outline, left to right, as heights over its rank's cut row: a talus skirt to `talus` of its height,
  // then a wall, a top that may step down (`drop` from `step` of the way across), and the same down again.
  const form = (x0, x1, h, o) => {
    o = o || {};
    const tl = h * (o.talus === undefined ? 0.45 : o.talus), run = tl * (o.slope || 1.25), h2 = h - (o.drop || 0);
    const a = x0 + run, b = x1 - run * (o.right || 1);
    const pts = [[x0, o.b0 || 1], [x0 + run * 0.45, tl * 0.34], [a - 1, tl * 0.92], [a + 0.5, tl + (h - tl) * 0.5], [a + 1.5, h - 1], [a + 3, h]];
    if (o.drop) {
      const sx = a + (b - a) * (o.step || 0.5);
      pts.push([sx - 1, h + (o.bump || 0)], [sx, h2 + 1], [sx + 2, h2]);
    }
    pts.push([b - 3, h2 + (o.tilt || 0)], [b - 1.5, h2 - 1], [b - 0.5, tl + (h2 - tl) * 0.45], [b + 1, tl * 0.9], [x1 - (x1 - b) * 0.45, tl * 0.3], [x1, o.b1 || 1]);
    return pts;
  };
  const RANKS = [
    {cut: 8, rows: 34, forms: [
      form(-652, -560, 30, {drop: 6, step: 0.3, talus: 0.5}), form(-548, -530, 22, {talus: 0.62, slope: 0.5}),
      form(-516, -372, 60, {drop: 12, step: 0.62, talus: 0.4, b0: 3, b1: 4}), form(-362, -338, 44, {talus: 0.6, slope: 0.4, b0: 4, b1: 2}),
      form(-326, -180, 50, {drop: 8, step: 0.2, talus: 0.42, b0: 2}),
    ]},
    {cut: -4, rows: 38, forms: [
      form(-574, -540, 30, {talus: 0.62, slope: 0.52}), form(-528, -454, 24, {drop: 5, step: 0.7, talus: 0.5, b1: 3}),
      form(-444, -428, 36, {talus: 0.66, slope: 0.3, b0: 3}), form(-422, -410, 22, {talus: 0.7, slope: 0.34, b1: 4}),
      form(-398, -318, 42, {drop: 9, step: 0.36, talus: 0.44, b0: 4, b1: 3}), form(-306, -170, 32, {drop: 6, step: 0.5, talus: 0.5, b0: 3}),
    ]},
    {cut: -16, rows: 44, forms: [
      form(-492, -474, 20, {talus: 0.7, slope: 0.4}), form(-466, -424, 36, {talus: 0.56, slope: 0.5, b0: 2, b1: 4}),
      form(-412, -338, 22, {drop: 4, step: 0.6, talus: 0.5, b0: 4, b1: 3}), form(-330, -292, 40, {talus: 0.56, slope: 0.46, b0: 3, b1: 5}),
      form(-284, -160, 28, {drop: 6, step: 0.3, talus: 0.46, b0: 5}),
    ]},
  ];
  const far = [];
  for (let r = 0; r < 3; r++) {
    const o = RANKS[r], I = rankInks[r];
    const top = o.cut + 66;
    const s = sheet(t, "rank" + r, "far" + r, top, top - (o.cut - o.rows) + 2);
    const scr = (level) => leanScreen(s.c, FADE.full, GONE[r], o.cut + 30, 24, level);
    for (const f of o.forms) {
      const pts = f.map(([x, y]) => [x, o.cut + y]);
      s.c.poly([[f[0][0], o.cut - 1], ...pts, [f[f.length - 1][0], o.cut - 1]], I.crown, scr(1));
      // Its lit left wall: a sliver along the wall's left edge.
      const wall = pts.slice(2, 6);
      s.c.poly([...wall, ...wall.slice().reverse().map(([x, y]) => [x + 2.5, y - 1])], I.lit, scr(0.9));
    }
    // The low ground between them, uneven, so that no level line runs under the text.
    const saddle = [];
    const rr = rng(40 + r);
    for (let x = GONE[r] - 20; x <= -150; x += 9 + 9 * rr()) saddle.push([x, o.cut + 1 + 4 * rr()]);
    s.c.poly([[saddle[0][0], o.cut - 1], ...saddle, [saddle[saddle.length - 1][0], o.cut - 1]], I.crown, scr(1));
    fadeDown(s.c, GONE[r] - 20, -150, o.cut, o.rows, [I.crown, I.t0, I.t1, I.t2, I.t3, I.t4], scr);
    far.push(s.item);
  }

  // ---- the desert floor ----
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);
  const floor = sheet(t, "floor", "floor", 6, 258);
  const bands = [
    {y: 0, amp: 1.6, len: 38, seed: 11, ink: F.m0, fade: EDGE, bottom: -42, shape: (x) => -20 * smooth(-252, -374, x)},
    {y: -36, amp: 3, len: 64, seed: 12, ink: F.m1, crest: F.c1, lenses: 9, lens: 34, rim: 1.6, fade: EDGE, bottom: -84},
    {y: -72, amp: 4.5, len: 58, seed: 13, ink: F.m2, crest: F.c2, lenses: 8, lens: 40, rim: 2, fade: EDGE, bottom: -128},
    {y: -116, amp: 6, len: 66, seed: 14, ink: F.m3, crest: F.c3, lenses: 7, lens: 46, rim: 2.4, fade: EDGE, bottom: -190},
    {y: -176, amp: 7, len: 72, seed: 15, ink: F.m4, crest: F.c4, lenses: 6, lens: 52, rim: 2.6, fade: EDGE, bottom: -252},
  ];
  mounds(floor.c, -470, 0, -252, bands);
  {
    const c = floor.c, r = rng(77);
    // Ruts and cracks in the dry ground: short level strokes, darker, here and there.
    for (let q = 0; q < 26; q++) {
      const x = -330 + 326 * r(), y = -40 - 200 * r() * (0.4 + 0.6 * r()), len = 5 + 14 * r();
      if (!inside(x - len, y, 26)) continue;
      c.box(Math.round(x - len), Math.round(y), Math.round(x), Math.round(y) + 1, y < -110 ? F.rut : F.m3);
    }
    // Small stones and dry grass over the whole floor, larger toward the window's foot.
    const I = {key: F.key, stone: F.stone, stoneShade: F.stoneShade, stoneLit: F.stoneLit};
    for (let q = 0; q < 16; q++) {
      const y = -42 - 196 * (q + r()) / 16, x = -340 + 336 * r(), near = Math.min(1, -y / 200);
      if (!inside(x - 12, y, 20)) continue;
      stone(c, x, y, 2.5 + 5 * near + 2 * r(), 1.6 + 3 * near + r(), I, 0);
    }
    for (let q = 0; q < 30; q++) {
      const y = -40 - 200 * (q + r()) / 30, x = -350 + 348 * r(), near = Math.min(1, -y / 200);
      if (!inside(x - 8, y, 18)) continue;
      tuft(c, x, y, 3.5 + 5 * near + 2 * r(), 900 + q, q % 3 ? F.grass : F.grassShade);
    }
    // Sage in low clumps.
  }
  // Sage in low clumps, on a plate of its own.
  const scrub = stand(t, "scrub", "floor", 310, 200, 320, -34);
  for (const [x, y, s, seed] of [[-248, -62, 5, 1], [-196, -70, 6, 2], [-118, -66, 5, 3], [-218, -98, 8, 4], [-36, -86, 8, 5], [-284, -150, 10, 6], [-124, -206, 13, 7]]) {
    bush(scrub.c, x, y, s, seed, {body: F.sage, lit: F.sageLit, shade: F.sageShade, key: F.key});
  }

  // ---- the mesa ----
  // Its canvas counts as the window does: x from the right edge, y up from the horizon.
  const mesa = stand(t, "mesa", "mesa", 320, 216, 320, 172);
  const talus = stand(t, "talus", "mesa", 320, 80, 320, 14);
  const face = [
    [RIM, MESA], [RIM - 2, 150], [RIM - 1, 141], [RIM - 3, 132], [-227, 128], [-226, 122], [-229, 118], [-230, 98], [-228, 82], [-232, 66],
    [-240, 62], [-242, 55], [-241, 34], [-245, 14], [-252, -2], [-263, -18], [-270, -32], [-270, -44], [0, -44], [0, MESA],
  ];
  // The flutes of a cliff: pillars of uneven width, each lit on its left and in shade on its right.
  const flutes = (seed, wmin, wmax) => {
    const r = rng(seed), list = [];
    let x = -276;
    while (x < 2) { const w = wmin + (wmax - wmin) * r(); list.push([x, x + w, r()]); x += w; }
    return (x) => {
      for (const [a, b, d] of list) if (x >= a && x < b) { const u = (x - a) / (b - a); return (u < 0.28 ? -1 : u < 0.66 ? 0 : u < 0.88 ? 1 : 2) + (d < 0.25 ? 1 : 0); }
      return 0;
    };
  };
  const baseTone = (x) => 1.2 + 3.4 * smooth(-250, -10, x);
  // The face is toned in level layers, each a plate of its own (a layer's runs of columns fill a plate's shapes).
  const kOf = (q) => K["k" + q];
  const faceItems = [];
  const layer = (name, y0, y1, fl, shiftTone, inkOf) => {
    const s = stand(t, name, "mesa", 320, y1 - y0, 320, y1);
    const part = clipBand(face, 1, y0, y1);
    const x0 = Math.min(...part.map((p) => p[0]));
    toned(s.c, part, 0, x0, 0, (x) => clampi(baseTone(x) + fl(x) + shiftTone, 0, 7), inkOf);
    faceItems.push(s.item(name, 0, 0));
  };
  // The caprock: a hard dark layer in blocks, overhanging the softer rock under it. The wall under it, in tall
  // flutes; the cream stratum across it; the bench; the lower wall, more broken.
  layer("cap", 131, MESA, flutes(3, 7, 16), 2.4, kOf);
  layer("wallA", 106, 131, flutes(4, 9, 22), 0, kOf);
  layer("cream", 99, 106, flutes(4, 9, 22), 0, (q) => (q < 2 ? K.cream0 : q < 4 ? K.cream1 : K.cream2));
  layer("wallB", 62, 99, flutes(4, 9, 22), 0.4, kOf);
  layer("wallC", -44, 62, flutes(5, 12, 30), 0.9, kOf);
  {
    const c = mesa.c, r = rng(21);
    // The lower wall goes into its shade toward the right through a halftone.
    c.poly(clipBand(clipPolygon(face, 0, -150, 1), 1, -40, 57), K.k6, cozy.screen(3, 45, 0, {x0: c.X(-150), y0: 0, x1: c.X(0), y1: 0, to: 0.26}));
    // The shadow under the caprock's lip and under the bench.
    c.poly(clipBand(face, 1, 127, 131), K.crack);
    c.poly(clipBand(face, 1, 125, 127), K.k6);
    c.poly([[-240, 62], [-20, 62], [-30, 57], [-234, 58]], K.crack);
    c.poly([[-242, 62.5], [-4, 62.5], [-10, 65], [-236, 65]], K.ledge);
    c.box(RIM, MESA - 1.5, 0, MESA, K.ledge);
    // The face goes into its shade toward the right through a halftone.
    // Joints in the caprock, bedding lines in the walls, stains of desert varnish running down from the rim.
    for (let q = 0; q < 12; q++) {
      const x = Math.round(-224 + 220 * r());
      c.box(x, 133 + 8 * r(), x + 1, MESA - 2 - 3 * r(), K.crack);
    }
    for (let q = 0; q < 22; q++) {
      const y = Math.round(-30 + 150 * r()), x = -224 + 214 * r(), len = 12 + 34 * r();
      if (y > 96 && y < 108) continue;
      if (y > 56 && y < 67) continue;
      const x0 = Math.max(x, y < 60 ? -238 : -224);
      c.box(x0, y, Math.min(-1, x0 + len), y + 1, y < 60 ? K.k6 : K.k5);
    }
    for (let q = 0; q < 11; q++) {
      const x = Math.round(-220 + 212 * r()), len = 14 + 34 * r(), w = 1 + Math.round(2 * r());
      c.poly([[x, 126], [x + w, 126], [x + w * 0.6, 126 - len], [x + w * 0.3, 126 - len]], K.varnish);
    }
    // A pillar that has come loose from the wall, standing on the bench with its own block of caprock.
    const pillar = [[-248, 62], [-233, 62], [-233.5, 74], [-235, 84], [-234.5, 96], [-235.5, 103], [-241.5, 103], [-242.5, 96], [-242, 86], [-244.5, 76], [-246.5, 68]];
    toned(c, pillar, 0, -248, -233, (x) => (x < -242 ? 0 : x < -239 ? 1 : x < -236 ? 3 : 5), kOf);
    c.poly([[-244.5, 103], [-233.5, 103], [-233, 108], [-236, 111.5], [-242.5, 110.5]], K.k5);
    c.poly([[-244.5, 103], [-241, 103], [-240, 111], [-242.5, 110.5]], K.k3);
    c.box(-245, 76, -234, 77, K.k5);
    c.box(-242, 90, -235, 91, K.k5);
    c.poly([[-248, 62], [-233, 62], [-234, 60], [-246, 60]], K.crack);
    // Alcoves: shallow arches of shadow in the wall.
    for (const [x, y, w, h] of [[-192, 66, 9, 18], [-124, 66, 13, 22], [-60, 66, 8, 15]]) {
      c.ellipse(x, y + h * 0.5, w, h * 0.5, K.k6);
      c.box(x - w, y, x + w, y + h * 0.5, K.k6);
      c.ellipse(x + 1.5, y + h * 0.45, w - 2.5, h * 0.45, K.crack);
      c.box(x - w + 4, y, x + w - 1, y + h * 0.45, K.crack);
    }
    // Scrub on the bench.
    for (const [x, s] of [[-220, 4], [-158, 5], [-92, 4], [-34, 5]]) bush(c, x, 65, s, -x, {body: K.sage, lit: K.sageLit, shade: K.sageShade, key: K.crack});
    // Dry grass and pebbles along the rim.
    for (const x of [RIM + 3, -60, -48, -22, -6]) tuft(c, x, MESA, 4 + (x % 3), 300 - x, K.grass);
  }
  {
    // The talus at its foot: fallen blocks and scree, lying on the floor in front of the wall.
    const c = talus.c, r = rng(31);
    const I = (lit) => ({key: K.key, stone: lit ? K.k2 : K.k4, stoneShade: lit ? K.k5 : K.k7, stoneLit: lit ? K.ledge : K.k1});
    // Cones of scree against the wall's foot, highest under its flutes, running out to nothing at the left.
    const top = (x) => -56 + 16 * smooth(-290, -268, x) + 26 * smooth(-280, -246, x) * (0.55 + 0.45 * Math.sin(x / 17 + 1) * Math.sin(x / 41)) + 7 * Math.sin(x / 9.3) * smooth(-274, -250, x);
    const apron = [[-290, -57]];
    for (let x = -290; x <= 0; x += 6) apron.push([x, top(x)]);
    apron.push([0, top(0)]);
    apron.push([0, -58], [-150, -60]);
    c.poly(shift(apron, 1.5, -1), K.key);
    toned(c, apron, 0, -290, 0, (x) => clampi(2 + 3.2 * smooth(-250, -10, x) + (Math.sin(x / 17 + 1) * Math.sin(x / 41) > 0.1 ? -1 : 0.6), 1, 6), kOf);
    for (let q = 0; q < 30; q++) {
      const x = -270 + 266 * (q + r()) / 30, y = -58 + (top(x) + 54) * r() * 0.8, s = 2.5 + 5 * r() * (0.5 + 0.5 * smooth(-30, -60, y));
      stone(c, x, y, s * 1.3, s * 0.8, I(x < -120), 0);
    }
    for (const [x, y, rx, ry] of [[-250, -56, 13, 9], [-206, -59, 9, 6], [-150, -57, 13, 9], [-84, -60, 10, 6], [-22, -57, 14, 9]]) stone(c, x, y, rx, ry, I(x < -120), 0);
  }

  // ---- what grows ----
  // A yucca in a canvas, its foot at (x, y): a trunk in its thatch of dead leaves, a head of blades, and a stalk of
  // cream bells over it. o: {trunk, r (the head's reach), stalk, seed, lean}.
  const yucca = (c, x, y, o) => {
    const r = rng(o.seed), hx = x + (o.lean || 0), hy = y + o.trunk;
    const tw = Math.max(1.5, o.r * 0.16);
    c.poly([[x - tw + 1, y - 1], [x + tw + 1, y - 1], [hx + tw * 0.8 + 1, hy - 1], [hx - tw * 0.8 + 1, hy - 1]], P.key);
    c.poly([[x - tw, y], [x + tw, y], [hx + tw * 0.8, hy], [hx - tw * 0.8, hy]], P.thatch);
    c.poly([[x + tw * 0.1, y], [x + tw, y], [hx + tw * 0.8, hy], [hx + tw * 0.1, hy]], P.thatchShade);
    // The thatch: dead blades hanging down under the head.
    for (let k = 0; k < 7; k++) {
      const a = Math.PI * (1.12 + 0.76 * k / 6), len = o.r * (0.5 + 0.25 * r());
      c.poly([[hx - 1.2, hy], [hx + 1.2, hy], [hx + Math.cos(a) * len, hy + Math.sin(a) * len]], k > 3 ? P.thatchShade : P.thatch);
    }
    // The stalk and its bells.
    if (o.stalk) {
      const top = hy + o.r * 0.6 + o.stalk;
      c.box(hx - 0.5, hy, hx + 0.75, top - 2, P.stalk);
      const n = Math.max(4, Math.round(o.stalk / 3.4));
      for (let k = 0; k < n; k++) {
        const f = k / (n - 1), yy = top - o.stalk * 0.52 * (1 - f), w = (1.2 + o.stalk * 0.11 * Math.sin(Math.PI * (0.18 + 0.72 * f)));
        const side = k % 2 ? 1 : -1;
        c.ellipse(hx + side * w * 0.5, yy, w * 0.8, 1.5, side > 0 ? P.bloomShade : P.bloom);
      }
      c.ellipse(hx, top - 1, 1.2, 1.8, P.bloom);
    }
    // The head: blades out from its middle, the lowest drooping, lit to the left.
    const n = o.blades || 19;
    for (let k = 0; k < n; k++) {
      const a = Math.PI * (-0.2 + 1.4 * (k + 0.3 * r()) / (n - 1)), len = o.r * (0.78 + 0.3 * r());
      const tx = hx + Math.cos(a) * len, ty = hy + o.r * 0.12 + Math.sin(a) * len * 0.95;
      const nx = -Math.sin(a) * o.r * 0.085, ny = Math.cos(a) * o.r * 0.085;
      const inkOf = Math.cos(a) < -0.25 ? P.leafLit : Math.cos(a) > 0.45 ? P.leafShade : (k % 2 ? P.leaf : P.leafLit);
      c.poly([[hx + nx, hy + o.r * 0.12 + ny], [tx, ty], [hx - nx, hy + o.r * 0.12 - ny]], k % 3 === 2 && Math.abs(Math.cos(a)) < 0.4 ? P.leaf : inkOf);
    }
    c.ellipse(hx, hy + o.r * 0.14, o.r * 0.2, o.r * 0.18, P.leaf);
  };
  // The yucca at the rim, against the sky.
  const rimYucca = stand(t, "rimYucca", "flora", 44, 84, 22, 80);
  yucca(rimYucca.c, 0, 0, {trunk: 12, r: 12, stalk: 32, seed: 5, lean: -3});
  // The near things on the floor: the tall yucca with a young one beside it, the prickly pear, a boulder.
  const near = stand(t, "near", "flora", 130, 150, 60, 146);
  {
    const c = near.c;
    const I = {key: P.key, stone: P.stone, stoneShade: P.stoneShade, stoneLit: P.stoneLit};
    stone(c, 34, 0, 22, 13, I, 0);
    stone(c, 54, -2, 9, 6, I, 0);
    yucca(c, 0, 0, {trunk: 46, r: 30, stalk: 54, seed: 8, lean: 3, blades: 25});
    yucca(c, -34, -3, {trunk: 7, r: 17, stalk: 0, seed: 9, blades: 17});
    for (let q = 0; q < 5; q++) tuft(c, -50 + 24 * q, -3, 7 + (q % 3) * 2, 40 + q, P.grass);
  }
  const pear = stand(t, "pear", "flora", 70, 44, 34, 40);
  {
    const c = pear.c;
    const pads = [[-14, 7, 8, 7], [0, 9, 9, 9], [15, 7, 8, 7], [-21, 19, 6, 7], [-7, 23, 7, 8], [9, 24, 7, 8], [22, 18, 6, 6], [1, 34, 5, 5]];
    for (const [x, y, rx, ry] of pads) c.ellipse(x + 1, y - 1, rx, ry, P.key);
    for (const [x, y, rx, ry] of pads) {
      c.ellipse(x, y, rx, ry, P.pad);
      c.ellipse(x + rx * 0.3, y - ry * 0.2, rx * 0.66, ry * 0.7, P.padShade);
      c.ellipse(x - rx * 0.3, y + ry * 0.3, rx * 0.5, ry * 0.5, P.padLit);
    }
    for (const [x, y] of [[-23, 26], [-9, 31], [11, 32], [24, 24], [3, 39], [-17, 14]]) c.box(x, y, x + 2.5, y + 2.5, P.fruit);
    for (let q = 0; q < 4; q++) tuft(c, -28 + 18 * q, 0, 5 + (q % 2) * 2, 60 + q, P.grass);
  }

  // ---- the observatory ----
  const obs = stand(t, "obs", "obs", 140, 82, 88, 78);
  // The stair's line: step j's nose, down to the right from the landing's edge. Its side, as far up as `lift`
  // over the treads.
  const stairAt = (j) => [LAND.x1 + STEP.run * j, LAND.h - STEP.rise * j];
  const stairSide = (lift) => {
    const pts = [[LAND.x1, 0]];
    for (let j = 1; j < STEP.n; j++) {
      const [x, y] = stairAt(j);
      pts.push([x - STEP.run, y + lift], [x, y + lift]);
    }
    pts.push([stairAt(STEP.n - 1)[0], 0]);
    return pts;
  };
  {
    const c = obs.c;
    const wOf = (q) => W["w" + q], dOf = (q) => W["d" + q];
    // The base: battered adobe under whitewash, its parapet, the vigas' ends in a row with their shadows.
    c.poly([[BASE.x1 + 1, -1], [BASE.x1 + 2, -1], [BASE.x1, BASE.h - 1], [BASE.x1 - 1, BASE.h - 1]], W.key);
    const body = [[BASE.x0, 0], [BASE.x1 + 1, 0], [BASE.x1 - 1, BASE.h], [BASE.x0, BASE.h]];
    toned(c, body, 0, BASE.x0, BASE.x1 + 1, (x) => clampi(2 + 2.6 * smooth(-10, 50, x), 2, 4), wOf);
    c.ellipse(BASE.x1 - 4, BASE.h - 0.5, 4, 2.5, W.w3);
    c.box(BASE.x0, BASE.h, DOME.cx - DOME.r - 1, BASE.h + 1, W.w0);
    c.box(0, 0, BASE.x1, 2, W.w4);
    c.box(0, 0, BASE.x1 + 1, 1, W.w5);
    for (const x of [-25, -14, -3, 33, 42]) {
      c.poly([[x + 1, 31], [x + 3, 31], [x + 7, 24], [x + 5, 24]], W.shadow);
      c.box(x, 31, x + 3, 34, W.viga);
      c.box(x, 33, x + 3, 34, W.frame);
    }
    // The landing's block: lighter than the base, lit on its left; the shade under its edge.
    const block = [[LAND.x0 - 1, 0], [LAND.x1, 0], [LAND.x1, LAND.h], [LAND.x0 + 1, LAND.h]];
    toned(c, block, 0, LAND.x0 - 1, LAND.x1, (x) => (x < -78 ? 0 : 1), wOf);
    c.box(LAND.x0 + 1, LAND.h - 1, LAND.x1, LAND.h, W.w0);
    c.box(LAND.x0 + 2, LAND.h - 4, LAND.x1, LAND.h - 3, W.w3);
    c.box(LAND.x0 - 1, 0, LAND.x1, 1, W.w4);
    // The niche in it with a water jar, and where the plaster has fallen: adobe bricks showing.
    c.ellipse(-56, 15, 10, 7, W.shadow);
    c.box(-66, 0, -46, 15, W.shadow);
    c.ellipse(-55, 14, 8, 6, W.dark);
    c.box(-63, 0, -47, 14, W.dark);
    c.ellipse(-55, 5, 5, 5, W.pot);
    c.ellipse(-53.5, 4.5, 3.4, 4, W.potShade);
    c.box(-57, 9, -53, 12, W.pot);
    c.box(-58, 11.5, -52, 12.5, W.potShade);
    c.poly([[-84, 2], [-74, 2], [-70, 5], [-71, 9], [-75, 13], [-83, 12]], W.adobe);
    c.box(-84, 5, -70, 6, W.viga);
    c.box(-83, 9, -72, 10, W.viga);
    c.box(-79, 2, -78, 5, W.viga);
    c.box(-81, 6, -80, 9, W.viga);
    c.box(-75, 6, -74, 9, W.viga);
    c.box(-78, 10, -77, 12, W.viga);
    // The stair's shadow on the base's wall, a little over its side wall (which is drawn in front of him).
    c.poly(stairSide(STEP.wall + 2).map(([x, y]) => [x + 1.5, y]), W.shadow);
    c.poly(stairSide(0), W.w1);
    // The window, deep in the wall, turquoise woodwork; the door under the dome, arched, with one handle.
    c.box(34, 12, 46, 26, W.shadow);
    c.box(35, 13, 45, 25, W.glass);
    c.poly([[36, 15], [39, 15], [42, 23], [39, 23]], W.glassLit);
    windowFrame(c, 35, 13, 45, 25, {frame: W.turq, frameShade: W.turqDark}, {frame: 1, bars: [1, 1]});
    c.box(33, 11, 47, 12, W.w0);
    c.box(33, 10, 47, 11, W.shadow);
    door(c, DOOR.x0, DOOR.x1, 0, DOOR.y1, {frame: W.frame, leaf: W.turq, leafDark: W.turqDark, brass: W.brass}, {frame: 2, plank: 6, arch: DOOR.arch, handle: "right"});
    c.box(DOOR.x0 + 1, 1, DOOR.x0 + 2, DOOR.y1, W.turqLit);
    c.box(DOOR.x0 - 3, 0, DOOR.x1 + 4, 1, W.viga);
    // A string of chilies on the block's wall.
    c.box(-45.5, 25, -44.5, 31, W.viga);
    c.ellipse(-45, 21, 2.2, 5, W.chili);
    c.ellipse(-44.4, 17, 1.4, 2.4, W.chili);

    // The dome: its ring, then a half sphere of painted metal toned across, with the slit left open in it.
    const ring = [[DOME.cx - DOME.r - 1, BASE.h], [DOME.cx + DOME.r + 1, BASE.h], [DOME.cx + DOME.r + 1, DOME.y], [DOME.cx - DOME.r - 1, DOME.y]];
    const half = [];
    for (let k = 0; k <= 30; k++) {
      const a = Math.PI * k / 30;
      half.push([DOME.cx + DOME.r * Math.cos(a), DOME.y + DOME.r * Math.sin(a)]);
    }
    c.poly(shift(clipPolygon(half, 0, SLIT.x1 + 3, 1), 1.5, -1), W.key);
    c.box(DOME.cx + DOME.r + 1, BASE.h - 1, DOME.cx + DOME.r + 2.5, DOME.y - 1, W.key);
    toned(c, ring, 0, DOME.cx - DOME.r - 1, DOME.cx + DOME.r + 1, (x) => clampi(1 + 5 * smooth(DOME.cx - 26, DOME.cx + 26, x), 1, 6), dOf);
    c.box(DOME.cx - DOME.r - 1, DOME.y - 1, DOME.cx + DOME.r + 1, DOME.y, W.iron);
    c.box(DOME.cx - DOME.r - 1, BASE.h, DOME.cx + DOME.r + 1, BASE.h + 1, W.shadow);
    const dtone = (x) => clampi(6 * Math.pow(smooth(DOME.cx - DOME.r * 0.9, DOME.cx + DOME.r * 0.98, x), 0.9), 0, 6);
    const print = (shape, x0, x1) => { if (shape && shape.length >= 3) toned(c, shape, 0, x0, x1, dtone, dOf); };
    print(clipPolygon(half, 0, SLIT.x0, -1), DOME.cx - DOME.r, SLIT.x0);
    print(clipPolygon(half, 0, SLIT.x1, 1), SLIT.x1, DOME.cx + DOME.r);
    const mid = clipBand(half, 0, SLIT.x0, SLIT.x1);
    print(clipPolygon(mid, 1, SLIT.y0, -1), SLIT.x0, SLIT.x1);
    print(clipPolygon(mid, 1, SLIT.y1, 1), SLIT.x0, SLIT.x1);
    // Its seams: two level rings and a plumb one; a soft light high on its left.
    for (const y of [55, 64]) {
      const w = Math.sqrt(DOME.r * DOME.r - (y - DOME.y) * (y - DOME.y)) - 1.5;
      c.box(DOME.cx - w, y, SLIT.x0 - 2, y + 1, W.d2);
      c.box(SLIT.x1 + 2, y, DOME.cx + w, y + 1, W.d5);
    }
    c.box(DOME.cx + 14, DOME.y, DOME.cx + 15, DOME.y + 23, W.d6);
    c.ellipse(DOME.cx - 17, 61, 4, 5, W.d0);
    // The slit's rails, and its shutter run up over the crown.
    c.box(SLIT.x0 - 1.5, DOME.y, SLIT.x0, SLIT.y1 + 1, W.iron);
    c.box(SLIT.x1, DOME.y, SLIT.x1 + 1.5, SLIT.y1 + 1, W.iron);
    c.box(SLIT.x0 - 1.5, SLIT.y1, SLIT.x1 + 1.5, SLIT.y1 + 1.5, W.iron);
    c.box(SLIT.x0 - 1.5, SLIT.y0 - 2, SLIT.x1 + 1.5, SLIT.y0, W.iron);
    c.poly([[SLIT.x1 + 1.5, SLIT.y1 - 3], [SLIT.x1 + 12, SLIT.y1 - 6], [SLIT.x1 + 12, SLIT.y1 - 1], [SLIT.x1 + 1.5, SLIT.y1 + 3.5]], W.d3);
    c.poly([[SLIT.x1 + 1.5, SLIT.y1 + 2.5], [SLIT.x1 + 12, SLIT.y1 - 2], [SLIT.x1 + 12, SLIT.y1 - 1], [SLIT.x1 + 1.5, SLIT.y1 + 3.5]], W.d1);
  }
  // The stair's side wall, drawn over him: he goes down behind it, as behind a low parapet. Each tread's lit cap,
  // each riser's shade, and a post at its foot.
  const stairWall = stand(t, "stairWall", "obs", 44, 44, 42, 42);
  {
    const c = stairWall.c;
    c.poly(stairSide(STEP.wall), W.w1);
    for (let j = 1; j < STEP.n; j++) {
      const [x, y] = stairAt(j);
      c.box(x - STEP.run, y + STEP.wall - 1, x, y + STEP.wall, W.w0);
      c.box(x - 1, y + STEP.wall - STEP.rise, x, y + STEP.wall - 1, W.w3);
    }
    c.box(LAND.x1, 0, stairAt(STEP.n - 1)[0], 1, W.w4);
  }
  // The dark slit while no light is on: the room's dark, and the great telescope's nose in it.
  const SW = SLIT.x1 - SLIT.x0, SH = SLIT.y1 - SLIT.y0;
  const glass = stand(t, "slitGlass", "obs", SW, SH, 0, SH);
  glass.c.box(0, 0, SW, SH, W.dark);
  glass.c.poly([[4, 2], [9, 2], [6.5, 15], [1.5, 15]], W.d5);
  glass.c.poly([[4, 2], [6, 2], [3.5, 15], [1.5, 15]], W.d2);
  glass.c.poly([[1, 15], [7, 15], [6.6, 17], [0.6, 17]], W.iron);

  // The landing's railing, 8 tall, drawn over him: timber posts and a rail.
  const RAILH = cozy.reach.starRail;
  const rail = stand(t, "rail", "obs", 42, RAILH + 2, 0, RAILH + 1);
  for (let x = 0; x <= 35; x += 5) rail.c.box(x, 0, x + 1, RAILH - 1, x % 2 ? W.viga : W.frame);
  rail.c.box(0, RAILH - 1, 40, RAILH, W.frame);
  rail.c.box(0, 0, 2, RAILH, W.viga);
  rail.c.box(38, 0, 40, RAILH, W.viga);

  // The small telescope on its tripod, on the landing: its tube up to the left, the eyepiece at his side.
  const scope = stand(t, "scope", "gear", 30, 36, 20, 34);
  {
    const c = scope.c;
    c.poly([[-0.8, 14], [0.8, 14], [-4.4, 0], [-6, 0]], G.timber);
    c.poly([[-0.8, 14], [0.8, 14], [6, 0], [4.4, 0]], G.timberShade);
    c.box(-0.6, 0, 0.6, 14, G.timber);
    c.box(-2, 13, 2, 16, G.iron);
    const tube = [[5.5, 11.5], [8, 14], [-9.5, 30], [-12, 27.5]];
    c.poly(shift(tube, 1, -1), G.key);
    c.poly(tube, G.white);
    c.poly([[6.75, 12.75], [8, 14], [-9.5, 30], [-10.75, 28.75]], G.whiteShade);
    c.poly([[-7, 22.8], [-4.5, 25.3], [-10.5, 31], [-13, 28.5]], G.brass);
    c.poly([[5.5, 11.5], [8, 14], [5.5, 16.5], [3, 14]], G.brass);
    c.poly([[7.5, 10], [9.5, 12], [7.6, 13.6], [5.9, 11.9]], G.iron);
  }

  // The water tank on its timber stand, behind the base's right end.
  const tank = stand(t, "tank", "gear", 40, 66, 20, 63);
  {
    const c = tank.c;
    for (const x of [-7, 5]) c.box(x, 0, x + 2, 30, G.timberShade);
    c.line(-11, 3, 11, 26, 1.5, G.timberShade);
    c.line(11, 3, -11, 26, 1.5, G.timber);
    for (const [x, i] of [[-13, G.timberLit], [10, G.timber]]) {
      c.box(x + 1, -1, x + 4, 30, G.key);
      c.box(x, 0, x + 3, 30, i);
    }
    c.box(-13, 14, 13, 16, G.timber);
    c.box(-16, 29, 17, 32, G.key);
    c.box(-16, 30, 16, 33, G.timber);
    c.box(-16, 32, 16, 33, G.timberLit);
    const body = [[-14, 33], [14, 33], [14, 53], [-14, 53]];
    c.poly(shift(body, 1.5, -1), G.key);
    toned(c, body, 0, -14, 14, (x) => clampi(3.4 * smooth(-12, 12, x), 0, 3), (q) => G["steel" + q]);
    for (const y of [37, 42, 47]) c.box(-14, y, 14, y + 1, G.steel3);
    c.box(-14, 52, 14, 53, G.steel0);
    c.poly([[-15, 53], [15, 53], [2, 60], [-2, 60]], G.steel2);
    c.poly([[-15, 53], [-3, 53], [-0.5, 60], [-2, 60]], G.steel0);
    c.box(-0.5, 60, 0.5, 62, G.iron);
    c.poly([[6, 46], [8, 46], [7.6, 36], [6.6, 34]], G.rust);
    c.box(-1, 0, 1, 30, G.iron);
    c.box(-1, 0, 0, 30, G.ironLit);
  }

  // The weather mast at the mesa's right end: a pole, an instrument shelter with its louvres, a cross arm with a
  // vane. Its head (the cups and the windsock) is the flipbook below.
  const MAST = {x: -11, h: 92};
  const mast = stand(t, "mast", "gear", 30, MAST.h + 4, 15, MAST.h + 2);
  {
    const c = mast.c;
    c.box(-1, 0, 1, MAST.h, G.iron);
    c.box(-1, 0, 0, MAST.h, G.ironLit);
    c.box(-4, 0, 4, 2, G.iron);
    c.box(-2, 25, 11, 39, G.key);
    c.box(-3, 26, 10, 40, G.white);
    c.box(5, 26, 10, 40, G.whiteShade);
    for (const y of [29, 32, 35]) c.box(-2, y, 9, y + 1, G.steel2);
    c.poly([[-5, 40], [12, 40], [9, 43], [-2, 43]], G.steel1);
    c.box(-9, 60, 9, 61, G.iron);
    c.box(8, 61, 9, 65, G.iron);
    c.poly([[5, 65], [12, 65], [12, 68], [5, 68]], G.steel1);
    c.box(-9, 61, -8, 64, G.iron);
    c.ellipse(-8.5, 65.5, 2, 2, G.steel0);
  }
  // The mast's head in the wind: three cups going round, and the windsock streaming to the left and flapping. Eight
  // drawings, eight a second; every part moves by whole pixels.
  const HEAD = {w: 36, h: 26, ox: 28, oy: 22};
  t.flipbook("head", "gear", HEAD.w, HEAD.h, 8, (k, f) => {
    const c = canvas(f, HEAD.ox, HEAD.oy, HEAD.w, HEAD.h);
    // The windsock: a ring at the pole, then four lengths, each a little lower and narrower, waving.
    const wave = (j) => Math.round((0.6 + 0.75 * j) * Math.sin(2 * Math.PI * (k / 8 - j * 0.21)));
    c.box(-3, 4, -2, 13, G.iron);
    let x = -3, half = 4.5, y = 8.5;
    for (let j = 0; j < 4; j++) {
      const x1 = x - 6, half1 = half - 0.8, y1 = 8.5 - j * 0.6 + wave(j + 1) - (j + 1) * 0.5;
      const yy = Math.round(y1 * 2) / 2;
      c.poly([[x, y + half], [x1, yy + half1], [x1, yy - half1], [x, y - half]], j % 2 ? G.white : G.sock);
      c.poly([[x, y - half + 1.5], [x1, yy - half1 + 1.2], [x1, yy - half1], [x, y - half]], j % 2 ? G.whiteShade : G.sockShade);
      x = x1; half = half1; y = yy;
    }
    // The pole's top and the cups: one arm across, the cups at three places about it, the near ones lit.
    c.box(-1, 0, 1, 17, G.iron);
    c.box(-1, 0, 0, 17, G.ironLit);
    c.box(-6, 17, 6, 18, G.iron);
    for (let i = 0; i < 3; i++) {
      const a = 2 * Math.PI * (k / 12 + i / 3), cx = Math.round(6 * Math.cos(a)), front = Math.sin(a) > 0;
      c.box(cx - 1.5, 16, cx + 1.5, 19, front ? G.steel0 : G.steel2);
    }
  }, {fps: 8});

  // ---- places, the routine, the alarm ----
  const at = (x, y) => ({x: Math.round(-(B.x + x)), y: MESA + y, fromRight: true});
  // He stands with his middle on the stair's line: the line through the steps' noses.
  t.place("landing", at(-64, LAND.h));
  t.place("stairTop", at(LAND.x1 - 11, LAND.h));
  t.place("stairFoot", at(LAND.x1 + STEP.run * STEP.n - 11, 0));
  t.place("door", at(DOOR.x0 + 1, 0));
  t.place("slit", {x: -(B.x + (SLIT.x0 + SLIT.x1) / 2), y: MESA + (SLIT.y0 + SLIT.y1) / 2, fromRight: true});
  t.place("pane", {x: -(B.x + 40), y: MESA + 19, fromRight: true});
  t.path("landing", "stairTop", "walk");
  t.path("stairTop", "stairFoot", "walk");
  t.path("stairFoot", "door", "walk");
  t.spots({gazeTall: cozy.reach.starRail});
  t.routine([{name: "idle", when: "always", place: "landing", pose: "gaze", facingRight: false}]);
  t.alarm({place: "door", pose: "lantern", beamLayer: "beam"});

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "behind", kind: "eventsBehind", cadence: 1});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [
    far[0], far[1], far[2], floor.item, scrub.item("scrub", 0, 0),
    ...faceItems, mesa.item("mesa", 0, 0), talus.item("talus", 0, 0),
    rimYucca.item("rimYucca", RIM + 16, MESA),
    mast.item("mast", MAST.x, MESA), tank.item("tank", -40, MESA),
  ]});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "slit", ray: false, lamp: {x: -SW / 2, y: -SH / 2, w: SW, h: SH}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    glass.item("slitGlass", B.x + SLIT.x0, MESA + SLIT.y0, {when: ["not-lit"]}),
    obs.item("obs", B.x, MESA),
    scope.item("scope", B.x - 78, MESA + LAND.h),
  ]});
  t.layer({name: "lights", kind: "lights", cadence: 2, params: {fade: 4, lights: [
    {at: "pane", color: "#ffb054", radius: 11, strength: 0.42, breath: {seconds: 11, depth: 0.25}, when: ["dark", "not-asleep"]},
  ]}});
  t.layer({name: "wind", kind: "sprites", cadence: 3, items: [
    {id: "head", sprite: "head", anchor: {x: -(MAST.x - HEAD.ox), y: MESA + MAST.h - 4 + HEAD.oy, fromRight: true}},
  ]});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: [
    rail.item("rail", B.x + LAND.x0 + 2, MESA + LAND.h),
    stairWall.item("stairWall", B.x, MESA),
    pear.item("pear", -176, -84),
    near.item("near", -62, -132),
  ]});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}

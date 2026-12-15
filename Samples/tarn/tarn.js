// The tarn: a small dark lake among boulders under a low mist, a sample scene drawn in tone, the way the engine draws
// at its level: dots against smooth, things coming out of the dark through dots, light that makes the dots denser.
// Across the water the far shore is a low wood of spruce tops, dithered between two inks far apart, and a mist lies
// along its foot and sinks upward into it; the sky and the water are one toned field that goes on past the canvas, so
// the far shore runs on under the text, dark and calm, and sinks away with the fade. In front the boulders stand in the
// water, smooth on top where the sky lights them, their edges drawn in single points, sinking into dots toward the
// water, their broken reflections under them. On the largest stands a lantern. The moon hangs over the far wood and
// its path lies on the water in broken strokes of light, both a lift that follows `moonlight`, so a full moon lays a
// bright path and a new moon none; the mist's cover follows the weather's `cover`, thin on a clear night and thick
// under cloud. When the agent asks, the lantern is lit: its glass feeds the glow's wide reach, whose light the stone
// and the water take through `takes` and `lit`, so the lit faces of the boulders turn warm in denser dots up their
// flanks; when the question is urgent, the glass burns red and beats once a second.
//
// Units: points of the canvas, x from its left edge (16 pt left of the strip at 960 x 600) and u up from its bottom
// edge, which is the window's floor, since the canvas is anchored at the bottom. Cells are 2 × 2 pt with a tone of 2,
// so a tone cell is a point in density 1 (two thirds of one in 1.5); everything is worked out at each tone cell's
// centre in points, so the 1.5 is the same scene in finer dots. The core is the right 240 × 600 pt; the 60 pt over it
// are what a full screen shows.

const TAU = Math.PI * 2;
const CW = 2, TONE = 2, COLS = 128, ROWS = 330;
const WIDTH = COLS * CW, HEIGHT = ROWS * CW;            // 256 × 660 pt
const SHORE = 280;                                      // the far shore's waterline, up from the floor
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
const h2 = (a, b) => { const x = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return x - Math.floor(x); };
const h3 = (a, b, c) => { const x = Math.sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453; return x - Math.floor(x); };
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = h2(xi, yi), b = h2(xi + 1, yi), c = h2(xi, yi + 1), d = h2(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
function vnoise3(x, y, z) {
  const xi = Math.floor(x), yi = Math.floor(y), zi = Math.floor(z);
  const s = (t) => t * t * (3 - 2 * t), u = s(x - xi), v = s(y - yi), w = s(z - zi);
  const l = (dx, dy, dz) => h3(xi + dx, yi + dy, zi + dz);
  return mix(mix(mix(l(0, 0, 0), l(1, 0, 0), u), mix(l(0, 1, 0), l(1, 1, 0), u), v),
    mix(mix(l(0, 0, 1), l(1, 0, 1), u), mix(l(0, 1, 1), l(1, 1, 1), u), v), w);
}
// Two octaves, -1…1.
const fbm = (x, y) => (vnoise(x, y) * 2 - 1) * 0.65 + (vnoise(x * 2.1 + 5.3, y * 2.1 - 1.7) * 2 - 1) * 0.35;
function mulberry(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const norm = (v) => { const n = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / n, v[1] / n, v[2] / n]; };

// Every tone cell of a tone layer's frame, with its centre in points: x from the canvas's left, u up from its floor.
function eachCell(f, draw) {
  const w = f.cell.width, h = f.cell.height;
  for (let j = 0; j < f.rows; j++) {
    const u = HEIGHT - (j + 0.5) * h;
    for (let i = 0; i < f.columns; i++) draw(i, j, (i + 0.5) * w, u);
  }
}
// Only the cells of a box of points [x0, x1] × [u0, u1], for a small thing.
function eachCellIn(f, x0, x1, u0, u1, draw) {
  const w = f.cell.width, h = f.cell.height;
  const i0 = Math.max(0, Math.floor(x0 / w)), i1 = Math.min(f.columns - 1, Math.ceil(x1 / w));
  const j0 = Math.max(0, Math.floor((HEIGHT - u1) / h)), j1 = Math.min(f.rows - 1, Math.ceil((HEIGHT - u0) / h));
  for (let j = j0; j <= j1; j++) for (let i = i0; i <= i1; i++) draw(i, j, (i + 0.5) * w, HEIGHT - (j + 0.5) * h);
}

// ---- the light of the day ------------------------------------------------------------------------------------------
// Three stops: a blue night, a dusk whose sky glows rose and amber at the horizon, and a grey-green day. The scene is
// dark at every hour, so the text over its edge keeps its rim; the day is in the inks' colours, not in a brighter
// ground.
const STOPS = [
  { elevation: -12, side: "both" }, { elevation: -4, side: "both" }, { elevation: 10, side: "both" },
];
// [night, dusk, day]
const INK = {
  under: ["#04060b", "#0a0810", "#0a1012"],
  // The sky and the water: their dark, middle and pale.
  deep: ["#070b16", "#1a1424", "#14262e"],
  air: ["#1c2a44", "#6a4660", "#4a7484"],
  pale: ["#7e94b8", "#f2a678", "#b8d0d0"],
  // The water as the lantern's light takes it.
  wetDark: ["#1a0e08", "#24100a", "#1c120a"], wetLit: ["#c86a28", "#d87430", "#c87838"],
  // The far wood, two inks far apart.
  woodDark: ["#020409", "#08060c", "#06100c"], woodPale: ["#5a6c8e", "#b07c84", "#6c9282"],
  // The mist, two inks far apart.
  mistDark: ["#1a2840", "#5a3c54", "#40687a"], mistPale: ["#b4c4dc", "#f4cab4", "#dce8e6"],
  // The stone, and the stone as the lantern's light takes it.
  stoneDark: ["#06080c", "#0c0a0e", "#0c1010"], stoneMid: ["#2a3242", "#4c3c46", "#465250"],
  stonePale: ["#94a2b8", "#d4b0a4", "#aab8b0"],
  litDark: ["#2a1408", "#2e1608", "#2a1808"], litMid: ["#8c4818", "#9a501c", "#8c5420"], litPale: ["#ffc274", "#ffc87c", "#ffcc88"],
  // The lantern: its iron, its dark glass, its flame, and the urgency's red.
  iron: ["#020203", "#040304", "#040505"], ironEdge: ["#2a2622", "#3a302a", "#3a3630"],
  glassDark: ["#0e0a08", "#140e0a", "#141210"], glassDim: ["#3a2a1a", "#4a3220", "#4a3a28"],
  flameDark: ["#5a2408", "#5a2408", "#5a2408"], flame: ["#ffae4a", "#ffae4a", "#ffb050"], flameHot: ["#fff0c8", "#fff0c8", "#fff4d0"],
  redDark: ["#4a0804", "#4a0804", "#4a0804"], red: ["#ff3018", "#ff3018", "#ff3420"], redHot: ["#ff9070", "#ff9070", "#ff9878"],
};

// The field's tones from the canvas's top down: [u up from the floor, tone], the first at the top and the last at the
// floor, which g.tone takes as shares of its length.
// A tone that falls on an ink of the ramp (0.5 here, the middle one) lays that ink alone, flat and undithered, so the
// sky's glow at the horizon stays under it, its light in denser dots of the middle ink.
const FIELD = [[HEIGHT, 0.14], [SHORE + 160, 0.24], [SHORE + 40, 0.36], [SHORE + 6, 0.47],
  [SHORE, 0.34], [SHORE - 90, 0.18], [0, 0.05]];
// The field's tone at u, as g.tone lays it.
function fieldTone(u) {
  for (let k = 1; k < FIELD.length; k++) {
    if (u >= FIELD[k][0]) return mix(FIELD[k][1], FIELD[k - 1][1], (u - FIELD[k][0]) / (FIELD[k - 1][0] - FIELD[k][0]));
  }
  return FIELD[FIELD.length - 1][1];
}

// ---- the far shore -------------------------------------------------------------------------------------------------
// A row of spruce tops along the far shore: narrow spires, taller toward the right where the shore rises, thinning to
// a low ragged bank toward the strip's left edge and gone under the text.
const SPRUCES = (() => {
  const r = mulberry(11), out = [];
  for (let x = 6; x < WIDTH + 12;) {
    const rise = smooth(20, 190, x);
    const h = (6 + 22 * rise) * (0.45 + 0.75 * r());
    out.push({ x, h, w: 0.3 + 0.15 * r() });
    x += 2.5 + 4 * r();
  }
  return out;
})();
// The wood's height over the waterline at x, in points: the bank, and the spires on it with their tiers notched.
function woodTop(x) {
  let top = (4 + 9 * smooth(10, 180, x) + 3 * fbm(x / 22, 3.1)) * smooth(14, 70, x);
  for (const s of SPRUCES) {
    const d = Math.abs(x - s.x), half = s.h * s.w;
    if (d > half) continue;
    // A spire whose flanks step out in tiers, a little ragged.
    const along = 1 - d / half;
    const tiers = 0.85 + 0.15 * Math.abs(Math.sin(along * 9 + s.x));
    top = Math.max(top, (4 + s.h * along * tiers) * smooth(14, 70, x));
  }
  return top;
}

// A far fell behind the wood, its long back paler than the wood since it is farther.
function ridgeTop(x) {
  return 30 + 34 * smooth(-40, 230, x) - 10 * smooth(150, 256, x) + 6 * fbm(x / 40, 7.7) + 2 * fbm(x / 9, 1.3);
}

// How many of a block's 4 × 4 samples the wood and the fell cover, the block w × h pt about (x, u). The fell sinks
// toward the strip's left edge by its height, the wood by how much of it stands.
function shoreIn(x, u, w, h) {
  let wood = 0, fell = 0, n = 0;
  for (let sy = 0; sy < 4; sy++) for (let sx = 0; sx < 4; sx++) {
    const px = x + (sx - 1.5) / 4 * w, pu = u + (sy - 1.5) / 4 * h;
    n++;
    if (pu < SHORE - 6) continue;
    if (pu <= SHORE + woodTop(px) && h2(px * 3.1, pu * 1.7) < smooth(-10, 50, px)) wood++;
    else if (pu <= SHORE + ridgeTop(px) * smooth(-20, 110, px)) fell++;
  }
  return { wood, fell, n };
}

// ---- the boulders --------------------------------------------------------------------------------------------------
// Each a rounded dome of granite standing in the water: its middle x, its foot (the waterline at it, up from the floor),
// its half width and its height over the water. The nearer the lower its foot and the larger it is.
const BOULDERS = [
  { x: 146, foot: 214, rx: 11, h: 8, lean: 0.1, seed: 5 },
  { x: 100, foot: 150, rx: 24, h: 22, lean: -0.15, seed: 3 },
  { x: 58, foot: 44, rx: 40, h: 34, lean: 0.2, seed: 7, crack: -6 },
  { x: 196, foot: 80, rx: 66, h: 88, lean: -0.12, seed: 9, crack: -22 },
];
// The light on the stone: the sky and the moon from the upper left.
const SUN = norm([-0.45, 0.8, 0.4]);
// How far (x, u) lies inside boulder b, the outline ragged; under 1 is inside. Over the foot a dome flattened on top,
// under it the stone goes on a little before the water takes it.
function inside(b, x, u) {
  const rag = 1 + 0.1 * fbm(x / 11 + b.seed, u / 11) + 0.03 * fbm(x / 3 + b.seed, u / 3);
  if (u >= b.foot) {
    const du = (u - b.foot) / b.h;
    // It leans a little, its crown off its middle, and its top is flattened by the ice that went over it.
    const dx = (x - b.x - b.lean * b.rx * du) / b.rx;
    return (Math.pow(Math.abs(dx), 2.2) + Math.pow(du, 3.2)) * rag;
  }
  // Under the waterline it draws in, as a stone seen through dark water does.
  const dx = (x - b.x) / b.rx, du = (b.foot - u) / (b.h * 0.3);
  return (Math.pow(Math.abs(dx) * (1 + 0.6 * du), 2.2) + du * du) * rag;
}
// The stone's top over x, for what stands on it.
function boulderTop(b, x) {
  let u = b.foot;
  while (u < b.foot + b.h + 4 && inside(b, x, u + 0.5) < 1) u += 0.5;
  return u;
}
// The tone of the stone at (x, u) and whether it is the edge of the outline (a point in from it).
function stoneTone(b, x, u) {
  const dx = (x - b.x) / b.rx, du = Math.max(0, (u - b.foot) / b.h);
  const nz = Math.sqrt(Math.max(0, 1 - Math.min(1, dx * dx * 0.8 + du * du * 0.9)));
  const n = norm([dx * 1.1, 0.35 + du * 1.3, nz * 0.8]);
  const lit = Math.max(0, n[0] * SUN[0] + n[1] * SUN[1] + n[2] * SUN[2]);
  // Lichen and grain in the granite, a slow mottle.
  const mottle = 0.07 * fbm(x / 5 + b.seed * 3, u / 4) + 0.04 * fbm(x / 1.6, u / 1.6);
  // The foot is darker where the water's dark rises into it.
  const foot = smooth(b.foot - 2, b.foot + b.h * 0.45, u);
  // A wet sheen a few points over the waterline, where the stone gives back the sky.
  const wet = 0.26 * Math.exp(-Math.pow((u - b.foot - 1) / 5, 2));
  return clamp((0.07 + 0.5 * Math.pow(lit, 1.4)) * (0.7 + 0.3 * foot) + mottle + wet, 0.02, 0.92);
}

// Whether (x, u) lies on a boulder or on its reflection, where nothing on the water's face shows.
function underStone(x, u) {
  for (const b of BOULDERS) {
    if (Math.abs(x - b.x) > b.rx * 1.2 + 2) continue;
    if (inside(b, x, u) < 1.08) return true;
    if (u < b.foot && u > b.foot - b.h * 1.1 && inside(b, x, 2 * b.foot - u) < 1.05) return true;
  }
  return false;
}

// ---- the lantern ---------------------------------------------------------------------------------------------------
// On the largest boulder, a little right of its crown: an iron lantern 7 pt wide, its glass 3 × 5 pt.
const BIG = BOULDERS[3];
const LAMP_X = 158;
const LAMP_U = (() => boulderTop(BIG, LAMP_X) - 1)();
// What of the lantern lies at (x, u): "iron", "edge", "glass" or nothing.
function lantern(x, u) {
  const dx = x - LAMP_X, du = u - LAMP_U;
  if (du < 0 || du > 16) return null;
  if (du < 1.5) return Math.abs(dx) <= 4 ? "iron" : null;                    // its foot
  if (du < 10.5) {                                                             // its body
    if (Math.abs(dx) <= 1.6 && du >= 3 && du <= 9) return "glass";
    if (Math.abs(dx) <= 3.2) return Math.abs(dx) > 2.4 ? "edge" : "iron";
    return null;
  }
  if (du < 12.5) return Math.abs(dx) <= 4 - (du - 10.5) ? "iron" : null;      // its roof
  const ring = Math.hypot(dx, du - 14);                                        // the ring it hangs by
  return ring > 1.1 && ring < 2.2 ? "iron" : null;
}

// ---- the moon ------------------------------------------------------------------------------------------------------
const MOON_X = 96, MOON_U = 400, MOON_R = 8;

function generate() {
  const g = cozy.glyphs({
    name: "tarn", title: "Tarn", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "bottom", cell: [CW, CW], densities: [1, 1.5], tone: TONE },
  });
  g.rim([[-10, 0.6], [0, 0.75], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));

  // Every ink before anything is drawn, so each density's file holds the same list.
  const ink = {};
  ink.under = g.ink(INK.under);                         // ink 0: what lies under everything, and under the text
  for (const key of Object.keys(INK)) if (key !== "under") ink[key] = g.ink(INK[key]);

  // The lantern's light: a wide reach that climbs the boulders and lies on the water, and a near one for its halo.
  g.glow({ wide: { reach: 64, gain: 11 }, near: { reach: 12, gain: 6 }, haze: 0.04 });

  // The surfaces. The sky and the water in fine blue-noise dots, taking the lantern's light warm; the far wood and the
  // mist each between two inks far apart in coarse Bayer, so they read as one weave of dots; the stone near smooth, a
  // blend more than a step, in fine blue noise, warm where the lantern lights it; the lantern's iron and glass.
  const sky = g.surface({ ramp: [ink.deep, ink.air, ink.pale], grain: 0.5, threshold: "blue", takes: 0.05,
    lit: [ink.wetDark, ink.wetLit, ink.litPale] });
  const water = g.surface({ ramp: [ink.deep, ink.air, ink.pale], grain: 0.5, threshold: "blue", takes: 1.2,
    lit: [ink.wetDark, ink.wetLit, ink.litPale] });
  const glint = g.surface({ ramp: [ink.wetDark, ink.wetLit, ink.litPale], grain: 0.5, threshold: "blue" });
  const redGlint = g.surface({ ramp: [ink.redDark, ink.red, ink.redHot], grain: 0.5, threshold: "blue" });
  const wood_ = g.surface({ ramp: [ink.woodDark, ink.woodPale], grain: 0.5, threshold: "bayer", takes: 0.6 });
  const fellSurface = g.surface({ ramp: [ink.woodDark, ink.woodPale], grain: 0.5, threshold: "blue" });
  const mist = g.surface({ ramp: [ink.mistDark, ink.mistPale], grain: 0.5, threshold: "blue", takes: 0.8,
    lit: [ink.litDark, ink.litPale] });
  const stone = g.surface({ ramp: [ink.stoneDark, ink.stoneMid, ink.stonePale], dither: 0.3, grain: 0.5,
    threshold: "blue", takes: 3, lit: [ink.litDark, ink.litMid, ink.litPale] });
  const iron = g.surface({ ramp: [ink.iron, ink.ironEdge], dither: 0, takes: 0.6 });
  const glassOff = g.surface({ ramp: [ink.glassDark, ink.glassDim], dither: 0 });
  const flame = g.surface({ ramp: [ink.flameDark, ink.flame, ink.flameHot], dither: 0, emits: { strength: 4, reach: "wide" } });
  const halo = g.surface({ ramp: [ink.flameDark, ink.flame], dither: 0, emits: { strength: 4, reach: "near" } });
  const spark = g.surface({ ramp: [ink.redDark, ink.red], grain: 0.5, threshold: "blue", emits: { strength: 4, reach: "wide" } });
  const burn = g.surface({ ramp: [ink.redDark, ink.red, ink.redHot], dither: 0, emits: { strength: 4, reach: "wide" } });

  // 1: the sky and the water, one toned field from the canvas's top over the whole scene, on past the canvas under
  // the text: the sky darkening upward from a pale band at the far shore, the shore's line, the water a darker mirror
  // of the sky, darkest at the window's floor. Its length is in units of 3 pt.
  const at = (u) => (HEIGHT - u) / HEIGHT;
  g.tone({
    name: "sky-and-water", from: "top", length: HEIGHT / 3, surface: sky,
    tones: FIELD.map(([u, tone]) => [at(u), tone]),
  });

  // 2: the water over the canvas, the same tones in a surface of its own that takes the lantern's light warm, so the
  // light lies on the water and hardly on the sky. Under the text the field goes on in the sky's surface, unlit.
  g.toneStill("water", {}, (f) => {
    eachCell(f, (i, j, x, u) => {
      if (u > SHORE) return;
      f.tone(i, j, { surface: water, tone: fieldTone(u) });
    });
  });

  // 2: the far shore, a still in steps of 4: the long back of a fell far behind, pale with distance, and in front of it
  // the wood, its spires dark and a little paler at their tips where the sky catches them. Both edges sink into the
  // sky by how much of each block they cover, so they come out of it in dots rather than in steps.
  g.toneStill("far-wood", { step: 4 }, (f) => {
    eachCell(f, (i, j, x, u) => {
      if (u < SHORE - 8 || u > SHORE + 80) return;
      const { wood, fell, n } = shoreIn(x, u, f.cell.width, f.cell.height);
      if (wood + fell === 0) return;
      const cover = (wood + fell) / n;
      if (wood >= fell) {
        const top = woodTop(x), rel = (u - SHORE) / Math.max(4, top);
        const tone = clamp(0.03 + 0.12 * smooth(0.7, 1, rel) + 0.02 * fbm(x / 6, u / 6), 0.01, 0.18);
        f.tone(i, j, cover >= 0.98 ? { surface: wood_, tone } : { surface: wood_, tone, coverage: cover });
      } else {
        const tone = clamp(0.24 - 0.08 * smooth(SHORE, SHORE + 60, u) + 0.04 * fbm(x / 10, u / 8), 0.1, 0.34);
        f.tone(i, j, cover >= 0.98 ? { surface: fellSurface, tone } : { surface: fellSurface, tone, coverage: cover });
      }
    });
  });

  // 3: the stars, a lift of single points over the sky while it is dark, fewer near the horizon's glow.
  g.toneStill("stars", { lift: true }, (f) => {
    const r = mulberry(23);
    const per = f.cell.width * f.cell.height;
    eachCell(f, (i, j, x, u) => {
      if (u < SHORE + 70 || x < 8) return;
      if (r() > 0.0016 * per * smooth(SHORE + 70, SHORE + 200, u)) return;
      f.tone(i, j, { tone: 0.25 + 0.45 * r() * r() });
    });
  }).when("dark");

  // 4: the moon and its path on the water, a lift that follows `moonlight`: a disc over the far wood with a faint
  // halo, and under it on the water broken strokes of light, wider toward the eye and densest in the path's middle.
  g.toneStill("moon", { lift: true }, (f) => {
    eachCell(f, (i, j, x, u) => {
      const d = Math.hypot(x - MOON_X, u - MOON_U);
      if (d < MOON_R) {
        // The maria, faintly.
        const mare = 0.12 * smooth(0.3, 0.8, vnoise((x - MOON_X) / 3 + 7, (u - MOON_U) / 3));
        f.tone(i, j, { tone: 0.75 - mare });
        return;
      }
      if (d < MOON_R + 40) {
        const halo = 0.22 * Math.exp(-(d - MOON_R) / 10);
        if (halo > 0.01) f.tone(i, j, { tone: halo });
        return;
      }
    });
  }).when("!day", "in:moonlight:0.02:1").follows({ what: "lift", of: "moonlight", line: [[0, 0], [0.6, 1]], inertia: 3 });

  // The moon's path on the water, a lift loop of 4 s that follows `moonlight` as the disc does: broken strokes of
  // light, wider toward the eye and densest in the path's middle, shimmering as the ripples run through them, and
  // never on a boulder or its reflection.
  const PATH_FRAMES = 24;
  g.toneLoop("moon-path", { seconds: 4, every: 4, lift: true }, (f, k) => {
    const turn = k / PATH_FRAMES * TAU;
    eachCell(f, (i, j, x, u) => {
      if (u > SHORE - 3 || u < 4) return;
      const near = (SHORE - u) / SHORE;
      const half = 4 + 40 * near * near + 8 * near;
      const dx = (x - MOON_X) / half;
      if (Math.abs(dx) > 1.3 || underStone(x, u)) return;
      const ripple = vnoise3(x / (6 + 8 * near) + 3 + Math.cos(turn) * 0.6, u / (1.1 + 1.6 * near), Math.sin(turn) * 0.6);
      const broken = vnoise(x / 18, u / 7 + 11);
      const weight = Math.exp(-dx * dx * 2) * (0.5 + 0.5 * broken);
      const glint = smooth(1 - 0.6 * weight, 1 - 0.3 * weight, ripple) * weight;
      const sheen = 0.08 * Math.exp(-dx * dx * 3);
      const tone = Math.max(glint * 0.85, sheen);
      if (tone > 0.03) f.tone(i, j, { tone: clamp(tone, 0, 0.8) });
    });
  }).when("!day", "in:moonlight:0.02:1").follows({ what: "lift", of: "moonlight", line: [[0, 0], [0.6, 1]], inertia: 3 });

  // The water's face: a lift loop of faint horizontal streaks of paler dots, long across and thin, denser toward the
  // far shore where the water gives back the bright horizon and sparse toward the floor, running slowly over 6 s.
  const STREAK_FRAMES = 36;
  g.toneLoop("streaks", { seconds: 6, every: 4, lift: true }, (f, k) => {
    const turn = k / STREAK_FRAMES * TAU;
    eachCell(f, (i, j, x, u) => {
      if (u > SHORE - 2 || u < 2 || underStone(x, u)) return;
      const far = smooth(20, SHORE, u);
      const streak = vnoise3(x / (16 + 10 * (1 - far)) + Math.cos(turn) * 1.4, u / (0.9 + 1.2 * (1 - far)), Math.sin(turn) * 1.4);
      const edge = 0.8 - 0.12 * far;
      if (streak < edge) return;
      f.tone(i, j, { tone: clamp((streak - edge) * (0.6 + 0.6 * far) * 2.2, 0.03, 0.3) });
    });
  });

  // 5: the mist, a loop in steps of 4 sinking into what lies under it: thick along the far shore's foot and over the
  // far water, thinning upward into the wood in a ragged top and paler where it is thick, drifting slowly over 16 s and
  // gone toward the strip's left edge. Its cover follows the weather's.
  const MIST_FRAMES = 96;
  g.toneLoop("mist", { seconds: 16, every: 4, step: 4 }, (f, k) => {
    const turn = k / MIST_FRAMES * TAU;
    eachCell(f, (i, j, x, u) => {
      if (u < SHORE - 30 || u > SHORE + 66) return;
      // A block where the shore sinks into the sky is left to it: one sinking cell over another would hide it.
      const shore = shoreIn(x, u, f.cell.width, f.cell.height);
      if (shore.wood + shore.fell > 0 && shore.wood + shore.fell < shore.n * 0.98) return;
      const drift = vnoise3(x / 34 + Math.cos(turn) * 2.5, u / 10, Math.sin(turn) * 2.5);
      const fine = vnoise3(x / 12 + Math.cos(turn + 1) * 0.5 + 9, u / 6, Math.sin(turn + 1) * 0.5);
      // Its body over the waterline, its top ragged by the drift; under it a thin breath over the far water.
      // Over open water it rises high and thins to sparse dots; in front of the tall wood on the right it keeps under
      // the spires' tips, so they stand dark against the fell.
      const open = 1 - smooth(100, 140, x);
      const top = mix(SHORE + 6 + 12 * drift, SHORE + 30 + 30 * drift, open);
      const body = (1 - smooth(SHORE - 2, top, u)) * smooth(SHORE - 22, SHORE + 2, u) * smooth(6, 60, x);
      const thin = 1 - 0.6 * smooth(SHORE, top, u);
      const cover = clamp(body * thin * (0.45 + 0.7 * fine), 0, 0.95);
      if (cover < 0.04) return;
      f.tone(i, j, { surface: mist, tone: clamp(0.08 + 0.45 * body * (0.6 + 0.5 * fine), 0, 1), coverage: cover });
    });
  }).follows({ what: "cover", of: "cover", line: [[0, 0.55], [1, 1]], inertia: 20 });

  // 6: the boulders, a still in single points: smooth where the sky lights their tops, a point of pale lip along their
  // upper edge and a point of dark along their flanks, sinking into dots at the waterline, their broken reflections
  // under them on the water. The far ones first, so the near ones stand over them.
  g.toneStill("boulders", {}, (f) => {
    const w = f.cell.width;
    for (const b of BOULDERS) {
      eachCellIn(f, b.x - b.rx - 2, b.x + b.rx + 2, b.foot - b.h - 2, b.foot + b.h + 2, (i, j, x, u) => {
        const k = inside(b, x, u);
        if (k < 1) {
          let tone = stoneTone(b, x, u);
          // The edge, a point wide: lit along the top, dark down the flanks.
          if (inside(b, x, u + w) >= 1 && u > b.foot + b.h * 0.25) tone = Math.min(0.95, tone + 0.22);
          else if (u > b.foot && (inside(b, x - w, u) >= 1 || inside(b, x + w, u) >= 1)) tone = 0.03;
          // A crack down the stone's face, a dark line a point wide with a lit lip on its left.
          if (b.crack !== undefined && u > b.foot + 2) {
            const du = (u - b.foot) / b.h;
            const cx = b.x + b.crack + 7 * Math.sin(du * 4 + b.seed) + 3 * fbm(u / 6, b.seed);
            if (du < 0.85 && Math.abs(x - cx) < w * 0.6) tone = 0.02;
            else if (du < 0.85 && x < cx && cx - x < w * 1.6) tone = Math.min(0.95, tone + 0.12);
          }
          // Under the foot the stone sinks into the water in dots.
          const cover = smooth(b.foot - b.h * 0.25, b.foot + b.h * 0.3, u);
          if (cover <= 0.02) return;
          f.tone(i, j, cover >= 0.98 ? { surface: stone, tone } : { surface: stone, tone, coverage: cover });
          return;
        }
        // The reflection, the dome mirrored in the foot and broken into strokes by the ripples.
        if (u >= b.foot) return;
        const mu = 2 * b.foot - u;
        if (inside(b, x, mu) >= 1) return;
        const fall = 1 - (b.foot - u) / (b.h * 1.1);
        if (fall <= 0) return;
        const strokes = smooth(0.35, 0.6, vnoise(x / 7 + b.seed, u / 1.6));
        const cover = clamp(0.7 * fall * (0.35 + 0.65 * strokes), 0, 1);
        if (cover < 0.05) return;
        f.tone(i, j, { surface: stone, tone: stoneTone(b, x, mu) * 0.45, coverage: cover });
      });
    }
  });

  // 7: the lantern, unlit: iron and dark glass.
  g.toneStill("lantern", {}, (f) => {
    eachCellIn(f, LAMP_X - 5, LAMP_X + 5, LAMP_U - 1, LAMP_U + 17, (i, j, x, u) => {
      const part = lantern(x, u);
      if (part === "iron") f.tone(i, j, { surface: iron, tone: 0.12 });
      else if (part === "edge") f.tone(i, j, { surface: iron, tone: 0.55 });
      else if (part === "glass") f.tone(i, j, { surface: glassOff, tone: 0.25 + 0.25 * (u - LAMP_U - 3) / 6 });
    });
  });

  // 8 and 9: the lantern lit, one at a time. While the agent asks, a steady flame, hottest at its heart, and the iron
  // round the glass glowing into the near reach, the lantern's halo. When the question is urgent the glass burns red
  // and the lantern flares: a ring of red sparks sinks into the air round it and beats once a second, its reach
  // breathing from a few points to about 26, while the glass burns steady. Under it, in the water below the big
  // boulder's foot, the lantern's light lies as a broken column of warm strokes (red when urgent), down to where the
  // water mirrors it.
  const flameAt = (x, u, beat) => {
    const dx = (x - LAMP_X) / 1.6, du = (u - LAMP_U - 5.5) / 3.2;
    return clamp(beat * (0.62 + 0.38 * Math.exp(-(dx * dx + du * du) * 1.4)), 0, 1);
  };
  const lit = (surface, beat, flare, mirror) => (f) => {
    const reach = flare ? 28 : 0;
    // The reflection: strokes long across, widening toward the eye and thinning away from the column's middle.
    const low = Math.max(3, 2 * BIG.foot - LAMP_U - 10);
    eachCellIn(f, LAMP_X - 30, LAMP_X + 30, low, BIG.foot - 1, (i, j, x, u) => {
      const depth = (BIG.foot - u) / (BIG.foot - low);
      const half = flare ? 5 + 16 * depth : 3 + 9 * depth;
      const dx = (x - LAMP_X) / half;
      if (Math.abs(dx) > 1.4) return;
      const ripple = vnoise(x / (4 + 4 * depth) + 5, u / (1 + 0.8 * depth));
      const weight = Math.exp(-dx * dx * 2) * (0.4 + 0.6 * smooth(0, 0.5, depth));
      const cover = smooth(1 - 0.7 * weight, 1 - 0.35 * weight, ripple) * weight;
      if (cover > 0.08) f.tone(i, j, { surface: mirror, tone: 0.55 + 0.4 * weight, coverage: clamp(cover * 1.4, 0, 1) });
    });
    eachCellIn(f, LAMP_X - 5 - reach, LAMP_X + 5 + reach, LAMP_U - 1, LAMP_U + 17 + reach, (i, j, x, u) => {
      const part = lantern(x, u);
      if (part === "glass") { f.tone(i, j, { surface, tone: flameAt(x, u, 1) }); return; }
      if (part === "edge" || (part === "iron" && Math.abs(x - LAMP_X) < 2.6 && u > LAMP_U + 2 && u < LAMP_U + 10)) {
        f.tone(i, j, { surface: halo, tone: 0.7 });
        return;
      }
      if (part !== null || !flare || u < LAMP_U + 1) return;
      // The flare: sparks thickest just round the lantern and thinning outward, their reach breathing with the beat.
      const d = Math.hypot(x - LAMP_X, (u - LAMP_U - 6) * 0.9);
      const swell = (beat - 0.65) / 0.35;
      const cover = clamp((0.7 - 0.3 * swell) * Math.exp(-Math.max(0, d - 4) / (5.5 + 4 * swell)), 0, 1);
      if (cover > 0.08) f.tone(i, j, { surface: spark, tone: 0.5 + 0.4 * beat, coverage: cover });
    });
  };
  const BEATS = 12;
  // Sparks rise from the flare and die out as they climb, each once round the beat at its own phase and lean.
  const SPARKS = (() => {
    const r = mulberry(31), out = [];
    for (let n = 0; n < 34; n++) out.push({ x: (r() - 0.5) * 10, phase: r(), lean: (r() - 0.5) * 18, rise: 34 + 30 * r() });
    return out;
  })();
  g.toneLoop("lamp-urgent", { seconds: 1, every: 2 }, (f, k) => {
    lit(burn, 0.65 + 0.35 * (0.5 + 0.5 * Math.cos(k / BEATS * TAU)), true, redGlint)(f);
    for (const sp of SPARKS) {
      const t = (k / BEATS + sp.phase) % 1;
      const x = LAMP_X + sp.x + sp.lean * t * t, u = LAMP_U + 14 + sp.rise * t;
      const i = Math.floor(x / f.cell.width), j = Math.floor((HEIGHT - u) / f.cell.height);
      if (i < 0 || j < 0 || i >= f.columns || j >= f.rows) continue;
      f.tone(i, j, { surface: spark, tone: clamp(1 - t, 0.2, 1) });
    }
  }).either("lamp").when("urgent");
  g.toneStill("lamp-lit", {}, lit(flame, 1, false, glint)).either("lamp").when("asking");

  return g.doc();
}

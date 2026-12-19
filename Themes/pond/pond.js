// The pond: calm water, lily pads, a lotus and two buds, a willow hanging in from above and three koi, and, when the
// agent asks, the lotus lit and a dragonfly come to rest beside it; when the question is urgent, rings of warm light
// leave the lotus; and when it rains, drops fall and the water is broken up. Ported from the browser test the pond was first
// drawn in (docs/research/2026-12-10-ny-riktning/dammprov/index.html), whose numbers, palettes and shapes it keeps,
// and from the glyph probe's bake, which drew the same motifs as layers of cells.
//
// Where things lie is a form's layout (layout.js, LAYOUTS[g.form]): its canvas, its pads, lotus, buds, willow, koi,
// the dragonfly's perch and way in, the rain's drops and the lit lotus's reach. Everything here reads them from the
// form the run builds, and nothing else; the drawing, the inks and the timing are the same in every form.
//
// Units: as in the test, x and y are in strip widths of 240 pt, y from the canvas's top and x from where the layout's
// origin puts it: "right", the strip's left edge 240 pt in from the canvas's right edge, or "left", the canvas's left
// edge. The strip's canvas is 128 columns of 3 pt by 400 rows, anchored top: its rightmost 240 pt and top 600 pt are
// the test's window, the core; left of it and below it lie more pads, and the koi's paths reach out there and come back
// through the core.
//
// It is baked in two densities, 1 and 1.5 (the cells 3 pt and 2 pt), by the same code: the grid below is the density's,
// so every shape lies where it lies in points and is drawn in finer cells, with the grain it has today. What is a
// measure (the urgency's rings' thickness, the dragonfly's body and wings) is counted in points, three of them for each
// of density 1's cells; what is the grain (a mark's size in its cell, the willow's stem and its leaf a cell beside) stays
// in the density's cells. The fields' places and measures are density 1's, whatever the density.

const TAU = Math.PI * 2;
const SW = 240, LIVE = 0.4, FPS = 24;
const ONE = 3;  // density 1's cell in points, the unit of what the pond measured in cells before it had densities
// The layout of the form this run builds, set when generate begins.
let LAYOUT = null;
// A density's grid: its cell's side in points, its columns and rows, its column LEFT, where x = 0 lies (the strip's
// first column, or the canvas's first), and the cells the willow may reach in it. Set from g when generate begins, and
// for a while to each density's when the inks are made.
let CELL = ONE, COLUMNS = 0, ROWS = 0, LEFT = 0, WILLOW_REACH = null;
function setGrid(cell, columns, rows) {
  if (LAYOUT.origin !== "right" && LAYOUT.origin !== "left") {
    throw new Error("pond: a layout's origin is \"right\" or \"left\", not " + JSON.stringify(LAYOUT.origin));
  }
  CELL = cell; COLUMNS = columns; ROWS = rows; LEFT = LAYOUT.origin === "right" ? COLUMNS - SW / CELL : 0;
  WILLOW_REACH = willowReach();
}
// Density d's grid as cozy.js reckons it from the form's canvas: density 1's cell over d, its columns and rows times d.
const gridOf = (d) => [ONE / d, Math.round(LAYOUT.canvas.columns * d), Math.round(LAYOUT.canvas.rows * d)];

const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const h2 = (a, b) => { const x = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return x - Math.floor(x); };
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = h2(xi, yi), b = h2(xi + 1, yi), c = h2(xi, yi + 1), d = h2(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
function mulberry(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }

// The grid: a cell's centre in strip widths, and the cell a point lies in, in the density's cells.
const X = (i) => (i - LEFT + 0.5) * CELL / SW, Y = (j) => (j + 0.5) * CELL / SW;
const colOf = (x) => clamp(Math.floor(x * SW / CELL) + LEFT, 0, COLUMNS - 1);
const rowOf = (y) => clamp(Math.floor(y * SW / CELL), 0, ROWS - 1);
const cellOf = (x, y) => {
  const i = Math.floor(x * SW / CELL) + LEFT, j = Math.floor(y * SW / CELL);
  return (i < 0 || j < 0 || i >= COLUMNS || j >= ROWS) ? null : [i, j];
};
// A line's angle on the screen (y down) to the nearest of - \ | /.
function dirMark(a) {
  a = ((a % Math.PI) + Math.PI) % Math.PI;
  if (a < Math.PI / 8 || a >= 7 * Math.PI / 8) return "long";
  if (a < 3 * Math.PI / 8) return "backslash";
  if (a < 5 * Math.PI / 8) return "bar";
  return "slash";
}
// The test's dot radius was a share of the cell; a glyph's size is a share of half a cell.
const dot = (radius) => Math.min(1, radius * 2);

// ---- the light of the day: the test's five palettes, as stops by the sun ------------------------------------------
// `ha` is the lit lotus's halo in that light: the test's warm orange at night, cooler and paler as the day brightens,
// so that over bright water it reads as light rather than as a brown stain.
const NIGHT = { sh: [30, 58, 96], mi: [14, 30, 60], de: [6, 12, 30], gl: [190, 212, 255], li: [0.34, 0.42, 0.66],
  ha: [255, 186, 110] };
const DAWN  = { sh: [92, 128, 132], mi: [38, 74, 92], de: [14, 32, 50], gl: [255, 224, 206], li: [0.82, 0.78, 0.84],
  ha: [255, 206, 156] };
const DAY   = { sh: [70, 186, 156], mi: [22, 112, 98], de: [8, 56, 62], gl: [236, 255, 236], li: [1, 1, 1],
  ha: [244, 240, 218] };
const GOLD  = { sh: [186, 166, 74], mi: [84, 108, 58], de: [24, 52, 44], gl: [255, 228, 150], li: [1.12, 0.94, 0.62],
  ha: [255, 222, 168] };
const DUSK  = { sh: [64, 88, 136], mi: [28, 44, 90], de: [10, 18, 44], gl: [206, 204, 255], li: [0.52, 0.56, 0.9],
  ha: [248, 204, 164] };
// The test's hours by the sun: night, dawn rising, dusk and gold setting, day.
const STOPS = [
  { elevation: -12, side: "both", p: NIGHT }, { elevation: -4, side: "rising", p: DAWN },
  { elevation: -4, side: "setting", p: DUSK }, { elevation: 6, side: "setting", p: GOLD },
  { elevation: 12, side: "both", p: DAY },
];

const hex = (rgb) => "#" + rgb.map((c) => clamp(Math.round(c), 0, 255).toString(16).padStart(2, "0")).join("");
// A colour to the test's draw's 32 steps a channel, which also keeps the inks few.
const q5 = (v) => (clamp(Math.round(v), 0, 255) >> 3 << 3) | 4;

// ---- pads, the lotus, the buds, the willow ------------------------------------------------------------------------
const PAD_DARK = [22, 96, 44], PAD_LIGHT = [112, 206, 84], lx = -0.6, ly = -0.8;

// A pad's leaf at a cell: its mark, size, colour before the light, and ground; null off the leaf and in its notch.
function padLeaf(pd, i, j) {
  const dx = X(i) - pd.x, dy = Y(j) - pd.y, r = Math.hypot(dx, dy);
  if (r > pd.r) return null;
  const ang = Math.atan2(dy, dx), dn = Math.abs(Math.atan2(Math.sin(ang - pd.n), Math.cos(ang - pd.n)));
  if (dn < 0.3 && r > 0.1 * pd.r) return null;
  const rn = r / pd.r, vein = 0.5 + 0.5 * Math.cos((ang - pd.n) * 13);
  const m = clamp(0.3 + 0.45 * (1 - rn) - 0.3 * Math.pow(rn, 6) - (dx * lx + dy * ly) / pd.r * 0.18, 0, 1);
  const c = [0, 1, 2].map((k) => PAD_DARK[k] + (PAD_LIGHT[k] - PAD_DARK[k]) * m);
  if (vein > 0.93 && rn > 0.18) return { mark: dirMark(ang), size: 1, rgb: c.map((v) => v * 0.7), ground: 0.62 };
  return { mark: "dot", size: dot(rn > 0.9 ? 0.26 : 0.38), rgb: c, ground: 0.5 };
}
// Whether a pad's shadow, a little down and right of it, falls on a cell.
function padShadow(pd, i, j) {
  const cx = pd.x + 0.022, cy = pd.y + 0.032, dx = X(i) - cx, dy = Y(j) - cy, r = Math.hypot(dx, dy);
  if (r > pd.r) return false;
  const ang = Math.atan2(dy, dx), dn = Math.abs(Math.atan2(Math.sin(ang - pd.n), Math.cos(ang - pd.n)));
  return !(dn < 0.3 && r > 0.1 * pd.r);
}
// The top pad's leaf at a cell, the later pad over the earlier as the test drew them.
function leafAt(i, j) {
  let found = null;
  for (const pd of LAYOUT.pads) { const leaf = padLeaf(pd, i, j); if (leaf) found = leaf; }
  return found;
}
function budAt(i, j) {
  for (const bd of LAYOUT.buds) {
    const r = Math.hypot(X(i) - bd.x, Y(j) - bd.y);
    if (r <= bd.r) { const k = 1.15 - 0.5 * r / bd.r; return [168 * k, 44 * k, 78 * k]; }
  }
  return null;
}
// The lotus at a cell: its colour before the light and its dot's radius as the test had it; null off its petals.
function lotusAt(i, j) {
  const LOTUS = LAYOUT.lotus, R = LOTUS.r, dx = X(i) - LOTUS.x, dy = Y(j) - LOTUS.y, r = Math.hypot(dx, dy), ang = Math.atan2(dy, dx);
  const lo = Math.pow(Math.abs(Math.cos(4 * (ang - 0.3))), 0.7), li2 = Math.pow(Math.abs(Math.cos(3 * (ang + 0.5))), 0.7);
  if (r < 0.2 * R) return { rgb: [250, 208, 70], sz: 0.4 };
  if (r < 0.62 * R * (0.55 + 0.45 * li2)) {
    const m = r / (0.62 * R), e = li2 < 0.3 ? 0.78 : 1;
    return { rgb: [(214 + 41 * m) * e, (80 + 116 * m) * e, (128 + 86 * m) * e], sz: 0.4 };
  }
  if (r < R * (0.55 + 0.45 * lo)) {
    const m = r / R, e = lo < 0.3 ? 0.72 : 1;
    return { rgb: [(176 + 64 * m) * e, (44 + 106 * m) * e, (96 + 90 * m) * e], sz: 0.36 };
  }
  return null;
}
const lotusBox = () => {
  const LOTUS = LAYOUT.lotus;
  return { i0: colOf(LOTUS.x - LOTUS.r), i1: colOf(LOTUS.x + LOTUS.r), j0: rowOf(LOTUS.y - LOTUS.r),
    j1: rowOf(LOTUS.y + LOTUS.r) };
};

// The cells the willow may reach in any frame: its stems sway 0.05 at their tips, and a leaf hangs a cell beside.
// Worked out whenever a grid is set.
function willowReach() {
  const reach = new Set();
  for (const st of LAYOUT.willow) {
    const jn = rowOf(st.len);
    for (let j = 0; j <= jn; j++) {
      const sway = 0.05 * Math.pow(Y(j) / st.len, 1.5);
      for (let i = colOf(st.x - sway) - 1; i <= colOf(st.x + sway) + 1; i++) reach.add(j * COLUMNS + i);
    }
  }
  return reach;
}

// ---- koi: a head on a closed path, a spine behind it, a wave toward the tail --------------------------------------
function buildPath(pts) {
  const xs = [], ys = [], cum = [0], N = pts.length, K = 40;
  for (let i = 0; i < N; i++) {
    const p0 = pts[(i + N - 1) % N], p1 = pts[i], p2 = pts[(i + 1) % N], p3 = pts[(i + 2) % N];
    for (let k = 0; k < K; k++) {
      const t = k / K, t2 = t * t, t3 = t2 * t;
      xs.push(0.5 * (2 * p1[0] + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3));
      ys.push(0.5 * (2 * p1[1] + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3));
    }
  }
  xs.push(xs[0]); ys.push(ys[0]);
  for (let i = 1; i < xs.length; i++) cum.push(cum[i - 1] + Math.hypot(xs[i] - xs[i - 1], ys[i] - ys[i - 1]));
  return { xs, ys, cum, len: cum[cum.length - 1] };
}
function at(tab, D, out) {
  D = ((D % tab.len) + tab.len) % tab.len;
  let lo = 0, hi = tab.cum.length - 1;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (tab.cum[m] <= D) lo = m; else hi = m; }
  const f = (D - tab.cum[lo]) / (tab.cum[hi] - tab.cum[lo] || 1);
  out[0] = tab.xs[lo] + (tab.xs[hi] - tab.xs[lo]) * f; out[1] = tab.ys[lo] + (tab.ys[hi] - tab.ys[lo]) * f;
}
const M = 14, T = 5, NP = M + T + 1;
// A form's koi as they swim: its layout's, each with its path laid out and its spine's points.
const koiOf = (layout) => layout.koi.map((f) => Object.assign({}, f,
  { tab: buildPath(f.pts), px: new Float64Array(NP), py: new Float64Array(NP) }));

function spine(f, D, beats) {
  const seg = f.len / M, p = [0, 0];
  const rx = new Float64Array(NP), ry = new Float64Array(NP);
  for (let j = 0; j < NP; j++) { at(f.tab, D - j * seg, p); rx[j] = p[0]; ry[j] = p[1]; }
  for (let j = 0; j < NP; j++) {
    const a = Math.max(0, j - 1), b = Math.min(NP - 1, j + 1);
    let tx = rx[b] - rx[a], ty = ry[b] - ry[a]; const l = Math.hypot(tx, ty) || 1; tx /= l; ty /= l;
    const u = j / M, off = 0.024 * (f.len / .34) * Math.pow(Math.min(u, 1.36), 1.7) * Math.sin(TAU * (beats - u * 0.9));
    f.px[j] = rx[j] - ty * off; f.py[j] = ry[j] + tx * off;
  }
}
const bodyW = (u) => Math.min(1, Math.sqrt((u + 0.02) / 0.14)) * (1 - 0.8 * smooth(0.4, 1, u));
let sKind = 0, sU = 0, sV = 0, sW = 0, sAng = 0;  // what sample() found
function sample(f, x, y) {
  let best = 1e9, bj = 0, bt = 0, bs = 1;
  for (let j = 0; j < NP - 1; j++) {
    const ax = f.px[j], ay = f.py[j], ex = f.px[j + 1] - ax, ey = f.py[j + 1] - ay;
    const tp = clamp(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey || 1), 0, 1);
    const dx = x - (ax + ex * tp), dy = y - (ay + ey * tp), d2 = dx * dx + dy * dy;
    if (d2 < best) { best = d2; bj = j; bt = tp; bs = (ex * (y - ay) - ey * (x - ax)) < 0 ? -1 : 1; }
  }
  const u = (bj + bt) / M, v = Math.sqrt(best);
  sKind = 0; sU = u; sV = v * bs; sAng = Math.atan2(f.py[bj + 1] - f.py[bj], f.px[bj + 1] - f.px[bj]);
  if (u <= 1) {
    const w = f.wid * bodyW(u); sW = w;
    if (v <= w) sKind = 1;
    else if (u > 0.22 && u < 0.44 && v <= w + 0.034 * (f.len / .34) * Math.sin(Math.PI * (u - 0.22) / 0.22)) sKind = 3;
  } else {
    const uu = (u - 1) / (T / M), wt = f.wid * (0.2 + 1.25 * uu);
    if (uu < 0.999 && v <= wt * (0.8 + 0.3 * h2(Math.floor(u * 40), bs))) { sKind = 2; sW = wt; }
  }
}
// A koi's colour at a place on its body; `side`, when given, is which of a two-coloured coat's colours (the red or the
// dark) it is, in place of the pattern's.
function coat(f, u, vn, out, side) {
  if (f.coat === "kohaku") {
    const red = side !== undefined ? side : vnoise(u * 4.4 + f.seed, vn * 1.3 + f.seed) > 0.56 || u < 0.13;
    if (red) { out[0] = 228; out[1] = 76; out[2] = 38; } else { out[0] = 246; out[1] = 238; out[2] = 224; }
  } else if (f.coat === "yamabuki") {
    const k = Math.exp(-vn * vn * 5); out[0] = 244 + 11 * k; out[1] = 172 + 44 * k; out[2] = 50 + 62 * k;
  } else {
    const dark = side !== undefined ? side : vnoise(u * 5 + f.seed, vn * 1.5 + f.seed) > 0.6;
    if (dark) { out[0] = 86; out[1] = 90; out[2] = 102; } else { out[0] = 200; out[1] = 200; out[2] = 206; }
  }
}
// Once round its path a loop, the tail's beat a whole number of beats over it, so the last frame meets the first.
function koiTiming(f, every) {
  const frames = Math.round(f.tab.len / (f.speed * (0.55 + 0.45 * LIVE)) * FPS / every);
  const seconds = frames * every / FPS;
  return { frames, seconds, beats: Math.round(f.beat * seconds) };
}

// ---- the dragonfly ------------------------------------------------------------------------------------------------
function bez(a, b, c, f, o) {
  const g = 1 - f;
  o[0] = g * g * a[0] + 2 * g * f * b[0] + f * f * c[0]; o[1] = g * g * a[1] + 2 * g * f * b[1] + f * f * c[1];
  o[2] = Math.atan2(2 * g * (b[1] - a[1]) + 2 * f * (c[1] - b[1]), 2 * g * (b[0] - a[0]) + 2 * f * (c[0] - b[0]));
}

function generate() {
  const options = { name: "pond", title: "Pond", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: LAYOUTS.strip.canvas };
  if (LAYOUTS.screen) options.screen = LAYOUTS.screen.canvas;
  const g = cozy.glyphs(options);
  LAYOUT = LAYOUTS[g.form];
  const LOTUS = LAYOUT.lotus, PERCH = LAYOUT.perch, KOI = koiOf(LAYOUT);
  setGrid(g.cell.width, g.columns, g.rows);
  const grid = [CELL, COLUMNS, ROWS];
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: hex(s.p.li.map((v) => v * 255)) })));
  const PALETTES = STOPS.map((s) => s.p);
  // Ink 0, what lies under everything and left of the fade: the test's window behind the pond, half its deep water.
  g.ink(PALETTES.map((p) => hex(p.de.map((v) => v * 0.5))));

  // An ink by a key that fixes it, worked out a stop at a time. Every density's file must hold the same inks in the
  // same order, so all of them are made before anything is drawn (makeEveryInk), and once they are sealed a key not
  // among them stops the bake rather than give this density an ink the others lack.
  const made = new Map();
  let sealed = false;
  function inkOf(key, colourAt) {
    let n = made.get(key);
    if (n === undefined) {
      if (sealed) throw new Error("pond: the ink " + key + " was not made before the drawing (makeEveryInk)");
      n = g.ink(PALETTES.map((p) => hex(colourAt(p).map(q5)))); made.set(key, n);
    }
    return n;
  }
  const qrgb = (rgb) => rgb.map(q5);
  // A colour times the stop's light, as the test lit its pads, koi and willow.
  const lit = (rgb) => { const c = qrgb(rgb); return inkOf("li:" + c, (p) => c.map((v, k) => v * p.li[k])); };

  // ---- the water: one field of the test's twelve waves ----
  const WAVES = (() => {
    const r = mulberry(21), out = [];
    for (let i = 0; i < 12; i++) {
      const big = i < 3;
      const len = big ? [0.62, 0.45, 0.34][i] : 0.05 + 0.14 * r();
      const dir = big ? [0.35, 1.31, 2.44][i] : 2.36 + (r() - 0.5) * 2.2;
      const k = TAU / len;
      out.push({ kx: Math.cos(dir) * k, ky: Math.sin(dir) * k, speed: 0.42 * Math.sqrt(k), slope: big ? 0.30 : 0.16,
        phase: r() * TAU });
    }
    return out;
  })();
  const water = (key) => g.ink(PALETTES.map((p) => hex(p[key])));
  const waterInks = { shallow: water("sh"), middle: water("mi"), deep: water("de"), glint: water("gl") };
  g.waves({
    name: "water", waves: WAVES, caustic: [0.5, 0.45, 0.9, 1.3], live: LIVE, inks: waterInks, spark: 0.1, dashBelow: 0.24,
  }).when("!rain");
  // The water under rain: the same twelve waves, broken up by drops that fall in it and spread as rings, also in light
  // mode where the streaks are not drawn. Its live follows the wind within calm.
  // Its inks are duller, overcast: shallow and middle a quarter of the way to a grey as bright, the glint dimmed.
  const grey = (rgb) => { const y = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]; return rgb.map((v) => v * 0.75 + y * 0.25); };
  const rainWater = (key, f) => g.ink(PALETTES.map((p) => hex(f(p[key]))));
  g.waves({
    name: "water-rain", waves: WAVES, drops: { rate: 4, life: 2.2, speed: 7, wavelength: 4, strength: 3 }, caustic: [0.3, 0.45, 0.9, 1.3], live: LIVE,
    inks: { shallow: rainWater("sh", grey), middle: rainWater("mi", grey), deep: waterInks.deep,
      glint: rainWater("gl", (c) => c.map((v) => v * 0.7)) },
    spark: 0.08, dashBelow: 0.24,
  }).when("rain").follows({ of: "wind", param: "live", from: 0.4, to: 0.55, between: [3, 12] });

  // ---- the lotus, its buds and the pads ----
  // The lotus's petals in the day's light, `lit` 0...1 toward the lit lotus, a halo `hg` added. At night the lit
  // lotus is the test's warm white; from dawn on it turns a warm cream, so in the light it reads as lit, not as the
  // unlit lotus gone pale. The halo on the petals wanes smoothly as the light brightens, so the lit petals keep their
  // gaps instead of saturating to white.
  const LIT_NIGHT = [255, 240, 220], LIT_DAY = [255, 226, 160];
  const lotusInk = (rgb, lit, hg) => {
    const c = qrgb(rgb), l = Math.round(lit * 20) / 20, h = Math.round(hg * 20) / 20;
    return inkOf("lotus:" + c + ":" + l + ":" + h, (p) => c.map((v, k) => {
      const most = Math.max(...p.li), lk = v * (0.45 + 0.55 * p.li[k]), bright = 1 - 0.75 * smooth(0.66, 1, most);
      // In the light the lit lotus goes further from its own pink, which the halo cannot whiten there.
      const day = smooth(0.7, 0.82, most), le = Math.min(1, l * (1 + 0.65 * day));
      const to = LIT_NIGHT[k] + (LIT_DAY[k] - LIT_NIGHT[k]) * day;
      return lk + (to - lk) * le + p.ha[k] * h * 0.75 * bright;
    }));
  };
  function drawLotus(f, lit, hg) {
    const box = lotusBox();
    for (let j = box.j0; j <= box.j1; j++) for (let i = box.i0; i <= box.i1; i++) {
      const petal = lotusAt(i, j);
      if (!petal) continue;
      f.put(i, j, { mark: "dot", size: dot(petal.sz + 0.05 * lit), ink: lotusInk(petal.rgb, lit, hg ? hg(i, j) : 0),
        ground: 0.5 });
    }
  }
  function drawLotusAndBuds(f) {
    drawLotus(f, 0, null);
    for (const bd of LAYOUT.buds) {
      for (let j = rowOf(bd.y - bd.r); j <= rowOf(bd.y + bd.r); j++) for (let i = colOf(bd.x - bd.r); i <= colOf(bd.x + bd.r); i++) {
        const rgb = budAt(i, j);
        if (rgb) f.put(i, j, { mark: "dot", size: dot(0.4), ink: lit(rgb), ground: 0.5 });
      }
    }
  }
  // The pads: their shadows on the water, then the leaves with their veins.
  function drawPads(f) {
    for (const pd of LAYOUT.pads) {
      for (let j = rowOf(pd.y + 0.032 - pd.r); j <= rowOf(pd.y + 0.032 + pd.r); j++) {
        for (let i = colOf(pd.x + 0.022 - pd.r); i <= colOf(pd.x + 0.022 + pd.r); i++) {
          if (padShadow(pd, i, j)) f.shade(i, j, 0.55);
        }
      }
    }
    for (const pd of LAYOUT.pads) {
      for (let j = rowOf(pd.y - pd.r); j <= rowOf(pd.y + pd.r); j++) for (let i = colOf(pd.x - pd.r); i <= colOf(pd.x + pd.r); i++) {
        const leaf = padLeaf(pd, i, j);
        if (leaf) f.put(i, j, { mark: leaf.mark, size: leaf.size, ink: lit(leaf.rgb), ground: leaf.ground });
      }
    }
  }
  // A willow stem's ink and its leaves'.
  const willowStem = (st) => { const tone = 0.75 + 0.25 * st.tone; return lit([96 * tone, 152 * tone, 66 * tone]); };
  const willowLeaf = (st) => lit([150 + 70 * st.tone, 204, 70]);

  // ---- the question: the lotus lit, its light on what lies near, and the dragonfly ----
  // The lit lotus at `glow` 0...1 and a breath, its halo where the light is strong enough to show: the test's halo
  // added to the pads and buds under it, and on the water a warm dot mixed over what lies there. The halo fades in
  // from where it starts, so it has no edge.
  const BREATH = 0.93;  // the test's breath, 0.86 to 1 over 3.2 s, at its middle
  const HALO_FROM = 0.35;
  function drawLit(f, glow) {
    const R = LOTUS.r * LAYOUT.halo, reach = R * 0.8;
    const halo = (i, j) => {
      const d = Math.hypot(X(i) - LOTUS.x, Y(j) - LOTUS.y) / R;
      return glow * BREATH * Math.exp(-d * d * 2.2);
    };
    for (let j = rowOf(LOTUS.y - reach); j <= rowOf(LOTUS.y + reach); j++) {
      for (let i = colOf(LOTUS.x - reach); i <= colOf(LOTUS.x + reach); i++) {
        const hg = halo(i, j);
        if (hg < HALO_FROM || lotusAt(i, j)) continue;
        const shown = hg * smooth(HALO_FROM, HALO_FROM + 0.2, hg), add = Math.round(shown * 20) / 20;
        const bud = budAt(i, j), leaf = bud ? null : leafAt(i, j);
        if (bud || leaf) {
          const c = qrgb(bud || leaf.rgb);
          const ink = inkOf("halo:" + c + ":" + add, (p) => c.map((v, k) => v * p.li[k] + p.ha[k] * add * 0.75));
          f.put(i, j, bud ? { mark: "dot", size: dot(0.4), ink, ground: 0.5 }
            : { mark: leaf.mark, size: leaf.size, ink, ground: leaf.ground });
          continue;
        }
        if (WILLOW_REACH.has(j * COLUMNS + i)) continue;
        const through = 1 - 0.75 * shown;
        if (Math.round(through * 7) >= 7) continue;
        // The water under the halo darkened with the glow, most at the lotus, so the lit lotus has something to stand
        // against by bright water: the water's share `through` times the shade, and the dot's ink scaled so that what
        // it adds stays as it was (one cell a place, so the darkening is carried by the dot itself).
        const d = Math.hypot(X(i) - LOTUS.x, Y(j) - LOTUS.y) / reach;
        const shade = 1 - (1 - (0.42 + 0.58 * smooth(0.35, 1, d))) * glow;
        const a = Math.round(through * 7) / 7, a2 = Math.round(a * shade * 7) / 7;
        const scale = Math.round((1 - a) / (1 - a2) * 20) / 20;
        const ink = inkOf("halo-dot:" + scale, (p) => p.ha.map((v) => v * scale));
        f.put(i, j, { mark: "dot", size: 0.46, ink, through: a2, ground: 0.42 });
      }
    }
    drawLotus(f, 0.6 * glow * BREATH, halo);
  }
  // How far the lotus has opened at a frame of its opening.
  const openTicks = 12;
  const opening = (k) => smooth(0, openTicks, k + 1);

  // ---- the urgency's ink, the dragonfly and the rain's ink ----
  // Warm light in every light, a little warmer where it is dark.
  const ringInk = inkOf("urgent-ring", (p) => Math.max(...p.li) < 0.8 ? [255, 214, 140] : [255, 226, 170]);
  // The dragonfly: head, body and four wings, lit a little by the day. Its measures are in points: a body reaching
  // three of density 1's cells back from its head, a head half of one, and each wing from the body out to two of them,
  // the fore wings 0.4 of one behind the head and the hind wings 1.5. Each is a stroke laid down at `fill` steps a cell
  // of the density (one in density 1, two in 1.5), so in a denser density it is the same shape filled in with its
  // finer cells, closed as in density 1, and not the same few marks spread apart; the wings there have a row between
  // the fore and the hind. Each later mark lies over an earlier one in the same cell, the body over the wings.
  const flyInk = (rgb) => {
    const c = qrgb(rgb);
    return inkOf("fly:" + c, (p) => c.map((v) => v * (0.5 + 0.5 * Math.max(p.li[0], p.li[1], p.li[2]))));
  };
  const FLY_BODY = 3, FLY_HEAD = 0.5, FLY_WING = 2, FLY_FORE = 0.4, FLY_HIND = 1.5;  // in density 1's cells
  function drawFly(f, x, y, heading, wings, spread) {
    const fill = Math.ceil(ONE / CELL - 1e-9), one = ONE / SW, step = CELL / fill / SW;
    const hx = Math.cos(heading), hy = Math.sin(heading);
    if (wings) {
      const backs = [];
      for (let n = 0; n <= fill; n++) backs.push(n === 0 ? FLY_FORE : n === fill ? FLY_HIND : FLY_FORE + (FLY_HIND - FLY_FORE) * n / fill);
      const last = Math.round(FLY_WING * ONE / CELL * fill);
      for (const side of [-1, 1]) for (const back of backs) for (let d = fill; d <= last; d++) {
        const c = cellOf(x - hx * one * back - hy * side * d * step * spread, y - hy * one * back + hx * side * d * step * spread);
        if (c) f.put(c[0], c[1], { mark: dirMark(heading + side * (back < 1 ? 1.25 : 1.75)), ink: flyInk([214, 240, 255]), ground: 0.25 });
      }
    }
    const last = Math.round(FLY_BODY * ONE / CELL * fill);
    for (let b = 0; b <= last; b++) {
      const c = cellOf(x - hx * step * b, y - hy * step * b);
      if (c) f.put(c[0], c[1], b * CELL / fill < FLY_HEAD * ONE
        ? { mark: "dot", size: dot(0.4), ink: flyInk([130, 222, 255]), ground: 0.3 }
        : { mark: dirMark(heading), ink: flyInk([60, 150, 255]), ground: 0.3 });
    }
  }
  const rainInk = inkOf("rain", (p) => p.gl.map((v, k) => Math.min(255, (v * 0.85 + p.mi[k] * 0.15) * 0.6 + 255 * 0.4)));

  // ---- every ink, made before anything is drawn ----
  // The koi's bodies are lit by how round they are across, kk 0.55...1. Over one of a coat's two colours an ink changes
  // only where a channel times kk crosses from one of q5's steps to the next, so one kk between each two such places
  // meets every ink. The gold's colour is itself a function of the place across, vn = sin t, and is worked out at so
  // many t that every ink between them is met. The rest is drawn once in every density's grid into a frame that keeps
  // nothing.
  const tmp = [0, 0, 0];
  function makeEveryInk() {
    for (const fish of KOI) {
      if (fish.coat === "yamabuki") {
        const ACROSS = 400000;
        for (let s = 0; s <= ACROSS; s++) {
          const vn = Math.sin(Math.PI / 2 * s / ACROSS), round = Math.sqrt(Math.max(0, 1 - vn * vn)), kk = 0.55 + 0.45 * round;
          coat(fish, 0.5, vn, tmp);
          lit(tmp.map((v) => v * kk));
        }
      } else {
        for (const side of [true, false]) {
          coat(fish, 0.5, 0, tmp, side);
          const at = [0.55, 1];
          for (const v of tmp) for (let n = 0; n <= 32; n++) {
            const kk = (8 * n - 0.5) / v;
            if (kk > 0.55 && kk < 1) at.push(kk);
          }
          at.sort((a, b) => a - b);
          const colour = tmp.slice();
          for (let n = 0; n < at.length; n++) {
            lit(colour.map((v) => v * at[n]));
            if (n + 1 < at.length) lit(colour.map((v) => v * (at[n] + at[n + 1]) / 2));
          }
        }
      }
      coat(fish, 0.5, 0, tmp);
      lit(tmp.map((v) => v * 0.8 + 40));
    }
    for (const st of LAYOUT.willow) { willowStem(st); willowLeaf(st); }
    for (const rgb of [[214, 240, 255], [130, 222, 255], [60, 150, 255]]) flyInk(rgb);
    const none = { put() {}, shade() {}, light() {} };
    for (const d of LAYOUT.canvas.densities) {
      setGrid(...gridOf(d));
      drawPads(none);
      drawLotusAndBuds(none);
      for (let k = 0; k < openTicks; k++) { drawLit(none, opening(k)); drawLit(none, 1 - opening(k)); }
      drawLit(none, 1);
    }
    setGrid(...grid);
    sealed = true;
  }
  makeEveryInk();

  // ---- the screen's small event, as a motion test: the theme's own event `breeze`, once in each slot of ten
  // minutes, drawn by one clip that never begins under a question or in rain and plays to its end once begun. The
  // layout's `event` says which ({name, ...its places}); the strip has none. ----
  function onBreeze(clip) {
    return clip.on("breeze", { finishes: true }).when("!asking", "!rain");
  }

  // A breath of wind crosses the pond from left to right: a patch of ruffled water, darker than the still water round
  // it, with a few sparks of light, comes in over the canvas's left edge, swells and narrows as it goes, and leaves
  // over its right edge; where it passes the willow a few leaves let go and are carried after it, fluttering, out over
  // the right edge too. It lies over the water and the koi, never over a pad, the lotus or a bud, and under the willow.
  function drawGust() {
    const E = LAYOUT.event, SECONDS = E.seconds, SPEED = E.speed, FROM = -E.along - 0.5;
    g.event("breeze", { every: 600 });
    // The cells the pads, the lotus and the buds cover, in this density's grid.
    const covered = new Set();
    const mark = { put(i, j) { covered.add(j * COLUMNS + i); }, shade() {}, light() {} };
    drawPads(mark);
    drawLotusAndBuds(mark);
    // The patch's middle at a second: it crosses at the wind's speed, its line of travel bending a little.
    const centre = (t) => [FROM + SPEED * t, E.y + E.bend * Math.sin(t * 0.35)];
    // The leaves: each from a willow stem, let go as the patch's front reaches it, carried after it.
    const leaves = (() => {
      const r = mulberry(23), out = [];
      const stems = LAYOUT.willow.filter((st) => st.len > 0.5);
      for (let n = 0; n < E.leaves; n++) {
        const st = stems[Math.floor(r() * stems.length)], y0 = st.len * (0.35 + 0.55 * r());
        out.push({ st, x0: st.x, y0, at: (st.x - E.along - FROM) / SPEED + 0.4 * r(), carry: E.carry * (0.85 + 0.3 * r()),
          fall: 0.035 + 0.04 * r(), ph: r() * TAU });
      }
      return out;
    })();
    onBreeze(g.clip("gust", { seconds: SECONDS, every: 1 }, (f, k) => {
      const t = k / FPS, [cx, cy] = centre(t);
      // It swells as it comes in and narrows as it leaves.
      const across = E.across * (0.8 + 0.2 * Math.sin(Math.PI * clamp(t / (8.4 / SPEED), 0, 1)));
      const flick = Math.floor(k / 3);  // its ripples change eight times a second
      for (let j = rowOf(cy - across - 0.1); j <= rowOf(cy + across + 0.1); j++) {
        for (let i = colOf(cx - E.along * 1.3); i <= colOf(cx + E.along * 1.3); i++) {
          if (covered.has(j * COLUMNS + i)) continue;
          const x = X(i), y = Y(j);
          let u = (x - cx) / E.along; const v = (y - cy) / across;
          if (u > 0) u *= 1.35;  // its front, where the wind first touches the water, is sharper than its back
          const r = Math.hypot(u, v) + 0.7 * (vnoise((x - cx) * 2.6 + 7.3, y * 2.6 + t * 0.3) - 0.5)
            + 0.25 * (vnoise((x - cx) * 9 + 1.1, y * 9 - t * 0.6) - 0.5);
          const strength = 1 - smooth(0.4, 1, r);
          if (strength <= 0) continue;
          // Its ripples: crests across the wind, a cell apart, running through it a little faster than it moves and
          // wavering, broken where the wind does not reach; a spark of the sky here and there between them.
          const n = h2(i * 0.731 + flick * 0.377, j * 1.913 + flick * 0.119);
          const run = (x * SW - 1.25 * SPEED * SW * t + 8 * vnoise(y * 14, t * 0.5)) / (3 * ONE);
          const crest = run - Math.floor(run);
          if (crest < 0.36 && n < 0.35 + 0.6 * strength) {
            const through = Math.round((1 - (0.3 + 0.55 * strength)) * 7) / 7;
            f.put(i, j, { mark: "bar", size: 0.55 + 0.35 * strength, ink: waterInks.deep, through, ground: 0 });
          } else if (crest > 0.5 && crest < 0.8 && n > 1 - 0.08 * strength) {
            f.put(i, j, { mark: "dot", size: 0.34, ink: waterInks.glint, through: 2 / 7 });
          } else {
            const shade = 1 - 0.38 * strength;
            if (shade < 0.97) f.shade(i, j, shade);
          }
        }
      }
      for (const lf of leaves) {
        const tau = t - lf.at;
        if (tau < 0) continue;
        const x = lf.x0 + lf.carry * (tau - 1.2 * (1 - Math.exp(-tau / 1.2))) + 0.015 * Math.sin(tau * 4.7 + lf.ph);
        const y = lf.y0 + lf.fall * tau + 0.03 * Math.sin(tau * 2.9 + lf.ph);
        // A leaf is a short stroke of three cells, turning as it flutters.
        const turn = lf.ph + tau * 2.3, step = ONE / SW, ca = Math.cos(turn), sa = Math.sin(turn);
        for (let d = -1; d <= 1; d++) {
          const c = cellOf(x + d * step * ca, y + d * step * sa);
          if (c) f.put(c[0], c[1], { mark: dirMark(turn), ink: willowLeaf(lf.st), ground: 0.3 });
        }
      }
    }));
  }

  // Two koi side by side: a kohaku and a gold, smaller than the three, rise out from under a group of pads and swim
  // together at a koi's pace; then one turns in under another group and slows and sinks out of sight there, and the
  // other swims on into the open water and over the canvas's edge. Each is drawn by the koi's own spine, body and coat.
  function drawPair() {
    const E = LAYOUT.event, SECONDS = E.seconds;
    g.event("breeze", { every: 600 });
    // An open path: its first and last points only bend its ends, and the head swims from the second to the last but
    // one, tail and all on the path from the first frame.
    const fish = E.fish.map((p) => {
      const f = Object.assign({}, p, { tab: buildPath(p.pts), px: new Float64Array(NP), py: new Float64Array(NP) });
      const K = 40, n = p.pts.length;
      f.from = f.tab.cum[K] + f.len * (NP - 1) / M;
      f.to = f.tab.cum[(n - 2) * K];
      return f;
    });
    // They keep together at the pace of the one that swims on, which takes the whole clip over its way; the one that
    // turns in keeps that pace until `slows`, then slows evenly to reach its end as the clip ends.
    const on = fish.find((fi) => !fi.slows), pace = (on.to - on.from) / SECONDS;
    if (pace * SW > 14.9) throw new Error("pond: the pair swim faster than the red koi, " + (pace * SW).toFixed(1) + " pt a second");
    const way = (fi, t) => {
      if (!fi.slows || t <= fi.slows) return fi.from + pace * t;
      const left = SECONDS - fi.slows, rest = fi.to - fi.from - pace * fi.slows, last = 2 * rest / left - pace;
      if (last < 0 || last > pace) throw new Error("pond: the pair's " + fi.coat + " cannot slow into its end");
      const tau = t - fi.slows;
      return fi.from + pace * fi.slows + pace * tau + (last - pace) * tau * tau / (2 * left);
    };
    onBreeze(g.clip("pair", { seconds: SECONDS, every: 1 }, (f, k) => {
      const t = k / FPS;
      for (const fi of fish) {
        const up = smooth(0, fi.rise, t), down = fi.slows ? smooth(SECONDS - fi.sinks, SECONDS - 0.4, t) : 0;
        const sunk = Math.max(1 - up, down);
        if (sunk >= 1) continue;
        spine(fi, Math.min(way(fi, t), fi.to), fi.beat * t);
        drawKoi(f, fi, sunk);
      }
    }));
  }

  // ---- the koi, deepest first: each a loop once round its path ----
  // A koi as its spine lies, with its shadow a little down and right of it. `sunk` 0...1 takes it down out of sight:
  // its body and fins show less of themselves and its shadow fades, until at 1 nothing of it is drawn.
  function drawKoi(f, fish, sunk = 0) {
    let x0 = 9, x1 = -9, y0 = 9, y1 = -9;
    for (let j = 0; j < NP; j++) {
      x0 = Math.min(x0, fish.px[j]); x1 = Math.max(x1, fish.px[j]); y0 = Math.min(y0, fish.py[j]); y1 = Math.max(y1, fish.py[j]);
    }
    const ox = 0.02 + 0.03 * (1 - fish.depth), oy = 0.03 + 0.04 * (1 - fish.depth);
    const bodyThrough = fish.depth + (1 - fish.depth) * sunk, fin = 0.18 + fish.depth * 0.5, finThrough = fin + (1 - fin) * sunk;
    const shadow = 1 - 0.45 * (1 - sunk);
    for (let j = rowOf(y0 - 0.1); j <= rowOf(y1 + 0.1 + oy); j++) for (let i = colOf(x0 - 0.1); i <= colOf(x1 + 0.1 + ox); i++) {
      const x = X(i), y = Y(j);
      sample(fish, x - ox, y - oy); if (sKind && shadow < 1) f.shade(i, j, shadow);
      sample(fish, x, y); if (!sKind) continue;
      if (sKind === 1) {
        if (Math.round(bodyThrough * 7) >= 7) continue;
        const vn = sV / sW, round = Math.sqrt(Math.max(0, 1 - vn * vn)), kk = 0.55 + 0.45 * round;
        coat(fish, sU, vn, tmp);
        f.put(i, j, { mark: "dot", size: dot(0.32 + 0.1 * round), ink: lit(tmp.map((v) => v * kk)),
          through: bodyThrough, ground: 0.5 });
      } else {
        if (Math.round(finThrough * 7) >= 7) continue;
        coat(fish, 0.5, 0, tmp);
        const fan = sKind === 2 ? (sV / sW) * 0.55 : (sV > 0 ? 0.9 : -0.9);
        f.put(i, j, { mark: dirMark(sAng + fan), ink: lit(tmp.map((v) => v * 0.8 + 40)),
          through: finThrough, ground: 0.45 });
      }
    }
  }
  for (const fish of KOI) {
    const every = 1, timing = koiTiming(fish, every);
    g.loop(fish.name, { seconds: timing.seconds, every }, (f, k) => {
      spine(fish, fish.start + fish.tab.len * k / timing.frames, timing.beats * k / timing.frames);
      drawKoi(f, fish);
    });
    // The pair swim among the koi, between the gold and the red, as deep as they are.
    if (fish.name === "koi-gold" && g.form === "screen" && LAYOUT.event && LAYOUT.event.name === "pair") drawPair();
  }

  // ---- the pads: their shadows on the water, then the leaves with their veins ----
  g.still("pads", drawPads);

  // The lotus and the buds in one still, which keeps the stack within its cap.
  g.still("lotus", drawLotusAndBuds);

  // The gust crosses the water over the pads and the lotus, under the willow.
  if (g.form === "screen" && LAYOUT.event && LAYOUT.event.name === "gust") drawGust();

  // ---- the willow: stems and leaves hanging in from above, one sway a loop ----
  const willowFrames = Math.round(TAU / (0.6 * LIVE) * FPS);
  g.loop("willow", { seconds: willowFrames / FPS, every: 1 }, (f, k) => {
    const turn = TAU * k / willowFrames;
    for (let w = 0; w < LAYOUT.willow.length; w++) {
      const st = LAYOUT.willow[w], jn = rowOf(st.len);
      for (let j = 0; j <= jn; j++) {
        const y = Y(j), x = st.x + 0.05 * Math.pow(y / st.len, 1.5) * Math.sin(turn + st.ph);
        const c = cellOf(x, y); if (!c) continue;
        f.put(c[0], j, { mark: "bar", ink: willowStem(st), ground: 0.4 });
        if (h2(w + 1.3, j) > 0.3) {
          const left = (j + w) % 2 === 0;
          f.put(c[0] + (left ? -1 : 1), j, { mark: left ? "slash" : "backslash",
            ink: willowLeaf(st), ground: 0.3 });
        }
      }
    }
  });

  g.clip("lotus-opens", { seconds: openTicks / FPS, every: 1 }, (f, k) => drawLit(f, opening(k)));
  g.clip("lotus-closes", { seconds: openTicks / FPS, every: 1 }, (f, k) => drawLit(f, 1 - opening(k)));
  g.still("lotus-lit", (f) => drawLit(f, 1)).when("asking").enter("lotus-opens").exit("lotus-closes");

  // ---- the urgency: a ring of warm light leaves the lotus once a second and spreads over the water, fading as it
  // goes; two show at once. Over the lit lotus and under the dragonfly. ----
  // A ring has faded RING_HALF of the way when it starts to go, along a curve that keeps it strong through its first
  // second: in the ticks when the old ring is gone, the young one carries the urgency alone, and A2 judges it there.
  const RING_HALF = 0.29;
  const RING_LIFE = 1.9, RING_FROM = LOTUS.r * 1.05, RING_TO = LOTUS.r * 2.9;
  g.loop("urgent-rings", { seconds: 1, every: 1 }, (f, k) => {
    for (let n = 0; n < 2; n++) {
      const age = k / FPS + n;
      if (age >= RING_LIFE) continue;
      const u = age / RING_LIFE, rad = RING_FROM + (RING_TO - RING_FROM) * Math.sqrt(u);
      // Each ring eases in over 0.15 s, then fades all the way out before it ends, so nothing dies at once.
      const easeIn = age < 0.15 ? (2 / 7) * (1 - age / 0.15) : 0;
      const fade = u < 0.7 ? RING_HALF * Math.pow(u / 0.7, 1.2) : RING_HALF + (1 - RING_HALF) * (u - 0.7) / 0.3;
      const through = Math.round(Math.max(easeIn, fade) * 7) / 7, box = rad + 2 * ONE / SW;
      if (through >= 1) continue;
      for (let j = rowOf(LOTUS.y - box); j <= rowOf(LOTUS.y + box); j++) for (let i = colOf(LOTUS.x - box); i <= colOf(LOTUS.x + box); i++) {
        if (Math.abs(Math.hypot(X(i) - LOTUS.x, Y(j) - LOTUS.y) - rad) > 1.25 * ONE / SW) continue;
        if (lotusAt(i, j) || budAt(i, j) || leafAt(i, j) || WILLOW_REACH.has(j * COLUMNS + i)) continue;
        f.put(i, j, { mark: "dot", size: 0.8, ink: ringInk, through, ground: 0.5 });
      }
    }
  }).when("urgent");

  // It comes in from above the window's right edge and settles beside the lotus, its wings beating as it flies.
  const landTicks = 60;
  g.clip("dragonfly-lands", { seconds: landTicks / FPS, every: 1 }, (f, k) => {
    const t = (k + 1) / FPS, fl = (k + 1) / landTicks, e = 1 - Math.pow(1 - fl, 2.2), o = [0, 0, 0];
    bez(LAYOUT.flyIn[0], LAYOUT.flyIn[1], PERCH, e, o);
    const wob = (1 - e) * 0.03 * Math.sin(t * 9);
    o[0] += -Math.sin(o[2]) * wob; o[1] += Math.cos(o[2]) * wob;
    if (fl >= 1) drawFly(f, o[0], o[1], -2.2, true, 1);
    else drawFly(f, o[0], o[1], o[2], (k + 1) % 2 === 0, 1);
  });
  // At rest: its wings open and close a little.
  const restSeconds = 5, restEvery = 2, restFrames = restSeconds * FPS / restEvery;
  g.loop("dragonfly", { seconds: restSeconds, every: restEvery }, (f, k) => {
    drawFly(f, PERCH[0], PERCH[1], -2.2, true, 0.85 + 0.15 * Math.sin(TAU * k / restFrames));
  }).when("asking").enter("dragonfly-lands");

  // ---- the rain: drops falling over everything, a little slanted, born only over the canvas where the pond is ----
  g.particles({
    name: "rain", count: LAYOUT.rain, area: { column: 0, row: 0, columns: LAYOUT.canvas.columns, rows: LAYOUT.canvas.rows }, velocity: [-12, 66], spread: 4,
    life: 0.4, mark: "lens", along: true, weight: 2, tail: 4, fade: [0.1, 0.3],
    ink: rainInk, over: true,
  }).when("rain");

  return g.doc();
}

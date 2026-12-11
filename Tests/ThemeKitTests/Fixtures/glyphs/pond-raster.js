// The drawing core of the glyph probe's pond bake (probe/bake.mjs in the probe's worktree), made to run in cozydev's
// sandbox: no fs, no zlib, no process, the cell fixed at 3 pt. rasterAll() draws every frame of every layer, keeps
// them all as a bake would (past the call, see below), and returns how many cells they hold. It measures what a
// glyph bake spends; it ships nothing.
const CELL = 3, TAU = Math.PI * 2, SW = 240, H = 600, LIVE = 0.4, FPS = 24;
const COLS = Math.ceil(SW * 1.15 / CELL), ROWS = Math.ceil(H / CELL), TILE = [SW / CELL, H / CELL];
const NONE = 0, DASH = 1, DOT = 2, BAR = 3, SLASH = 4, BACK = 5, LONG = 6;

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

// The grid of one tile and a margin to its right, in the test's units: x and y in strip widths.
const X = i => (i + 0.5) * CELL / SW, Y = j => (j + 0.5) * CELL / SW;
const colOf = x => clamp(Math.floor(x * SW / CELL), 0, COLS - 1), rowOf = y => clamp(Math.floor(y * SW / CELL), 0, ROWS - 1);
const cellOf = (x, y) => {
  const i = Math.floor(x * SW / CELL), j = Math.floor(y * SW / CELL);
  return (i < 0 || j < 0 || i >= COLS || j >= ROWS) ? null : [i, j];
};
function dirGlyph(a) {
  a = ((a % Math.PI) + Math.PI) % Math.PI;
  if (a < Math.PI / 8 || a >= 7 * Math.PI / 8) return LONG;
  if (a < 3 * Math.PI / 8) return BACK;
  if (a < 5 * Math.PI / 8) return BAR;
  return SLASH;
}

// One frame's cells: a later cell at the same place replaces an earlier one, as the test's put() does, but a shade
// stays under whatever is put over it.
class Frame {
  constructor() { this.shade = new Map(); this.put = new Map(); }
  s(i, j, k) { this.shade.set(j * 4096 + i, [i, j, 0, 0, 0, 0, k * 255, 0, 0, 0]); }
  p(i, j, g, sz, r, gg, b, ground, mix = 0, light = 1) {
    this.put.set(j * 4096 + i, [i, j, g, sz * 510, mix * 255, ground * 255, r, gg, b, light]);
  }
  cells() { return [...this.shade.values(), ...this.put.values()]; }
  get shades() { return this.shade.size; }
}

// ---- pads, the lotus, the buds ----------------------------------------------------------------------------------
const PADS = [
  { x: .74, y: .66, r: .17, n: 2.2 }, { x: .55, y: .87, r: .11, n: .6 }, { x: .90, y: 1.0, r: .13, n: 4.0 },
  { x: .28, y: .36, r: .085, n: 1.1 }, { x: .20, y: 1.72, r: .15, n: 5.2 }, { x: .44, y: 1.99, r: .10, n: 3.3 },
  { x: .84, y: 2.17, r: .16, n: .9 }, { x: .14, y: 2.37, r: .09, n: 2.7 },
];
const LOTUS = { x: .76, y: .53, r: .125 };
const BUDS = [{ x: .52, y: .80, r: .036 }, { x: .93, y: .92, r: .042 }];
const PAD_DARK = [22, 96, 44], PAD_LIGHT = [112, 206, 84], lx = -0.6, ly = -0.8;

function plates() {
  const f = new Frame();
  for (let pass = 0; pass < 2; pass++) for (const pd of PADS) {
    const cx = pd.x + (pass ? 0 : 0.022), cy = pd.y + (pass ? 0 : 0.032);
    for (let j = rowOf(cy - pd.r); j <= rowOf(cy + pd.r); j++) for (let i = colOf(cx - pd.r); i <= colOf(cx + pd.r); i++) {
      const dx = X(i) - cx, dy = Y(j) - cy, r = Math.hypot(dx, dy);
      if (r > pd.r) continue;
      const ang = Math.atan2(dy, dx), dn = Math.abs(Math.atan2(Math.sin(ang - pd.n), Math.cos(ang - pd.n)));
      if (dn < 0.3 && r > 0.1 * pd.r) continue;
      if (i >= TILE[0]) continue;
      if (!pass) { f.s(i, j, 0.55); continue; }
      const rn = r / pd.r, vein = 0.5 + 0.5 * Math.cos((ang - pd.n) * 13);
      const m = clamp(0.3 + 0.45 * (1 - rn) - 0.3 * Math.pow(rn, 6) - (dx * lx + dy * ly) / pd.r * 0.18, 0, 1);
      const c = [0, 1, 2].map(k => PAD_DARK[k] + (PAD_LIGHT[k] - PAD_DARK[k]) * m);
      if (vein > 0.93 && rn > 0.18) f.p(i, j, dirGlyph(ang), 0.5, c[0] * 0.7, c[1] * 0.7, c[2] * 0.7, 0.62);
      else f.p(i, j, DOT, rn > 0.9 ? 0.26 : 0.38, c[0], c[1], c[2], 0.5);
    }
  }
  for (const bd of BUDS) {
    for (let j = rowOf(bd.y - bd.r); j <= rowOf(bd.y + bd.r); j++) for (let i = colOf(bd.x - bd.r); i <= colOf(bd.x + bd.r); i++) {
      const r = Math.hypot(X(i) - bd.x, Y(j) - bd.y); if (r > bd.r) continue;
      const k = 1.15 - 0.5 * r / bd.r; f.p(i, j, DOT, 0.4, 168 * k, 44 * k, 78 * k, 0.5);
    }
  }
  const R = LOTUS.r;
  for (let j = rowOf(LOTUS.y - R); j <= rowOf(LOTUS.y + R); j++) for (let i = colOf(LOTUS.x - R); i <= colOf(LOTUS.x + R); i++) {
    const dx = X(i) - LOTUS.x, dy = Y(j) - LOTUS.y, r = Math.hypot(dx, dy), ang = Math.atan2(dy, dx);
    const lo = Math.pow(Math.abs(Math.cos(4 * (ang - 0.3))), 0.7), li2 = Math.pow(Math.abs(Math.cos(3 * (ang + 0.5))), 0.7);
    let cr, cg, cb, sz = 0.4;
    if (r < 0.2 * R) { cr = 250; cg = 208; cb = 70; }
    else if (r < 0.62 * R * (0.55 + 0.45 * li2)) { const m = r / (0.62 * R), e = li2 < 0.3 ? 0.78 : 1; cr = (214 + 41 * m) * e; cg = (80 + 116 * m) * e; cb = (128 + 86 * m) * e; }
    else if (r < R * (0.55 + 0.45 * lo)) { const m = r / R, e = lo < 0.3 ? 0.72 : 1; cr = (176 + 64 * m) * e; cg = (44 + 106 * m) * e; cb = (96 + 90 * m) * e; sz = 0.36; }
    else continue;
    f.p(i, j, DOT, sz, cr, cg, cb, 0.5, 0, 2);
  }
  return [f];
}

// ---- the willow: one sway, a whole turn a loop -------------------------------------------------------------------
const WILLOW = (() => {
  const r = mulberry(5), out = [];
  for (let i = 0; i < 10; i++) {
    const x = 0.05 + 0.9 * (i + 0.2 + 0.6 * r()) / 10;
    out.push({ x, len: (x > 0.58 ? 0.14 + 0.16 * r() : 0.35 + 0.6 * r()), ph: r() * TAU, tone: r() });
  }
  return out;
})();
function willow() {
  const frames = Math.round(TAU / (0.6 * LIVE) * FPS), out = [];
  for (let k = 0; k < frames; k++) {
    const f = new Frame(), turn = TAU * k / frames;
    for (let w = 0; w < WILLOW.length; w++) {
      const st = WILLOW[w], jn = rowOf(st.len);
      for (let j = 0; j <= jn; j++) {
        const y = Y(j), x = st.x + 0.05 * Math.pow(y / st.len, 1.5) * Math.sin(turn + st.ph);
        const c = cellOf(x, y); if (!c) continue;
        const g = 0.75 + 0.25 * st.tone;
        f.p(c[0], j, BAR, 0.5, 96 * g, 152 * g, 66 * g, 0.4);
        if (h2(w + 1.3, j) > 0.3) {
          const left = (j + w) % 2 === 0, ci = c[0] + (left ? -1 : 1);
          if (ci >= 0 && ci < COLS) f.p(ci, j, left ? SLASH : BACK, 0.5, 150 + 70 * st.tone, 204, 70, 0.3);
        }
      }
    }
    out.push(f);
  }
  return out;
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
const KOI = [
  { coat: 'grey', len: .22, wid: .030, beat: 1.25, speed: .070, depth: .46, seed: 9.3, start: 1.1,
    pts: [[.30, 2.30], [.14, 2.05], [.30, 1.75], [.55, 1.62], [.62, 1.30], [.40, 1.12], [.18, 1.30], [.12, 1.62], [.40, 1.86], [.70, 2.02], [.66, 2.30]] },
  { coat: 'yamabuki', len: .28, wid: .040, beat: 1.05, speed: .060, depth: .30, seed: 4.1, start: 0.4,
    pts: [[.76, 1.62], [.86, 1.22], [.62, 1.04], [.32, 1.22], [.16, 1.56], [.30, 1.98], [.60, 2.10], [.86, 1.96]] },
  { coat: 'kohaku', len: .34, wid: .046, beat: .95, speed: .085, depth: .16, seed: 1.7, start: 2.6,
    pts: [[.40, 2.20], [.20, 1.80], [.30, 1.30], [.55, .96], [.45, .56], [.25, .32], [.54, .19], [.80, .40], [.70, .90], [.80, 1.40], [.66, 1.90], [.60, 2.30]] },
].map(f => Object.assign(f, { tab: buildPath(f.pts), px: new Float32Array(NP), py: new Float32Array(NP) }));

function spine(f, D, beats) {
  const seg = f.len / M, p = [0, 0];
  const rx = new Float32Array(NP), ry = new Float32Array(NP);
  for (let j = 0; j < NP; j++) { at(f.tab, D - j * seg, p); rx[j] = p[0]; ry[j] = p[1]; }
  for (let j = 0; j < NP; j++) {
    const a = Math.max(0, j - 1), b = Math.min(NP - 1, j + 1);
    let tx = rx[b] - rx[a], ty = ry[b] - ry[a]; const l = Math.hypot(tx, ty) || 1; tx /= l; ty /= l;
    const u = j / M, off = 0.024 * (f.len / .34) * Math.pow(Math.min(u, 1.36), 1.7) * Math.sin(TAU * (beats - u * 0.9));
    f.px[j] = rx[j] - ty * off; f.py[j] = ry[j] + tx * off;
  }
}
const bodyW = u => Math.min(1, Math.sqrt((u + 0.02) / 0.14)) * (1 - 0.8 * smooth(0.4, 1, u));
let sKind = 0, sU = 0, sV = 0, sW = 0, sAng = 0;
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
function coat(f, u, vn, out) {
  if (f.coat === 'kohaku') {
    const red = vnoise(u * 4.4 + f.seed, vn * 1.3 + f.seed) > 0.56 || u < 0.13;
    if (red) { out[0] = 228; out[1] = 76; out[2] = 38; } else { out[0] = 246; out[1] = 238; out[2] = 224; }
  } else if (f.coat === 'yamabuki') {
    const k = Math.exp(-vn * vn * 5); out[0] = 244 + 11 * k; out[1] = 172 + 44 * k; out[2] = 50 + 62 * k;
  } else {
    const dark = vnoise(u * 5 + f.seed, vn * 1.5 + f.seed) > 0.6;
    if (dark) { out[0] = 86; out[1] = 90; out[2] = 102; } else { out[0] = 200; out[1] = 200; out[2] = 206; }
  }
}
// One fish's loop: once round its path, the tail's beat a whole number of beats over it, so the last frame meets
// the first.
function koi(f) {
  const seconds = f.tab.len / (f.speed * (0.55 + 0.45 * LIVE)), frames = Math.round(seconds * FPS);
  const beats = Math.round(f.beat * seconds), out = [], tmp = [0, 0, 0];
  for (let k = 0; k < frames; k++) {
    const fr = new Frame();
    spine(f, f.start + f.tab.len * k / frames, beats * k / frames);
    let x0 = 9, x1 = -9, y0 = 9, y1 = -9;
    for (let j = 0; j < NP; j++) { x0 = Math.min(x0, f.px[j]); x1 = Math.max(x1, f.px[j]); y0 = Math.min(y0, f.py[j]); y1 = Math.max(y1, f.py[j]); }
    const ox = 0.02 + 0.03 * (1 - f.depth), oy = 0.03 + 0.04 * (1 - f.depth);
    for (let j = rowOf(y0 - 0.1); j <= rowOf(y1 + 0.1 + oy); j++) for (let i = colOf(x0 - 0.1); i <= colOf(x1 + 0.1 + ox); i++) {
      const x = X(i), y = Y(j);
      sample(f, x - ox, y - oy); if (sKind) fr.s(i, j, 0.55);
      sample(f, x, y); if (!sKind) continue;
      if (sKind === 1) {
        const vn = sV / sW, round = Math.sqrt(Math.max(0, 1 - vn * vn));
        coat(f, sU, vn, tmp);
        const kk = 0.55 + 0.45 * round;
        fr.p(i, j, DOT, 0.32 + 0.1 * round, tmp[0] * kk, tmp[1] * kk, tmp[2] * kk, 0.5, f.depth);
      } else {
        coat(f, 0.5, 0, tmp);
        const fan = sKind === 2 ? (sV / sW) * 0.55 : (sV > 0 ? 0.9 : -0.9);
        fr.p(i, j, dirGlyph(sAng + fan), 0.5, tmp[0] * 0.8 + 40, tmp[1] * 0.8 + 40, tmp[2] * 0.8 + 40, 0.45, 0.18 + f.depth * 0.5);
      }
    }
    out.push(fr);
  }
  return out;
}

// ---- every layer ---------------------------------------------------------------------------------------------------
// The drawn layers stay in a global after the call, so the sandbox's heap sample after it sees what a bake holds
// before it packs; it samples only between scripts and calls, and would otherwise see them already freed.
let drawn = null;
function rasterAll() {
  const layers = drawn = [plates(), willow(), ...KOI.map(koi)];
  let cells = 0;
  for (const frames of layers) for (const f of frames) cells += f.cells().length;
  return { cells };
}

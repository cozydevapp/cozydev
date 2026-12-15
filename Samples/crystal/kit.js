// The crystal's kit: the canvas's units and the helpers every drawer uses.
//
// Units: points of the canvas, x from its left edge (16 pt left of the strip at 960 × 600) and u up from its bottom
// edge, which is the window's floor, since the canvas is anchored at the bottom. Cells are 2 × 2 pt with a tone of 2,
// so a tone cell is a point in density 1 and half of one in density 2; everything is worked out at each tone cell's
// centre in points and turned to tone cells through the frame's own lattice, so every density is the same scene in
// finer dots. The core is the right 240 × 600 pt; the 60 pt over it are what a larger window shows.

const CW = 2, TONE = 2, COLS = 128, ROWS = 330;
const WIDTH = COLS * CW, HEIGHT = ROWS * CW;            // 256 × 660 pt
const TAU = Math.PI * 2;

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
// A tone cell laid full where it covers all, sinking by its share otherwise, and nothing where it covers nothing.
// Whether it laid one.
function lay(f, i, j, surface, tone, cover) {
  if (cover <= 0.02) return false;
  f.tone(i, j, cover >= 0.98 ? { surface, tone: clamp(tone, 0, 1) } : { surface, tone: clamp(tone, 0, 1), coverage: cover });
  return true;
}

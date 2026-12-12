// The glade: a night glade by a small fall, a sample scene of free marks, free grains and the glow. From the top
// down: an almost empty sky; a dark rock face coming in from the right, its ledges catching the moon; a thin fall of
// free grains down a cleft, breaking on a ledge, with spray and mist where it lands; a small dark pool seen from the
// side, where the rock goes into the water wet, with stones standing in it and the water lapping at its foot; a bank
// of grass along the left and the bottom, its body lens strokes on the grid and its tufts free lenses that sway; a
// small lantern on a flat stone, whose light the glow lays on the stone, the grass and the water near it; and five
// fireflies at night. When the agent asks, the lantern is turned up and breathes; when the question is urgent, its
// flame swells and sinks once a second and its light reaches out over the bank and the pool.
//
// Drawn anew for the real engine from the level probe's glade, which was a throwaway on a throwaway engine. Units:
// cells of 3 pt, column 0 the strip's left edge (240 pt from the window's right edge), row 0 the canvas's top; free
// marks are placed in points, `P` turning a strip cell into the canvas's points. The canvas is 128 columns: the 48
// left of the strip hold only sky, thinning to ink 0 toward the text, and the bank dissolves over the strip's first
// columns, so nothing stands under the text. The light comes from the upper left.

const TAU = Math.PI * 2;
const CELL = 3, COLS = 80, ROWS = 200, OFF = 48;  // OFF: the canvas's columns left of the strip
const P = (c) => (c + OFF) * CELL;                // a strip column (or a row, with OFF 0) in the canvas's points
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
const h2 = (a, b) => { const x = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return x - Math.floor(x); };
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = h2(xi, yi), b = h2(xi + 1, yi), c = h2(xi, yi + 1), d = h2(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
const sn = (x, y) => vnoise(x, y) * 2 - 1;
function mulberry(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const hex = (rgb) => "#" + rgb.map((c) => clamp(Math.round(c), 0, 255).toString(16).padStart(2, "0")).join("");
// A line through points [x, y] rising in x, straight between them.
function poly(points) {
  return (x) => {
    if (x <= points[0][0]) return points[0][1];
    for (let k = 1; k < points.length; k++) {
      if (x <= points[k][0]) {
        const [x0, y0] = points[k - 1], [x1, y1] = points[k];
        return y0 + (y1 - y0) * (x - x0) / (x1 - x0 || 1);
      }
    }
    return points[points.length - 1][1];
  };
}

// ---- the light of the day ------------------------------------------------------------------------------------------
// A surface's colour is its own colour times (the sky's fill + the key light × how much of it the surface catches +
// the moon's rim light × how much of that it keeps): the fill is cool and the key warm, so a tone turns warmer as it
// turns lighter. No surface carries the lantern's light in its ink: the glow lays it on whatever stands near. Sky from
// its top to the horizon; the water's colours (deep and middle for its ground, `gl` its glints); the fall and the
// mist; `under` ink 0.
const LIGHTS = {
  night: { fill: [0.065, 0.09, 0.175], key: [0.16, 0.205, 0.35], moon: [0.12, 0.165, 0.30], under: [4, 6, 12],
    sky: [[4, 6, 13], [9, 13, 28]], star: [116, 126, 156],
    mi: [11, 20, 42], de: [5, 9, 22], gl: [140, 164, 208],
    fall: [16, 22, 38], fallLight: [44, 56, 84], mist: [5, 7, 12], ring: [70, 88, 124] },
  dawn: { fill: [0.24, 0.25, 0.34], key: [0.60, 0.47, 0.43], moon: [0, 0, 0], under: [14, 16, 26],
    sky: [[30, 34, 56], [120, 96, 96]], star: [130, 120, 130],
    mi: [28, 46, 60], de: [11, 22, 36], gl: [236, 208, 196],
    fall: [70, 68, 74], fallLight: [170, 156, 150], mist: [16, 14, 16], ring: [150, 140, 144] },
  dusk: { fill: [0.165, 0.165, 0.30], key: [0.36, 0.26, 0.33], moon: [0.05, 0.06, 0.11], under: [8, 8, 18],
    sky: [[14, 14, 34], [62, 44, 70]], star: [90, 90, 120],
    mi: [20, 28, 56], de: [8, 13, 30], gl: [196, 188, 232],
    fall: [46, 46, 68], fallLight: [110, 104, 140], mist: [10, 10, 15], ring: [110, 106, 150] },
  gold: { fill: [0.18, 0.175, 0.28], key: [1.0, 0.66, 0.30], moon: [0, 0, 0], under: [14, 13, 22],
    sky: [[34, 32, 58], [156, 100, 66]], star: [160, 110, 80],
    mi: [44, 54, 48], de: [14, 26, 30], gl: [255, 212, 136],
    fall: [84, 68, 52], fallLight: [200, 164, 112], mist: [20, 15, 11], ring: [190, 160, 110] },
  day: { fill: [0.20, 0.245, 0.31], key: [0.76, 0.73, 0.62], moon: [0, 0, 0], under: [12, 18, 26],
    sky: [[34, 52, 78], [84, 110, 126]], star: [90, 116, 130],
    mi: [18, 58, 64], de: [7, 30, 38], gl: [222, 242, 230],
    fall: [70, 80, 84], fallLight: [176, 190, 190], mist: [15, 18, 19], ring: [150, 180, 176] },
};
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "rising", name: "dawn" },
  { elevation: -4, side: "setting", name: "dusk" }, { elevation: 6, side: "setting", name: "gold" },
  { elevation: 12, side: "both", name: "day" },
];

// Materials: their own colour.
const ROCK = [122, 114, 108], WET = [64, 70, 80], GRASS = [[58, 104, 50], [74, 112, 44], [50, 98, 62]];
const SEED = [222, 206, 150], FRAME = [46, 38, 32], GLASS = [96, 74, 50];

// ---- the land's shape ----------------------------------------------------------------------------------------------
// The rock is a few solids standing in front of each other, each a front face cut by a bevel at its top, its left
// and its right (and its bottom, for a block): its height toward the eye is the least of those planes, and the rock's
// is the highest solid's. A cell's light is its plane's turn toward the light, so the tops and the left sides are
// lit, the fronts are the body and the right sides are in shade; a higher solid casts its shadow down to the right.
const SUN = (() => { const v = [-0.55, -0.62, 0.56], n = Math.hypot(v[0], v[1], v[2]); return v.map((c) => c / n); })();
const NONE = 999;
const SOLIDS = [
  // The wall at the back, which shows only in the cleft the fall runs down: wet.
  { ty: 25.5, tx: 58, tm: -0.10, lx: 50, ly: 25, lm: -0.05, rx: NONE, h: 1.1, level: 0, wet: true },
  // Right of the cleft: the cliff's highest part, and a buttress that steps out below it.
  { ty: 21.5, tx: 58, tm: -0.13, lx: 58, ly: 30, lm: 0.015, rx: NONE, h: 3.6, level: 0.10 },
  { ty: 55, tx: 60, tm: 0.16, lx: 59.2, ly: 55, lm: 0.03, rx: NONE, h: 6.2, level: 0.21 },
  { ty: 88, tx: 62, tm: -0.07, lx: 60.5, ly: 88, lm: 0.05, rx: NONE, h: 8.6, level: 0.34 },
  // Left of it: a shoulder, a buttress under it that leans out, and a low step toward the pool.
  { ty: 33.5, tx: 51, tm: -0.27, lx: 37, ly: 36, lm: -0.2, rx: 51.6, ry: 30, rm: -0.05, h: 3.4, level: 0.10 },
  { ty: 61, tx: 46, tm: -0.3, lx: 27, ly: 62, lm: -0.13, rx: 47.4, ry: 62, rm: -0.02, h: 6.4, level: 0.21 },
  { ty: 85.5, tx: 36, tm: -0.19, lx: 16, ly: 86, lm: -0.26, rx: 37.5, ry: 86, rm: 0.04, h: 9.0, level: 0.34 },
  // The low shore at the left, beginning inside the strip, and the block in the cleft the fall breaks on.
  { ty: 99.5, tx: 16, tm: -0.05, lx: 7, ly: 100, lm: -0.4, rx: 23, ry: 100, rm: 0.1, h: 3.2, level: 0.12 },
  { ty: 54, tx: 54, tm: 0.08, lx: 51.4, ly: 54, lm: 0, rx: 57, ry: 54, rm: 0, by: 58.2, h: 2.6, level: 0, wet: true },
].map((s, id) => Object.assign(s, { id }));
const TOP_S = 1.0, LEFT_S = 1.15, RIGHT_S = 2.0;
// A solid's height at a point of the canvas (cells), and which of its planes that is; its edges waver a little.
function solidAt(s, x, y) {
  let z = s.h, face = "front";
  const top = (y - (s.ty + s.tm * (x - s.tx) + 0.7 * sn(x * 0.4, s.id * 3.1))) * TOP_S;
  if (top < z) { z = top; face = "top"; }
  const left = (x - (s.lx + s.lm * (y - s.ly) + 0.7 * sn(y * 0.33, s.id * 5.3 + 1))) * LEFT_S;
  if (left < z) { z = left; face = "left"; }
  if (s.rx !== NONE) {
    const right = (s.rx + s.rm * (y - s.ry) + 0.6 * sn(y * 0.3, s.id * 2.2 + 7) - x) * RIGHT_S;
    if (right < z) { z = right; face = "right"; }
  }
  if (s.by !== undefined) {
    const bottom = (s.by - y) * 2;
    if (bottom < z) { z = bottom; face = "bottom"; }
  }
  return { z, face, solid: s };
}
function rockAt(x, y) {
  let best = null;
  for (const s of SOLIDS) {
    const at = solidAt(s, x, y);
    if (at.z > 0 && (best === null || at.z > best.z)) best = at;
  }
  return best;
}
const rockHeight = (x, y) => { const at = rockAt(x, y); return at ? at.z : 0; };
// How much of the key light a rock cell's plane catches, 0…1.
function planeLight(at) {
  const s = at.solid;
  const n = at.face === "top" ? [TOP_S * s.tm, -TOP_S, 1] : at.face === "left" ? [-LEFT_S, LEFT_S * s.lm, 1]
    : at.face === "right" ? [RIGHT_S, -RIGHT_S * s.rm, 1] : at.face === "bottom" ? [0, 2, 1] : [0, 0, 1];
  return Math.max(0, (n[0] * SUN[0] + n[1] * SUN[1] + n[2] * SUN[2]) / Math.hypot(n[0], n[1], n[2]));
}

// Where the rock goes into the pool. The waterline wanders a row or two, and stones stand in the water at the rock's
// foot: low rounded humps, each its centre column, half width and height in cells, which the waterline runs round.
// The probe's foot was one ruled row, and the rock read as cut out and laid on the water.
const WATER = (i) => 108 + Math.round(0.9 * sn(i * 0.3, 9.1));
const STONES = [{ x: 9.5, w: 3.2, h: 2.2 }, { x: 18, w: 4.5, h: 3.1 }, { x: 40.5, w: 2.6, h: 1.7 },
  { x: 47.5, w: 4.2, h: 2.8 }, { x: 63, w: 5.5, h: 3.4 }, { x: 70.5, w: 2.8, h: 2.0 }, { x: 76.5, w: 3.6, h: 2.6 }];
// How high a stone stands over the water at a column, in cells (0 where none does), and which stone.
function stoneAt(x) {
  for (const s of STONES) {
    const d = (x - s.x) / s.w;
    if (Math.abs(d) < 1) return { s, up: s.h * Math.sqrt(1 - d * d) * (0.85 + 0.15 * sn(x * 0.9, s.x)) };
  }
  return null;
}
// The first row of water in a column.
const foot = WATER;
const bankLine = poly([[-48, 97.5], [-22, 96.5], [0, 97], [4, 99], [8, 106], [12, 120], [19, 138], [26, 146], [32, 150],
  [44, 152.5], [56, 152.5], [66, 150.5], [74, 147.5], [79, 145.5]]);
const bankTopF = (x) => bankLine(x) + 1.1 * sn(x * 0.35, 5.7);
const bankTop = (i) => Math.round(bankTopF(i + 0.5));
// How much of the bank a strip column keeps: it dissolves over the strip's first ten columns, so its edge toward the
// text is no ruled line, and nothing of it lies under the text.
const keep = (x) => smooth(0, 10, x);
// How much of the sky a column left of the strip keeps, 1 at the strip and 0 at the canvas's left edge.
const skyKeep = (x) => clamp((x + OFF) / 40, 0, 1);

// The lantern: its middle column, standing on a flat stone on the crest. SY is the stone's top row, LY the lantern's
// base's row: over it four rows of glass, a cap and a ring.
const LX = 30, SY = bankTop(LX) - 1, LY = SY - 1;
const STONE = [4, 5, 4];  // the stone's half width, row by row
const GLASS_ROWS = [LY - 4, LY - 1];

// What each cell of the strip is, and the rock's cells as rockAt found them.
const LAND = [], ROCKS = [];
for (let j = 0; j < ROWS; j++) for (let i = 0; i < COLS; i++) {
  let land = "sky", at = null;
  if (j >= bankTop(i)) land = "bank";
  else if (j >= foot(i)) land = "water";
  else if (stoneAt(i + 0.5) && j >= WATER(i) - Math.round(stoneAt(i + 0.5).up)) land = "stone";
  else if ((at = rockAt(i + 0.5, j + 0.5)) !== null) land = "rock";
  LAND.push(land);
  ROCKS.push(at);
}
function landAt(i, j) {
  if (j < 0 || j >= ROWS || i >= COLS || i < 0) return "sky";
  return LAND[j * COLS + i];
}

// The cracks that run down a face: the solid, the column, from which row to which.
const CRACKS = [{ id: 1, x: 68, from: 27, to: 52 }, { id: 2, x: 71, from: 63, to: 87 }, { id: 5, x: 37, from: 68, to: 86 }];

// A rock cell: its kind and how much light it catches 0…1. A ledge's top edge is a lens along it, lit by the moon at
// night, and the rest of a top or a left side plain ground lit by its plane: no tiles, which in the probe read as a
// band drawn round the rock. The body and the shade are plain ground, the body in one of three levels by its solid,
// with strata across it, each solid's set off from its neighbour's, and under some of them a lip that catches a
// little light. The last rows over the water are wet: darker, cooler and with a faint sheen.
function rockCell(i, j) {
  const at = ROCKS[j * COLS + i], s = at.solid, x = i + 0.5, y = j + 0.5;
  const lit = planeLight(at);
  let shadow = false;
  for (let k = 1; k <= 6 && !shadow; k++) {
    if (rockHeight(x - 0.66 * k, y - 0.75 * k) > at.z + 0.62 * k + 0.5) shadow = true;
  }
  const wetness = smooth(WATER(i) - 7, WATER(i) - 1, j);
  if (s.wet) {
    if (at.face === "top" && s.by !== undefined) return { kind: "rim", lit: 0.5, angle: Math.atan(-s.tm), wet: 1 };
    return { kind: "plain", lit: shadow ? 0.03 : 0.05 + 0.14 * lit + 0.03 * sn(i * 0.9, j * 0.25), wet: 1 };
  }
  const far = 1 - 0.18 * i / (COLS - 1);  // the light thins a little toward the right
  const low = s.id === 7 ? 0.6 : 1;        // and the low shore lies dim
  const up = ROCKS[(j - 1) * COLS + i];
  if (at.face === "top" && !shadow && (!up || up.solid !== s)) {
    return { kind: "rim", lit: 0.8 * far * low, angle: Math.atan(-s.tm), wet: wetness };
  }
  if (shadow) return { kind: "plain", lit: 0.025, wet: wetness };
  if (at.face === "top") return { kind: "plain", lit: (0.42 + 0.3 * lit) * far * low, moon: 0.4, wet: wetness };
  if (at.face === "left") {
    // A left side catches less, and its vertical grain shows in a few strokes.
    const lt = (0.22 + 0.2 * lit) * far * low;
    if (h2(i * 1.3, Math.floor(j / 3)) < 0.22) return { kind: "lip", lit: lt + 0.08, angle: Math.PI / 2, wet: wetness };
    return { kind: "plain", lit: lt, moon: 0.25, wet: wetness };
  }
  if (at.face !== "front") return { kind: "plain", lit: 0.04, wet: wetness };
  for (const c of CRACKS) {
    if (c.id === s.id && j >= c.from && j <= c.to && i === c.x + Math.round(1.3 * sn(j * 0.13, c.id * 3.7))) {
      return { kind: "plain", lit: 0.02, wet: wetness };
    }
  }
  const level = s.level * (1 - 0.25 * clamp((y - s.ty) / 45, 0, 1));
  const spacing = 6 + Math.floor(3 * h2(s.id, 7.7)), run = j - Math.round(0.13 * i) + Math.floor(spacing * h2(s.id, 3.3));
  const row = ((run % spacing) + spacing) % spacing, there = h2(Math.floor(i / 13 + s.id), Math.floor(run / spacing) + 0.4) < 0.85;
  if (row === 0 && there) return { kind: "plain", lit: level * 0.3 - 0.02, wet: wetness };
  if (row === 1 && there && h2(i * 1.7, j * 2.9) < 0.3) return { kind: "lip", lit: level + 0.16, angle: Math.atan(0.13), wet: wetness };
  return { kind: "plain", lit: level, wet: wetness };
}

// ---- the grass's blades --------------------------------------------------------------------------------------------
// Each blade: its root in cells, its height in points, its lean, its own phase, how many strokes, its hue, whether it
// carries a seed head. Thick along the crest, where the bank's edge stands against the water, and in tufts below.
// Its inks are the day's light alone: the lantern's light on it is the glow's.
const BLADES = (() => {
  const r = mulberry(31), out = [];
  const add = (x, y, tall, light) => {
    if (x < 0 || x >= COLS || y >= ROWS + 3 || y < bankTopF(x)) return;
    const kept = keep(x);
    if (r() > Math.pow(kept, 1.5)) return;
    const depth = clamp((y - 112) / 88, 0, 1), scale = 0.7 + 0.65 * depth;
    let h = (7.5 + 6 * r()) * scale * tall;
    // Behind the lantern and its stone nothing grows over them; in front a blade may reach the stone's foot.
    const dx = Math.abs(x - (LX + 0.5));
    if (dx < 6.4 && y < SY + 2.6 && y > SY - 1.5) return;
    if (dx < 3.4 && y <= SY - 1.5 && y > LY - 10) return;
    if (dx < 6.4 && y >= SY + 2.6 && y < SY + 9) h = Math.min(h, (y - SY - 1.1) * 3);
    // The light lies over the bank in broad patches, and the foreground at the bottom is in shade.
    const broad = (0.5 + 0.6 * smooth(0.3, 0.7, vnoise(x / 17 + 1.7, y / 11))) * (1 - 0.45 * smooth(172, 200, y));
    out.push({ x, y, h, lean: (r() - 0.5) * 0.7, phase: (r() - 0.5) * 1.4, segs: h > 9.5 ? 3 : 2, hue: Math.floor(r() * 3),
      seed: light > 0.8 && r() < 0.04, tone: r(), light: light * broad, kept });
  };
  for (let x = 0.2; x < COLS; x += 0.3 + 0.35 * r()) add(x, bankTopF(x) + 0.4 + 2.6 * r() * r(), 0.85, 0.9);
  for (let n = 0; n < 360; n++) {
    const x = r() * COLS, top = bankTopF(x);
    add(x, top + 2 + (ROWS + 2 - top - 2) * r(), 0.75, 0.5 + 0.2 * r());
  }
  for (let n = 0; n < 90; n++) {
    const cx = r() * COLS, top = bankTopF(cx), cy = top + 3 + (ROWS + 2 - top - 3) * Math.pow(r(), 0.8);
    const count = 3 + Math.floor(r() * 4), light = 0.8 + 0.3 * r();
    for (let k = 0; k < count; k++) add(cx + (r() - 0.5) * 3.4, cy + (r() - 0.5) * 2.2, 1, light);
  }
  // Round the lantern the grass stands thicker, where its light shows each blade.
  for (let n = 0; n < 80; n++) {
    const a = r() * TAU, d = 3 + 9 * Math.sqrt(r());
    add(LX + 0.5 + Math.cos(a) * d, SY + 3 + Math.abs(Math.sin(a)) * d * 0.7, 0.8, 0.9);
  }
  return out.sort((a, b) => a.y - b.y);
})();
const GRASS_SECONDS = 8, GRASS_EVERY = 2;
// The wind's lean at a blade at second t: a slow wave that crosses the bank once a loop and a smaller, quicker one
// against it, so no two tufts turn together.
function sway(b, t) {
  const u = t / GRASS_SECONDS;
  return 0.20 * Math.sin(TAU * (u - b.x / 46 - b.y / 90) + b.phase)
    + 0.07 * Math.sin(TAU * (3 * u + b.x / 17 + b.y / 23) + b.phase * 2.3);
}
// A blade's strokes at t: each its centre in cells, its angle (up is π/2), its length in points, which of the blade's.
function strokes(b, t) {
  const out = [], len = b.h / b.segs, bend = b.lean + sway(b, t);
  let x = b.x, y = b.y;
  for (let k = 0; k < b.segs; k++) {
    const s = (k + 0.5) / b.segs, a = Math.PI / 2 - bend * (0.3 + 1.0 * s);
    const dx = Math.cos(a) * len / CELL, dy = -Math.sin(a) * len / CELL;
    out.push({ x: x + dx / 2, y: y + dy / 2, a, len, k, tipX: x + dx, tipY: y + dy });
    x += dx;
    y += dy;
  }
  return out;
}

// How light the pool's ground is at a cell, 0…1: darkest along the far edge, where it mirrors the rock, lightest in
// the middle, where it mirrors the sky, dark again along the near bank; in faint flat bands.
function waterTone(i, j) {
  const far = (j - WATER(i)) / 11, near = (bankTop(i) - j) / 6;
  const open = Math.exp(-(((i - 44) / 30) ** 2) - (((j - 131) / 9) ** 2));
  const tone = (0.16 + 0.6 * open + 0.05 * Math.sin(j * 1.1 + 0.4 * Math.sin(i * 0.13)))
    * (0.12 + 0.88 * smooth(0, 1, far)) * (0.35 + 0.65 * smooth(0, 1, near));
  return clamp(tone, 0, 1);
}

function generate() {
  const g = cozy.glyphs({
    name: "glade", title: "Glade", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS + OFF, rows: ROWS, anchor: "top" },
  });
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: hex(LIGHTS[s.name].key.map((v) => v * 255)) })));
  const perStop = (f) => g.ink(STOPS.map((s) => hex(f(LIGHTS[s.name], s.name))));
  // Ink 0, what lies under everything and left of the canvas.
  perStop((L) => L.under);
  // The glow: the lantern's light spread wide over the bank and the water, its flame and the fireflies near.
  g.glow({ wide: { reach: 36, gain: 7 }, near: { reach: 9, gain: 3 }, haze: 0.1 });
  // A frame's api counting columns from the strip's left edge; a free mark's place is given in strip cells.
  const strip = (f) => ({
    put: (i, j, cell) => f.put(i + OFF, j, cell), shade: (i, j, k) => f.shade(i + OFF, j, k),
    light: (i, j, cell) => f.light(i + OFF, j, cell),
  });
  const free = (f) => ({ mark: (x, y, m) => f.mark(P(x), y * CELL, m) });

  // A surface's ink: its own colour, how much key light it catches (to a twentieth) and how much of the moon's rim
  // light it keeps (to a quarter).
  const made = new Map();
  function surface(own, lit, moon) {
    const l = Math.round(clamp(lit, 0, 1) * 20) / 20, m = Math.round(clamp(moon || 0, 0, 1) * 4) / 4;
    const key = own.join(",") + ":" + l + ":" + m;
    let ink = made.get(key);
    if (ink === undefined) {
      ink = perStop((L) => own.map((c, k) => c * (L.fill[k] + L.key[k] * l + L.moon[k] * m)));
      made.set(key, ink);
    }
    return ink;
  }
  // Rock, wet by `wet` 0…1 in eighths: darker and cooler toward the water.
  const wetRock = (wet) => { const w = Math.round(clamp(wet || 0, 0, 1) * 8) / 8; return [ROCK.map((c, k) => Math.round(mix(c, WET[k], w))), w]; };
  const rock = (lit, moon, wet) => {
    const [own, w] = wetRock(wet);
    return surface(own, lit * (1 - 0.35 * w), moon);
  };
  const of = (key) => perStop((L) => L[key]);
  const skyInks = [], waterInks = [];
  const sky = (j) => skyInks[j] || (skyInks[j] = perStop((L) => {
    const t = Math.pow(clamp(j / 100, 0, 1), 1.3);
    return L.sky[0].map((v, k) => mix(v, L.sky[1][k], t));
  }));
  const waterRGB = (L, q) => L.de.map((v, k) => mix(v * 0.4, L.mi[k] * 0.78, q / 16));
  const water = (tone) => {
    const q = Math.round(tone * 16);
    return waterInks[q] || (waterInks[q] = perStop((L) => waterRGB(L, q)));
  };
  // The rock mirrored in the pool under it: the water's own tone with the rock's colour laid in by `t`, which fades
  // with the depth under the waterline, so the rock goes down into its own darker image instead of ending on a ruled
  // edge. The rock's light, its moon and its wetness as rockCell found them, in the same steps as its own ink.
  const reflectInks = new Map();
  function reflection(tone, lit, moon, wet, t) {
    const q = Math.round(tone * 16), l = Math.round(clamp(lit, 0, 1) * 20) / 20, m = Math.round(clamp(moon || 0, 0, 1) * 4) / 4;
    const [own, w] = wetRock(wet), tt = Math.round(clamp(t, 0, 1) * 8) / 8;
    const key = [q, l, m, w, tt].join(":");
    let ink = reflectInks.get(key);
    if (ink === undefined) {
      const ll = l * (1 - 0.35 * w);
      ink = perStop((L) => {
        const under = waterRGB(L, q);
        return own.map((c, k) => mix(under[k], 0.62 * c * (L.fill[k] + L.key[k] * ll + L.moon[k] * m), tt));
      });
      reflectInks.set(key, ink);
    }
    return ink;
  }
  // What the pool mirrors at a water cell, or null: the rock or a stone straight above the waterline, as far over it
  // as the cell lies under it, shifted a column or so by the ripples row by row.
  const MIRROR = 11;
  function mirrored(i, j) {
    const depth = j - WATER(i);
    if (depth < 0 || depth >= MIRROR) return null;
    const ii = clamp(i + Math.round(0.9 * sn(j * 0.9, 3.3)), 0, COLS - 1), m = WATER(ii) - 1 - depth;
    const land = landAt(ii, m);
    const fadeDown = (1 - depth / MIRROR) * (h2(j, 7.1) < 0.3 ? 0.7 : 1);
    if (land === "rock") {
      const c = rockCell(ii, m);
      return { lit: c.lit, moon: c.moon || (c.kind === "rim" ? 1 : 0), wet: c.wet, t: 0.7 * fadeDown };
    }
    if (land === "stone") return { lit: 0.35, moon: 0.5, wet: 0.5, t: 0.75 * fadeDown };
    return null;
  }
  // Left of the strip a sky cell lets ink 0 through, more the further left, in dithered steps; 1 is no cell at all.
  const thinSky = (i, j) => i >= 0 ? 0 : clamp(Math.round((1 - skyKeep(i + 0.5)) * 7 + h2(i * 1.3, j * 0.7) - 0.5), 0, 7) / 7;
  // Near the strip's left edge and left of it the sky darkens toward ink 0 as it comes down to the bank's crest, in
  // smooth steps of its ink, and under the crest left of the strip there is no sky at all: so under the text the sky
  // only dims, and the bank's edge toward the text meets darkness rather than a lit sky.
  const CREST = bankTop(0);
  const skyDims = new Map();
  const skyCell = (i, j) => {
    if (i < 0 && j >= CREST - 1) return null;
    const t = Math.round(smooth(58, CREST, j) * (1 - smooth(-4, 10, i + 0.5)) * 12) / 12;
    if (t >= 1) return null;
    if (t <= 0) return sky(j);
    const key = j + ":" + t;
    let ink = skyDims.get(key);
    if (ink === undefined) {
      ink = perStop((L) => {
        const u = Math.pow(clamp(j / 100, 0, 1), 1.3);
        return L.sky[0].map((v, k) => mix(mix(v, L.sky[1][k], u), L.under[k], t));
      });
      skyDims.set(key, ink);
    }
    return ink;
  };

  // ---- the world that stands still: sky, rock, the wet foot and its stones, the pool, the bank, the stone and the
  // lantern's body ----
  g.still("world", (canvas) => {
    const f = strip(canvas);
    for (let j = 0; j < ROWS; j++) for (let i = -OFF; i < COLS; i++) {
      const land = landAt(i, j);
      if (land === "sky") {
        const through = thinSky(i, j), ink = skyCell(i, j);
        if (through < 1 && ink !== null) f.put(i, j, { mark: "dot", size: 0, ink, ground: 1, through });
        continue;
      }
      if (land === "rock") {
        const c = rockCell(i, j);
        // Its last rows over the water are wet, with a faint sheen in flat strokes where the water has run.
        if (c.wet > 0.6 && c.kind === "plain" && h2(i * 2.3, j * 1.7) < 0.16) {
          f.put(i, j, { mark: "lens", angle: 0.1 * sn(i, j), weight: 1, ink: rock(c.lit + 0.12, 0.5, c.wet), ground: 0.8 });
        } else if (c.kind === "plain") f.put(i, j, { mark: "dot", size: 0, ink: rock(c.lit, c.moon, c.wet), ground: 1 });
        else if (c.kind === "lip") f.put(i, j, { mark: "lens", angle: c.angle, weight: 1, ink: rock(c.lit, 0.3, c.wet), ground: 0.78 });
        else f.put(i, j, { mark: "lens", angle: c.angle, weight: 2, ink: rock(c.lit, 1, c.wet), ground: 0.6 });
      } else if (land === "stone") {
        // A stone standing in the water: lit on its upper left, its foot wet and dark.
        const st = stoneAt(i + 0.5), d = (i + 0.5 - st.s.x) / st.s.w, topRow = WATER(i) - Math.round(st.up);
        const fromTop = j - topRow, side = -d;
        const lit = clamp(0.3 + 0.35 * side + (fromTop <= 0 ? 0.25 : 0) - 0.1 * fromTop, 0.05, 0.85);
        const wet = smooth(0.5, 3, fromTop);
        if (fromTop <= 0 && d < 0.45) {
          f.put(i, j, { mark: "lens", angle: Math.atan(d * 0.8), weight: 2, ink: rock(lit, 1, wet), ground: 0.6 });
        } else f.put(i, j, { mark: "dot", size: 0, ink: rock(lit, 0.25, wet), ground: 1 });
      } else if (land === "water") {
        const r = mirrored(i, j), tone = waterTone(i, j);
        f.put(i, j, { mark: "dot", size: 0, ink: r ? reflection(tone, r.lit, r.moon, r.wet, r.t) : water(tone), ground: 1 });
      } else {
        const d = j - bankTop(i), kept = keep(i + 0.5);
        // Toward the text the bank dissolves into ink 0, in dithered steps.
        if (h2(i * 2.1, j * 1.3) > kept) continue;
        // The bank's body: low mounds lit from the upper left, darker with depth; strokes combed by a slow field,
        // close to their ground, so the body is one dark mass the free blades stand out of.
        const lit = clamp(0.13 + 0.16 * sn(i / 11 + 3, j / 7) + (d < 2 ? 0.08 : 0) - 0.05 * d / 50, 0.04, 0.4);
        const ink = surface(GRASS[(((i * 7 + j * 3) % 3) + 3) % 3], lit);
        const a = Math.PI / 2 + 0.6 * sn(i / 9, j / 9 + 4) + 0.5 * (h2(i, j) - 0.5);
        f.put(i, j, { mark: "lens", angle: a, weight: h2(i * 0.7, j * 1.9) < 0.4 ? 1 : 2, ink, ground: 0.6 });
      }
    }
    // The flat stone: its top catches the sun, less where the lantern's shadow falls by day.
    for (let r = 0; r < STONE.length; r++) for (let i = LX - STONE[r]; i <= LX + STONE[r]; i++) {
      const off = Math.abs(i - LX);
      if (r === 0) {
        f.put(i, SY, { mark: "lens", angle: 0, weight: 3, ink: rock(i > LX && off <= 3 ? 0.3 : 0.75, 0.5, 0), ground: 0.45 });
      } else {
        f.put(i, SY + r, { mark: "dot", size: 0, ink: rock(0.32 - 0.03 * (i - LX) - 0.08 * r, 0, 0), ground: 1 });
      }
    }
    // The lantern's body: a ring to carry it by, a dark cap wider than it, four rows of glass, dull when unlit, and a
    // dark base.
    const frame = surface(FRAME, 0.3), glass = surface(GLASS, 0.2), glassLit = surface(GLASS, 0.5);
    f.put(LX, LY - 6, { mark: "ring", size: 0.85, ink: frame, ground: 0 });
    for (let i = LX - 2; i <= LX + 2; i++) {
      f.put(i, LY - 5, { mark: "square", size: Math.abs(i - LX) === 2 ? 0.6 : 0.95, ink: frame, ground: 0.35, tile: true });
    }
    for (let i = LX - 1; i <= LX + 1; i++) {
      for (let j = GLASS_ROWS[0]; j <= GLASS_ROWS[1]; j++) {
        f.put(i, j, { mark: "square", size: 0.84, ink: i < LX ? glassLit : glass, ground: 0.4, tile: true });
      }
      f.put(i, LY, { mark: "square", size: 0.95, ink: frame, ground: 0.35, tile: true });
    }
  });

  // ---- the pool's light: flat dashes only where light is caught, each fading in and out in its place. The sky's
  // glints in the middle, in short broken rows; the fall's reflection, a broken pale column under it, widest by the
  // fall; rings leaving the fall's foot, flat ellipses seen from the side, broken and stepped, a darker trough behind
  // each front; and foam at the foot ----
  const FX = 54.5, FY = WATER(54) + 0.2, FLAT = 0.3;
  const glint = of("ring"), foam = of("fallLight"), fallMirror = perStop((L) => L.fallLight.map((v) => v * 0.8));
  const POOL_SECONDS = 12, RING_SECONDS = 6, RINGS = 3;
  const dash = (f, i, j, a, most, ink, ground) => {
    const through = Math.round((1 - most * clamp(a, 0, 1)) * 7) / 7;
    if (through >= 1 || landAt(i, j) !== "water") return;
    f.put(i, j, { mark: "lens", angle: 0.12 * Math.sin(i * 0.7 + j * 1.3), weight: a > 0.6 ? 2 : 1, ink, through,
      ground: ground || 0.1 });
  };
  g.loop("pool", { seconds: POOL_SECONDS, every: 2 }, (canvas, k, t) => {
    const f = strip(canvas), u = t / POOL_SECONDS;
    for (let j = 110; j < 156; j++) for (let i = 0; i < COLS; i++) {
      if (landAt(i, j) !== "water" || h2(Math.floor((i + 7 * h2(j, 1.1)) / 3), j * 1.7) > 0.42) continue;
      const tone = waterTone(i, j);
      const light = 0.5 + 0.25 * Math.sin(TAU * (j / 7.3 + 0.35 * Math.sin(i / 19) - u))
        + 0.25 * Math.sin(TAU * (j / 4.1 - i / 61 + 2 * u) + 1.3);
      dash(f, i, j, (light - (0.9 - 0.3 * tone)) / 0.1, 0.5 + 0.4 * tone, glint);
    }
    for (let n = 0; n < RINGS; n++) {
      const v = (t / RING_SECONDS + n / RINGS) % 1;
      const rad = 3 + 17 * Math.pow(v, 0.75), show = smooth(0, 0.08, v) * Math.pow(1 - v, 0.9);
      for (let j = Math.floor(FY); j <= FY + rad * FLAT + 2; j++) for (let i = Math.floor(FX - rad - 2); i <= FX + rad + 2; i++) {
        if (landAt(i, j) !== "water") continue;
        const dx = i + 0.5 - FX, dy = (j + 0.5 - FY) / FLAT, d = Math.hypot(dx, dy), ang = Math.atan2(dy, dx);
        const wander = 0.6 * Math.sin(3 * ang + n * 2.1) + 0.4 * Math.sin(5 * ang + n * 4.7);
        const off = (d - rad - wander) / Math.hypot(dx / d, dy / d / FLAT);
        const gap = h2(Math.floor(ang * 7 + n * 3.3), n * 1.7 + 0.3) < 0.2 + 0.5 * v;
        if (Math.abs(off) <= 0.5 && !gap) {
          const through = Math.round((1 - 0.9 * show) * 7) / 7;
          if (through >= 1) continue;
          f.put(i, j, { mark: "lens", angle: Math.atan2(dx * FLAT, dy), weight: show > 0.45 ? 2 : 1, ink: glint, through,
            ground: 0.12 });
        } else if (off < -0.5 && off >= -1.5 && show > 0.25) {
          f.shade(i, j, 1 - 0.3 * show);
        }
      }
    }
    for (let j = Math.floor(FY) + 1; j <= FY + 25; j++) {
      const v = (j - FY) / 25, half = 0.7 + 3.3 * Math.pow(1 - v, 1.2);
      for (let i = Math.floor(FX - half); i <= FX + half; i++) {
        if (Math.abs(i + 0.5 - FX) > half || h2(i * 0.7, j * 1.3) < 0.3) continue;
        const s = 0.5 + 0.5 * Math.sin(TAU * (3 * u + h2(i * 1.9, j * 2.3)) + j * 0.9);
        dash(f, i, j, (s - (0.3 + 0.55 * v)) / 0.25, 0.85 - 0.4 * v, fallMirror);
      }
    }
    const beat = Math.floor(t * 3);
    for (let i = Math.floor(FX) - 4; i <= Math.floor(FX) + 4; i++) for (let j = Math.floor(FY); j <= Math.floor(FY) + 1; j++) {
      if (landAt(i, j) !== "water") continue;
      const near = 1 - Math.abs(i + 0.5 - FX) / 5 - (j - Math.floor(FY)) * 0.35;
      if (h2(i * 3.7 + beat * 1.3, j * 5.1 + beat * 0.7) < near * 0.7) {
        f.put(i, j, { mark: "dot", size: 0.36 + 0.26 * near, ink: foam, through: 0.4, ground: 0.2 });
      }
    }
  });

  // ---- the water at the rock's foot: thin flat lenses lapping along the waterline and round each stone, placed in
  // points so they lie across the cells' edges, coming and going, so the waterline is broken rather than ruled ----
  const lapInk = perStop((L) => L.gl.map((v, k) => mix(L.mi[k], v, 0.55)));
  const LAPS = (() => {
    const r = mulberry(77), out = [];
    for (let x = 4; x < COLS; x += 0.8 + 1.2 * r()) {
      const st = stoneAt(x);
      out.push({ x, phase: r(), len: 2.5 + 4 * r(), round: st !== null, dy: 0.15 + 0.5 * r() });
    }
    return out;
  })();
  g.freeLoop("lap", { seconds: POOL_SECONDS, every: 2 }, (canvas, k, t) => {
    const f = free(canvas), u = t / POOL_SECONDS;
    for (const l of LAPS) {
      if (bankTop(Math.floor(l.x)) <= WATER(Math.floor(l.x)) + 1) continue;
      const row = foot(Math.floor(l.x));
      const y = row + l.dy + 0.25 * Math.sin(TAU * (2 * u + l.phase));
      const s = 0.5 + 0.5 * Math.sin(TAU * (3 * u + l.phase) + l.x * 0.3);
      const alpha = Math.round(clamp((s - 0.45) / 0.55, 0, 1) * (l.round ? 0.7 : 0.45) * 15) / 15;
      if (alpha < 1 / 15) continue;
      f.mark(l.x + 0.4 * Math.sin(TAU * (u + l.phase)), y, { mark: "lens", size: l.len, ink: lapInk, alpha,
        weight: l.round ? 2 : 1 });
    }
  });

  // ---- the lantern's light ----
  // The flame's light, what it feeds the glow; the glass's, deeper, since the glow adds the more to a lighter cell and
  // a glass laid in the flame's own colour burns to yellow under it; the ember of its halo; and its glints on the water.
  const flame = g.ink("#ffb45a"), glassFire = g.ink("#ff7a24"), ember = g.ink("#ffa040"), warm = g.ink("#ff9a3a");
  // The glass's twelve cells take the flame's light laid on them, the middle column the brightest, and the lantern's
  // frame round them feeds the glow: its sides and its base the wide reach, its cap the near one, each laying nothing
  // on its own cell. Kept apart because the glow lights a cell the more the brighter it is drawn: glass laid as bright
  // as it feeds would burn to yellow under its own glow.
  const glassLights = (f, most, laid) => {
    if (laid > 0) for (let i = LX - 1; i <= LX + 1; i++) for (let j = GLASS_ROWS[0]; j <= GLASS_ROWS[1]; j++) {
      f.light(i, j, { ink: glassFire, strength: clamp(laid * (i === LX ? 1 : 0.7), 0, 1) });
    }
    const feed = (i, j, reach, k) => f.light(i, j, { ink: flame, strength: clamp(most * k, 0, 1), lay: false, glow: reach });
    for (let j = GLASS_ROWS[0]; j <= GLASS_ROWS[1]; j++) { feed(LX - 2, j, "wide", 0.8); feed(LX + 2, j, "wide", 0.8); }
    for (let i = LX - 1; i <= LX + 1; i++) feed(i, LY, "wide", 0.8);
    for (let i = LX - 2; i <= LX + 2; i++) feed(i, LY - 5, "near", 0.12);
  };
  // Its light caught on the wavelets of the water just behind it: short flat warm lenses, placed in points, each coming
  // and going in its place, the most where the water lies nearest the lantern.
  const GLINTS = (() => {
    const r = mulberry(53), out = [];
    for (let n = 0; n < 60; n++) {
      const x = LX + 0.5 + (r() - 0.45) * 20, y = LY - 3 - Math.pow(r(), 1.3) * 15;
      const d = Math.hypot((x - LX - 1) / 10, (y - (LY - 4)) / 9);
      if (d < 1 && landAt(Math.floor(x), Math.floor(y)) === "water") out.push({ x, y, d, phase: r(), len: 2.5 + 3 * r() });
    }
    return out;
  })();
  const onWater = (f, u, most) => {
    for (const w of GLINTS) {
      const s = 0.5 + 0.5 * Math.sin(TAU * (2 * u + w.phase));
      const alpha = Math.round(clamp((s - 0.35) / 0.65, 0, 1) * most * (1 - w.d) * 15) / 15;
      if (alpha > 0) f.mark(w.x, w.y, { mark: "lens", size: w.len * (1 - 0.4 * w.d), ink: warm, alpha, add: true, weight: 2 });
    }
  };
  // Weak lights round the lantern that feed the wide reach and lay nothing on their own cells: they carry its light
  // further over the bank and the water than the glass alone, falling off round.
  const halo = (f, most, width, from, to) => {
    for (let j = LY - 20; j <= LY + 16; j++) for (let i = LX - 20; i <= LX + 20; i++) {
      if (Math.abs(i - LX) <= 2 && j >= LY - 6 && j <= LY) continue;
      const d = Math.hypot(i - LX, (j - (LY - 2)) * 1.2);
      const s = Math.round(most * Math.exp(-d * d / width) * 80) / 80;
      if (s > 0 && d >= (from || 0) && d <= (to || 99)) f.light(i, j, { ink: ember, strength: s, lay: false, glow: "wide" });
    }
  };
  // Lit when it is dark, and with it the stars, a few and faint; its glints on the water come and go beside it.
  const star = of("star");
  g.still("lantern-lit", (canvas) => {
    const f = strip(canvas);
    glassLights(f, 0.7, 0.3);
    halo(f, 0.1, 70);
    for (const [i, j, size] of [[8, 11, 0.34], [23, 5, 0.26], [36, 16, 0.3], [14, 31, 0.24], [44, 7, 0.22], [5, 54, 0.28],
      [26, 44, 0.22], [-14, 22, 0.26]]) {
      f.put(i, j, { mark: "dot", size, ink: star, ground: 0 });
    }
  }).when("dark");
  g.freeLoop("lantern-water", { seconds: 4, every: 2 }, (canvas, k, t) => onWater(free(canvas), t / 4, 0.8)).when("dark");

  // A question: the flame turned up, breathing slowly between most and a floor it never sinks under, so the question
  // shows in every frame of it.
  g.loop("lantern-asking", { seconds: 4, every: 2 }, (canvas, k, t) => {
    const f = strip(canvas), breath = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    glassLights(f, 0.55 + 0.15 * breath, 0.22 + 0.06 * breath);
    halo(f, 0.1 + 0.03 * breath, 60, 0, 12);
  }).when("asking");
  // An urgent one, over the question: the flame swells and sinks once a second, never under a floor that already
  // shows, and its light reaches out over the bank and the water, from lights that feed the wide reach without laying
  // on their own cells.
  g.loop("lantern-urgent", { seconds: 1, every: 1 }, (canvas, k, t) => {
    const f = strip(canvas), beat = 0.5 - 0.5 * Math.cos(TAU * t);
    glassLights(f, 0.3 + 0.3 * beat, 0);
    halo(f, 0.3 + 0.25 * beat, 70, 0, 14);
  }).when("urgent");

  // ---- the grass: free strokes, three inks from root to tip by the day's light alone, and seed heads ----
  const grassInk = (b, k) => {
    const own = GRASS[b.hue], s = k / (b.segs - 1 || 1);
    const tone = [own[0] * (1 + 0.3 * s), own[1] * (1 + 0.12 * s), own[2] * (1 - 0.2 * s)];
    // The upper strokes keep a little of the moon's rim light, so at night a blade is a shade lighter than the bank it
    // stands on, and the lantern's glow, which lights a thing the more the lighter it is drawn, picks it out.
    return surface(tone.map(Math.round), b.light * (0.10 + 0.62 * s * (0.7 + 0.3 * b.tone)), 0.75 * s * b.light);
  };
  const WEIGHTS = [6, 4, 2];
  g.freeLoop("grass", { seconds: GRASS_SECONDS, every: GRASS_EVERY }, (canvas, k, t) => {
    const f = free(canvas);
    for (const b of BLADES) {
      const parts = strokes(b, t), alpha = Math.max(2, Math.round(b.kept * 15)) / 15;
      for (const s of parts) {
        f.mark(s.x, s.y, { mark: "lens", angle: s.a, size: Math.min(7.8, s.len * 1.2), ink: grassInk(b, s.k), alpha,
          weight: WEIGHTS[s.k + 3 - b.segs] });
      }
      if (b.seed) {
        const tip = parts[parts.length - 1];
        f.mark(tip.tipX, tip.tipY, { mark: "lens", angle: tip.a, size: 2.6, ink: surface(SEED, 0.55 + 0.3 * b.tone), alpha,
          weight: 7 });
      }
    }
  });

  // ---- the fall: free grains down the cleft. Narrow where it leaves the lip; it strikes the ledge a third of the
  // way down, where a few grains are thrown outward; below it comes down wider and thinner, in two strands with a
  // veil between them; spray and mist at its foot ----
  const fallInk = of("fall"), fallLight = of("fallLight");
  const strand = perStop((L) => L.fall.map((v, k) => mix(v, L.fallLight[k], 0.3)));
  const LIP = 27, LEDGE = 54, UNDER = 58, FOOT = 108;
  const along = (size, extra) => Object.assign({ mark: "lens", along: true, tail: 2, fade: [0.12, 0.2],
    free: { size, sizeSpread: 0.35, add: true, weight: 2 } }, extra);
  g.particles(along(4.2, { name: "fall-upper", count: 76, area: { column: OFF + 54, row: LIP, columns: 2, rows: LEDGE - LIP },
    velocity: [0, 26], spread: 0.5, life: (LEDGE - LIP) / 26, ink: strand }));
  g.particles({ name: "fall-burst", count: 54, area: { column: OFF + 50, row: LEDGE - 4, columns: 9, rows: 8 },
    velocity: [0, -1.5], spread: 5.5, life: 0.5, fade: [0.1, 0.7], mark: "dot", ink: strand,
    free: { size: 1.0, sizeSpread: 0.4, add: true } });
  g.particles(along(4.6, { name: "fall-strand-a", count: 80, area: { column: OFF + 51, row: UNDER, columns: 3, rows: FOOT - UNDER },
    velocity: [-0.1, 30], spread: 1.0, life: (FOOT - UNDER) / 30, ink: fallInk }));
  g.particles(along(4.4, { name: "fall-strand-b", count: 58, area: { column: OFF + 55, row: UNDER, columns: 3, rows: FOOT - UNDER },
    velocity: [0.15, 33], spread: 1.0, life: (FOOT - UNDER) / 33, ink: strand }));
  g.particles({ name: "fall-lights", count: 12, area: { column: OFF + 53, row: UNDER, columns: 3, rows: FOOT - UNDER },
    velocity: [0, 34], spread: 0.8, life: 1.0, fade: [0.3, 0.45], mark: "lens", along: true, tail: 2, ink: fallLight,
    free: { size: 3.2, sizeSpread: 0.35, add: true, weight: 1 } });
  g.particles({ name: "fall-veil", count: 56, area: { column: OFF + 51, row: UNDER, columns: 7, rows: FOOT - UNDER },
    velocity: [0, 22], spread: 0.6, life: 1.6, fade: [0.3, 0.4], mark: "dot", ink: of("mist"),
    free: { size: 5.2, sizeSpread: 0.3, add: true, weight: 6 } });
  g.particles({ name: "splash", count: 60, area: { column: OFF + 48, row: 104, columns: 13, rows: 6 }, velocity: [0, -3],
    spread: 5, life: 0.55, fade: [0.15, 0.6], mark: "dot", ink: fallInk, free: { size: 0.9, sizeSpread: 0.4, add: true } });
  g.particles({ name: "mist", count: 260, area: { column: OFF + 40, row: 92, columns: 30, rows: 22 }, velocity: [0.4, -0.4],
    spread: 0.5, life: 7, fade: [0.45, 0.5], sway: { amount: 1.0, period: 5 }, mark: "dot",
    ink: perStop((L) => L.mist.map((v) => v * 0.45)), free: { size: 3.6, sizeSpread: 0.3, add: true, weight: 7 } });

  // ---- the fireflies: five, slow, over the grass at night, each feeding the glow's near reach ----
  g.particles({ name: "fireflies", count: 5, area: { column: OFF + 6, row: 140, columns: 72, rows: 54 }, velocity: [0, 0],
    spread: 0.35, life: 9, fade: [0.35, 0.45], sway: { amount: 1.6, period: 4.2 }, mark: "dot",
    ink: g.ink("#dcee6c"), free: { size: 1.5, add: true, glow: { strength: 2, reach: "near" } } }).when("dark");

  return g.doc();
}

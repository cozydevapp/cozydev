// The gorge: a narrow gorge at night in letters of 4 × 6 pt, a sample scene of characters picked by shape and of a
// fine subject in a world of letters. A near wall of jointed rock stands up the right of the strip; behind it, across
// the middle, a farther wall with a cleft a thin fall comes down; over its rim a slit of night sky. At the foot a dark
// pool lies between the walls and a bank of ferns, and on a shelf at the near wall's foot stands a lantern whose light
// warms the letters near it. In the pool, on a stone, stands a heron in fine free marks, lit by the moon from the
// upper left and by the lantern from the right, its shadow on the water and its reflection under it. When the agent
// asks, the lantern is turned up, and the letters of the wall round it flip like a departure board into the wall as
// the brighter light shows it; when the question is urgent, that light swells redder and sinks once a second.
//
// The wall is drawn from a height and a light. The rock is a height field (courses of blocks standing out of the
// face, bevelled where they meet, cracks, a shelf), lit by the moon from the upper left, which casts the blocks'
// shadows, by the lantern and by the fall's own pale light. Each cell's light is worked out in the six boxes of its
// cell and given to g.chars.nearest, so a lit block top is written by letters with their ink at the top, a crack's
// lit lip by a standing stroke on its side, and a face in shade by nothing or a speck. A letter's ground is a share of
// its own ink, so every cell of the rock takes the same share and an ink that is the rock's tone over that share: the
// grounds together are the rock's tone, smooth from cell to cell, and the letters stand on it without boxes. The value
// "wall" ("shape", the default, or "ramp") draws the same wall by the cell's mean light alone (g.chars.shade).
//
// Drawn anew for the real engine from the level probe's gorge, whose wall was dim rectangles of text and whose dim
// letters punched dark boxes. Units: points of the strip, x from the strip's left edge (240 pt left of the window's
// right edge), y down from the core's top; the canvas reaches 160 pt left of the strip and 180 pt over the core, and is
// anchored at the bottom. Everything is drawn in points and turned to the density's cells, so the 1.5 is the same
// gorge in finer letters. The heron and the ferns are free marks, which grow with the window without densities.

const TAU = Math.PI * 2;
const CW = 4, CH = 6, COLS = 100, ROWS = 130;     // density 1's cell and canvas
const OFFX = COLS * CW - 240, OFFY = ROWS * CH - 600; // the canvas's points left of the strip and over the core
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
const norm = (v) => { const n = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / n, v[1] / n, v[2] / n]; };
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

// The theme's characters: no letter and no digit, which read as words beside the terminal's text; strokes that
// follow an edge, two dense fills for a lit face, the water's flat strokes, and the question's rays and stars.
const CHARS = " .,'`:-_~=+*^!|/\\()[]<>#%";
// What the rock is written in, and what a stone in the pool is: edge strokes only.
const ROCK_AMONG = " .,'`:-_~=^!|/\\()[]<>#%", STONE_AMONG = " .,'`-_~^:";
// The rock's letters stand on a ground of this share of their ink, the water's and the bank's on theirs.
const G_ROCK = 3 / 7, G_EARTH = 3 / 7;

// ---- the light of the day ------------------------------------------------------------------------------------------
// A surface's colour is its own colour times (the fill + the key × how much of it the surface catches) plus the
// lantern's warm share (`warm`, its everyday ember; `ask`, the light it is turned up to when the agent asks). At night
// the key is the moon. The heron's own: `hfill`, `hkey`. The water's dark and glint, the sky's top and its horizon,
// the fall's grains and the mist.
const LIGHTS = {
  night: { fill: [0.030, 0.038, 0.072], key: [0.50, 0.60, 0.92], warm: 1, ask: 1.25, under: [2, 3, 7],
    hfill: [0.10, 0.12, 0.20], hkey: [0.55, 0.64, 0.88],
    sky: [[3, 4, 10], [10, 13, 28]], star: [120, 130, 160],
    wd: [5, 8, 18], wg: [118, 142, 192], fall: [22, 30, 48], fallLight: [70, 88, 124], mist: [5, 7, 11] },
  dawn: { fill: [0.20, 0.21, 0.30], key: [0.62, 0.50, 0.46], warm: 0.15, ask: 0.9, under: [12, 13, 22],
    hfill: [0.30, 0.31, 0.40], hkey: [0.74, 0.62, 0.58],
    sky: [[30, 34, 56], [120, 96, 96]], star: [130, 120, 130],
    wd: [20, 28, 42], wg: [226, 200, 190], fall: [64, 62, 68], fallLight: [160, 148, 144], mist: [14, 13, 14] },
  dusk: { fill: [0.12, 0.12, 0.24], key: [0.38, 0.28, 0.36], warm: 0.6, ask: 1.1, under: [7, 7, 15],
    hfill: [0.20, 0.20, 0.34], hkey: [0.56, 0.46, 0.60],
    sky: [[14, 14, 34], [62, 44, 70]], star: [90, 90, 120],
    wd: [12, 15, 32], wg: [180, 172, 220], fall: [42, 42, 62], fallLight: [104, 98, 134], mist: [9, 9, 14] },
  gold: { fill: [0.15, 0.15, 0.25], key: [0.74, 0.49, 0.22], warm: 0, ask: 0.8, under: [11, 10, 18],
    hfill: [0.26, 0.25, 0.36], hkey: [1.0, 0.74, 0.42],
    sky: [[34, 32, 58], [156, 100, 66]], star: [160, 110, 80],
    wd: [18, 24, 30], wg: [250, 206, 130], fall: [78, 64, 50], fallLight: [190, 156, 108], mist: [18, 14, 10] },
  day: { fill: [0.17, 0.21, 0.28], key: [0.46, 0.45, 0.40], warm: 0, ask: 0.8, under: [10, 14, 20],
    hfill: [0.32, 0.36, 0.42], hkey: [0.84, 0.82, 0.74],
    sky: [[30, 46, 70], [70, 92, 106]], star: [90, 116, 130],
    wd: [12, 30, 38], wg: [200, 222, 214], fall: [62, 72, 76], fallLight: [160, 174, 174], mist: [14, 17, 18] },
};
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "rising", name: "dawn" },
  { elevation: -4, side: "setting", name: "dusk" }, { elevation: 6, side: "setting", name: "gold" },
  { elevation: 12, side: "both", name: "day" },
];
const LANTERN = [1.5, 0.80, 0.26];
const ROCK = [124, 118, 112], EARTH = [70, 60, 46];
const LEAVES = [[58, 108, 56], [74, 112, 48], [50, 100, 70]];

// ---- the gorge's shape ---------------------------------------------------------------------------------------------
// The near wall's left edge, where it turns its side to the cleft; the back wall's rim against the sky (it falls away
// to the left, under the text, into low dark rock); the fall's line down its cleft from the lip; where the walls meet
// the pool; the bank's edge.
const nearEdge = (y) => 150 - 0.025 * (y - 200) + (6 * sn(y / 58, 1.3) + (1 - smooth(340, 390, y)) * (7 * sn(y / 23, 2.7) + 3 * sn(y / 9, 6.2)))
  + 2 * sn(y / 13, 4.1);
const rimLine = poly([[-170, 150], [-110, 128], [-60, 96], [-10, 74], [40, 58], [80, 52], [100, 60], [110, 74],
  [126, 74], [138, 52], [160, 30]]);
const rimY = (x) => rimLine(x) + 3 * sn(x / 17, 2.2) + 1.2 * sn(x / 5, 8.1);
const LIP = 76, SHORE = 408, FOOT = 446;
// The back wall's foot along the pool: a ragged line of fallen rock, not a ruler.
const shoreY = (x) => SHORE + 5 * sn(x / 19, 5.5) + 2.5 * sn(x / 6.5, 9.1) + 4 * Math.max(0, sn(x / 37, 1.1))
  + 7 * Math.max(0, sn(x / 9, 3.7)) - 4 * Math.max(0, sn(x / 15, 8.2));
const fallX = (y) => 118 + 2 * Math.sin(y / 70 + 0.4);
const bankLine = poly([[-170, 548], [-60, 540], [0, 532], [50, 526], [110, 516], [160, 506], [205, 500], [250, 496]]);
const bankY = (x) => bankLine(x) + 2.2 * sn(x / 21, 3.3);
// The near wall's foot meets the water at FOOT, the back wall's at SHORE.
const footEdge = (y) => nearEdge(y) + 4;
// How much of the scene a place left of the strip keeps: all of it from the strip's tenth point, nothing at 110 pt
// left of it, so the rock and the bank go into the dark before the text and nothing of them stands under it.
const keepX = (x) => smooth(-110, 10, x);
// Where letters may stand: none under the text, from the strip's tenth point on.
const lettersX = (x) => smooth(10, 30, x);

// The rock as a height field: strata of uneven thickness, each broken into slabs of its own length that stand out of
// the face by their own amount, so where a slab stands further out than the one over it its top is a lit edge, where
// it stands back it lies in the upper one's shadow, and a slab standing out past its neighbour turns a side to the
// moon. The edges are rounded over a few points, the joints are irregular and some slabs run on unbroken; the faces
// undulate and carry a fine grain. The near wall stands NEAR_Z points nearer than the back wall.
const NEAR_COURSES = [-260, -196, -150, -96, -50, -2, 44, 96, 140, 192, 236, 288, 332, 380, 420, 470];
const BACK_COURSES = [-260, 34, 60, 90, 118, 152, 178, 210, 238, 264, 298, 324, 356, 384, 410, 470];
// The strata whose slabs stand furthest out, ledges where ferns root.
const LEDGES = new Set(["1:6"]);
const NEAR_Z = 26;
// How far a slab stands out: course c, slab k of a wall; about a third of the joints are none, the slab running on.
function slabOut(side, c, k) {
  const seed = side * 17.3, kk = h2(c * 2.3 + seed, k * 0.9) < 0.35 ? k - 1 : k;
  const out = (side === 0 ? 7 : 3.6) * h2(c * 3.1 + seed, kk * 7.7 + 0.5) + (LEDGES.has(side + ":" + c) ? 3 : 0);
  return out + 0.4 * (h2(c * 1.7 + seed, kk * 3.9) - 0.5) * (side === 0 ? 6 : 3);
}
// A stratum's height at x along its own line yy: its slabs, blended over `W` points at each joint.
function courseZ(side, c, x, yy, courses) {
  const seed = side * 17.3, w = (side === 0 ? 46 : 26) + (side === 0 ? 60 : 30) * h2(c + seed, 3.3);
  const lean = 1.1 * (h2(c + seed, 6.1) - 0.5);
  const xx = x + 70 * h2(c + seed, 8.8) + lean * (yy - courses[c]) + 9 * sn(yy / 17, c + seed) + 3 * sn(yy / 5, c + seed + 3.1) + 600;
  const k = Math.floor(xx / w), into = xx - k * w, W = 1.0;
  if (into < W) return mix(slabOut(side, c, k - 1), slabOut(side, c, k), smooth(-W, W, into));
  if (w - into < W) return mix(slabOut(side, c, k), slabOut(side, c, k + 1), smooth(-W, W, into - w));
  return slabOut(side, c, k);
}
// The cracks that run down a face: which wall, its x at its top, from and to which y, and its lean.
const CRACKS = [[0, 196, 46, 128, 0.12], [0, 222, 196, 270, -0.1], [0, 172, 300, 372, 0.05], [1, 30, 128, 214, 0.08],
  [1, 74, 240, 330, -0.06], [1, 8, 300, 380, 0.1]];
// How far a point lies under its stratum's top line, in points, on a wall.
function underLine(side, x, y) {
  const courses = side === 0 ? NEAR_COURSES : BACK_COURSES, tilt = side === 0 ? 0.05 : -0.06, seed = side * 17.3;
  const yy = y - tilt * (x - 120) - 9 * sn(x / 41, seed + 2.1) - 3 * sn(x / 13, seed + 7.4) - 1.2 * sn(x / 4, seed + 1.9);
  let c = 0;
  while (c < courses.length - 2 && yy >= courses[c + 1]) c++;
  return yy - courses[c];
}
function wallZ(side, x, y) {
  const courses = side === 0 ? NEAR_COURSES : BACK_COURSES, tilt = side === 0 ? 0.05 : -0.06, seed = side * 17.3;
  const yy = y - tilt * (x - 120) - 9 * sn(x / 41, seed + 2.1) - 3 * sn(x / 13, seed + 7.4) - 1.2 * sn(x / 4, seed + 1.9);
  let c = 0;
  while (c < courses.length - 2 && yy >= courses[c + 1]) c++;
  const W = 1.3, top = yy - courses[c], bottom = courses[c + 1] - yy;
  let z = courseZ(side, c, x, yy, courses);
  if (top < W && c > 0) z = mix(courseZ(side, c - 1, x, yy, courses), z, smooth(-W, W, top));
  else if (bottom < W) z = mix(z, courseZ(side, c + 1, x, yy, courses), smooth(-W, W, -bottom));
  z += 2.2 * vnoise(x / 26 + seed, y / 19) + 0.9 * vnoise(x / 9 + seed, y / 7) + 0.3 * vnoise(x / 1.6 + seed, y / 1.8);
  for (const [s, cx, y0, y1, lean] of CRACKS) {
    if (s !== side || y < y0 || y > y1) continue;
    const at = cx + lean * (y - y0) + 2.5 * sn(y / 23, cx), d = Math.abs(x - at);
    if (d < 3) z -= 3.2 * (1 - d / 3) * smooth(y0, y0 + 10, y) * (1 - smooth(y1 - 10, y1, y));
  }
  return z;
}
// The lantern's shelf, a slab standing out of the near wall's foot.
// The lantern's flame, its middle.
const LX = 155, LY = 422, LZ = NEAR_Z + 12;
const SHELF = { x0: LX - 14, x1: LX + 20, y0: 434, y1: 444 };
// The stone the heron stands on, and two more in the pool: middle, half width, top, height over the water.
const STONES = [{ x: 88, w: 17, y: 470, h: 6 }, { x: 30, w: 9, y: 452, h: 4 }, { x: 205, w: 11, y: 462, h: 4 }];
// The height of the scene's rock at a point, or null where there is none (sky, water, bank).
function rockZ(x, y) {
  if (y >= bankY(x)) return null;
  for (const s of STONES) {
    const d = (x - s.x) / s.w, top = s.y - s.h * Math.sqrt(Math.max(0, 1 - d * d));
    if (Math.abs(d) < 1 && y >= top && y < s.y + 3) return NEAR_Z + 10 + Math.min((y - top) * 1.2, 4) - 3 * d * d;
  }
  const near = x >= nearEdge(y) - 1 && y < FOOT;
  let z = null;
  if (y < shoreY(x) && y >= rimY(x)) {
    z = wallZ(1, x, y);
    // The cleft: a groove the fall has cut, deeper toward its foot.
    if (y > LIP - 4) z -= 5 * Math.exp(-(((x - fallX(y)) / 10) ** 2)) * smooth(LIP - 4, LIP + 20, y);
  }
  if (near) {
    let n = NEAR_Z + wallZ(0, x, y);
    n = Math.min(n, (x - nearEdge(y) + 1) * (0.9 + 2.6 * vnoise(x / 5, y / 7)) + 2 * vnoise(x / 3, y / 4.5));
    if (x >= SHELF.x0 && x <= SHELF.x1 && y >= SHELF.y0 - 4 && y < SHELF.y1) {
      n = Math.max(n, Math.min(NEAR_Z + 16, NEAR_Z + (y - SHELF.y0 + 4) * 0.7 + 10, (x - SHELF.x0) * 2 + NEAR_Z,
        (SHELF.x1 - x) * 2 + NEAR_Z));
    }
    z = z === null ? n : Math.max(z, n);
  }
  return z;
}
// What lies at a point: sky, rock, water or bank.
function landAt(x, y) {
  if (y >= bankY(x)) return "bank";
  if (rockZ(x, y) !== null) return "rock";
  if (y >= shoreY(x) || (x >= footEdge(y) && y >= FOOT)) return "water";
  return "sky";
}

// The lantern: its flame's middle, and its body in points (a ring, a cap, the glass between two posts, a base),
// standing on the shelf.
const LANTERN_BOX = { ring: [LX, 409, 2.4], cap: [LX - 7, 412, LX + 7, 416], glass: [LX - 5, 416, LX + 5, 429],
  base: [LX - 7, 429, LX + 7, 433] };
const MOON = norm([-0.45, -0.72, 0.52]);

// The fall: its lip, its foot, its speed in points a second.
const FALL_SPEED = 96;

// The heron: its feet's middle on the stone, the water line its reflection turns about.
const HX = 86, HY = 466, WATERLINE = 471, SQUEEZE = 0.6;

// ---- the heron -----------------------------------------------------------------------------------------------------
// Drawn in its own frame: u to the right (it faces right, toward the lantern), v up, its feet at 0, 0; marks on a
// lattice of about 1.5 pt. Each mark carries its own colour's index and how much of the moon (from the upper left) and
// of the lantern (from the right, a little below) it catches, so the bird is modelled by the scene's two lights: a
// warm lit breast and neck, a grey body, a cool rim along its back and crown.
const HERON_SECONDS = 24, HERON_EVERY = 2;
const OWN = [[228, 230, 234], [176, 184, 198], [128, 138, 156], [52, 58, 74], [30, 32, 42], [80, 88, 114], [216, 172, 82],
  [132, 114, 86]];
const WHITE = 0, PALE = 1, GREY = 2, DARK = 3, BLACK = 4, SLATE = 5, BEAK = 6, LEG = 7;
const HM = norm([-0.5, 0.62, 0.6]), HW = norm([0.88, -0.2, 0.42]);
function heronLight(n) {
  const m = Math.max(0, n[0] * HM[0] + n[1] * HM[1] + n[2] * HM[2]), w = Math.max(0, n[0] * HW[0] + n[1] * HW[1] + n[2] * HW[2]);
  const edge = (1 - n[2]) ** 2;
  return { m: clamp(m * (0.45 + 1.4 * edge), 0, 1), w: clamp(w * (0.5 + 1.2 * edge), 0, 1) };
}
// The pose at second t: mostly still, its breath slow; once a loop it lowers its head toward the water and looks,
// and lifts it again; later it lifts its near foot and sets it down a little forward.
function pose(t) {
  return { look: smooth(4, 7.5, t) - smooth(11.5, 15, t), leg: smooth(17, 18.6, t) - smooth(20, 21.8, t),
    breath: Math.sin(TAU * t / 6) };
}
function bezier(p, s) {
  const a = (1 - s) ** 3, b = 3 * (1 - s) ** 2 * s, c = 3 * (1 - s) * s * s, d = s ** 3;
  return [a * p[0][0] + b * p[1][0] + c * p[2][0] + d * p[3][0], a * p[0][1] + b * p[1][1] + c * p[2][1] + d * p[3][1]];
}
// The heron's marks at second t, back to front: {u, v, mark, size, angle, weight, own, m, w, part}.
function heronMarks(t) {
  const P = pose(t), out = [];
  const add = (u, v, mark, size, own, light, more) =>
    out.push(Object.assign({ u, v, mark, size, angle: 0, weight: 3, own, m: light.m, w: light.w, part: "body" }, more));
  // A limb from a to b as a chain of short lenses along it.
  const limb = (a, b, weight, light) => {
    const len = Math.hypot(b[0] - a[0], b[1] - a[1]), count = Math.max(1, Math.ceil(len / 3)), angle = Math.atan2(b[1] - a[1], b[0] - a[0]);
    for (let k = 0; k < count; k++) {
      const s = (k + 0.5) / count;
      add(mix(a[0], b[0], s), mix(a[1], b[1], s), "lens", len / count * 1.35, LEG, light, { angle, weight, part: "leg" });
    }
  };
  // The far leg, in the body's shade.
  limb([-2.4, 16.8], [-3.4, 9], 3, { m: 0.04, w: 0.1 });
  limb([-3.4, 9], [-2.3, 0.6], 2, { m: 0.04, w: 0.1 });
  add(-1.1, 0.4, "lens", 3.6, LEG, { m: 0.04, w: 0.1 }, { angle: -0.06, weight: 2, part: "leg" });
  // The body: an egg lying at an angle, its breast the higher end, on a lattice of its own turned with it, every other
  // row set off by half a step. The folded wing over its back is short lenses along the body, darker toward its
  // flight feathers; the breast and the belly are dots.
  const BT = 0.38 + 0.004 * P.breath, ca = Math.cos(BT), sa = Math.sin(BT), S = 1.5;
  const BC = [-2.0, 22.0 + 0.12 * P.breath];
  for (let q = -5; q <= 5; q++) for (let p = -11; p <= 8; p++) {
    const a = p * S + (q & 1 ? S / 2 : 0), b = q * S * 0.87;
    const A = a < 0 ? 12.8 : 8.4, B = 5.9 * (a < 0 ? 1 - 0.3 * (a / 12.8) ** 2 : 1);
    const r2 = (a / A) ** 2 + (b / B) ** 2;
    if (r2 >= 1) continue;
    const nl = norm([a / (A * A), b / (B * B), Math.sqrt(1 - r2) / B]);
    const n = [nl[0] * ca - nl[1] * sa, nl[0] * sa + nl[1] * ca, nl[2]];
    const u = BC[0] + a * ca - b * sa, v = BC[1] + a * sa + b * ca, light = heronLight(n);
    const wing = b > -0.34 * B - 0.1 * a && a < 5.0;
    if (!wing) add(u, v, "dot", 1.45, a > 2 ? WHITE : PALE, light);
    else if (a > 3 && b < 2.6 && b > -0.5) add(u, v, "dot", 1.5, BLACK, { m: light.m * 0.6, w: light.w * 0.5 });
    else if (a < -3 && b < 0.9 + 0.1 * a) add(u, v, "lens", 2.9, DARK, light, { angle: BT - 0.1, weight: 5 });
    else add(u, v, "lens", 2.7, GREY, light, { angle: BT - 0.16 + 0.12 * (b / B), weight: 5 });
  }
  // The wing tips and the tail, past the egg's rear.
  for (const [a, b] of [[-12.6, 0.6], [-13.6, -0.6], [-14.4, -1.6]]) {
    add(BC[0] + a * ca - b * sa, BC[1] + a * sa + b * ca, "lens", 3.6, DARK, { m: 0.32, w: 0.02 }, { angle: BT - 0.05, weight: 4 });
  }
  // The breast's long plumes, hanging, lit from the lantern's side.
  for (let k = 0; k < 4; k++) {
    add(5.2 + 0.5 * k, 20.2 - 0.25 * k, "lens", 3.4, WHITE, { m: 0.05, w: 0.45 + 0.1 * k }, { angle: -1.3 - 0.08 * k, weight: 1 });
  }
  // The neck: an S from the breast up to the head, three dots across, lit as a tube; as the bird looks down the S
  // opens forward and the head comes down over the water.
  const L = P.look;
  const neck = [[4.2, 25.4], [11.8 - 0.8 * L, 29.8], [0.8 + 3.8 * L, 34.8 - 1.4 * L], [5.8 + 3.4 * L, 41.2 - 3.4 * L]];
  const N = 15;
  for (let i = 0; i <= N; i++) {
    const s = i / N, at = bezier(neck, s), ahead = bezier(neck, Math.min(1, s + 0.02)), back = bezier(neck, Math.max(0, s - 0.02));
    const tx = ahead[0] - back[0], ty = ahead[1] - back[1], tl = Math.hypot(tx, ty) || 1;
    const nx = ty / tl, ny = -tx / tl, width = mix(3.5, 2.3, s);
    for (const o of [-1, 0, 1]) {
      add(at[0] + nx * o * width / 3.1, at[1] + ny * o * width / 3.1, "dot", 1.4, WHITE,
        heronLight([nx * o * 0.82, ny * o * 0.82, Math.sqrt(1 - 0.67 * o * o)]), { part: "neck" });
    }
  }
  // The head, turned with the look; a black stripe over the eye that runs back into the crest's plume; the beak,
  // which shortens as the head turns toward the eye; one bright eye.
  const HA = -0.08 - 0.44 * L, ch = Math.cos(HA), sh = Math.sin(HA);
  const HC = [neck[3][0] + 0.9, neck[3][1] + 0.8];
  const head = (a, b) => [HC[0] + a * ch - b * sh, HC[1] + a * sh + b * ch];
  for (let q = -2; q <= 2; q++) for (let p = -3; p <= 3; p++) {
    const a = p * 1.15 + (q & 1 ? 0.58 : 0), b = q, A = 3.7, B = 2.6;
    const r2 = (a / A) ** 2 + (b / B) ** 2;
    if (r2 >= 1) continue;
    const nl = norm([a / (A * A), b / (B * B), Math.sqrt(1 - r2) / B]), at = head(a, b);
    add(at[0], at[1], "dot", 1.4, WHITE, heronLight([nl[0] * ch - nl[1] * sh, nl[0] * sh + nl[1] * ch, nl[2]]), { part: "head" });
  }
  for (const [a, b, size] of [[-0.6, 1.75, 3.6], [-3.6, 1.5, 3.6], [-6.4, 0.6, 3.8], [-8.6, -0.5, 3.2]]) {
    const at = head(a, b);
    add(at[0], at[1], "lens", size, SLATE, { m: 0.6, w: 0 }, { angle: HA + (a < -5 ? 0.42 : 0.1), weight: a < -5 ? 1 : 3,
      part: a < -5 ? "plume" : "head" });
  }
  const reach = 9.8 * (1 - 0.38 * L), base = head(3.0, -0.4), bx = Math.cos(HA - 0.06), by = Math.sin(HA - 0.06);
  add(base[0] + bx * reach * 0.27, base[1] + by * reach * 0.27, "lens", reach * 0.6, BEAK, { m: 0.2, w: 0.55 },
    { angle: HA - 0.06, weight: 6, part: "beak" });
  add(base[0] + bx * reach * 0.68, base[1] + by * reach * 0.68, "lens", reach * 0.62, BEAK, { m: 0.2, w: 0.7 },
    { angle: HA - 0.06, weight: 2, part: "beak" });
  const eye = head(1.55, 0.35);
  out.push({ u: eye[0], v: eye[1], mark: "dot", size: 1.05, angle: 0, weight: 3, own: -1, m: 0, w: 0, part: "eye" });
  // The near leg, which the lantern lights; lifted, its knee comes forward and its foot hangs.
  const G = P.leg;
  const hip = [0.9, 16.4], knee = [mix(-0.1, 2.6, G), mix(8.8, 10.6, G)], foot = [mix(1.7, 1.2, G), mix(0.6, 4.8, G)];
  limb(hip, knee, 4, { m: 0.1, w: 0.75 });
  limb(knee, foot, 3, { m: 0.1, w: 0.75 });
  add(foot[0] + 1.2, foot[1] - 0.15 - 0.7 * G, "lens", 3.6, LEG, { m: 0.1, w: 0.75 }, { angle: -0.08 - 0.9 * G, weight: 2, part: "leg" });
  return out;
}

// ---- the ferns -----------------------------------------------------------------------------------------------------
// A frond: a rib that arches over, and leaflets either side of it that shorten toward its tip. Clumps along the bank,
// larger and darker toward the bottom of the frame, and small ones on the near wall's ledges and by the lantern.
const FRONDS = (() => {
  const r = mulberry(47), out = [];
  const clump = (x, y, count, len, depth) => {
    for (let k = 0; k < count; k++) {
      const side = (k + 0.5) / count * 2 - 1 + (r() - 0.5) * 0.3;
      out.push({ x: x + side * 3, y: y + r() * 2, len: len * (0.7 + 0.5 * r()), lean: side * 0.95,
        curl: (0.5 + 0.5 * r()) * Math.sign(side || 1), phase: r() * TAU, depth, tone: r(), hue: Math.floor(r() * 3) });
    }
  };
  clump(18, 560, 4, 26, 0.5); clump(56, 578, 7, 40, 0.85); clump(102, 548, 3, 22, 0.4); clump(146, 568, 5, 34, 0.7);
  clump(196, 552, 6, 30, 0.5); clump(232, 574, 4, 36, 0.8); clump(34, 610, 5, 50, 1); clump(126, 612, 6, 54, 1);
  clump(208, 610, 5, 48, 1); clump(LX + 22, 446, 3, 12, 0.15); clump(LX + 62, 444, 4, 14, 0.15);
  for (const [x, y, count, len] of [[214, 92, 4, 15], [234, 186, 5, 17], [180, 334, 3, 13], [70, 126, 3, 11]]) {
    clump(x, y, count, len, 0.15);
  }
  return out;
})();
const LEAF_SECONDS = 8, LEAF_EVERY = 3;

function generate() {
  const g = cozy.glyphs({
    name: "gorge", title: "Gorge", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "bottom", cell: [CW, CH], densities: [1, 1.5] },
    chars: CHARS,
  });
  const WALL = cozy.value("wall", "shape");
  if (WALL !== "shape" && WALL !== "ramp") throw new Error("gorge: the value wall is \"shape\" or \"ramp\", not " + WALL);
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: hex(LIGHTS[s.name].key.map((v) => v * 255)) })));
  g.glow({ wide: { reach: 40, gain: 6 }, near: { reach: 10, gain: 3 }, haze: 0.06 });

  // ---- the inks, every one made before anything is drawn, in one order, so each density's file holds the same ----
  const perStop = (f) => g.ink(STOPS.map((s) => hex(f(LIGHTS[s.name], s.name))));
  perStop((L) => L.under);  // ink 0
  const Q_M = 24, Q_W = 12;
  // The rock: its key light in 24ths and the lantern's in 12ths, its everyday ember or the light it is turned up to
  // when asked, over the rock's ground share.
  const rockInk = [[], []];
  for (const lit of [0, 1]) for (let m = 0; m <= Q_M; m++) for (let w = 0; w <= Q_W; w++) {
    rockInk[lit][m * (Q_W + 1) + w] = perStop((L) => ROCK.map((c, k) => (c * (L.fill[k] + L.key[k] * m / Q_M)
      + (lit ? L.ask : L.warm) * w / Q_W * (c * 0.6 + 40) * LANTERN[k]) / G_ROCK));
  }
  const rock = (m, w, lit) => rockInk[lit ? 1 : 0][Math.round(clamp(m, 0, 1) * Q_M) * (Q_W + 1) + Math.round(clamp(w, 0, 1) * Q_W)];
  // The earth of the bank, the same way.
  const earthInk = [];
  for (let m = 0; m <= 12; m++) for (let w = 0; w <= 8; w++) {
    earthInk[m * 9 + w] = perStop((L) => EARTH.map((c, k) => (c * (L.fill[k] + L.key[k] * m / 12) + L.warm * w / 8 * (c * 0.6 + 30) * LANTERN[k]) / G_EARTH));
  }
  const earth = (m, w) => earthInk[Math.round(clamp(m, 0, 1) * 12) * 9 + Math.round(clamp(w, 0, 1) * 8)];
  // The water's tone: its sky glint share in 24ths and the lantern's warm share in 12ths; a water cell is its tone.
  const waterInk = [];
  for (let c = 0; c <= 24; c++) for (let w = 0; w <= 12; w++) {
    waterInk[c * 13 + w] = perStop((L) => L.wd.map((v, k) => mix(v, L.wg[k], 0.85 * c / 24) + L.warm * w / 12 * [226, 140, 60][k] * 0.8));
  }
  const water = (c, w) => waterInk[Math.round(clamp(c, 0, 1) * 24) * 13 + Math.round(clamp(w, 0, 1) * 12)];
  // The sky, top to horizon in twentieths.
  const skyInk = [];
  for (let s = 0; s <= 20; s++) skyInk[s] = perStop((L) => L.sky[0].map((v, k) => mix(v, L.sky[1][k], s / 20)));
  // The ferns: three hues, the key in twelfths and the lantern in eighths.
  const leafInk = [];
  for (let hue = 0; hue < 3; hue++) for (let m = 0; m <= 12; m++) for (let w = 0; w <= 8; w++) {
    leafInk[(hue * 13 + m) * 9 + w] = perStop((L) => LEAVES[hue].map((c, k) => c * (L.fill[k] + L.key[k] * m / 12) + L.warm * w / 8 * (c * 0.7 + 30) * LANTERN[k]));
  }
  const leaf = (hue, m, w) => leafInk[(hue * 13 + Math.round(clamp(m, 0, 1) * 12)) * 9 + Math.round(clamp(w, 0, 1) * 8)];
  // The heron's: its own colours, the moon in eighths and the lantern in eighths, on the subject's own fill and key.
  const featherInk = [];
  for (let o = 0; o < OWN.length; o++) for (let m = 0; m <= 8; m++) for (let w = 0; w <= 8; w++) {
    featherInk[(o * 9 + m) * 9 + w] = perStop((L) => OWN[o].map((c, k) => c * (L.hfill[k] + L.hkey[k] * m / 8) + L.warm * w / 8 * c * 0.5 * LANTERN[k]));
  }
  const feather = (o, m, w) => featherInk[(o * 9 + Math.round(clamp(m, 0, 1) * 8)) * 9 + Math.round(clamp(w, 0, 1) * 8)];
  const eyeInk = perStop((L) => L.warm > 0.5 ? [255, 236, 170] : [250, 226, 120]);
  const of = (key, k) => perStop((L) => L[key].map((v) => v * (k === undefined ? 1 : k)));
  const fallInk = of("fall"), fallLight = of("fallLight"), mistInk = of("mist", 0.4), starInk = of("star");
  const reflectFall = perStop((L) => L.wg.map((v, k) => mix(L.wd[k], v, 0.55)));
  // The lantern's column on the water: warm where the lantern burns, by day the water's own dark tone, so not there.
  const reflectWarm = perStop((L) => [226, 150, 70].map((v, k) => mix(mix(L.wd[k], L.wg[k], 0.1), mix(L.wd[k], v, 0.25 + 0.6 * L.warm), Math.min(1, L.warm))));
  const glintInk = perStop((L) => L.wg.map((v, k) => mix(L.wd[k], v, 0.7)));
  const frameInk = perStop((L) => [70, 58, 46].map((c, k) => c * (L.fill[k] + L.key[k] * 0.3) + L.warm * 30 * LANTERN[k]));
  const glassInk = perStop((L) => [120, 104, 80].map((c, k) => c * (L.fill[k] + L.key[k] * 0.2) + L.warm * 50 * LANTERN[k]));
  const flame = g.ink("#ffb45a"), ember = g.ink("#ffa040"), glassFire = g.ink("#ff8a30"), urge = g.ink("#ff5a1e");
  const firefly = g.ink("#dcee6c");
  // The rock's dark tone for the free marks along its edges, at the edge still's six shades.
  const rockEdge = [];
  for (let k = 0; k <= 5; k++) rockEdge.push(perStop((L) => ROCK.map((c, n) => c * (L.fill[n] + L.key[n] * 0.02) * (0.5 + 0.1 * k))));
  // The urgency's stars, from a dim ember to a bright red-orange, so their pulse never falls under a floor that shows.
  const urgeInk = [];
  for (let k = 0; k < 6; k++) urgeInk.push(g.ink(hex([255, 84 + 22 * k, 30 + 8 * k].map((v) => v * (0.5 + 0.1 * k)))));

  // ---- the grid: the density's cells, and where each lies in the strip's points ----
  const COLUMNS = g.columns, ROWS_D = g.rows, cw = g.cell.width, chh = g.cell.height;
  const SX = (i) => g.x(i) - OFFX, SY = (j) => g.y(j) - OFFY;
  const colOf = (x) => g.column(x + OFFX), rowOf = (y) => g.row(y + OFFY);

  // ---- the rock's light, worked out once on a lattice of 2/3 pt over the rock's box ----
  // For each point: the moon it catches (its turn toward the moon through a curve that leaves a face looking at you
  // dark and lights a top or a left bevel, thinned toward the bottom of the gorge, and none where a block above casts
  // its shadow), the lantern's light as it is every night and as it is turned up, and the fall's.
  const GS = 2 / 3, GX0 = -164, GY0 = -184, GNX = Math.ceil((248 - GX0) / GS), GNY = Math.ceil((478 - GY0) / GS);
  const Z = new Float32Array(GNX * GNY), HAS = new Uint8Array(GNX * GNY);
  for (let b = 0; b < GNY; b++) for (let a = 0; a < GNX; a++) {
    const z = rockZ(GX0 + a * GS, GY0 + b * GS);
    if (z !== null) { Z[b * GNX + a] = z; HAS[b * GNX + a] = 1; }
  }
  const zAt = (a, b) => {
    a = clamp(a, 0, GNX - 1); b = clamp(b, 0, GNY - 1);
    return HAS[b * GNX + a] ? Z[b * GNX + a] : -40;
  };
  const AMB = new Float32Array(GNX * GNY), MOONL = new Float32Array(GNX * GNY), LAMP = new Float32Array(GNX * GNY), LAMP_ASK = new Float32Array(GNX * GNY),
    FALL = new Float32Array(GNX * GNY);
  const shadowStep = [MOON[0] / Math.hypot(MOON[0], MOON[1]), MOON[1] / Math.hypot(MOON[0], MOON[1])];
  const rise = MOON[2] / Math.hypot(MOON[0], MOON[1]);
  for (let b = 0; b < GNY; b++) for (let a = 0; a < GNX; a++) {
    const at = b * GNX + a;
    if (!HAS[at]) continue;
    const x = GX0 + a * GS, y = GY0 + b * GS, z = Z[at];
    const zx = (zAt(a + 1, b) - zAt(a - 1, b)) / (2 * GS), zy = (zAt(a, b + 1) - zAt(a, b - 1)) / (2 * GS);
    const n = norm([-clamp(zx, -6, 6), -clamp(zy, -6, 6), 1]);
    const turn = n[0] * MOON[0] + n[1] * MOON[1] + n[2] * MOON[2];
    const back = x < nearEdge(y) - 1 || y >= FOOT, stone = y > shoreY(x);
    const reach = stone ? 0.6 : back ? 0.62 * (0.4 + 0.6 * (1 - smooth(70, 400, y))) : (0.3 + 0.7 * smooth(-120, 40, y)) * (0.4 + 0.6 * (1 - smooth(140, 440, y)));
    let shade = 1;
    for (let k = 1; k <= 9; k++) {
      const d = 1.6 * k, aa = Math.round(a + shadowStep[0] * d / GS), bb = Math.round(b + shadowStep[1] * d / GS);
      if (zAt(aa, bb) > z + rise * d + 0.6) { shade = 0.12; break; }
    }
    // The near wall's lit edge catches the moon in patches, not as one column down its whole height.
    const patch = !back && x < nearEdge(y) + 12 ? 0.2 + 0.8 * smooth(0.5, 0.62, vnoise(y / 17, x / 23 + 3.3)) : 1;
    MOONL[at] = smooth(0.47, 0.97, turn) * reach * shade * patch;
    AMB[at] = Math.max(0, turn) * reach * (0.5 + 0.5 * shade);
    const d = [LX - x, LY - y, LZ - z], dist = Math.hypot(d[0], d[1], d[2]);
    const facing = Math.max(0, (n[0] * d[0] + n[1] * d[1] + n[2] * d[2]) / dist);
    LAMP[at] = clamp(1.3 * facing / (1 + (dist / 30) ** 2), 0, 1);
    LAMP_ASK[at] = clamp(1.6 * facing * Math.exp(-((dist / 56) ** 2)), 0, 1);
    const fx = fallX(y), toward = x > fx ? -n[0] : n[0];
    FALL[at] = clamp(Math.exp(-(((x - fx) / 14) ** 2)) * smooth(LIP - 10, LIP + 40, y) * (0.3 + 0.7 * Math.max(0, toward + 0.3))
      * (0.5 + 0.6 * smooth(220, SHORE, y)), 0, 1);
  }
  // A field's value at a point, bilinear between lattice points.
  const sample = (F, x, y) => {
    const fa = (x - GX0) / GS, fb = (y - GY0) / GS, a = Math.floor(fa), b = Math.floor(fb), u = fa - a, v = fb - b;
    const at = (aa, bb) => F[clamp(bb, 0, GNY - 1) * GNX + clamp(aa, 0, GNX - 1)];
    return mix(mix(at(a, b), at(a + 1, b), u), mix(at(a, b + 1), at(a + 1, b + 1), u), v);
  };
  // A rock cell's light: each of its six boxes (two across, three down) as the mean of four points in it, and the
  // cell's own means. `ask` reads the lantern turned up.
  const BOX = [[0, 0], [1, 0], [0, 1], [1, 1], [0, 2], [1, 2]];
  function rockCell(i, j, ask) {
    const x0 = SX(i) - cw / 2, y0 = SY(j) - chh / 2, bw = cw / 2, bh = chh / 3;
    const boxes = [];
    let m = 0, w = 0, f = 0, amb = 0;
    for (const [bx, by] of BOX) {
      let bm = 0, bl = 0, bf = 0;
      for (const [sx, sy] of [[0.25, 0.25], [0.75, 0.25], [0.25, 0.75], [0.75, 0.75]]) {
        const x = x0 + (bx + sx) * bw, y = y0 + (by + sy) * bh;
        bm += sample(MOONL, x, y); bl += sample(ask ? LAMP_ASK : LAMP, x, y); bf += sample(FALL, x, y); amb += sample(AMB, x, y) / 24;
      }
      bm /= 4; bl /= 4; bf /= 4;
      m += bm / 6; w += bl / 6; f += bf / 6;
      boxes.push(bm + 0.3 * bf + 0.4 * bl);
    }
    return { boxes, m, w, f, amb };
  }
  // A rock cell as a put: its character from its six boxes by shape (or its mean alone, for the value "ramp"), among
  // the edge strokes (a stone in the pool among its flattest), kept as `keep` where that is near enough and never the
  // fourth alike in a row (`avoid`, the row's last three); none under the text. Its ink is the cell's light over the
  // rock's ground share, and its ground the rock's tone without the light's edges: the share in sevenths that brings
  // the ink nearest that tone at night, so a lit letter stands on the rock and not in a lighter box of its own.
  const SHAPE_GAIN = 1.1;
  const N = LIGHTS.night, NL = (c) => 0.3 * c[0] + 0.55 * c[1] + 0.15 * c[2];
  const rockLum = (m, w, ask) => NL(ROCK.map((c, k) => c * (N.fill[k] + N.key[k] * m) + (ask ? N.ask : N.warm) * w * (c * 0.6 + 40) * LANTERN[k]));
  const q = (v, n) => Math.round(clamp(v, 0, 1) * n) / n;
  function rockPut(i, j, ask, keep, avoid) {
    const c = rockCell(i, j, ask), x = SX(i), kept = keepX(x), letters = lettersX(x);
    const stone = SY(j) > shoreY(x);
    let among = stone ? STONE_AMONG : ROCK_AMONG;
    if (avoid !== undefined && avoid.length === 3 && avoid[0] === avoid[1] && avoid[1] === avoid[2] && avoid[0] !== " ") {
      among = among.split(avoid[0]).join("");
    }
    const samples = c.boxes.map((v) => clamp(v * SHAPE_GAIN * kept * letters, 0, 1));
    const options = { among };
    if (keep !== undefined && among.includes(keep)) options.keep = keep;
    let char = WALL === "ramp" ? g.chars.shade(samples.reduce((t, v) => t + v, 0) / 6, options) : g.chars.nearest(samples, options);
    if (!among.includes(char) || letters <= 0) char = " ";
    // On the back wall, where the stratum's line crosses a cell the light left blank, now and then a dim lying stroke,
    // so the strata read by mark and not only by tone.
    let ledge = false;
    if (char === " " && !stone && letters > 0 && x < nearEdge(SY(j)) - 2 && SY(j) > rimY(x) + 8) {
      const under = underLine(1, x, SY(j)), n = h2(i * 3.7 + 0.2, j * 1.9 + 0.4);
      if (under < chh * 0.7 && n < 0.5) { char = n < 0.3 ? "_" : n < 0.42 ? "~" : "^"; ledge = true; }
    }
    const m = (0.3 * c.amb + c.m + 0.55 * c.f + (ledge ? 0.12 : 0)) * kept, w = c.w * 1.4 * kept, tone = 0.3 * c.amb * kept;
    const share = char === " " ? G_ROCK
      : clamp(Math.round(7 * G_ROCK * rockLum(q(tone, Q_M), q(w, Q_W), ask) / Math.max(1e-3, rockLum(q(m, Q_M), q(w, Q_W), ask))), 1, 7) / 7;
    return { mark: "char", char, ink: rock(m, w, ask), ground: share };
  }

  // ---- what each cell of the density is, worked out once ----
  const LAND = new Array(COLUMNS * ROWS_D);
  for (let j = 0; j < ROWS_D; j++) for (let i = 0; i < COLUMNS; i++) LAND[j * COLUMNS + i] = landAt(SX(i), SY(j));
  const landOf = (i, j) => (i < 0 || j < 0 || i >= COLUMNS || j >= ROWS_D) ? "sky" : LAND[j * COLUMNS + i];

  // The water's tone at a point, 0…1 its sky glint share and its warm share: dark along the far edge, where it
  // mirrors the rock, a faint band of sky in the middle, the fall's and the lantern's light mirrored in columns, and
  // dark toward the near bank; darker in the heron's shadow, which the lantern casts to its left over the water.
  function waterTone(x, y) {
    const band = 0.1 * Math.exp(-(((y - 478) / 26) ** 2)) * (0.5 + 0.5 * vnoise(x / 40, y / 9));
    const fy = (y - SHORE) / 90;
    const fall = fy < 0 || fy > 1 ? 0 : Math.exp(-(((x - fallX(SHORE)) / (8 + 14 * fy)) ** 2)) * Math.pow(1 - fy, 1.2);
    const ly = (y - FOOT) / 60;
    const column = ly < 0 || ly > 1 ? 0 : Math.exp(-(((x - LX) / (6 + 10 * ly)) ** 2)) * Math.pow(1 - ly, 1.2);
    const spill = 0.45 / (1 + (Math.hypot(x - LX, (y - LY - 16) * 1.6) / 28) ** 2);
    const shade = smooth(0, 22, bankY(x) - y) * keepX(x) ** 1.5;
    const cast = 1 - 0.7 * Math.exp(-(((x - (HX - 26)) / 26) ** 2) - (((y - (HY + 6)) / 5) ** 2));
    return { cool: clamp(band + 0.35 * fall, 0, 1) * shade * cast, warm: clamp(0.5 * column + spill * smooth(FOOT - 8, FOOT + 10, y), 0, 1) * shade * cast,
      fall, column, shade: shade * cast };
  }

  // ---- the world that stands still: the sky, the rock, the pool's tone, the bank, the lantern's body ----
  // The rock's picture is kept to be flipped from when the agent asks.
  const WORLD = new Map(), WATER = new Map();
  g.still("world", (f) => {
    WORLD.clear(); WATER.clear();
    let run = [];
    for (let j = 0; j < ROWS_D; j++) for (let i = 0; i < COLUMNS; i++) {
      const x = SX(i), y = SY(j), land = LAND[j * COLUMNS + i];
      if (i === 0 || land !== "rock") run = [];
      if (land === "sky") {
        f.put(i, j, { mark: "dot", size: 0, ink: skyInk[Math.round(clamp((y + 180) / 330, 0, 1) * 20)], ground: 1 });
      } else if (land === "rock") {
        const put = rockPut(i, j, false, undefined, run.slice(-3));
        run.push(put.char);
        WORLD.set(j * COLUMNS + i, put);
        f.put(i, j, put);
      } else if (land === "water") {
        const t = waterTone(x, y), put = { mark: "dot", size: 0, ink: water(0.05 + t.cool, t.warm), ground: 1 };
        WATER.set(j * COLUMNS + i, put);
        f.put(i, j, put);
      } else {
        // The bank: dark earth, its lip lit by the moon and by the lantern; a few lying strokes along the lip and
        // specks below, on a ground of the earth's tone.
        const d = y - bankY(x), kept = keepX(x), n = h2(i * 2.9 + 0.1, j * 1.3 + 0.7);
        const lamp = 0.6 / (1 + (Math.hypot(x - LX, (y - LY) * 1.2) / 40) ** 2);
        const lit = (d < chh ? 0.35 + 0.25 * n : 0.06 + 0.06 * vnoise(x / 13, y / 9)) * kept;
        const char = x < 10 ? " " : d < chh && n < 0.8 ? (n < 0.3 ? "_" : n < 0.55 ? "-" : n < 0.7 ? "=" : "~")
          : n < 0.12 - 0.08 * smooth(0, 70, d) ? (n < 0.05 ? "." : ",") : " ";
        f.put(i, j, { mark: "char", char, ink: earth(lit, lamp * kept), ground: G_EARTH });
      }
    }
    // The lantern's body: its parts in points written by the shapes they make in each cell, in the frame's ink.
    for (const [i, j, samples, ink] of lanternCells()) {
      f.put(i, j, { mark: "char", char: g.chars.nearest(samples, { among: ROCK_AMONG }), ink, ground: 1 / 7 });
      WORLD.delete(j * COLUMNS + i);
    }
    for (const [i, j] of glassCells()) {
      f.put(i, j, { mark: "char", char: " ", ink: glassInk, ground: 1 });
      WORLD.delete(j * COLUMNS + i);
    }
  });
  // The lantern's ring, cap, posts and base as six-box coverage, cell by cell; and the cells of its glass.
  function lanternCells() {
    const out = [];
    const cover = (x, y) => {
      const r = LANTERN_BOX.ring, c = LANTERN_BOX.cap, gl = LANTERN_BOX.glass, b = LANTERN_BOX.base;
      const ring = Math.abs(Math.hypot(x - r[0], y - r[1]) - r[2]) < 0.9;
      const cap = y >= c[1] && y < c[3] && Math.abs(x - LX) < 2 + (y - c[1]) * 1.3;
      const post = y >= gl[1] && y < gl[3] && (Math.abs(x - gl[0]) < 1 || Math.abs(x - gl[2]) < 1);
      const base = y >= b[1] && y < b[3] && x >= b[0] && x < b[2];
      return ring || cap || post || base ? 1 : 0;
    };
    for (let j = rowOf(404); j <= rowOf(434); j++) for (let i = colOf(LX - 9); i <= colOf(LX + 9); i++) {
      const x0 = SX(i) - cw / 2, y0 = SY(j) - chh / 2;
      const samples = BOX.map(([bx, by]) => {
        let s = 0;
        for (const [u, v] of [[0.25, 0.25], [0.75, 0.25], [0.25, 0.75], [0.75, 0.75]]) s += cover(x0 + (bx + u) * cw / 2, y0 + (by + v) * chh / 3);
        return s / 4;
      });
      if (samples.some((v) => v > 0)) out.push([i, j, samples, frameInk]);
    }
    return out;
  }
  function glassCells() {
    const out = [], gl = LANTERN_BOX.glass;
    for (let j = rowOf(gl[1] + 1); j <= rowOf(gl[3] - 1); j++) for (let i = colOf(gl[0] + 1.2); i <= colOf(gl[2] - 1.2); i++) {
      const x = SX(i), y = SY(j);
      if (x > gl[0] + 1 && x < gl[2] - 1 && y > gl[1] && y < gl[3]) out.push([i, j, 1 - Math.abs(x - LX) / 6]);
    }
    return out;
  }

  // ---- the pool's light: lying letters where light is caught, picked each frame by the shape of the ripples' light
  // in the cell and kept while that is near enough, so a letter changes only when the water clearly does: the fall's
  // pale broken column under its foot, the lantern's warm one under it, rings leaving the fall's foot, and a few
  // glints of the sky ----
  const POOL_SECONDS = 12, POOL_EVERY = 3, POOL_FRAMES = POOL_SECONDS * 24 / POOL_EVERY;
  const POOL = [];
  for (let j = rowOf(SHORE - 12); j <= rowOf(546); j++) for (let i = colOf(10); i < COLUMNS; i++) {
    if (landOf(i, j) !== "water") continue;
    const x = SX(i), y = SY(j), t = waterTone(x, y);
    // Not over the heron's stone, which stands in the water.
    if (Math.abs(x - HX) < 20 && Math.abs(y - HY) < 7) continue;
    // The lantern's letters on the water lie only in a band the height of its body; at night its long warm column is
    // in the water's own tone, and by day that band is a small dark reflection.
    if (t.column > 0.12 && y > FOOT + 16) continue;
    const kind = t.fall > 0.12 ? "fall" : t.column > 0.12 ? "lamp" : h2(i * 1.7, j * 2.3) < 0.06 && x > 0 ? "glint" : "ring";
    if (kind === "ring" && Math.hypot(x - fallX(SHORE), (y - SHORE) * 3) > 70) continue;
    POOL.push({ i, j, x, y, t, kind, phase: h2(i * 1.9, j * 2.3) });
  }
  // The light at a point of a cell at second t: the ripples crossing it (rows of light that drift), its column's or
  // glint's strength, and the rings leaving the fall's foot as flat ellipses.
  const FXP = fallX(SHORE), FYP = SHORE + 2, FLATNESS = 0.3;
  function poolLight(c, x, y, t) {
    const u = t / POOL_SECONDS;
    const ripple = 0.5 + 0.5 * Math.sin(TAU * (y / 5.5 + 0.3 * Math.sin(x / 17 + TAU * u) - 2 * u) + c.phase * 2);
    let s = 0;
    if (c.kind === "fall") s = ripple * (0.25 + 0.75 * c.t.fall) * smooth(0.45, 0.8, ripple);
    else if (c.kind === "lamp") s = ripple * (0.2 + 0.8 * c.t.column) * smooth(0.5, 0.85, ripple);
    else if (c.kind === "glint") s = 0.7 * smooth(0.75, 1, 0.5 + 0.5 * Math.sin(TAU * (u + c.phase)));
    for (let n = 0; n < 3; n++) {
      const v = (t / 6 + n / 3) % 1, rad = 6 + 40 * Math.pow(v, 0.8), show = smooth(0, 0.1, v) * Math.pow(1 - v, 1.1);
      const d = Math.hypot(x - FXP, (y - FYP) / FLATNESS);
      s = Math.max(s, 0.8 * show * Math.max(0, 1 - Math.abs(d - rad) / 3.5));
    }
    return s;
  }
  // Every frame's letter for every pool cell, picked in order with each the last frame's kept, twice round the loop
  // so its first frame keeps its last.
  const POOL_LETTERS = " -=_~.'";
  const POOL_CHAR = POOL.map(() => new Array(POOL_FRAMES));
  const POOL_LIGHT = POOL.map(() => new Float32Array(POOL_FRAMES));
  POOL.forEach((c, n) => {
    let was = " ";
    for (let round = 0; round < 2; round++) for (let k = 0; k < POOL_FRAMES; k++) {
      const t = k * POOL_EVERY / 24, x0 = c.x - cw / 2, y0 = c.y - chh / 2;
      let sum = 0;
      const samples = BOX.map(([bx, by]) => {
        const v = poolLight(c, x0 + (bx + 0.5) * cw / 2, y0 + (by + 0.5) * chh / 3, t);
        sum += v;
        return clamp(v * 1.4, 0, 1);
      });
      was = g.chars.nearest(samples, { among: POOL_LETTERS, keep: was, by: 0.18 });
      POOL_CHAR[n][k] = was;
      POOL_LIGHT[n][k] = sum / 6;
    }
  });
  // A pool letter's ground is a share of its ink: the share, in sevenths, that comes nearest the water's tone under it
  // at night, the scene's home, so the letter stands on the water and not in a box of its own.
  const mean = (c) => (c[0] + c[1] + c[2]) / 3;
  const nightLetter = { fall: mean(N.wg.map((v, k) => mix(N.wd[k], v, 0.55))), ring: mean(N.wg.map((v, k) => mix(N.wd[k], v, 0.55))),
    lamp: mean([226, 150, 70].map((v, k) => mix(N.wd[k], v, 0.85))), glint: mean(N.wg.map((v, k) => mix(N.wd[k], v, 0.7))) };
  for (const c of POOL) {
    const tone = mean(N.wd.map((v, k) => mix(v, N.wg[k], 0.85 * clamp(0.05 + c.t.cool, 0, 1)) + clamp(c.t.warm, 0, 1) * [226, 140, 60][k] * 0.8));
    c.ground = clamp(Math.round(7 * tone / nightLetter[c.kind]), 0, 7) / 7;
  }
  g.loop("pool", { seconds: POOL_SECONDS, every: POOL_EVERY }, (f, k) => {
    POOL.forEach((c, n) => {
      const char = POOL_CHAR[n][k];
      if (char === " ") return;
      const ink = c.kind === "fall" || c.kind === "ring" ? reflectFall : c.kind === "lamp" ? reflectWarm : glintInk;
      f.put(c.i, c.j, { mark: "char", char, ink, through: 2 / 7, ground: c.ground });
    });
  });

  // ---- the canvas's left edge: everything shaded down toward the window's ground over its last 165 pt, so a
  // wide window, where the canvas stops short of the left edge, shows no seam where it ends ----
  g.still("edge", (f) => {
    for (let j = 0; j < ROWS_D; j++) for (let i = 0; i < COLUMNS; i++) {
      const factor = 0.5 + 0.5 * smooth(-OFFX, -OFFX + 165, SX(i));
      if (factor < 0.98) f.shade(i, j, factor);
      else break;
    }
  });

  // ---- the heron's shadow on the water: the cells under it darkened, longest to its left, away from the lantern ----
  g.still("heron-shade", (f) => {
    for (let j = rowOf(HY - 2); j <= rowOf(HY + 14); j++) for (let i = colOf(HX - 60); i <= colOf(HX + 8); i++) {
      if (landOf(i, j) !== "water") continue;
      const x = SX(i), y = SY(j), d = Math.exp(-(((x - (HX - 24)) / 28) ** 2) - (((y - (HY + 5)) / 4.5) ** 2));
      if (d > 0.08) f.shade(i, j, 1 - 0.55 * d);
    }
  });

  // ---- the ferns: free strokes, their inks the key light and the lantern's near them ----
  const leafAt = (x, y, key, hue) => leaf(hue, key, 1.2 / (1 + (Math.hypot(x - LX, (y - LY) * 1.1) / 36) ** 2) * keepX(x));
  // Tufts of grass and small ferns along the back wall's rim, dark against the sky, so its edge is a living line and
  // not the cells' steps.
  const TUFTS = [];
  for (let x = 12; x < 150; x += 3.2 + 2.4 * h2(x, 4.4)) {
    if (h2(x * 1.3, 2.2) < 0.25) continue;
    const blades = 2 + Math.floor(3 * h2(x, 7.7));
    for (let b = 0; b < blades; b++) {
      TUFTS.push({ x: x + (b - blades / 2) * 0.9, y: rimY(x) + 1.5, len: 3 + 5 * h2(x + b, 1.9), lean: (h2(x, b + 3.3) - 0.5) * 1.2,
        phase: h2(x, b) * TAU, hue: b % 3 });
    }
  }
  g.freeLoop("ferns", { seconds: LEAF_SECONDS, every: LEAF_EVERY }, (f, k, t) => {
    const u = t / LEAF_SECONDS;
    for (const b of TUFTS) {
      const a = Math.PI / 2 - b.lean - 0.06 * Math.sin(TAU * u + b.phase);
      f.mark(b.x + Math.cos(a) * b.len / 2 + OFFX, b.y - Math.sin(a) * b.len / 2 + OFFY,
        { mark: "lens", angle: a, size: b.len, weight: 1, ink: leaf(b.hue, 0.06, 0) });
    }
    for (const b of FRONDS) {
      let x = b.x, y = b.y, a = Math.PI / 2 - b.lean * 0.55;
      const steps = Math.round(b.len / 2.1), bend = b.curl * (1.5 + 0.12 * Math.sin(TAU * u + b.phase) + 0.05 * Math.sin(TAU * 2 * u + b.phase * 1.7));
      const dark = 1 - 0.8 * b.depth * b.depth, kept = keepX(b.x);
      if (kept < 0.05) continue;
      for (let q = 0; q < steps; q++) {
        const v = (q + 0.5) / steps;
        a -= bend / steps * (0.4 + 1.2 * v);
        x += Math.cos(a) * 2.1; y -= Math.sin(a) * 2.1;
        if (x < -150 || x > 238 || y > 598) continue;
        const key = (0.12 + 0.6 * v * (0.5 + 0.5 * b.tone)) * dark * kept;
        if (q % 2 === 0) f.mark(x + OFFX, y + OFFY, { mark: "lens", angle: a, size: 4.6, weight: 0, ink: leafAt(x, y, key * 0.7, b.hue) });
        const reachOut = (1.6 + 4.2 * Math.sin(Math.PI * Math.pow(v, 0.7)) ** 0.9) * (0.75 + 0.4 * b.depth);
        for (const side of [-1, 1]) {
          const la = a + side * 1.05;
          f.mark(x + Math.cos(la) * reachOut * 0.5 + OFFX, y - Math.sin(la) * reachOut * 0.5 + OFFY, { mark: "lens", angle: la,
            size: Math.min(7.8, reachOut * 1.15), weight: 3, ink: leafAt(x, y, key * (side * b.curl < 0 ? 1.25 : 0.8), b.hue) });
        }
      }
    }
  });

  // ---- the heron, with its reflection: its marks turned about the waterline and squeezed, each a short lying stroke,
  // whole rows missing and each row swaying, fainter with depth ----
  g.freeLoop("heron", { seconds: HERON_SECONDS, every: HERON_EVERY }, (f, k, t) => {
    const marks = heronMarks(t);
    for (const m of marks) {
      if (m.part === "eye" || h2(m.u * 5.1 + 0.3, m.v * 3.3) < 0.3) continue;
      const y = WATERLINE + (m.v + (WATERLINE - HY)) * SQUEEZE, row = Math.round(y / 1.6), depth = clamp((y - WATERLINE) / 32, 0, 1);
      if (h2(row * 3.3, 1.7) < 0.2 + 0.18 * depth) continue;
      const x = HX + m.u + (0.5 + 2.2 * depth) * Math.sin(TAU * t / 6 + row * 1.1);
      f.mark(x + OFFX, row * 1.6 + OFFY, { mark: "lens", angle: 0, size: m.mark === "lens" ? 3.2 : 2.5, weight: 2,
        ink: m.own < 0 ? eyeInk : feather(m.own, m.m * 0.6, m.w * 0.6), alpha: 0.75 - 0.6 * depth });
    }
    for (const m of marks) {
      const spec = { mark: m.mark, size: m.size, ink: m.own < 0 ? eyeInk : feather(m.own, m.m, m.w) };
      if (m.mark === "lens") { spec.angle = m.angle; spec.weight = m.weight; }
      f.mark(HX + m.u + OFFX, HY - m.v + OFFY, spec);
    }
  });

  // ---- the fall: free grains down the cleft, a narrow strand over a wider veil, brighter grains among them; spray
  // and mist at its foot ----
  const C = (x) => Math.floor((x + OFFX) / CW), R = (y) => Math.floor((y + OFFY) / CH);
  const V = FALL_SPEED / 3, R0 = R(LIP), R1 = R(SHORE), FC = C(fallX(200));
  g.particles({ name: "fall", count: 300, area: { column: FC, row: R0, columns: 1, rows: R1 - R0 },
    velocity: [0.02, V], spread: 0.5, life: (R1 - R0) * CH / FALL_SPEED, mark: "lens", along: true, tail: 2,
    fade: [0.1, 0.12], ink: fallInk, free: { size: 5, sizeSpread: 0.35, add: true, weight: 2 } });
  g.particles({ name: "fall-veil", count: 220, area: { column: FC - 1, row: R0 + 12, columns: 3, rows: R1 - R0 - 12 },
    velocity: [0.03, V * 1.1], spread: 0.9, life: (R1 - R0 - 12) * CH / (FALL_SPEED * 1.1), mark: "lens", along: true, tail: 2,
    fade: [0.3, 0.12], ink: fallInk, free: { size: 4.4, sizeSpread: 0.35, add: true, weight: 2 } });
  g.particles({ name: "fall-lights", count: 40, area: { column: FC - 1, row: R0 + 4, columns: 3, rows: R1 - R0 - 6 },
    velocity: [0, V * 1.2], spread: 0.6, life: 1.2, fade: [0.3, 0.45], mark: "lens", along: true, tail: 2, ink: fallLight,
    free: { size: 3.4, sizeSpread: 0.35, add: true, weight: 1 } });
  g.particles({ name: "splash", count: 80, area: { column: FC - 3, row: R1 - 1, columns: 7, rows: 2 }, velocity: [0, -2.4],
    spread: 3.2, life: 0.6, fade: [0.15, 0.6], mark: "dot", ink: fallInk, free: { size: 1.0, sizeSpread: 0.4, add: true } });
  g.particles({ name: "mist", count: 700, area: { column: FC - 9, row: R1 - 7, columns: 19, rows: 10 }, velocity: [0.25, -0.22],
    spread: 0.35, life: 8, fade: [0.45, 0.5], sway: { amount: 0.8, period: 5 }, mark: "dot", ink: mistInk,
    free: { size: 5.4, sizeSpread: 0.3, add: true, weight: 7 } });

  // ---- the stars in the slit of sky, and the fireflies over the ferns and the water's edge, at night ----
  // The back wall's rim and the pool's far edge, drawn over the cells' steps: along the rim, lenses of the sky's colour
  // above the line and of the rock's below it; along the shore, low stones of the rock's dark.
  const edgeSky = (y) => skyInk[Math.round(clamp((y + 180) / 330, 0, 1) * 20)];
  g.freeStill("edges", (f) => {
    for (let x = -158; x < 150; x += 2.2) {
      const y = rimY(x), slope = Math.atan2(rimY(x + 2) - rimY(x - 2), 4), level = Math.round(clamp(0.5 + 0.5 * smooth(-OFFX, -OFFX + 165, x), 0, 1) * 5);
      f.mark(x + OFFX, y - 2.4 + OFFY, { mark: "lens", angle: slope, size: 6, weight: 7, ink: edgeSky(y - 3) });
      f.mark(x + OFFX, y + 2.4 + OFFY, { mark: "lens", angle: slope, size: 6, weight: 7, ink: rockEdge[level] });
    }
    const r = mulberry(91);
    for (let x = -150; x < 112; x += 3 + 5 * r()) {
      const level = Math.round(clamp(0.5 + 0.5 * smooth(-OFFX, -OFFX + 165, x), 0, 1) * 5);
      f.mark(x + OFFX, shoreY(x) + 0.5 + OFFY, { mark: "lens", angle: (r() - 0.5) * 0.3, size: 3 + 5 * r(), weight: 6, ink: rockEdge[level] });
    }
  });
  g.freeStill("stars", (f) => {
    const r = mulberry(5);
    for (let n = 0; n < 40; n++) {
      const x = -150 + r() * 300, y = -175 + r() * 240;
      if (landAt(x, y) !== "sky" || y > rimY(x) - 6) continue;
      f.mark(x + OFFX, y + OFFY, { mark: "dot", size: 0.7 + 0.8 * r() * r(), ink: starInk, alpha: (6 + Math.floor(9 * r()) * keepX(x + 60)) / 15 });
    }
  }).when("dark");
  g.particles({ name: "fireflies", count: 6, area: { column: C(10), row: R(470), columns: 56, rows: 18 }, velocity: [0, 0],
    spread: 0.3, life: 9, fade: [0.35, 0.45], sway: { amount: 1.4, period: 4.2 }, mark: "dot", ink: firefly,
    free: { size: 1.6, add: true, glow: { strength: 1.5, reach: "near" } } }).when("dark");

  // ---- the lantern's light ----
  // Its glass laid with the flame's light, the middle the brightest, feeding the wide glow.
  const glassLights = (f, laid, fed) => {
    // One light a cell: the glass's cells lay the flame's light and feed the wide glow with it; the middle feeds most.
    for (const [i, j, mid] of glassCells()) {
      f.light(i, j, { ink: glassFire, strength: clamp(mix(laid, fed, 0.5) * (0.6 + 0.4 * mid), 0, 1), glow: "wide" });
    }
  };
  // At night, every night, an ember: the glass barely lit and a small glow.
  g.still("lantern-lit", (f) => glassLights(f, 0.12, 0.12)).when("dark");

  // ---- the question: a figure round the lantern, rays of strokes, long and short by turns, each ending in a +; the
  // wall's letters where the rays lie flip into them like a departure board, and only those, so the churn stays
  // inside the figure. The lantern itself is turned up and breathes, and its light is laid on the rock round it,
  // never under a floor that shows. ----
  const RAYS = 12, RAY_IN = 13, RAY_OUT = 54, LYC = 422.5;
  function rayChar(x, y) {
    const dx = x - LX, dy = LYC - y, d = Math.hypot(dx, dy);
    if (d < RAY_IN || d > RAY_OUT) return null;
    const step = TAU / RAYS, k = Math.round(Math.atan2(dy, dx) / step), off = Math.abs(Math.atan2(dy, dx) - k * step) * d;
    const reach = RAY_OUT - ((k & 1) ? 14 : 0);
    if (d > reach || off > 0.45 * cw) return null;
    if (d > reach - 5) return "+";
    const deg = (((k % RAYS) + RAYS) % RAYS) * 30 % 180;
    return deg === 0 ? "-" : deg === 90 ? "|" : deg < 90 ? "/" : "\\";
  }
  function rayPut(i, j, char) {
    const c = rockCell(i, j, true), x = SX(i), y = SY(j), d = Math.hypot(x - LX, LYC - y);
    const w = Math.max(c.w * 1.4, 1 - 0.75 * (d - RAY_IN) / (RAY_OUT - RAY_IN)), m = 0.3 * c.amb + c.m + 0.55 * c.f;
    const share = clamp(Math.round(7 * G_ROCK * rockLum(q(0.3 * c.amb, Q_M), q(c.w * 1.4, Q_W), true)
      / Math.max(1e-3, rockLum(q(m, Q_M), q(w, Q_W), true))), 1, 7) / 7;
    return { mark: "char", char, ink: rock(m, w, true), ground: share };
  }
  const LIT = [], NEAR = [];
  for (let j = rowOf(LYC - RAY_OUT - 6); j <= rowOf(LYC + RAY_OUT + 6); j++) {
    for (let i = colOf(LX - RAY_OUT - 6); i <= colOf(LX + RAY_OUT + 6); i++) {
      if (i < 0 || j < 0 || i >= COLUMNS || j >= ROWS_D) continue;
      const rock = WORLD.get(j * COLUMNS + i), was = rock === undefined ? WATER.get(j * COLUMNS + i) : rock;
      if (was === undefined) continue;
      const x = SX(i), y = SY(j), d = Math.hypot(x - LX, LYC - y), char = rayChar(x, y);
      if (rock !== undefined) NEAR.push([i, j, d, char !== null]);
      if (char !== null && x >= 10) LIT.push([i, j, was, rayPut(i, j, char)]);
    }
  }
  g.loop("lantern-asking", { seconds: 4, every: 2 }, (f, k, t) => {
    const breath = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    glassLights(f, 0.55 + 0.15 * breath, 0.7 + 0.2 * breath);
    for (const [i, j, d] of NEAR) {
      const strength = (0.16 + 0.06 * breath) * Math.exp(-((d / 38) ** 2));
      if (strength > 0.02) f.light(i, j, { ink: flame, strength });
    }
  }).when("asking");
  const FLAP = { every: 2, flips: 10, stagger: 0.9, seed: 7 };
  g.flap("wall-lights", FLAP, (f) => { for (const [i, j, was] of LIT) f.put(i, j, was); },
    (f) => { for (const [i, j, , put] of LIT) f.put(i, j, put); });
  g.flap("wall-dims", Object.assign({}, FLAP, { seed: 11 }), (f) => { for (const [i, j, , put] of LIT) f.put(i, j, put); },
    (f) => { for (const [i, j, was] of LIT) f.put(i, j, was); });
  g.still("lit-wall", (f) => { for (const [i, j, , put] of LIT) f.put(i, j, put); })
    .when("asking").enter("wall-lights").exit("wall-dims");
  // The urgency: a figure of its own over the question's, a ring of stars between the rays that beats once a second
  // from an ember to red-orange, and the light round the lantern laid redder in the same beat.
  const RING = NEAR.filter(([i, j, d, ray]) => !ray && SX(i) >= 10 && Math.abs(d - 34) < 0.5 * chh);
  g.loop("lantern-urgent", { seconds: 1, every: 2 }, (f, k, t) => {
    const beat = 0.5 - 0.5 * Math.cos(TAU * t);
    for (const [i, j, d, ray] of NEAR) {
      const strength = (0.18 + 0.2 * beat) * Math.exp(-((d / 44) ** 2));
      if (ray && strength > 0.02) f.light(i, j, { ink: urge, strength });
    }
    const level = 2 + Math.round(3 * beat);
    for (const [i, j] of RING) f.put(i, j, { mark: "char", char: "*", ink: urgeInk[level], ground: 1 / 7 });
    for (const [i, j, mid] of glassCells()) f.light(i, j, { ink: urge, strength: clamp(0.5 + 0.4 * beat, 0, 1), glow: "wide" });
  }).when("urgent");

  return g.doc();
}

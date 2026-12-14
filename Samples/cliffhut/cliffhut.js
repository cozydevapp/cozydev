// The cliff hut: a log hut on a ledge of a snowy cliff under the northern lights, a sample scene of letters in
// materials. What is solid is written: four clouds in characters gathered into one picture, the nearest point in a cell
// winning, each surface in a material of its own so that it reads by its characters as much as by its light: the
// logs in low strokes, a row a log, the gable's boards in standing ones, the roof's and the ledges' snow in specks and
// carets, the cliff's stone and the chimney in dense marks, the spruces' needles in sharp ones, the far fells in sparse
// ones and the windows in full ones that shine. Shadow is written too: the dark side of a form keeps dense, dim
// characters, and only the air is empty. Each solid material has a body, a flat ground under its letters that is the
// sky's own colour at night and a dark slate, timber, needle or snow-shadow by day, against a day sky clearly lighter
// than the night's, so by day the hut, the cliff and the trees stand as dark silhouettes with lit letters on them.
// What is not solid is light: the aurora is long, slow curtains of free strokes that lie before the clouds in the
// stack, so the hut, the cliff, the trees and the fells hide it where they stand; the smoke from the chimney and the
// snow's glitter lie after them, over the written.
//
// Three planes: a knoll of snow at the frame's lower left with two spruces in it, the cliff with the hut on its ledge
// and two small spruces beside it, the main subject; and a ridge of far fells behind, low under the hut's roof, which
// stands against the sky and the aurora's hem. The camera stands across the gulf over the hut's ridge, looking a little
// down, the hut turned so its gable with the door faces the left and the moon, and its long wall with two windows the
// right, in the shade.
//
// When the agent asks, the lantern by the door is lit bright and its light breathes on the wall and the snow round it,
// in whole cells; when the question is urgent the lantern burns red and beats once a second.
//
// Units on the canvas are its points: x from the canvas's left edge, y down from its top. The canvas is 86 columns by
// 110 rows of 4 × 6 pt in density 1 (344 × 660 pt), anchored at the bottom: the strip is its right 240 pt and the core
// its lower 600. The 104 pt left of the strip lie under the terminal's text in a window of 960 × 600 and right of it in a
// full screen, so nothing solid stands there: the fells, the knoll and the spruces dissolve before the strip's left edge
// and only sky and a trace of the aurora reach over it. The 60 pt over the core are the margin a taller window shows.
// World units are metres: x to the right, y up, z away from the eye.

const TAU = Math.PI * 2;
const CW = 4, CH = 6, COLS = 86, ROWS = 110;
const W = COLS * CW, H = ROWS * CH;
const OFFX = W - 240, OFFY = H - 600;  // the strip's left edge and the core's top, in canvas points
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
const hex = (rgb) => "#" + rgb.map((c) => clamp(Math.round(c), 0, 255).toString(16).padStart(2, "0")).join("");
const unit = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };

// ---- the characters ------------------------------------------------------------------------------------------------
// Each material's ramp, the least light's character first. No letter and no digit, which would read as words beside
// the terminal's text. A solid's ramp begins with a dense or a low mark rather than a space, so its shaded side is
// written dim and not left empty.
const RAMPS = {
  log: "_-~=",              // a log a row: its seam, its shaded underside, its lit top
  board: ".:|!",            // the gable's and the door's standing boards
  snow: ".,-~^\"",          // the roof's and the ledges' snow
  stone: "%#;:+*",          // the cliff and the chimney: dense and dim in the shade, open where the light catches
  needle: "&%;/^*",         // the spruces' boughs
  far: " -~^",              // the far fells: sparse, their shaded sides and the air between them empty
  window: "+=%#$@",         // the windows' panes, shining
};
const EXTRA = "()'`|o";      // the lantern, the stars
const CHARS = Array.from(new Set(Array.from(Object.values(RAMPS).join("") + EXTRA))).join("");

// ---- the light of the day ------------------------------------------------------------------------------------------
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "rising", name: "dawn" },
  { elevation: -4, side: "setting", name: "dusk" }, { elevation: 6, side: "setting", name: "gold" },
  { elevation: 12, side: "both", name: "day" },
];
// A colour at night, at the golden hour and by day; dawn and dusk lie between.
const byStop = (night, gold, day, duskShare = 0.5) => ({
  night, dawn: night.map((v, k) => mix(v, day[k], 0.4)), dusk: night.map((v, k) => mix(v, gold[k], duskShare)), gold, day,
});
const scaled = (c, v) => Object.fromEntries(Object.entries(c).map(([k, x]) => [k, x.map((y) => y * v)]));
// The sky, ink 0: near black at night, a deep violet at dusk, a pale winter blue by day.
const SKY = byStop([4, 6, 13], [96, 70, 92], [132, 156, 186], 0.45);
// The letters' inks: each material its own colour.
const LOG = byStop([196, 150, 112], [236, 168, 112], [222, 176, 132]);
const BOARD = byStop([180, 140, 108], [222, 158, 108], [206, 164, 124]);
const SNOW = byStop([200, 218, 255], [255, 216, 196], [250, 252, 255]);
const STONE = byStop([100, 110, 142], [208, 168, 150], [196, 200, 210]);
const NEEDLE = byStop([104, 176, 146], [156, 160, 96], [104, 170, 120]);
const NEEDLE_DARK = byStop([76, 136, 116], [120, 126, 80], [76, 132, 96]);
const FAR = byStop([70, 84, 126], [176, 132, 150], [176, 194, 220]);
const FAR_SNOW = byStop([130, 148, 196], [255, 200, 190], [236, 244, 255]);
const WINDOW = byStop([255, 184, 92], [255, 176, 96], [84, 98, 120]);
const WINDOW_WARM = byStop([255, 214, 140], [255, 200, 130], [96, 110, 132]);
// The bodies: the sky's own colour at night, a flat dark tone of the material by day.
const body = (gold, day) => byStop(SKY.night, gold, day, 0.45);
const LOG_BODY = body([50, 34, 34], [58, 44, 38]);
const SNOW_BODY = body([86, 72, 96], [96, 112, 140]);
const STONE_BODY = body([46, 38, 50], [52, 60, 76]);
const NEEDLE_BODY = body([32, 34, 34], [28, 44, 42]);
const FAR_BODY = body([72, 56, 80], [114, 136, 168]);
const WINDOW_BODY = body([40, 28, 30], [40, 44, 52]);
// The light: the aurora's, the smoke's, the glitter's, the stars' and the lantern's.
const AURORA_G = [70, 255, 160], AURORA_T = [60, 220, 200], AURORA_V = [160, 100, 255];
const AFTERGLOW = byStop([0, 0, 0], [150, 84, 60], [40, 44, 46], 0.6);
const SMOKE = byStop([30, 32, 42], [52, 44, 50], [44, 48, 58]);
const SPARK = byStop([220, 236, 255], [255, 236, 214], [255, 255, 255]);
const STAR = byStop([196, 210, 255], [120, 96, 120], [0, 0, 0]);
const LAMP = byStop([255, 190, 100], [255, 196, 120], [150, 130, 100]);
const LAMP_HEART = byStop([255, 236, 190], [255, 236, 200], [220, 200, 160]);
const URGENT = byStop([255, 72, 44], [255, 78, 50], [255, 86, 60]);
const URGENT_HEART = byStop([255, 176, 110], [255, 180, 120], [255, 190, 130]);

// ---- the camera ----------------------------------------------------------------------------------------------------
// Across the gulf and over the hut's ridge, looking a little down at the ledge, so the roof's snow shows.
const EYE = [-5, 13.5, -42], LOOK = [2.2, 6.4, 0], FOV = 29, CENTRE = [OFFX + 150, OFFY + 330];
const LIGHT = [-0.62, 0.72, -0.32];  // the moon by night, the low sun by day: from the upper left and a little before
const FOCAL = H / 2 / Math.tan(FOV / 2 * Math.PI / 180);
const FORWARD = unit(LOOK.map((v, k) => v - EYE[k]));
const RIGHT = unit([FORWARD[2], 0, -FORWARD[0]]);
const UP = [FORWARD[1] * RIGHT[2] - FORWARD[2] * RIGHT[1], FORWARD[2] * RIGHT[0] - FORWARD[0] * RIGHT[2],
  FORWARD[0] * RIGHT[1] - FORWARD[1] * RIGHT[0]];
// Where a point of the world lands on the canvas, in points from its top-left, at the camera as written, as the engine
// sees it; and how far along the view it lies.
function project(p) {
  const v = p.map((c, k) => c - EYE[k]);
  const depth = v[0] * FORWARD[0] + v[1] * FORWARD[1] + v[2] * FORWARD[2];
  return [CENTRE[0] + (v[0] * RIGHT[0] + v[1] * RIGHT[1] + v[2] * RIGHT[2]) / depth * FOCAL,
    CENTRE[1] - (v[0] * UP[0] + v[1] * UP[1] + v[2] * UP[2]) / depth * FOCAL, depth];
}
// Whether a point lands on the canvas with a margin for the sway.
const onCanvas = (p, m = 16) => { const [x, y, d] = project(p); return d > 1 && x > -m && x < W + m && y > -m && y < H + m; };
// What reaches toward the strip's left edge dissolves before it, thinner and darker, so nothing solid lies under the
// text at 960 × 600 and a full screen shows no seam where it ends: whether a point at canvas x is kept, by a hash of
// where it lies, and how many ink steps darker it is.
const keptAtEdge = (x, a, b) => h2(a * 3.17 + 0.3, b * 5.11 + 0.7) < smooth(OFFX + 2, OFFX + 58, x);
const edgeSteps = (x) => clamp(Math.floor((OFFX + 58 - x) / 18), 0, 3);

// ---- the hut, in its own frame: x across the gable, z along its long walls, y up from the floor ----------------------
const HW = 3.8, HD = 4.4, WALL = 2.3, RIDGE = 1.7, OVER = 0.4, LOGR = 0.14;
const ANGLE = 38 * Math.PI / 180, HUT = [1.4, 6.0, 0.6];
const ca = Math.cos(ANGLE), sa = Math.sin(ANGLE);
const toWorld = (x, y, z) => [HUT[0] + x * ca + z * sa, HUT[1] + y, HUT[2] - x * sa + z * ca];
const turn = (n) => [n[0] * ca + n[2] * sa, n[1], -n[0] * sa + n[2] * ca];
const DOOR = { x0: -0.55, x1: 0.3, y1: 1.85 };
const GABLE_WINDOW = { x0: -0.36, x1: 0.36, y0: WALL + 0.22, y1: WALL + 0.78 };
const SIDE_WINDOWS = [{ z0: -1.45, z1: -0.75, y0: 0.9, y1: 1.6 }, { z0: 0.55, z1: 1.25, y0: 0.9, y1: 1.6 }];
const CHIMNEY = { x: 0.95, z: 1.1, half: 0.26, top: WALL + RIDGE + 0.5 };
const LANTERN = [0.62, 1.62, -HD / 2 - 0.16];
// The points' spacing on the hut, in metres: about three points a cell in density 1.5.
const S = 0.032;
// A seeded jitter for a lattice's point, so a surface's points do not line up with the cells.
const jit = (a, b) => (h2(a * 0.731 + 0.13, b * 1.371 + 0.71) - 0.5) * S;

function hutPoints() {
  const out = [];
  const push = (x, y, z, n, mat, ink, light, emit) =>
    out.push({ p: toWorld(x, y, z), n: turn(n), mat, ink, light, emit: !!emit });
  // A log at height y: s from its seam below (−1) through its middle (0) to its seam above (+1).
  const logAt = (y) => {
    const k = Math.floor(y / (2 * LOGR)), yc = (k + 0.5) * 2 * LOGR, s = clamp((y - yc) / LOGR, -1, 1);
    return { s, bulge: LOGR * Math.sqrt(Math.max(0, 1 - s * s)), seam: Math.abs(s) > 0.8, k };
  };
  // The light a log keeps along its length: smooth, a log at a time, so a cell keeps its letter.
  const logLight = (L, along) => L.seam ? 0.25 : 0.86 + 0.14 * (vnoise(along * 1.3 + L.k * 5.1, L.k * 0.7) - 0.5);
  // The long wall, facing the right and the shade, with two windows.
  for (let y = 0; y < WALL; y += S) for (let z = -HD / 2 - 0.15; z <= HD / 2 + 0.15; z += S) {
    const yy = y + jit(y, z) * 0.5, zz = z + jit(z, y);
    const L = logAt(yy), win = SIDE_WINDOWS.find((w) => zz >= w.z0 && zz <= w.z1 && yy >= w.y0 && yy <= w.y1);
    if (win) {
      const bar = Math.abs(zz - (win.z0 + win.z1) / 2) < 0.035 || Math.abs(yy - (win.y0 + win.y1) / 2) < 0.035;
      const frame = zz - win.z0 < 0.05 || win.z1 - zz < 0.05 || yy - win.y0 < 0.05 || win.y1 - yy < 0.05;
      if (bar || frame) { push(HW / 2 + 0.03, yy, zz, [1, 0, 0], "board", "board", 0.3); continue; }
      const pane = h2(Math.floor(zz / 0.12) + 31, Math.floor(yy / 0.16));
      push(HW / 2 + 0.01, yy, zz, [1, 0, 0], "window", pane > 0.5 ? "windowWarm" : "window", 0.55 + 0.4 * pane, true);
      continue;
    }
    push(HW / 2 + L.bulge, yy, zz, [Math.sqrt(Math.max(0, 1 - L.s * L.s)), L.s, 0], "log", "log", logLight(L, zz));
  }
  // The gable, facing the left and the moon: logs to the eaves with the door, boards above with the window.
  for (let y = 0; y < WALL + RIDGE; y += S) {
    const half = y < WALL ? HW / 2 + 0.15 : (HW / 2) * (1 - (y - WALL) / RIDGE);
    for (let x = -half; x <= half; x += S) {
      const xx = x + jit(x, y), yy = y + jit(y, x) * 0.5;
      if (yy < WALL) {
        if (xx >= DOOR.x0 && xx <= DOOR.x1 && yy <= DOOR.y1) {
          const seam = Math.abs(((xx - DOOR.x0) / 0.17) % 1 - 0.5) > 0.4;
          push(xx, yy, -HD / 2 - 0.05, [0, 0, -1], "board", "board", seam ? 0.3 : 0.75);
          continue;
        }
        const L = logAt(yy);
        push(xx, yy, -HD / 2 - L.bulge, [0, L.s, -Math.sqrt(Math.max(0, 1 - L.s * L.s))], "log", "log", logLight(L, xx));
      } else {
        if (xx >= GABLE_WINDOW.x0 && xx <= GABLE_WINDOW.x1 && yy >= GABLE_WINDOW.y0 && yy <= GABLE_WINDOW.y1) {
          const bar = Math.abs(xx) < 0.035 || Math.abs(yy - (GABLE_WINDOW.y0 + GABLE_WINDOW.y1) / 2) < 0.035;
          const pane = h2(Math.floor(xx / 0.12) + 7, Math.floor(yy / 0.16));
          if (bar) push(xx, yy, -HD / 2 - 0.02, [0, 0, -1], "board", "board", 0.3);
          else push(xx, yy, -HD / 2 - 0.02, [0, 0, -1], "window", pane > 0.5 ? "windowWarm" : "window", 0.6 + 0.4 * pane, true);
          continue;
        }
        const seam = Math.abs(((xx + 5) / 0.18) % 1 - 0.5) > 0.38;
        push(xx, yy, -HD / 2, [0, 0, -1], "board", "board", seam ? 0.3 : 0.8);
      }
    }
  }
  // The log ends at the gable's right corner, standing out past the long wall: round ends, a ring of shade.
  for (let k = 0; k < Math.floor(WALL / (2 * LOGR)); k++) {
    const yc = (k + 0.5) * 2 * LOGR;
    for (let a = 0; a < TAU; a += 0.35) for (let r = 0; r <= LOGR; r += S * 0.6) {
      push(HW / 2 + 0.16 + Math.cos(a) * r * 0.25, yc + Math.sin(a) * r, -HD / 2 - 0.14, [0.3, 0, -1], "log", "log",
        r > LOGR * 0.7 ? 0.3 : 0.95);
    }
  }
  // The roof: two slopes under snow from the eaves to the ridge and past both gables; the snow's lip along the gable's
  // edge and over the eaves; the eaves' dark underside, seen from under them.
  const run = HW / 2 + OVER;
  for (const side of [-1, 1]) {
    const slopeN = unit([side * RIDGE, run, 0]);
    for (let q = 0; q <= 1; q += S / 2.8) for (let z = -HD / 2 - OVER; z <= HD / 2 + OVER; z += S) {
      const zz = z + jit(z, q * 50);
      const x = side * run * (1 - q), y = WALL - 0.12 + (RIDGE + 0.12) * q;
      const ch = CHIMNEY;
      if (side > 0 && Math.abs(x - ch.x) < ch.half + 0.04 && Math.abs(zz - ch.z) < ch.half + 0.04) continue;
      const drift = 0.16 + 0.05 * vnoise(zz * 1.5, q * 3 + side);
      push(x + slopeN[0] * drift, y + slopeN[1] * drift, zz, slopeN, "snow", "roofSnow", 0.96 + 0.1 * (vnoise(zz * 2.2, q * 5) - 0.5));
      if (q < 0.14) push(x, y - 0.05, zz, [0, -1, 0], "log", "log", 0.28);
    }
    // The lip of snow along the gable's front edge, and the barge board under it.
    for (let q = 0; q <= 1; q += S / 3) for (let t = -0.08; t <= 0.22; t += S * 0.7) {
      const x = side * run * (1 - q), y = WALL - 0.12 + (RIDGE + 0.12) * q;
      push(x, y + t, -HD / 2 - OVER - 0.02, [side * 0.2, 0.5, -1], t < 0.04 ? "board" : "snow", t < 0.04 ? "board" : "snow",
        t < 0.04 ? 0.45 : 0.95);
    }
    // The snow hanging over the eaves, seen from the right.
    if (side > 0) for (let z = -HD / 2 - OVER; z <= HD / 2 + OVER; z += S) for (let t = 0; t <= 0.18; t += S * 0.7) {
      push(run + 0.05, WALL - 0.12 + t - 0.06 * vnoise(z * 3, 1), z + jit(z, t * 40), [1, 0.3, 0], "snow", "snow", 0.7);
    }
  }
  // The chimney: stone in courses, on the right slope.
  const ch = CHIMNEY;
  for (let y = WALL + 0.5; y <= ch.top; y += S) for (let u = -ch.half; u <= ch.half; u += S) {
    const course = Math.abs(((y / 0.15) % 1) - 0.5) > 0.4;
    push(ch.x + ch.half, y, ch.z + u, [1, 0, 0], "stone", "stone", course ? 0.3 : 0.85);
    push(ch.x + u, y, ch.z - ch.half, [0, 0, -1], "stone", "stone", course ? 0.3 : 0.9);
  }
  // A cap of snow on the chimney.
  for (let u = -ch.half - 0.04; u <= ch.half + 0.04; u += S) for (let v = -ch.half - 0.04; v <= ch.half + 0.04; v += S) {
    push(ch.x + u, ch.top + 0.06, ch.z + v, [0, 1, 0], "snow", "snow", 0.95);
  }
  // Snow banked against the foot of both walls.
  for (let t = 0; t < 1; t += S / 5) {
    for (let w = 0; w <= 0.5; w += S) {
      const hgt = 0.38 * (1 - w / 0.5) * (0.7 + 0.3 * vnoise(t * 9, 2));
      // Along the long wall, and along the gable but not before the door.
      const z = -HD / 2 - 0.2 + (HD + 0.4) * t;
      push(HW / 2 + 0.15 + w, hgt, z, unit([0.4, 1, 0]), "snow", "snow", 0.75);
      const x = -HW / 2 - 0.2 + (HW + 0.4) * t;
      if (x > DOOR.x0 - 0.1 && x < DOOR.x1 + 0.1) continue;
      push(x, hgt, -HD / 2 - 0.15 - w, unit([0, 1, -0.4]), "snow", "snow", 0.8);
    }
  }
  return out;
}

// ---- the cliff: a promontory of great rounded blocks under the hut, stepping down toward the eye ---------------------
// Each block is a rounded box (a superellipsoid), at least three metres across, so it is a dozen cells or more and
// reads as a stone and not as noise; its points lie on its whole surface that can face the eye, and the gather keeps
// the nearest, so a block hides what is behind it. Their tops carry snow, and the top slab is the ledge the hut stands
// on. To the left of the promontory is the gulf: air, with the far fells behind it.
const BLOCKS = [
  // centre, half-sizes, a turn about the vertical in radians
  { c: [2.8, 4.9, 1.4], h: [4.6, 1.15, 3.6], yaw: 0.05 },   // the ledge under the hut
  { c: [0.6, 2.9, -1.2], h: [2.5, 1.3, 2.3], yaw: -0.14 },
  { c: [5.4, 2.8, -1.0], h: [2.8, 1.5, 2.5], yaw: 0.1 },
  { c: [9.8, 3.4, 0.4], h: [2.4, 1.8, 2.6], yaw: -0.2 },
  { c: [3.6, 0.4, -2.7], h: [2.4, 1.3, 2.1], yaw: 0.18 },
  { c: [7.0, 0.5, -2.4], h: [2.7, 1.5, 2.3], yaw: -0.06 },
  { c: [11.0, 0.8, -1.6], h: [2.4, 1.7, 2.4], yaw: 0.14 },
  { c: [6.0, -2.3, -3.9], h: [2.6, 1.4, 2.2], yaw: 0.1 },
  { c: [9.2, -2.0, -3.4], h: [2.8, 1.5, 2.3], yaw: -0.15 },
  { c: [8.4, -4.9, -4.8], h: [3.0, 1.6, 2.4], yaw: -0.08 },
  { c: [11.6, -4.4, -4.2], h: [2.8, 1.7, 2.4], yaw: 0.12 },
];
const BLOCK_POWER = 2.6;  // how square a block is: 2 a sphere, higher a box with rounded edges
// Down the cliff its letters sink into the dark of the gulf: the ink step at height y, and each step's share of the
// full colour (the fells and the knoll take the same steps toward the strip's edge).
const FADE_STEPS = 4;
const fadeStep = (y) => clamp(Math.floor((4.2 - y) / 2.0), 0, FADE_STEPS - 1);
const FADE = (k) => [0.9, 0.55, 0.32, 0.18][k];
// The top of the ledge the hut stands on.
const LEDGE_TOP = BLOCKS[0].c[1] + BLOCKS[0].h[1];
function blockPoints(b, k, spacing) {
  const out = [];
  const [a, bb, c] = b.h, n = BLOCK_POWER;
  const cy = Math.cos(b.yaw), sy = Math.sin(b.yaw);
  const area = 4 * (a * bb + bb * c + c * a) * 1.15;
  const N = Math.round(area / (spacing * spacing));
  const golden = Math.PI * (3 - Math.sqrt(5));
  for (let i = 0; i < N; i++) {
    // A direction from the block's middle, spread evenly over the sphere, and where the surface lies along it.
    const y = 1 - 2 * (i + 0.5) / N, r = Math.sqrt(1 - y * y), t = golden * i;
    const d = [Math.cos(t) * r, y, Math.sin(t) * r];
    const s = Math.pow(Math.pow(Math.abs(d[0] / a), n) + Math.pow(Math.abs(d[1] / bb), n) + Math.pow(Math.abs(d[2] / c), n), -1 / n);
    const lp = [d[0] * s, d[1] * s, d[2] * s];
    const g = lp.map((v, m) => Math.sign(v) * Math.pow(Math.abs(v / b.h[m]), n - 1) / b.h[m]);
    // Weathered: the surface dented a little, slowly over it.
    const dent = 1 - 0.05 * vnoise(lp[0] * 1.3 + k * 7, lp[1] * 1.6 + lp[2] * 0.9);
    const local = lp.map((v) => v * dent);
    const p = [b.c[0] + local[0] * cy + local[2] * sy, b.c[1] + local[1], b.c[2] - local[0] * sy + local[2] * cy];
    const nrm = unit([g[0] * cy + g[2] * sy, g[1], -g[0] * sy + g[2] * cy]);
    // What faces away from the eye is never seen.
    const toEye = unit(EYE.map((e, m) => e - p[m]));
    if (nrm[0] * toEye[0] + nrm[1] * toEye[1] + nrm[2] * toEye[2] < -0.12) continue;
    if (!onCanvas(p)) continue;
    // Snow on what turns up, its edge ragged: the ledge under the hut wherever it faces up, a lower block's top in
    // patches, fewer down the cliff.
    const patchy = k === 0 ? 0.55 : 0.68 + 0.08 * clamp(2 - b.c[1], 0, 6) / 6;
    const snowy = nrm[1] > patchy + 0.3 * (vnoise(p[0] * 1.1 + k, p[2] * 1.3) - 0.5);
    if (snowy) {
      out.push({ p: [p[0], p[1] + 0.05, p[2]], n: unit([nrm[0] * 0.4, 1, nrm[2] * 0.4]), mat: "snow", ink: "snow" + fadeStep(p[1]),
        light: 0.72 + 0.2 * (vnoise(p[0] * 2.1, p[2] * 2.1) - 0.5) + 0.24 * (vnoise(p[0] * 5.3 + p[2] * 2, p[2] * 5.3) - 0.5) });
      continue;
    }
    // The stone's grain: slow, so a cell keeps its letter; darker low on a block, where the one under it shades it.
    const grain = 0.84 + 0.2 * (vnoise(p[0] * 2.2 + k * 3, p[1] * 3.4) - 0.5) + 0.2 * (vnoise(p[0] * 4.5 + p[2] * 3, p[1] * 6.5 + k) - 0.5);
    const low = 0.7 + 0.3 * smooth(-1, 0.2, local[1] / b.h[1]);
    out.push({ p, n: nrm, mat: "stone", ink: "stone" + fadeStep(p[1]), light: grain * low });
  }
  return out;
}
function cliffPoints() {
  const out = [];
  BLOCKS.forEach((b, k) => out.push(...blockPoints(b, k, 0.05)));
  return out;
}

// ---- the spruces: tiers of drooping boughs, points on their outer shell, snow on their upper sides --------------------
function sprucePoints(base, height, radius, spacing, seed) {
  const out = [];
  const TIERS = Math.max(5, Math.round(height / 0.5));
  for (let k = 0; k < TIERS; k++) {
    const f = k / (TIERS - 1), y0 = base[1] + 0.3 + f * (height - 0.55);
    const R = radius * Math.pow(1 - f, 0.95) + 0.08, droop = 0.3 * (1 - f) + 0.08;
    const boughs = Math.round(7 + 5 * (1 - f)), phase = h2(k, seed) * TAU;
    for (let q = 0.2; q <= 1; q += spacing / Math.max(R, 0.2)) {
      for (let a = 0; a < TAU; a += spacing / Math.max(0.05, R * q)) {
        const lobe = Math.pow(0.5 + 0.5 * Math.cos(boughs * (a - phase)), 1.5);
        const r = R * q * (0.8 + 0.25 * lobe), y = y0 + 0.3 - droop * q * q - 0.1 * q * q * lobe;
        const p = [base[0] + Math.cos(a) * r, y, base[2] + Math.sin(a) * r];
        // Snow in patches on the boughs' outer upper side.
        const bough = Math.round(boughs * (a - phase) / TAU);
        const top = q > 0.5 && vnoise(a * boughs / 2.2 + k * 3.7, q * 3 + seed) > 0.58;
        const under = k < TIERS - 1 ? 0.6 + 0.4 * smooth(0.55, 0.95, q) : 1;
        // The snow is written in the needles' own characters, white: a bough keeps one kind of stroke.
        if (top) out.push({ p: [p[0], p[1] + 0.03, p[2]], n: unit([0.3 * Math.cos(a), 1, 0.3 * Math.sin(a)]), mat: "needle", ink: "snow", light: 0.95 });
        else out.push({ p, n: unit([Math.cos(a), 0.55 - 0.3 * q, Math.sin(a)]), mat: "needle",
          ink: h2(bough + 17 * k, seed) > 0.5 ? "needle" : "needleDark", light: 0.95 * under });
      }
    }
  }
  return out;
}

// ---- the near plane: a knoll of snow at the frame's lower left and two spruces in it, inside the strip -------------
function nearPoints() {
  const out = [];
  // A knoll of snow at the frame's lower left, rising toward the left, its crest ragged; it ends in the air of the gulf.
  const knoll = (x, z) => 5.2 + 0.35 * (-x - 3) - 0.04 * (x + 3) ** 2 + 0.3 * vnoise(x * 0.9, z * 0.9);
  for (let z = -21; z <= -15; z += 0.045) for (let x = -9; x <= 0; x += 0.045) {
    const xx = x + (h2(x * 7, z * 3) - 0.5) * 0.045, zz = z + (h2(z * 5, x * 2) - 0.5) * 0.045;
    const y = knoll(xx, zz), p = [xx, y, zz];
    if (!onCanvas(p)) continue;
    const px = project(p)[0];
    if (!keptAtEdge(px, xx, zz)) continue;
    const e = 0.05, gx = (knoll(xx + e, zz) - knoll(xx - e, zz)) / (2 * e), gz = (knoll(xx, zz + e) - knoll(xx, zz - e)) / (2 * e);
    out.push({ p, n: unit([-gx, 1, -gz]), mat: "snow", ink: "snow" + clamp(1 + edgeSteps(px), 0, FADE_STEPS - 1), light: 0.7 + 0.2 * (vnoise(xx * 2.6, zz * 2.6) - 0.5)
      + 0.24 * (vnoise(xx * 7.1 + zz, zz * 6.3) - 0.5) });
  }
  out.push(...sprucePoints([-2.0, knoll(-2.0, -18) - 0.2, -18], 3.4, 1.0, 0.03, 5));
  out.push(...sprucePoints([-0.2, knoll(-0.2, -16.5) - 0.2, -16.5], 2.4, 0.75, 0.03, 9));
  // A bough that reaches toward the strip's edge dissolves there as the knoll does.
  return out.filter((q) => onCanvas(q.p) && keptAtEdge(project(q.p)[0], q.p[0] * 7.3, q.p[1] * 3.1 + q.p[2]));
}

// ---- the mid plane's trees: two small spruces on the ledge right of the hut ------------------------------------------
function ledgePoints() {
  const out = [];
  out.push(...sprucePoints([6.4, LEDGE_TOP - 0.05, 1.4], 2.6, 0.75, 0.04, 13));
  out.push(...sprucePoints([7.6, LEDGE_TOP - 0.05, 2.4], 1.9, 0.6, 0.04, 21));
  return out;
}

// ---- the far plane: a ridge of fells across the gulf, low under the hut's roof, snow on their tops --------------------
const FAR_Z = 150;
// The fells' crest: low, far under the eye, a long ridge with two tops at the left.
// Its small tops are steep enough that the aurora's hem, coming down behind it, is cut by a jagged line.
const ridge = (x) => -6 + 7 * vnoise(x / 16, 1) + 4 * vnoise(x / 6, 2) + 2.6 * vnoise(x / 2.2, 3) + 1.2 * vnoise(x / 0.9, 4);
function farPoints() {
  const out = [];
  const step = 0.2;
  for (let x = -70; x <= 70; x += step) {
    const xx = x + (h2(x * 3, 1) - 0.5) * step;
    const top = ridge(xx), slope = (ridge(xx + 0.4) - ridge(xx - 0.4)) / 0.8;
    for (let below = 0; below < 34; below += step * (1.1 + below / 12)) {
      const yy = top - below + (h2(below * 2, xx) - 0.5) * step;
      // The slope falls toward the eye as it goes down; gullies run down it.
      const z = FAR_Z + 8 * vnoise(xx / 10, 4) - 1.2 * below;
      const p = [xx, yy, z];
      if (!onCanvas(p, 8)) continue;
      const px = project(p)[0];
      if (!keptAtEdge(px, xx, yy)) continue;
      const gully = vnoise(xx / 2.2 + yy / 6, yy / 4);
      const n = unit([-slope * 1.4 + (gully - 0.5) * 0.6, 0.6, -0.8]);
      const snowy = below < 1.2 + 2.2 * vnoise(xx / 3, 5) || (gully > 0.78 && below < 9);
      // Down the slope, into the valley's dark.
      const k = clamp(Math.max(Math.floor(below / 2.6), edgeSteps(px)), 0, FADE_STEPS - 1);
      out.push({ p, n, mat: "far", ink: (snowy ? "farSnow" : "far") + k, light: snowy ? 0.95 : 0.4 + 0.3 * gully });
    }
  }
  return out;
}

function generate() {
  const g = cozy.glyphs({
    name: "cliffhut", title: "Cliff hut", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "bottom", cell: [CW, CH], densities: [1, 1.5] },
    chars: CHARS,
  });
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));
  // The near reach for the windows and the lantern, which lies on the logs and the snow about them; the wide one for
  // the question.
  g.glow({ near: { reach: 10, gain: 3 }, wide: { reach: 44, gain: 4 }, haze: 0.18 });

  // ---- the inks, every one made before anything is drawn, in one order, so each density's file holds the same ----
  const ink = (c) => g.ink(STOPS.map((s) => hex(c[s.name])));
  ink(SKY);  // ink 0: the sky
  const inks = {
    log: ink(LOG), board: ink(BOARD), needle: ink(NEEDLE), needleDark: ink(NEEDLE_DARK), window: ink(WINDOW), windowWarm: ink(WINDOW_WARM),
  };
  // The snow, the stone and the fells in steps sinking into the dark: their full colour first.
  // The snow holds the moon longer than the stone does.
  for (const [name, colour, keep] of [["snow", SNOW, 0.55], ["stone", STONE, 0], ["far", FAR, 0], ["farSnow", FAR_SNOW, 0.3]]) {
    for (let k = 0; k < FADE_STEPS; k++) inks[name + k] = ink(scaled(colour, mix(FADE(k), 1, keep)));
  }
  inks.snow = inks.snow0;
  inks.roofSnow = ink(SNOW);
  inks.stone = inks.stone0;
  const bodies = {
    log: ink(LOG_BODY), snow: ink(SNOW_BODY), stone: ink(STONE_BODY), needle: ink(NEEDLE_BODY), far: ink(FAR_BODY),
    window: ink(WINDOW_BODY),
  };
  const auroraInks = [];
  for (const colour of [AURORA_G, AURORA_T, AURORA_V]) {
    auroraInks.push([0.1, 0.17, 0.26, 0.36].map((v) => ink({
      night: colour.map((c) => c * v), dawn: colour.map((c) => c * v * 0.3), dusk: colour.map((c) => c * v * 0.45),
      gold: [0, 0, 0], day: [0, 0, 0],
    })));
  }
  const smokeInk = ink(SMOKE), sparkInk = ink(SPARK), starInk = ink(STAR), dimStarInk = ink(scaled(STAR, 0.55));
  const lampInk = ink(LAMP), lampHeart = ink(LAMP_HEART), postInk = ink(scaled(LOG, 0.55));
  const urgentInk = ink(URGENT), urgentHeart = ink(URGENT_HEART);
  const cw = g.cell.width, ch = g.cell.height;

  // ---- the materials: each its own ramp, gain, dim and body ----
  const materials = {
    log: g.material({ among: RAMPS.log, gain: 1.15, dim: 0.38, ground: bodies.log }),
    board: g.material({ among: RAMPS.board, gain: 1.15, dim: 0.3, ground: bodies.log }),
    snow: g.material({ among: RAMPS.snow, gain: 1.05, dim: 0.28, ground: bodies.snow }),
    stone: g.material({ among: RAMPS.stone, gain: 1.15, dim: 0.14, ground: bodies.stone }),
    needle: g.material({ among: RAMPS.needle, gain: 1.2, dim: 0.25, ground: bodies.needle }),
    far: g.material({ among: RAMPS.far, gain: 1.1, dim: 0.35, ground: bodies.far }),
    window: g.material({ among: RAMPS.window, gain: 1.05, dim: 0.5, ground: bodies.window }),
  };

  // ---- the stars, in whole cells, over the strip ----
  g.still("stars", (f) => {
    for (let j = 0; j < g.row(300); j++) for (let i = g.column(60); i < g.columns; i++) {
      const x = g.x(i), y = g.y(j);
      if (h2(Math.floor(x / 4) * 0.37, Math.floor(y / 6) * 0.71) < 0.988) continue;
      f.put(i, j, { mark: "char", char: h2(x, y) > 0.8 ? "+" : h2(x, y) > 0.4 ? "." : "'", ink: h2(y, x) > 0.5 ? starInk : dimStarInk });
    }
  }).when("dark");

  // ---- the aurora: before the clouds in the stack, so the solids hide it where they stand ----
  // Two slow curtains of long standing strokes, each a ray of lenses stacked up from a hem that waves: brightest at the
  // hem and fading up, green at the hem, teal over it and violet at the top; a wave of light travels along each. Over the
  // text only a trace.
  const AUR = 30, AUR_EVERY = 3;
  g.freeLoop("aurora", { seconds: AUR, every: AUR_EVERY }, (f, k, t) => {
    const ph = TAU * t / AUR;
    const curtains = [
      // The near curtain's hem dips behind the fells' crest and the hut's roof, so they cut it.
      { base: 262, amp: 26, len: 80, off: 0, gain: 1, rays: 4, step: 3.2 },
      { base: 186, amp: 22, len: 56, off: 2.1, gain: 0.7, rays: 3, step: 3.8 },
    ];
    curtains.forEach((c, ci) => {
      for (let xi = 0; xi < W / c.step; xi++) {
        const x = 1 + xi * c.step + 1.4 * (h2(xi, ci) - 0.5);
        const hem = c.base + c.amp * Math.sin(x / c.len + c.off + 0.4 * Math.sin(ph + x / 110)) + 7 * Math.sin(x / 19 + ph * 2 + ci);
        const wave = 0.45 + 0.55 * Math.pow(0.5 + 0.5 * Math.sin(x / 31 - ph * 3 + c.off), 1.5);
        const shimmer = 0.65 + 0.35 * vnoise(x / 7 + 3 * Math.cos(ph), 3 * Math.sin(ph) + ci * 5);
        const over = smooth(OFFX - 70, OFFX + 20, x);
        const b = wave * shimmer * c.gain * (0.12 + 0.88 * over);
        if (b < 0.1) continue;
        for (let s = 0; s < c.rays; s++) {
          // A ray's height and its lenses' spacing wander along the curtain, so its top is ragged and its rows do not
          // line up from ray to ray.
          const tall = 0.55 + 0.45 * vnoise(x / 13 + ci * 4, 2 + Math.sin(ph) * 0.6);
          if (s >= Math.round(c.rays * tall + 0.4)) break;
          const size = 20 + 8 * h2(xi, s + ci);
          const y = hem - s * (14 + 8 * h2(xi, ci + 11)) - 8 + 9 * (h2(xi, s + 3) - 0.5);
          const level = Math.round(clamp(b * (1.15 - 0.22 * s), 0, 1) * 3.5);
          const set = s < 2 ? auroraInks[0] : s < 3 ? auroraInks[1] : auroraInks[2];
          const alpha = Math.round(clamp(0.75 * b * (1 - 0.15 * s), 0, 1) * 15) / 15;
          if (alpha < 1 / 15) continue;
          f.mark(x, y, { mark: "lens", angle: Math.PI / 2, size, weight: 1, ink: set[clamp(level, 0, 3)], alpha, add: true });
        }
      }
    });
  }).when("dark");

  // ---- the afterglow: the sky's light low over the fells, warm at dusk and pale by day, a band of large soft lights
  // before the clouds in the stack, so the fells, the cliff and the hut stand against it ----
  const glowInk = ink(AFTERGLOW);
  g.freeStill("afterglow", (f) => {
    // Four rows from behind the crest upward, each fainter, so the band fades into the sky over it.
    for (let k = 0; k < 4; k++) for (let x = 6 + 11 * (k % 2); x < W + 16; x += 22) {
      const y = 276 - 22 * k + 14 * (vnoise(x / 40, k * 3) - 0.5);
      const a = Math.round(clamp([0.5, 0.4, 0.24, 0.12][k] * (0.75 + 0.5 * vnoise(x / 60, 7 + k))
        * (0.15 + 0.85 * smooth(OFFX - 60, OFFX + 30, x)), 0, 1) * 15) / 15;
      if (a < 1 / 15) continue;
      f.mark(x, y, { mark: "dot", size: 32, weight: 7, ink: glowInk, alpha: a, add: true });
    }
  }).when("!dark");

  // ---- the solids: one picture of letters, four clouds on one camera ----
  const camera = g.camera({ eye: EYE, look: LOOK, fov: FOV, centre: CENTRE, motion: { sway: { degrees: 1.2, period: 48 } } });
  const look = { camera, unit: 1 / 1024, sizeAt: 40, light: LIGHT, ambient: 0.3, back: 0.45 };
  const write = (c, list) => {
    for (const q of list) {
      c.point(q.p[0], q.p[1], q.p[2], { ink: inks[q.ink], light: clamp(q.light, 0, 1), size: 1, normal: q.n,
        chars: materials[q.mat], emit: q.emit || undefined });
    }
  };
  g.cloud("far", Object.assign({}, look, { unit: 1 / 128, fog: [150, 400], ambient: 0.08, chars: materials.far }),
    (c) => write(c, farPoints()));
  g.cloud("cliff", Object.assign({}, look, { fog: [60, 60], ambient: 0.2, chars: materials.stone }),
    (c) => write(c, cliffPoints().concat(ledgePoints())));
  const hut = hutPoints();
  g.cloud("hut", Object.assign({}, look, { fog: [60, 60], lit: 0.5, chars: materials.log }), (c) => {
    write(c, hut.filter((q) => q.emit));
    write(c, hut.filter((q) => !q.emit));
  }).emits({ strength: 0.45, reach: "near" });
  g.cloud("near", Object.assign({}, look, { fog: [60, 60], chars: materials.snow }), (c) => write(c, nearPoints()));

  // ---- the lantern by the door: unlit by day, lit at night, bright when the agent asks, beating red when urgent ----
  const [lx, ly] = project(toWorld(LANTERN[0], LANTERN[1], LANTERN[2]));
  const li = g.column(lx), lj = g.row(ly);
  // A halo of light cells round the lantern, falling as a Gaussian to nothing inside its square; `reach` in points.
  const halo = (f, inkN, strength, reach) => {
    const R = Math.ceil(reach / Math.min(cw, ch));
    for (let dy = -R; dy <= R; dy++) for (let dx = -R; dx <= R; dx++) {
      if (Math.abs(dx) <= 1 && Math.abs(dy) <= 1) continue;
      const d = Math.hypot(dx * cw, dy * ch);
      const s = Math.round(strength * Math.exp(-((2.3 * d / reach) ** 2)) * 40) / 40;
      if (s >= 0.025) f.light(li + dx, lj + dy, { ink: inkN, strength: s });
    }
  };
  const drawLantern = (lit, inkN, heart) => (f) => {
    f.put(li, lj - 1, { mark: "char", char: "^", ink: postInk });
    f.put(li - 1, lj, { mark: "char", char: "(", ink: lit ? inkN : postInk, emit: lit });
    f.put(li + 1, lj, { mark: "char", char: ")", ink: lit ? inkN : postInk, emit: lit });
    f.put(li, lj, { mark: "char", char: "o", ink: lit ? heart : postInk, emit: lit });
    f.put(li, lj + 1, { mark: "char", char: "'", ink: postInk });
  };
  g.still("lantern", drawLantern(false)).when("!dark", "!asking");
  g.still("lantern-lit", drawLantern(true, lampInk, lampHeart)).when("dark", "!asking").emits({ strength: 1.2, reach: "near" });
  g.still("lantern-asking", (f) => { halo(f, lampInk, 0.5, 46); drawLantern(true, lampInk, lampHeart)(f); })
    .when("asking", "!urgent").emits({ strength: 2.4, reach: "wide" });
  g.loop("lantern-breath", { seconds: 4, every: 2 }, (f, k, t) => {
    const breath = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    halo(f, lampInk, 0.12 + 0.16 * breath, 30);
  }).when("asking", "!urgent");
  g.loop("lantern-urgent", { seconds: 1, every: 2 }, (f, k, t) => {
    const beat = 0.5 - 0.5 * Math.cos(TAU * t);
    halo(f, urgentInk, 0.62 + 0.24 * beat, 58 + 14 * beat);
    drawLantern(true, urgentInk, urgentHeart)(f);
  }).when("urgent").emits({ strength: 3, reach: "wide" });

  // ---- the smoke from the chimney: soft grains rising and drifting to the right, thinning out ----
  const [sx, sy] = project(toWorld(CHIMNEY.x, CHIMNEY.top + 0.1, CHIMNEY.z));
  g.particles({ name: "smoke", count: 28, area: { column: Math.floor(sx / CW) - 1, row: Math.floor(sy / CH) - 2, columns: 3, rows: 2 },
    velocity: [0.4, -1.1], spread: 0.6, life: 8, fade: [0.25, 0.65], sway: { amount: 1.4, period: 7 }, mark: "dot", ink: smokeInk,
    free: { size: 6, sizeSpread: 0.5, add: true, weight: 7 } });

  // ---- the snow's glitter: points on the snow that catch the light and go out again, over the written ----
  // Only the cliff's snow, which lies about where the camera looks, so the sway leaves a glint where it lies.
  const snowy = cliffPoints().filter((q) => q.mat === "snow");
  const spots = snowy.filter((q, i) => h2(i * 0.37, 77) > 0.9965).map((q) => project(q.p));
  const GL = 6;
  g.freeLoop("glitter", { seconds: GL, every: 2 }, (f, k, t) => {
    spots.forEach(([x, y], i) => {
      const life = (t / GL + h2(i, 9)) % 1;
      if (life > 0.2) return;
      const a = Math.round(Math.sin(Math.PI * life / 0.2) * 15) / 15;
      if (a < 1 / 15) return;
      f.mark(x, y, { mark: "dot", size: 1.4, weight: 4, ink: sparkInk, alpha: a, add: true });
    });
  });

  return g.doc();
}

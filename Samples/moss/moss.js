// The moss: an old trunk in a dark wood at night, seen from near, a sample scene of a hard ground and of a scene that
// lights itself. The trunk stands up the right of the strip through the whole height of the core, moss climbing its
// left flank in cushions and tongues; glowing shelf fungi grow on it in tiers from its foot to high up, with tiny
// blue pinheads among the moss and a branch stub hung with beards of moss; at its foot a fallen log lies across the
// litter with a cluster of small glowing caps on its back. Far trunks, crooked and rough with bark, stand in the dark
// behind, seen only where the plants' light reaches them. Spores rise past the fungi and pale lights drift up the air.
// When the agent asks, the closed bud of the plant that grows from the trunk's flank opens into a glowing star of a
// flower whose light falls on the bark and the moss round it; when the question is urgent, the flower
// flushes rose and amber and beats once a second, laying a warm ring of light about it.
//
// Every cell is 2 × 2 pt and a cell is one pixel of the painting: a cell of one colour on a hard ground, edge to edge,
// so no lattice shows and no ground runs into its neighbour (the value "ground", "hard" by default or "soft", draws
// the same scene on a soft ground for the page). The plants' light on the moss, the bark and the air is worked out
// here, at the bake, from where each plant stands and how each surface turns toward it, and chosen into fine steps of
// each material's ramp: the dimmest light is in the inks, never a weak light laid at run time. The plants' cells emit
// (one cell each, the put itself feeding the glow), the glow's wide reach carries the shine of the air round them,
// and a near reach, fed by a few cells that breathe slowly, their halo. What moves (the spores, the drifting lights)
// moves as free grains between the cells.
//
// Drawn anew for the real engine from the level probe's moss, whose upper two thirds were thin, whose glowing cells
// cost two each, whose air's shine was a static field of weak lights that banded on black, and whose motion stepped
// a cell at a time. Units: points of the strip, x from the strip's left edge (240 pt left of the window's right edge),
// y down from the core's top; the canvas reaches 16 pt left of the strip and is the core's height, anchored at the
// bottom. Everything is drawn in points and evaluated at each cell's centre, so the 1.5 is the same scene in finer
// pixels.

const TAU = Math.PI * 2;
const CW = 2, COLS = 128, ROWS = 360;                    // density 1's cell and canvas
const OFFX = COLS * CW - 240;                            // the canvas's points left of the strip
const OFFY = ROWS * CW - 600;                            // and over the core's top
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
// A segment's distance and where along it a point lies, 0…1.
function onSegment(x, y, ax, ay, bx, by) {
  const dx = bx - ax, dy = by - ay, l2 = dx * dx + dy * dy || 1;
  const t = clamp(((x - ax) * dx + (y - ay) * dy) / l2, 0, 1);
  return { d: Math.hypot(x - ax - dx * t, y - ay - dy * t), t };
}
// A point on a quadratic curve.
const quad = (a, b, c, t) => [(1 - t) * (1 - t) * a[0] + 2 * t * (1 - t) * b[0] + t * t * c[0], (1 - t) * (1 - t) * a[1] + 2 * t * (1 - t) * b[1] + t * t * c[1]];

// ---- the light of the day ------------------------------------------------------------------------------------------
// Each material is a ramp for the night (lit by the plants, from its own dark to pale green-white) and one for the day
// (lit from the upper left by what the crowns let through). A cell holds a step of each; an ink is its night colour,
// the two mixed at twilight, the day's warmed at the golden hour, and the day's.
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "both", name: "twilight" },
  { elevation: 6, side: "setting", name: "gold" }, { elevation: 12, side: "both", name: "day" },
];
const GOLD = [1.28, 0.98, 0.62], TWILIGHT = [0.42, 0.46, 0.62];
const stopColours = (night, day) => [night, night.map((c, k) => mix(c, day[k] * TWILIGHT[k], 0.5)), day.map((c, k) => c * GOLD[k]), day];
// A ramp of n colours through the anchors, evenly.
function ramp(anchors, n) {
  const out = [];
  for (let s = 0; s < n; s++) {
    const t = s / (n - 1) * (anchors.length - 1), k = Math.min(anchors.length - 2, Math.floor(t)), u = t - k;
    out.push(anchors[k].map((c, m) => mix(c, anchors[k + 1][m], u)));
  }
  return out;
}
const AIR_NIGHT = [5, 8, 10], AIR_DAY = [40, 52, 48];
const RAMPS = {
  air: { n: ramp([AIR_NIGHT, [9, 16, 17], [16, 30, 27], [26, 46, 36]], 18), d: [AIR_DAY] },
  far: { n: ramp([[3, 5, 7], [7, 12, 13], [12, 22, 20]], 8), d: [[32, 42, 40], [26, 36, 26]] },
  moss: { n: ramp([[3, 7, 6], [8, 20, 13], [24, 54, 26], [62, 112, 48], [130, 184, 96], [200, 230, 160]], 26),
    d: ramp([[18, 30, 16], [44, 72, 30], [92, 128, 52], [150, 178, 86]], 8) },
  blue: { n: ramp([[3, 7, 8], [7, 22, 30], [24, 70, 90], [80, 160, 190]], 12),
    d: ramp([[18, 30, 16], [44, 72, 30], [92, 128, 52], [150, 178, 86]], 8) },
  bark: { n: ramp([[3, 5, 5], [10, 14, 12], [28, 34, 26], [64, 72, 52], [110, 118, 90]], 18),
    d: ramp([[20, 22, 20], [48, 46, 40], [84, 78, 66], [124, 116, 98]], 8) },
  wood: { n: ramp([[4, 5, 4], [22, 22, 16], [70, 66, 46], [140, 132, 96]], 10),
    d: ramp([[48, 40, 30], [96, 80, 58], [150, 128, 94]], 5) },
  ground: { n: ramp([[3, 5, 5], [9, 15, 11], [24, 38, 22], [52, 70, 38]], 14),
    d: ramp([[22, 24, 18], [46, 44, 32], [76, 70, 50], [100, 92, 66]], 6) },
};
// The plants' own colours, [night, day]: glowing at night, pale and dull by day. At twilight a part is dim.
const PART = {
  core: [[230, 252, 210], [206, 194, 160]], body: [[96, 178, 110], [176, 158, 120]], edge: [[70, 150, 92], [146, 128, 96]],
  gill: [[34, 88, 58], [108, 92, 70]], stem: [[44, 112, 66], [120, 108, 84]],
  bcap: [[150, 214, 250], [62, 96, 44]], bstem: [[40, 96, 140], [52, 82, 38]],
  leaf: [[34, 92, 58], [56, 92, 44]], shade: [[16, 52, 36], [36, 62, 30]], vein: [[110, 206, 140], [96, 136, 62]], bud: [[170, 236, 190], [150, 130, 120]],
  petal: [[200, 250, 220], [236, 228, 206]], tip: [[120, 220, 190], [214, 200, 180]], heart: [[255, 255, 236], [250, 226, 150]],
};
// How brightly each part feeds the glow's near halo when it breathes.
const PART_NAMES = Object.keys(PART);

// ---- the shapes ----------------------------------------------------------------------------------------------------
// The trunk: its middle and its half width down the core; a flare of roots at its foot, two buttresses running out to
// the left. Across it u runs from −1 at its left edge to 1 at its right.
const trunkMid = (y) => 176 + 6 * Math.sin(y / 170 + 0.6) - 0.018 * (y - 300) + 2 * sn(y / 40, 3.1);
const trunkHalf = (y) => 30 + 3 * sn(y / 90, 1.7) + 1.2 * sn(y / 17, 4.2);
// The flare of the roots at its foot, wider to the left, where a buttress runs out under the log.
const flareLeft = (y) => 42 * smooth(440, 600, y) ** 2.2 + 6 * smooth(500, 600, y) * sn(y / 13, 2.4);
const flareRight = (y) => 26 * smooth(470, 600, y) ** 2;
const GROUND = (x) => 580 + 5 * sn(x / 31, 1.1) + 2 * sn(x / 9, 5.3);
// The fallen log: its axis from its broken left end to where it lies against the roots, its radius growing a little.
const LOG_A = [26, 560], LOG_B = [150, 538];
const logRadius = (t) => 12 + 3.5 * t;
// The branch stub out of the trunk's left flank, and the moss beards that hang from it.
const BRANCH_A = [150, 176], BRANCH_B = [108, 166];
const BEARDS = (() => {
  const r = mulberry(17), out = [];
  for (let t = 0.12; t < 0.95; t += 0.05 + 0.07 * r()) {
    const x = mix(BRANCH_A[0], BRANCH_B[0], t), y = mix(BRANCH_A[1], BRANCH_B[1], t) + 3;
    out.push({ x, y, len: 6 + 22 * r() * (1 - 0.5 * t), sway: (r() - 0.5) * 3 });
  }
  return out;
})();
// Far trunks behind, slender, their middle and half width at the foot, and their lean.
const FAR = [{ x: 34, w: 6.5, lean: 0.035 }, { x: 112, w: 4.5, lean: -0.045 }, { x: 232, w: 11, lean: 0.02 }];

// The trunk's height toward the eye at a point, or null off it: a round trunk, its moss standing proud in cushions.
function mossOnTrunk(x, y, u) {
  // Thickest low down and on the left; higher up only tongues and patches down the left flank.
  const line = mix(-0.6, 0.5, smooth(120, 540, y)) + 0.34 * sn(y / 41, 3.3) + 0.22 * sn(y / 13, 1.9)
    + 0.35 * Math.max(0, sn(y / 6.5, 8.4)) - 0.25 * Math.max(0, sn(y / 9, 5.1)) + 0.06 * sn(x / 1.7, y / 1.7);
  return u < line || (u < line + 0.6 && vnoise(x / 6, y / 11 + 40) > 0.7);
}
function pillow(x, y) {
  const gx = (x * 0.8 + y * 0.6) / 5.2, gy = (y * 0.8 - x * 0.6) / 4.6, ix = Math.floor(gx), iy = Math.floor(gy);
  let best = 9;
  for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
    const cx = ix + dx + 0.2 + 0.6 * h2(ix + dx, iy + dy), cy = iy + dy + 0.2 + 0.6 * h2(ix + dx + 7.3, iy + dy + 1.9);
    best = Math.min(best, Math.hypot(gx - cx, gy - cy));
  }
  return Math.max(0, 1 - best * best * 1.6);
}
// The bark's furrows run up the trunk, wavy, breaking off: 0 in a furrow, 1 on a ridge.
function furrow(x, y, u) {
  const phase = (u * 5.5 + 0.35 * sn(y / 30, u * 3) + 0.15 * sn(y / 9, 2.2)), wave = Math.sin(TAU * phase);
  const broken = vnoise(y / 14 + Math.floor(phase) * 7.7, Math.floor(phase) * 3.1) > 0.7;
  return wave > 0.55 && !broken ? 0 : wave < -0.6 ? 1 : 0.55;
}

// What solid thing stands at a point, front to back: the log, the roots and the trunk, the ground, the branch and its
// beards; or null for the air. Each with its height z toward the eye and whether moss lies
// there.
function solid(x, y) {
  // The log.
  {
    const s = onSegment(x, y, LOG_A[0], LOG_A[1], LOG_B[0], LOG_B[1]);
    const ax = LOG_B[0] - LOG_A[0], ay = LOG_B[1] - LOG_A[1], len = Math.hypot(ax, ay);
    const along = ((x - LOG_A[0]) * ax + (y - LOG_A[1]) * ay) / len, across = ((x - LOG_A[0]) * -ay + (y - LOG_A[1]) * ax) / len;
    const t = along / len, r = logRadius(clamp(t, 0, 1));
    // Across: −1 at its upper edge (across is negative up), the moss's cushion on its back.
    const cushion = 2 + 2.4 * (0.5 + 0.5 * sn(along / 8, 1.3)) + 1.2 * (0.5 + 0.5 * sn(along / 3, 7.7));
    if (t >= 0 && t <= 1.02) {
      const v = across < 0 ? across / (r + cushion) : across / r;
      if (Math.abs(v) <= 1) {
        const moss = v < -0.25 + 0.25 * sn(along / 11, 3.3) + 0.3 * Math.max(0, sn(along / 4, 8.1)) || (v < 0.5 && vnoise(along / 5, across / 3 + 9) > 0.78);
        return { kind: "log", z: 40 + r * Math.sqrt(1 - v * v) + (moss ? 1.5 + 2.2 * pillow(x, y) : 0), moss, v };
      }
    }
    // Its broken end: a cut face seen a little from the side, its rings.
    if (t < 0) {
      const e = Math.hypot(along / 5, across / logRadius(0));
      if (e <= 1) return { kind: "end", z: 40 + logRadius(0), ring: Math.hypot(along / 0.5, across) , e };
    }
    void s;
  }
  // The trunk, its roots flaring at its foot.
  const mid = trunkMid(y), half = trunkHalf(y), u = (x - mid) / (half + (x < mid ? flareLeft(y) : flareRight(y)));
  if (Math.abs(u) <= 1 && y < GROUND(x) + 6) {
    const moss = mossOnTrunk(x, y, u);
    return { kind: "trunk", z: (30 + 0.4 * (flareLeft(y) + flareRight(y))) * Math.sqrt(1 - u * u) + (moss ? 1.2 + 2.4 * pillow(x, y) + 0.4 * vnoise(x / 2, y / 2) : 0), moss, u };
  }
  if (y >= GROUND(x)) return { kind: "ground", z: 20 + (y - 580) * 0.6 };
  // The branch stub and its beards.
  {
    const s = onSegment(x, y, BRANCH_A[0], BRANCH_A[1], BRANCH_B[0], BRANCH_B[1]), r = mix(4.2, 2, s.t);
    if (s.d <= r) {
      const v = (y - mix(BRANCH_A[1], BRANCH_B[1], s.t)) / r;
      return { kind: "branch", z: 32 + r * Math.sqrt(Math.max(0, 1 - v * v)), moss: v < 0.1 + 0.3 * sn(x / 4, 2), v };
    }
    for (const b of BEARDS) {
      const dy = y - b.y;
      if (dy < 0 || dy > b.len) continue;
      const bx = b.x + b.sway * (dy / b.len) ** 1.5 + 0.8 * Math.sin(dy / 3 + b.x);
      if (Math.abs(x - bx) <= 0.9 - 0.5 * dy / b.len) return { kind: "beard", z: 31 };
    }
  }
  return null;
}
// What stands behind in the dark: a far trunk's bark ("far"), a stroke in it ("stroke"), or null.
function behind(x, y) {
  for (const f of FAR) {
    // Leaning and tapering upward, a little crooked, each edge rough on its own: knots and peeled bark a cell or two
    // deep, a few points long.
    const mid = f.x + f.lean * (y - 300) + 2.5 * sn(y / 60, f.x) + 0.8 * sn(y / 17, f.x + 5);
    const w = f.w * (0.6 + 0.4 * smooth(-OFFY, 600, y)) + 4 * smooth(520, 600, y);
    const left = mid - w - 1.3 * sn(y / 6.5, f.x + 2) - 1.6 * Math.max(0, sn(y / 23, f.x + 9) - 0.4);
    const right = mid + w + 1.3 * sn(y / 5.5, f.x + 4) + 1.6 * Math.max(0, sn(y / 19, f.x + 11) - 0.4);
    if (x < left || x > right) continue;
    // Its bark in short upright strokes, each a cell wide and a few points long, scattered across it.
    const lane = Math.floor((x - left) / 2.6), off = 13 * h2(lane * 1.7 + f.x, 3.3), seg = Math.floor((y + off) / 13);
    if ((y + off) - seg * 13 < 4 + 4 * h2(lane, seg + f.x) && h2(lane * 2.3 + f.x, seg * 0.7) < 0.42) return "stroke";
    return "far";
  }
  return null;
}

// ---- the glowing plants --------------------------------------------------------------------------------------------
// Shelf fungi in tiers on the trunk, each [x, y of its middle, half width, half height]; small caps on the log and at
// the roots, each [x of its foot, y of its foot, stem's height, cap's half width, lean]; blue pinheads in the moss up
// the trunk, each [x, y]. The plant that grows from the trunk's flank: its leaves from one foot, and its stalk to the
// bud, where the question's flower opens.
const SHELVES = [
  [[177, -34, 4.5, 3.6], [173, -24, 6, 4.4]],
  [[205, 18, 4.5, 3.4]],
  [[188, 76, 5.5, 4.4], [184, 87, 7.5, 5.4]],
  [[164, 131, 8, 5.4], [158, 145, 10, 6.6], [165, 159, 7, 5]],
  [[195, 214, 5, 3.8], [198, 224, 4, 3]],
  [[154, 291, 10, 6.4], [149, 306, 12.5, 7.4], [157, 321, 9, 5.8]],
  [[166, 420, 7.5, 5.2], [171, 431, 5.5, 4]],
];
const CAPS_ON = [[62, 0, 9, 3.6, -0.15], [68, 0, 13, 4.8, 0.05], [74, 0, 7, 3, 0.2], [80, 0, 5, 2.2, 0.12], [92, 0, 8, 3.2, -0.05],
  [98, 0, 4, 2, 0.15], [120, 518, 7, 3, -0.2], [125, 516, 10, 4.2, 0.02], [131, 520, 5, 2.2, 0.2], [206, 566, 6, 2.6, 0.1], [212, 568, 4, 1.8, -0.1]]
  .map(([x, y, up, w, lean]) => {
    // Those with no foot given stand on the log's back.
    if (y === 0) {
      const t = (x - LOG_A[0]) / (LOG_B[0] - LOG_A[0]), ly = mix(LOG_A[1], LOG_B[1], t) - logRadius(t) - 3.5;
      return { x, y: ly + 2, up, w, lean };
    }
    return { x, y, up, w, lean };
  });
const BLUES = (() => {
  const r = mulberry(23), out = [];
  while (out.length < 22) {
    const y = 70 + 400 * r(), u = -0.95 + 0.75 * r(), x = trunkMid(y) + u * trunkHalf(y);
    if (mossOnTrunk(x, y, u)) out.push([x, y, r() < 0.3]);
  }
  return out;
})();
const PLANT_FOOT = [144, 240], BUD = [126, 194];
// Its strap leaves: the angle each leaves the flank at, its length and its width; each droops as it goes.
const LEAVES = [[-2.15, 28, 8, -7], [-2.85, 33, 9, 0], [2.6, 27, 8, 6], [-1.7, 18, 6, -12]];
const STALK = [PLANT_FOOT, [136, 214], BUD];

// The plants' parts at a point, the front one, or null: shelves, caps, pinheads, the plant's leaves, stalk and bud.
function plantAt(x, y) {
  for (const tier of SHELVES) for (const [bx, by, w, h] of tier.slice().reverse()) {
    // Seen a little from above, a lens that tapers to its ends: its upper side, the lit rim along its lip, and a
    // darker row of gills under the lip.
    // Thickest where it grows from the bark, on the side toward the trunk's middle, thinning a little to a blunt round tip.
    const toward = bx < trunkMid(by) ? 1 : -1, t = (bx + toward * w - x) * toward / (2 * w);
    if (t < 0 || t > 1) continue;
    const s = Math.sqrt(Math.max(0, 1 - t ** 8)) * (0.62 + 0.38 * (1 - t)), top = by - h * 0.95 * s, lip = by + h * 0.3 * s;
    const under = lip + Math.max(1.2, h * 0.45 * s);
    if (y < top || y > under) continue;
    if (y > lip) return "gill";
    // The rim along its upper edge and round its tip catches the glow; the cap under it is dimmer toward the bark.
    return y - top < 1.1 ? (t > 0.2 ? "core" : "body") : t > 0.5 ? "body" : "edge";
  }
  for (const c of CAPS_ON) {
    const top = c.y - c.up, cx = c.x + c.lean * c.up;
    const dx = (x - cx) / c.w, dy = (y - top) / (c.w * 0.75);
    if (dy <= 0.15 && dx * dx + dy * dy <= 1) return dy > -0.05 ? "edge" : dx * dx + (dy + 0.5) ** 2 < 0.3 ? "core" : "body";
    const s = (c.y - y) / c.up;
    if (s >= 0 && s <= 1 && Math.abs(x - (c.x + c.lean * c.up * s)) <= 0.8) return "stem";
  }
  for (const [bx, by, big] of BLUES) {
    if (Math.hypot(x - bx, (y - by) * 1.4) <= (big ? 1.6 : 1.05)) return "bcap";
    if (Math.abs(x - bx) <= 0.6 && y > by && y <= by + (big ? 3 : 2)) return "bstem";
  }
  // The bud, then the stalk, then the leaves, which arch out from the flank and droop.
  if (((x - BUD[0]) / 2.8) ** 2 + ((y - BUD[1] - 1.5) / 4.6) ** 2 <= 1) return "bud";
  for (let k = 0; k <= 30; k++) {
    const [px, py] = quad(STALK[0], STALK[1], STALK[2], k / 30);
    if (Math.hypot(x - px, y - py) <= 0.9) return "stem";
  }
  // Each an almond, widest a third of the way out: its upper edge catches the light, its lower half is in shade.
  for (const [angle, length, width, foot] of LEAVES) {
    const ca = Math.cos(angle), sa = Math.sin(angle);
    let best = 2, above = false;
    for (let d = 0; d <= length; d += 0.5) {
      const px = PLANT_FOOT[0] + ca * d, py = PLANT_FOOT[1] + foot + sa * d + 0.012 * d * d;
      const u = d / length, half = width * 0.5 * Math.sqrt(u) * Math.pow(1 - u, 0.8) / 0.53 + 0.3;
      const r = Math.hypot(x - px, y - py) / half;
      if (r < best) { best = r; above = y < py; }
    }
    if (best <= 1) return above ? (best > 0.55 ? "vein" : "leaf") : (best > 0.3 ? "shade" : "leaf");
  }
  return null;
}
// The question's flower, opened by `o` 0…1: six petals round a heart, facing out from the flank; null off it.
function flowerAt(x, y, o) {
  const cx = BUD[0] - 2 * o, cy = BUD[1] - 3 * o, dx = x - cx, dy = y - cy, r = Math.hypot(dx, dy);
  const R = mix(5, 18, o), W = mix(2.4, 6.4, o);
  if (r <= mix(1.6, 3.4, o)) return "heart";
  if (r > R) return null;
  const a = Math.atan2(dy, dx), turn = 0.3 + 0.25 * (1 - o);
  for (let k = 0; k < 6; k++) {
    const pa = turn + k * TAU / 6 - Math.PI / 2, along = dx * Math.cos(pa) + dy * Math.sin(pa), across = -dx * Math.sin(pa) + dy * Math.cos(pa);
    if (along <= 0) continue;
    const t = along / R, half = W * Math.sin(Math.PI * Math.pow(t, 0.7)) * 0.5 + 0.3;
    if (Math.abs(across) <= half) return t > 0.68 ? "tip" : "petal";
  }
  void a;
  return null;
}

// ---- the plants' light, as the bake works it out --------------------------------------------------------------------
// Each glowing part is a light a little in front of what it grows on: power and reach. A light is green unless blue.
const LIGHTS = [];
const trunkZ = (x, y) => { const u = (x - trunkMid(y)) / trunkHalf(y); return 30 * Math.sqrt(Math.max(0, 1 - u * u)); };
SHELVES.forEach((tier) => tier.forEach(([bx, by, w]) => LIGHTS.push({ x: bx, y: by + 2, z: trunkZ(bx, by) + 7, power: 0.16 + 0.028 * w, reach: 9 + 1.7 * w })));
for (const c of CAPS_ON) LIGHTS.push({ x: c.x + c.lean * c.up, y: c.y - c.up + 1, z: 58, power: 0.12 + 0.05 * c.w, reach: 7 + 1.6 * c.w });
const BLUE_LIGHTS = BLUES.map(([bx, by, big]) => ({ x: bx, y: by, z: trunkZ(bx, by) + 4, power: big ? 0.34 : 0.22, reach: big ? 7 : 5 }));
LIGHTS.push({ x: BUD[0], y: BUD[1], z: 40, power: 0.12, reach: 12 });
// The flower's light when it is open.
// Its light falls off as a Gaussian, so it is gone before the edge of the cells drawn again round it.
const FLOWER_LIGHT = { x: BUD[0] - 2, y: BUD[1] - 3, z: 44, power: 1.3, reach: 24, gauss: true };

function lightOn(x, y, z, n, lights) {
  let sum = 0;
  for (const l of lights) {
    const dx = l.x - x, dy = l.y - y;
    if (Math.abs(dx) > l.reach * 5 || Math.abs(dy) > l.reach * 5) continue;
    const dz = l.z - z, d = Math.hypot(dx, dy, dz) || 1;
    const facing = (n[0] * dx + n[1] * dy + n[2] * dz) / d;
    sum += l.power * clamp((facing + 0.35) / 1.35, 0, 1) * (l.gauss ? Math.exp(-((d / l.reach) ** 2)) : 1 / (1 + (d / l.reach) ** 2));
  }
  return sum;
}
// The air's own shine round the lights, in the plane: what the inks lay, the faintest part of it.
function airOn(x, y, lights) {
  let sum = 0;
  for (const l of lights) {
    const d2 = ((x - l.x) ** 2 + (y - l.y) ** 2) / (l.reach * (l.gauss ? 1 : 2.6)) ** 2;
    if (d2 < 9) sum += l.power * Math.exp(-d2);
  }
  return sum;
}
const DAY_SUN = norm([-0.45, -0.75, 0.5]);

function generate() {
  const GROUND_KIND = cozy.value("ground", "hard");
  if (GROUND_KIND !== "hard" && GROUND_KIND !== "soft") throw new Error("moss: the value ground is \"hard\" or \"soft\", not " + GROUND_KIND);
  const g = cozy.glyphs({
    name: "moss", title: "Moss", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "bottom", cell: [CW, CW], densities: [1, 1.5], ground: GROUND_KIND },
  });
  // The plants are pale at night, so the text laid over the strip keeps its rim then too.
  g.rim([[-10, 0.8], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: s.name === "night" ? "#c8f4b0" : "#ffffff" })));
  // The wide reach carries the shine of the air round the plants, 56 pt; the near one their halo.
  g.glow({ wide: { reach: 56, gain: 3.2 }, near: { reach: 9, gain: 2.2 }, haze: 0.22 });

  // ---- the inks, every one made before anything is drawn, in one order, so each density's file holds the same ----
  // Ink 0, what lies beyond the canvas: the air's own darkness, the air's first step.
  g.ink(stopColours(AIR_NIGHT, AIR_DAY).map(hex));
  const TONES = {};
  for (const material of Object.keys(RAMPS)) {
    const R = RAMPS[material];
    TONES[material] = R.n.map((night) => R.d.map((day) => g.ink(stopColours(night, day).map(hex))));
  }
  const tone = (material, n, d) => {
    const R = RAMPS[material];
    return TONES[material][clamp(n, 0, R.n.length - 1)][clamp(d, 0, R.d.length - 1)];
  };
  const partInk = {};
  for (const name of PART_NAMES) {
    const [night, day] = PART[name];
    partInk[name] = g.ink([night, night.map((c, k) => mix(c * 0.3, day[k] * TWILIGHT[k], 0.5)), day.map((c, k) => c * GOLD[k] * 0.92), day].map(hex));
  }
  // The urgency's flush, from a dim rose to a bright amber-rose, for its petals and its heart; its warm light.
  const flush = [];
  for (let k = 0; k < 6; k++) flush.push(g.ink(hex([255, 26 + 16 * k, 34 + 5 * k].map((v) => v * (0.62 + 0.076 * k)))));
  const warm = g.ink("#ff3a26"), halo = g.ink("#c8ffd0");
  // The flushed flower's heart, an ember lit from within.
  const ember = [];
  for (let k = 0; k < 6; k++) ember.push(g.ink(hex([255, 150 + 16 * k, 70 + 14 * k])));

  // ---- the grid ----
  const COLUMNS = g.columns, ROWS_D = g.rows, cell = g.cell.width;
  const SX = (i) => g.x(i) - OFFX, SY = (j) => g.y(j) - OFFY;
  const colOf = (x) => g.column(x + OFFX), rowOf = (y) => g.row(y + OFFY);
  // A value 0…1 chosen into one of n steps, dithered at the cell by an ordered threshold loosened by the cell's own
  // hash, so neither a step's edge nor the dither is ruled.
  const BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
  const step = (v, n, i, j) => clamp(Math.floor(clamp(v, 0, 1) * (n - 1) + 0.55 * (BAYER[(j & 3) * 4 + (i & 3)] + 0.5) / 16
    + 0.45 * h2(i * 1.37, j * 2.91)), 0, n - 1);
  // A pixel of the painting: a cell of one colour, its ground the whole of its ink.
  const pix = (f, i, j, ink, emit) => f.put(i, j, emit ? { mark: "dot", size: 0, ink, ground: 1, emit: true } : { mark: "dot", size: 0, ink, ground: 1 });

  // A surface's normal from its height, by differences a point apart.
  const zOf = (x, y) => { const s = solid(x, y); return s === null ? null : s.z; };
  function normalAt(x, y, z) {
    const zr = zOf(x + 1, y), zl = zOf(x - 1, y), zd = zOf(x, y + 1), zu = zOf(x, y - 1);
    const fx = ((zr === null ? z - 4 : zr) - (zl === null ? z - 4 : zl)) / 2, fy = ((zd === null ? z - 4 : zd) - (zu === null ? z - 4 : zu)) / 2;
    return norm([-clamp(fx, -5, 5), -clamp(fy, -5, 5), 1]);
  }
  // How far toward the canvas's edges the scene still stands: the air's shine and the things behind go into the
  // dark near the left and the top, so a window that shows past the canvas finds the dark it ends in.
  const keepEdge = (x, y) => smooth(-16, 26, x) * smooth(-OFFY, -OFFY + 90, y);
  // What a cell is, the plants left out: its ink, with `extra` lights added (the open flower's).
  function worldInk(i, j, extra) {
    const x = SX(i), y = SY(j), keep = keepEdge(x, y);
    // Toward the canvas's left edge the litter and the log dissolve into the air, pixel by pixel, so a window that
    // shows past the canvas finds no seam where they end; the trunks run solid up through the canvas's top, which
    // stands over the top of a full screen.
    const s = h2(i * 0.71 + 3.1, j * 1.13) < smooth(-14, 18, x) ? solid(x, y) : null;
    const lights = extra ? LIGHTS.concat(extra) : LIGHTS;
    if (s !== null) {
      const n = normalAt(x, y, s.z), fleck = 0.88 + 0.24 * vnoise(x / 1.6, y / 1.6 + 9);
      const green = lightOn(x, y, s.z, n, lights) * fleck, blue = lightOn(x, y, s.z, n, BLUE_LIGHTS) * fleck;
      const sun = (0.2 + 0.8 * Math.max(0, n[0] * DAY_SUN[0] + n[1] * DAY_SUN[1] + n[2] * DAY_SUN[2])) * fleck
        * (0.65 + 0.35 * smooth(600, 200, y));
      const lit = 1 - Math.exp(-1.6 * green), cool = 1 - Math.exp(-2 * blue);
      if (s.kind === "end") {
        const ring = Math.floor(s.ring / 1.6) % 2 ? 0.75 : 1, rim = s.e > 0.82 ? 0.4 : 1;
        return tone("wood", step(lit * ring * rim, RAMPS.wood.n.length, i, j), step(sun * ring * rim, RAMPS.wood.d.length, i, j));
      }
      if (s.kind === "ground") {
        const patch = 0.6 + 0.4 * vnoise(x / 5, y / 2.4 + 3) + 0.35 * (h2(x * 1.3, y * 1.7) - 0.5);
        return tone("ground", step(lit * patch * 1.4, RAMPS.ground.n.length, i, j), step((0.35 + 0.5 * patch) * sun, RAMPS.ground.d.length, i, j));
      }
      if (s.kind === "beard") {
        return tone("moss", step(lit * 0.85, RAMPS.moss.n.length, i, j), step(0.45 * fleck, RAMPS.moss.d.length, i, j));
      }
      if (s.moss) {
        if (cool * 0.8 > lit) return tone("blue", step(cool, RAMPS.blue.n.length, i, j), step(sun, RAMPS.blue.d.length, i, j));
        return tone("moss", step(lit, RAMPS.moss.n.length, i, j), step(sun, RAMPS.moss.d.length, i, j));
      }
      // Bark: its furrows stay dark and the ridges catch the light; it answers the light more than the moss does.
      const cut = s.kind === "trunk" ? [0.35, 1.15, 0.85][Math.round(furrow(x, y, s.u) * 2)] || 0.85 : 0.9;
      const body = 1 - Math.exp(-2.6 * (green + 0.6 * blue));
      return tone("bark", step(body * cut, RAMPS.bark.n.length, i, j), step(sun * cut, RAMPS.bark.d.length, i, j));
    }
    const shine = airOn(x, y, lights) * keep;
    const back = behind(x, y);
    if (back === "stroke") return tone("far", step(0.7 * (1 - Math.exp(-1.8 * shine)), RAMPS.far.n.length, i, j), 1);
    if (back === "far") return tone("far", step(0.45 * (1 - Math.exp(-1.8 * shine)), RAMPS.far.n.length, i, j), 0);
    // The air: its shine round the lights, and a faint mist low down where the log's caps light it.
    const mist = 0.1 * smooth(470, 590, y) * keep;
    return tone("air", step(1 - Math.exp(-1.5 * shine - mist), RAMPS.air.n.length, i, j), 0);
  }

  // ---- the plants, worked out once a density: their cells and their parts ----
  const PLANTS = new Map();
  for (let j = 0; j < ROWS_D; j++) for (let i = colOf(0); i < COLUMNS; i++) {
    const p = plantAt(SX(i), SY(j));
    if (p !== null) PLANTS.set(j * COLUMNS + i, p);
  }

  // ---- the world that stands still ----
  const WORLD = new Int32Array(COLUMNS * ROWS_D);
  g.still("world", (f) => {
    for (let j = 0; j < ROWS_D; j++) for (let i = 0; i < COLUMNS; i++) {
      const ink = worldInk(i, j, null);
      WORLD[j * COLUMNS + i] = ink;
      pix(f, i, j, ink, false);
    }
  });
  // The plants: by night their cells emit, each one cell that is drawn and feeds the wide glow; by day and at
  // twilight the same cells in the same inks feed nothing.
  const plants = (emit) => (f) => { for (const [place, part] of PLANTS) pix(f, place % COLUMNS, Math.floor(place / COLUMNS), partInk[part], emit); };
  g.still("plants-day", plants(false)).when("!dark");
  g.still("plants", plants(true)).when("dark").emits({ strength: 0.55, reach: "wide" });

  // ---- the plants' halo: the shelves' and the caps' brightest cells feed the near reach, breathing slowly, each
  // cluster at its own phase ----
  const BREATH_SECONDS = 9, BREATH_EVERY = 3;
  const HEARTS = [];
  for (const [place, part] of PLANTS) {
    if (part !== "core" && part !== "bcap") continue;
    const i = place % COLUMNS, j = Math.floor(place / COLUMNS);
    HEARTS.push([i, j, h2(Math.round(SX(i) / 24), Math.round(SY(j) / 30)), part === "bcap" ? 0.35 : 0.5]);
  }
  g.loop("breath", { seconds: BREATH_SECONDS, every: BREATH_EVERY }, (f, k, t) => {
    for (const [i, j, phase, most] of HEARTS) {
      const b = 0.5 + 0.5 * Math.sin(TAU * (t / BREATH_SECONDS + phase));
      f.light(i, j, { ink: halo, strength: most * (0.7 + 0.3 * b), lay: false, glow: "near" });
    }
  }).when("dark");

  // ---- the spores, rising past the shelves and the caps, and pale lights drifting through the air: free grains,
  // which move between the cells ----
  const area = (x, y, w, h) => ({ column: Math.floor((x + OFFX) / CW), row: Math.floor((y + OFFY) / CW), columns: Math.ceil(w / CW), rows: Math.ceil(h / CW) });
  const sporeInk = g.ink("#c4ffb4"), wispInk = g.ink("#9ff0c8");
  // As the wisps below, each field a column as tall as the canvas whose grains rise straight up with no spread or sway,
  // so none ever wraps round its area inside the window: one comes into being only as a fade over seconds.
  [[130, 30, 12], [150, 26, 14], [176, 30, 9], [58, 40, 12], [196, 22, 9]].forEach(([x, w, count], n) => {
    g.particles({ name: "spores-" + n, count, area: area(x, -OFFY, w, 600 + OFFY), velocity: [0, -0.5 - 0.08 * n], spread: 0,
      life: 13 + 2 * n, fade: [0.3, 0.5], mark: "dot", ink: sporeInk,
      free: { size: 1.1, sizeSpread: 0.4, add: true, weight: 5, glow: { strength: 0.9, reach: "near" } } }).when("dark");
  });
  // A field's grains wrap round its area, so the wisps rise straight up, all alike, through an area as tall as the
  // canvas: one that reaches its top goes round over the top of the window, out of sight, and comes up again from under
  // the window's foot; one that dies fades over thirteen seconds.
  g.particles({ name: "wisps", count: 4, area: area(30, -OFFY, 210, 600 + OFFY), velocity: [0, -0.26], spread: 0, life: 26,
    fade: [0.35, 0.5], mark: "dot", ink: wispInk,
    free: { size: 3.2, sizeSpread: 0.2, add: true, weight: 7, glow: { strength: 1.6, reach: "wide" } } }).when("dark");

  // ---- the question: the bud opens into a star of a flower, and its light falls on what stands round it ----
  // The cells round the flower drawn again under its light, each only where it differs from the everyday, and the
  // flower over them; opened by `o`, its light scaled with it.
  const REGION = 64, FX = FLOWER_LIGHT.x, FY = FLOWER_LIGHT.y;
  const REGION_CELLS = [];
  for (let j = rowOf(FY - REGION); j <= rowOf(FY + REGION); j++) for (let i = colOf(FX - REGION); i <= colOf(FX + REGION); i++) {
    if (i < 0 || j < 0 || i >= COLUMNS || j >= ROWS_D) continue;
    if (Math.hypot(SX(i) - FX, SY(j) - FY) <= REGION) REGION_CELLS.push([i, j]);
  }
  function bloom(f, o, pulse) {
    const light = Object.assign({}, FLOWER_LIGHT, { power: FLOWER_LIGHT.power * o });
    for (const [i, j] of REGION_CELLS) {
      const place = j * COLUMNS + i, x = SX(i), y = SY(j), part = flowerAt(x, y, o);
      if (part !== null) {
        const ink = pulse === undefined ? partInk[part] : part === "heart" ? ember[clamp(pulse, 0, 5)] : flush[clamp(pulse - (part === "tip" ? 1 : 0), 0, 5)];
        pix(f, i, j, ink, true);
        continue;
      }
      if (pulse !== undefined) continue;
      const plant = PLANTS.get(place);
      if (plant === "bud") { pix(f, i, j, WORLD[place], false); continue; }
      if (plant !== undefined) continue;
      const ink = o > 0 ? worldInk(i, j, [light]) : WORLD[place];
      if (ink !== WORLD[place]) pix(f, i, j, ink, false);
    }
  }
  const OPEN_SECONDS = 1, OPEN_EVERY = 2;
  const opening = (t) => smooth(0, 1, t / OPEN_SECONDS);
  g.clip("bloom-opens", { seconds: OPEN_SECONDS, every: OPEN_EVERY }, (f, k, t) => bloom(f, opening(t + OPEN_EVERY / 24)))
    .emits({ strength: 0.25, reach: "wide" });
  g.clip("bloom-closes", { seconds: OPEN_SECONDS, every: OPEN_EVERY }, (f, k, t) => bloom(f, 1 - opening(t + OPEN_EVERY / 24)))
    .emits({ strength: 0.25, reach: "wide" });
  g.still("bloom", (f) => bloom(f, 1)).when("asking").enter("bloom-opens").exit("bloom-closes").emits({ strength: 0.25, reach: "wide" });
  // Its heart breathes into the near halo while the question stands.
  const BLOOM_HEART = REGION_CELLS.filter(([i, j]) => flowerAt(SX(i), SY(j), 1) === "heart");
  g.loop("bloom-breath", { seconds: 4, every: 2 }, (f, k, t) => {
    const b = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    for (const [i, j] of BLOOM_HEART) f.light(i, j, { ink: halo, strength: 0.6 + 0.3 * b, lay: false, glow: "near" });
  }).when("asking", "!urgent");

  // ---- the urgency: the flower flushes rose and amber and beats once a second, a warm ring laid round it, never
  // under a floor that shows ----
  const RING = REGION_CELLS.filter(([i, j]) => {
    const d = Math.hypot(SX(i) - FX, SY(j) - FY);
    // Not on the flower's own cells, which the loop draws flushed: a frame holds one cell a place.
    return d > 6 && d < 60 && !PLANTS.has(j * COLUMNS + i) && flowerAt(SX(i), SY(j), 1) === null;
  }).map(([i, j]) => [i, j, Math.hypot(SX(i) - FX, SY(j) - FY)]);
  g.loop("urgent", { seconds: 1, every: 2 }, (f, k, t) => {
    const beat = 0.5 - 0.5 * Math.cos(TAU * t);
    const level = 2 + Math.round(3 * beat);
    bloom(f, 1, level);
    for (const [i, j, d] of RING) {
      // A Gaussian lowered so it reaches nothing at 56 pt, inside the ring's 60, with no last faint step at its rim.
      const fall = Math.max(0, (Math.exp(-((d / 24) ** 2)) - Math.exp(-((56 / 24) ** 2))) / (1 - Math.exp(-((56 / 24) ** 2))));
      const strength = (0.3 + 0.24 * beat) * fall;
      if (strength > 0.02) f.light(i, j, { ink: warm, strength });
    }
  }).when("urgent").emits({ strength: 0.5, reach: "wide" });
  void cell;

  return g.doc();
}

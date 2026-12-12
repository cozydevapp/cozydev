// The path: a trodden path into a wood, with a pale light at its end, a sample scene of point clouds that share one
// camera. The wood stands in the strip right of the text: broadleaf trees close by on both sides, their crowns uneven
// clumps that close overhead into a broken roof, spruces in tiers further in, darker and darker in the fog, and ferns
// and grass along the verges. The light at the path's end is caught by what stands near it and shines into the
// wide reach of the glow. The camera walks a little way up the path and back, so the light stays where it is and the
// wood opens slowly round it. When the agent asks, the light at the path's end grows in whole cells and breathes;
// when the question is urgent it beats once a second, warmer and wider.
//
// Drawn anew for the real engine from the level probe's path, whose foliage read as rows of alike pads: here every
// kind of growth is its own kind of mark, and each plant's height, width, lean and place come from the theme's seeded
// randomness, so no two neighbours are alike and nothing stands at an even pitch. World units are metres: x to the
// right, y up, z away from the eye, which stands 1.6 m over the path's start; the light is 26 m in. Cells are 3 pt;
// the canvas is anchored at the bottom, so the path stands on the window's floor at every height, and a taller window
// shows more of the wood over it. Column 0 is the canvas's left edge; the first OFF columns lie under the text's fade.

const TAU = Math.PI * 2;
const CELL = 3, COLS = 80, OFF = 48, ROWS = 328;   // the strip's columns, the canvas's columns left of it, its rows
const WIDTH = (COLS + OFF) * CELL, HEIGHT = ROWS * CELL;
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
// The theme's own seeded randomness: a small generator from a seed, and hashes for value noise in two and three.
function mulberry(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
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
  const a = mix(mix(l(0, 0, 0), l(1, 0, 0), u), mix(l(0, 1, 0), l(1, 1, 0), u), v);
  const b = mix(mix(l(0, 0, 1), l(1, 0, 1), u), mix(l(0, 1, 1), l(1, 1, 1), u), v);
  return mix(a, b, w);
}
const hex = (rgb) => "#" + rgb.map((c) => clamp(Math.round(c), 0, 255).toString(16).padStart(2, "0")).join("");
const unit = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };

// ---- the light of the day ------------------------------------------------------------------------------------------
// The wood's floor is dark at every hour. By day the dark under the trees is a step lighter and greener, the leaves
// a fresh warm green, the spruces a deep blue-green and the light at the path's end the daylight of a clearing; at the
// golden hour everything leans warm; at night the leaves are grey-green under a little moonlight and the light at the
// end is pale.
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "rising", name: "dawn" },
  { elevation: -4, side: "setting", name: "dusk" }, { elevation: 6, side: "setting", name: "gold" },
  { elevation: 12, side: "both", name: "day" },
];
const byStop = (night, gold, day) => ({
  night, dawn: night.map((v, k) => mix(v, day[k], 0.4)), dusk: night.map((v, k) => mix(v, gold[k], 0.4)), gold, day,
});
const DARK = byStop([4, 6, 8], [18, 13, 10], [14, 22, 16]);
const LEAF = [
  byStop([46, 68, 54], [112, 104, 44], [70, 104, 56]),
  byStop([60, 80, 58], [132, 118, 50], [92, 124, 64]),
  byStop([38, 58, 52], [92, 88, 46], [56, 90, 50]),
];
const LEAF_LIT = byStop([170, 192, 150], [255, 206, 120], [214, 232, 140]);   // leaves that catch the end's light
const NEEDLE = [byStop([46, 70, 62], [92, 92, 56], [58, 112, 78]), byStop([56, 80, 68], [110, 104, 60], [72, 128, 88])];
const FERN = [byStop([52, 78, 50], [130, 124, 52], [104, 164, 62]), byStop([66, 90, 54], [150, 134, 58], [140, 190, 74])];
const GRASS = byStop([70, 88, 62], [150, 132, 66], [132, 168, 80]);
const BARK = [byStop([84, 86, 90], [128, 96, 72], [100, 92, 80]), byStop([66, 70, 78], [106, 82, 64], [82, 78, 70])];
const BIRCH = byStop([150, 156, 160], [220, 196, 170], [200, 200, 188]);
const EARTH = byStop([92, 96, 98], [150, 118, 86], [128, 116, 94]);
const LITTER = byStop([84, 72, 60], [160, 108, 60], [140, 104, 64]);
const MOSS = byStop([44, 60, 48], [96, 96, 46], [64, 100, 52]);
const EARTH_LIT = byStop([176, 186, 172], [255, 210, 150], [220, 214, 170]);
const PALE = byStop([206, 222, 232], [255, 226, 170], [240, 242, 222]);       // the light at the path's end
const HEART = byStop([236, 244, 250], [255, 240, 210], [252, 252, 240]);
const ASK = byStop([150, 170, 188], [200, 168, 124], [160, 166, 150]);         // the question's light in cells
const WARM = byStop([255, 178, 96], [255, 170, 92], [255, 168, 96]);           // the urgency's

// ---- the camera ----------------------------------------------------------------------------------------------------
// The eye over the path's start, looking at the light at its end; the look lands on the strip's middle column, a
// little over the window's lower half at 600 pt. It walks along the path toward the light and back once in 40 s, a
// twentieth of the way, so the light stays where it is and the wood comes slowly nearer and goes back.
const EYE = [0, 1.6, 0], END = [0, 1.5, 26], FOV = 86;
const CENTRE = [(OFF + COLS / 2) * CELL, HEIGHT - 228];
const FOCAL = HEIGHT / 2 / Math.tan(FOV / 2 * Math.PI / 180);
const WALK = 1.3, PERIOD = 40;
// Where a place lands on the canvas, in points from its top-left, and its depth, at the authored pose or `walked`
// metres up the path.
function project(p, walked = 0) {
  const f = unit(END.map((v, k) => v - EYE[k]));
  const r = unit([f[2], 0, -f[0]]);
  const u = [f[1] * r[2] - f[2] * r[1], f[2] * r[0] - f[0] * r[2], f[0] * r[1] - f[1] * r[0]];
  const v = p.map((c, k) => c - EYE[k] - f[k] * walked);
  const depth = v[0] * f[0] + v[1] * f[1] + v[2] * f[2];
  return [CENTRE[0] + (v[0] * r[0] + v[1] * r[1] + v[2] * r[2]) / depth * FOCAL,
    CENTRE[1] - (v[0] * u[0] + v[1] * u[1] + v[2] * u[2]) / depth * FOCAL, depth];
}
// Where the wood is kept, and how much of its light: on the canvas at the authored pose, which is the walk's
// farthest (nearer in the walk everything moves outward from the light, never in), and within the strip right of the
// text. Its left edge is ragged and thins out over some 60 pt round the strip's left edge, wandering with the height
// so no straight cut slides by as the camera walks; and toward the top of a 600 pt window the wood's light falls
// away to a third, so the canopy goes quiet over the path. 0 is not kept.
const STRIP = OFF * CELL, TOP = HEIGHT - 600;
function kept(x, y, z) {
  const [sx, sy, d] = project([x, y, z]);
  if (!(d > 1.4 && sx < WIDTH + 2 && sy > -2 && sy < HEIGHT + 2)) return 0;
  const edge = STRIP + 6 + 34 * (vnoise(sy / 46, 3.1) - 0.5) + 14 * (vnoise(sy / 11, 8.7) - 0.5);
  // Thinned where it stands at the walk's nearest, its leftmost, so a near trunk thins as it nears the edge.
  const side = smooth(edge - 30, edge + 30, Math.min(sx, project([x, y, z], WALK)[0]));
  if (h3(x * 91.7, y * 53.3, z * 17.9) > side * side) return 0;
  return 0.34 + 0.66 * smooth(TOP + 10, TOP + 240, sy);
}

// The path: its middle wanders a little and comes to the light; its half-width narrows a little into the wood.
const pathX = (z) => (0.5 * Math.sin(0.19 * z + 0.9) + 0.18 * Math.sin(0.47 * z + 2.1)) * (1 - smooth(12, 26, z));
const pathW = (z) => 0.72 + 0.12 * vnoise(z * 0.3, 7.7) - 0.12 * smooth(8, 26, z);
const ground = (x, z) => 0.12 * (vnoise(x * 0.8 + 3, z * 0.3) - 0.5) + 0.04 * Math.max(0, Math.abs(x - pathX(z)) - pathW(z));
// How much of the end's light a place catches, by its distance from it and, when it has one, its facing.
const LAMP = [0, 1.7, 26.6];
function caught(x, y, z, n) {
  const d = [LAMP[0] - x, LAMP[1] - y, LAMP[2] - z], len = Math.hypot(d[0], d[1], d[2]) || 1;
  const facing = n ? Math.max(0, (n[0] * d[0] + n[1] * d[1] + n[2] * d[2]) / len) : 0.6;
  return facing / (1 + (len / 6.5) * (len / 6.5));
}
// A point's own size: the engine grows what is nearer than `sizeAt` and shrinks what is further; this takes most of
// the shrinking back, so the far wood is fine points and the near growth larger and sparser.
const SIZE_AT = 10;
const sized = (pt, z) => clamp(pt * Math.pow(Math.max(z, 1) / SIZE_AT, 0.62), 0.25, 6);

function generate() {
  const g = cozy.glyphs({
    name: "path", title: "Path", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS + OFF, rows: ROWS, anchor: "bottom" },
  });
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));
  const ink = (colour) => g.ink(STOPS.map((s) => hex(colour[s.name])));
  ink(DARK);   // ink 0: the dark of the wood
  // The glow: wide for the light at the path's end, which it lays on what stands near it.
  g.glow({ near: { reach: 8, gain: 2 }, wide: { reach: 46, gain: 2.2 }, haze: 0.22 });

  const leaf = LEAF.map(ink), leafLit = ink(LEAF_LIT), needle = NEEDLE.map(ink), fern = FERN.map(ink);
  const grass = ink(GRASS), bark = BARK.map(ink), birch = ink(BIRCH), earth = ink(EARTH), litter = ink(LITTER);
  const moss = ink(MOSS), earthLit = ink(EARTH_LIT), pale = ink(PALE), heart = ink(HEART), ask = ink(ASK), warm = ink(WARM);

  const along = unit(END.map((v, k) => v - EYE[k])).map((v) => v * WALK);
  const camera = g.camera({ eye: EYE, look: END, fov: FOV, centre: CENTRE, motion: { drift: { along, period: PERIOD } } });
  // The wood's clouds: everything is lit here, by the moon over the left shoulder and the light at the end, so the
  // points carry no normal; the fog takes the far wood to the dark, and the glow of the end lies a little on it all.
  const wood = { camera, unit: 1 / 512, sizeAt: SIZE_AT, fog: [8, 16], lit: 0.3 };

  // One point of the wood, kept only where the strip can show it, its light held down toward the top.
  const put = (c, x, y, z, p) => {
    const k = kept(x, y, z);
    if (k > 0) c.point(x, y, z, Object.assign({}, p, { light: clamp(p.light * k, 0, 1) }));
  };

  // ---- the trees: where they stand ----------------------------------------------------------------------------------
  // Broadleaf trees close by on both sides and a few over the path's far bends, spruces further in, each place drawn
  // from the seeded randomness and kept only where it does not stand on the path or too near a neighbour.
  const r0 = mulberry(31);
  const stands = [];
  const free = (x, z, room) => stands.every((t) => Math.hypot(t.x - x, (t.z - z) * 0.7) > room + t.room);
  // The strip is narrow: at a depth z it shows about a quarter of z to each side of its middle, so the wood that
  // frames the path stands close to it, and further in it may stand further out.
  const reachAt = (z) => (WIDTH - CENTRE[0]) / FOCAL * z;
  // Two near the eye, at the strip's sides, that frame the way in.
  stands.push({ kind: "broad", x: pathX(5.2) - pathW(5.2) - 0.32, z: 5.2, room: 1, seed: 2207 });
  stands.push({ kind: "broad", x: pathX(8.4) + pathW(8.4) + 0.55, z: 8.4, room: 1, seed: 6151 });
  for (let tries = 0; stands.filter((t) => t.kind === "broad").length < 13 && tries < 900; tries++) {
    const z = 5 + 18 * Math.pow(r0(), 1.1), side = r0() < 0.5 ? -1 : 1;
    const x = pathX(z) + side * (pathW(z) + 0.3 + reachAt(z) * 1.15 * Math.pow(r0(), 1.2));
    if (free(x, z, 0.8)) stands.push({ kind: "broad", x, z, room: 0.7 + 0.6 * r0(), seed: Math.floor(r0() * 1e6) });
  }
  // Two spruces nearer, one each side, where the way goes in among them.
  stands.push({ kind: "spruce", x: pathX(11) - pathW(11) - 1.1, z: 11, room: 1, seed: 4417 });
  stands.push({ kind: "spruce", x: pathX(14.5) + pathW(14.5) + 1.3, z: 14.5, room: 1, seed: 9013 });
  for (let tries = 0; stands.filter((t) => t.kind === "spruce").length < 14 && tries < 900; tries++) {
    const z = 12 + 30 * Math.pow(r0(), 0.8), side = r0() < 0.5 ? -1 : 1;
    const x = pathX(z) + side * (pathW(z) + 0.6 + reachAt(z) * 1.2 * Math.pow(r0(), 0.9));
    if (free(x, z, 0.7)) stands.push({ kind: "spruce", x, z, room: 0.6 + 0.5 * r0(), seed: Math.floor(r0() * 1e6) });
  }

  // ---- the far light --------------------------------------------------------------------------------------------------
  // A soft upright glow where the path goes out of the wood, a few shining points and a small heart low in it; counted
  // at its own small size, drawn three times larger at its distance, and shining into the wide reach.
  g.cloud("light", { camera, unit: 1 / 1024, sizeAt: 78 }, (c) => {
    const r = mulberry(21), bell = () => Math.sqrt(-2 * Math.log(1 - r())) * Math.cos(TAU * r());
    for (let k = 0; k < 150; k++) {
      const hot = k < 12, x = bell() * (hot ? 0.12 : 0.36), y = (hot ? 1.05 : 1.6) + bell() * (hot ? 0.2 : 0.62);
      if (y < 0.15) continue;
      c.point(x, y, 26.6 + r() * 1.8, { ink: hot ? heart : pale, size: hot ? 1.7 : 2.6, light: hot ? 0.22 : 0.06, emit: true });
    }
  }).emits({ strength: 1.4, reach: "wide" });

  // ---- the floor: the path, its verges, ferns and grass -------------------------------------------------------------
  g.cloud("floor", wood, (c) => {
    const r = mulberry(7);
    // The ground: scattered, never in rows; denser and paler on the trodden path, with leaves and small stones on it,
    // and the end's light lying on it near the end; off the path moss and litter, sparse and dark.
    for (let k = 0; k < 7000; k++) {
      const z = 3.3 * Math.pow(46 / 3.3, Math.pow(r(), 1.25)), off = (r() * 2 - 1);
      const onPath = r() < 0.72;
      const x = onPath ? pathX(z) + off * pathW(z) * 1.05
        : pathX(z) + Math.sign(off || 1) * (pathW(z) + Math.pow(Math.abs(off), 0.8) * (3 + 0.32 * z));
      const y = ground(x, z), across = Math.abs(x - pathX(z)) / pathW(z);
      const got = caught(x, y, z, [0, 1, 0]) * 1.6;
      const trodden = onPath ? (1 - 0.6 * across * across) * (0.55 + 0.45 * vnoise(x * 3, z * 0.9)) : 0;
      let colour, light, size = sized(onPath ? 1.3 : 0.95, z);
      if (onPath) {
        const leafy = vnoise(x * 1.7 + 9, z * 0.55) > 0.62 && r() < 0.5;
        colour = got > 0.18 && r() < got * 1.6 ? earthLit : leafy ? litter : earth;
        light = (0.2 + 0.55 * trodden) * (0.4 + 0.6 * smooth(4, 12, z)) + 1.1 * got;
        if (r() < 0.025) { size *= 1.7; light += 0.12; }   // a small stone
      } else {
        colour = r() < 0.55 ? moss : litter;
        light = (0.04 + 0.12 * vnoise(x * 1.3, z * 0.8)) + 0.7 * got;
      }
      put(c, x, y, z, { ink: colour, light: clamp(light, 0, 1), size });
    }

    // Grass along both edges of the path: short tufts of a few blades, each a little arc of points, leaning their own
    // ways, thick in places and missing in others.
    for (let k = 0; k < 300; k++) {
      const z = 3.4 * Math.pow(30 / 3.4, Math.pow(r(), 1.1)), side = r() < 0.5 ? -1 : 1;
      if (vnoise(z * 0.7, side * 5) < 0.3) continue;
      const x0 = pathX(z) + side * (pathW(z) + (r() - 0.3) * 0.35), y0 = ground(x0, z);
      const blades = 3 + Math.floor(r() * 5), tall = 0.12 + 0.3 * r() * r();
      for (let b = 0; b < blades; b++) {
        const lean = (r() - 0.5) * 0.9 + side * 0.25, h = tall * (0.6 + 0.6 * r()), bx = x0 + (r() - 0.5) * 0.12;
        const steps = 4 + Math.floor(h * 14);
        for (let s = 1; s <= steps; s++) {
          const t = s / steps, x = bx + lean * h * t * t, y = y0 + h * t * (1 - 0.25 * t * Math.abs(lean));
          const got = caught(x, y, z, null);
          put(c, x, y, z, { ink: got > 0.12 && r() < got * 2.5 ? leafLit : grass, light: clamp(0.14 + 0.3 * t + 1.6 * got, 0, 1),
            size: sized(0.8 - 0.25 * t, z) });
        }
      }
    }

    // Ferns along the verges and under the trees: a crown of fronds, each rising and arching out and down, its little
    // leaves in pairs along it, longest in the middle and none at the tip. Each fern has its own fronds' count, length,
    // arch and turn, and they stand in loose drifts, not in a line.
    const ferns = [];
    for (let tries = 0; ferns.length < 36 && tries < 900; tries++) {
      const z = 3.6 + 20 * Math.pow(r(), 1.3), side = r() < 0.5 ? -1 : 1;
      const x = pathX(z) + side * (pathW(z) + 0.25 + 2.6 * Math.pow(r(), 1.5) + 0.05 * z);
      if (vnoise(x * 0.6 + 2, z * 0.4) < 0.35) continue;
      if (ferns.some((f) => Math.hypot(f.x - x, f.z - z) < 0.55)) continue;
      ferns.push({ x, z, size: 0.35 + 0.5 * r() * (0.6 + 0.4 * smooth(4, 10, z)) });
    }
    for (const f of ferns) {
      const fronds = 5 + Math.floor(r() * 6), turn = r() * TAU, tone = fern[r() < 0.5 ? 0 : 1], y0 = ground(f.x, f.z);
      for (let q = 0; q < fronds; q++) {
        const a = turn + TAU * q / fronds + (r() - 0.5) * 0.7, L = f.size * (0.65 + 0.55 * r()), rise = 0.5 + 0.5 * r();
        const dir = [Math.cos(a), 0, Math.sin(a) * 0.8], side = [-dir[2], 0, dir[0]];
        const pairs = 6 + Math.floor(L * 10);
        for (let s = 0; s <= pairs; s++) {
          const t = s / pairs, out = L * t, up = L * rise * (t * 1.6 - 1.25 * t * t);
          const px = f.x + dir[0] * out, py = y0 + up, pz = f.z + dir[2] * out;
          const got = caught(px, py, pz, null), base = 0.24 + 0.42 * t + 1.5 * got;
          put(c, px, py, pz, { ink: tone, light: clamp(base * 0.8, 0, 1), size: sized(0.7, pz) });
          const leafLen = L * 0.24 * Math.sin(Math.PI * Math.min(1, t * 1.1)) * (0.8 + 0.4 * r());
          for (const sgn of [-1, 1]) {
            const bits = Math.max(1, Math.round(leafLen * 10));
            for (let b = 1; b <= bits; b++) {
              const u = b / bits * leafLen, droop = 0.25 * u;
              const x = px + side[0] * sgn * u + dir[0] * u * 0.35, z = pz + side[2] * sgn * u + dir[2] * u * 0.35;
              put(c, x, py - droop, z, { ink: got > 0.1 && r() < got * 2.5 ? leafLit : tone, light: clamp(base * (1 - 0.3 * b / bits), 0, 1),
                size: sized(0.75, z) });
            }
          }
        }
      }
    }

  });

  // ---- the trunks and the spruces ---------------------------------------------------------------------
  g.cloud("trees", wood, (c) => {
    for (const t of stands) {
      const r = mulberry(t.seed);
      const lean = (r() - 0.5) * 0.06, y0 = ground(t.x, t.z);
      if (t.kind === "spruce") {
        // A spruce: a straight dark stem and tiers of boughs that sweep down from it and turn up a little at the tip,
        // with needles hanging under each in a short curtain, so its side is a stack of falling strokes and its whole a
        // narrow cone. Its height, width, tiers' count and spacing and boughs' count are its own, and now and then a
        // bough is missing.
        const tall = 9 + 11 * r(), wide = tall * (0.13 + 0.07 * r()), bare = 1.0 + 2.2 * r();
        const tiers = Math.round(tall * (0.8 + 0.4 * r())), tone = needle[r() < 0.5 ? 0 : 1];
        const dimmer = t.z > 30 ? 0.75 : 1, dense = t.z < 18 ? 1.5 : 1;
        for (let k = 0; k < 30 + tall * 3; k++) {
          const y = y0 + r() * tall * 0.95, x = t.x + lean * (y - y0) + (r() - 0.5) * 0.12;
          put(c, x, y, t.z + (r() - 0.5) * 0.1, { ink: bark[1], light: 0.1 + 0.15 * r(), size: sized(1, t.z) });
        }
        for (let i = 0; i < tiers; i++) {
          const f = (i + 0.2 + r() * 0.6) / tiers, y = y0 + bare + (tall - bare) * f;
          const R = wide * Math.pow(1 - f, 0.9) * (0.8 + 0.4 * r()) + 0.06, boughs = Math.max(2, Math.round(3 + 3 * r() - 1.5 * f));
          const fall = 0.45 + 0.3 * r();
          for (let b = 0; b < boughs; b++) {
            if (r() < 0.1) continue;
            // Mostly out to the sides, where a spruce shows its boughs against the dark.
            const side = b % 2 ? 1 : -1, a = (side > 0 ? 0 : Math.PI) + (r() - 0.5) * 1.6, L = R * (0.75 + 0.35 * r());
            const d = [Math.cos(a), Math.sin(a) * 0.6];
            const count = Math.round((5 + L * 22) * dense);
            for (let k = 0; k < count; k++) {
              const s = Math.pow(r(), 0.6), out = s * L;
              const curtain = r() < 0.45 ? r() * (0.06 + 0.22 * s) * L : 0;
              const sweep = -fall * out + 0.35 * fall * L * Math.pow(s, 4);
              const x = t.x + lean * (y - y0) + d[0] * out + (r() - 0.5) * 0.05, z = t.z + d[1] * out + (r() - 0.5) * 0.05;
              const yy = y + sweep - curtain + (r() - 0.5) * 0.04;
              const got = caught(x, yy, z, null);
              const moon = (0.3 + 0.7 * s) * (0.55 + 0.45 * Math.max(0, -d[0])) * (curtain > 0 ? 0.6 : 1);
              put(c, x, yy, z, { ink: got > 0.12 && r() < got * 2 ? leafLit : tone, light: clamp((0.12 + 0.62 * moon) * dimmer + 1.5 * got, 0, 1),
                size: sized(1.7, z) });
            }
          }
        }
      } else {
        // A broadleaf tree: a trunk that forks into two or three limbs, and over them a crown of uneven clumps,
        // lobes of leaves of different sizes on the limbs' ends, with gaps where the light comes through. Birch or
        // dark bark by its own lot.
        const pale = r() < 0.3, crown = 1.3 + 1.3 * r(), tall = 4.2 + 3.2 * r() + 0.08 * t.z, girth = 0.09 + 0.09 * r();
        const toEye = Math.atan2(-t.z, -t.x), barkTone = pale ? birch : bark[r() < 0.5 ? 0 : 1];
        const lean2 = lean + (Math.sign(pathX(t.z) - t.x) || 1) * 0.04 * r();   // trees lean a little over the path
        const stem = (x0, y0s, z0, dx, dz, len, rad, count, dim) => {
          for (let k = 0; k < count; k++) {
            const across = (r() - 0.5) * 0.95, a = toEye + across * Math.PI, s = r(), y = y0s + s * len;
            const nx = Math.cos(a), nz = Math.sin(a), rr = rad * (1 - 0.45 * s) * (1 + 0.5 * Math.exp(-(y - y0) * 4));
            const x = x0 + dx * s * len + nx * rr, z = z0 + dz * s * len + nz * rr;
            const streak = pale ? (vnoise(a * 4, y * 6 + t.z) > 0.72 ? 0.25 : 1) : 0.4 + 0.6 * vnoise(a * 9 + t.z, y * 0.8);
            const moon = 0.2 + 0.8 * Math.pow(Math.max(0, -nx * 0.8 - nz * 0.4), 1.4);
            const got = caught(x, y, z, [nx, 0, nz]);
            put(c, x, y, z, { ink: got > 0.12 && r() < got * 2.2 ? leafLit : barkTone,
              light: clamp((0.08 + 0.5 * moon) * streak * dim * (pale ? 1.25 : 1) + 1.6 * got, 0, 1), size: sized(1.15, z) });
          }
        };
        const seenTall = tall - crown * 0.4, n = Math.round(clamp(2 * girth * seenTall * FOCAL * FOCAL / (t.z * t.z) * 0.3, 160, 1000));
        stem(t.x, y0, t.z, lean2, 0, seenTall, girth, n, 1);
        const limbs = 2 + Math.floor(r() * 2), fork = y0 + seenTall * (0.55 + 0.2 * r());
        t.lobes = [];
        for (let l = 0; l < limbs; l++) {
          const over = Math.sign(pathX(t.z) - t.x) || 1;
          // The limbs fan out toward the path, so the crowns lean over it.
          const a = (over > 0 ? 0 : Math.PI) + (l - (limbs - 1) / 2) * 1.1 + (r() - 0.5) * 0.9;
          const out = crown * (0.4 + 0.5 * r()), up = tall - (fork - y0) - crown * 0.35;
          const fx = t.x + lean2 * (fork - y0), dx = Math.cos(a) * out / up, dz = Math.sin(a) * out * 0.7 / up;
          stem(fx, fork, t.z, dx, dz, up * 0.9, girth * 0.55, Math.round(n * 0.22), 0.6);
          t.lobes.push({ x: fx + Math.cos(a) * out, y: fork + up * 0.9, z: t.z + Math.sin(a) * out * 0.7 });
        }
        t.crown = crown;
        t.top = y0 + tall;
      }
    }
  });

  // ---- the broadleaf crowns ------------------------------------------------------------------------------------------
  g.cloud("crowns", wood, (c) => {
    const r = mulberry(53);
    const broad = stands.filter((t) => t.kind === "broad");
    // Leaves a crown gets: more for a nearer and larger crown, but sparser per square of the window the nearer it is.
    const want = broad.map((t) => t.crown * t.crown * Math.pow(t.z, -0.55));
    const total = want.reduce((s, w) => s + w, 0), budget = 19500;
    broad.forEach((t, i) => {
      const rt = mulberry(t.seed + 7);
      // The crown's lobes: round the limbs' ends and over them, each its own size, a few hanging lower on one side.
      const lobes = [];
      for (const e of t.lobes) {
        const n = 2 + Math.floor(rt() * 3);
        for (let k = 0; k < n; k++) {
          const a = rt() * TAU, d = t.crown * 0.35 * rt();
          lobes.push({ x: e.x + Math.cos(a) * d, y: e.y + (rt() - 0.35) * t.crown * 0.45, z: e.z + Math.sin(a) * d * 0.8,
            rad: t.crown * (0.24 + 0.3 * rt()) });
        }
      }
      const holes = 1.1 + 1.2 * rt(), count = Math.round(want[i] / total * budget), tone = leaf[Math.floor(rt() * 3)];
      let made = 0;
      for (let k = 0; made < count && k < count * 6; k++) {
        const L = lobes[Math.floor(r() * lobes.length)];
        // A point on the lobe's skin, a little within it, more on its upper side.
        let n = unit([r() * 2 - 1, r() * 2 - 1 + 0.35, r() * 2 - 1]);
        const depth = 1 - 0.28 * Math.pow(r(), 1.8);
        const x = L.x + n[0] * L.rad * depth, y = L.y + n[1] * L.rad * depth * 0.85, z = L.z + n[2] * L.rad * depth;
        // Not inside a neighbouring lobe, so the crown is one uneven skin; and through the gaps the dark shows.
        if (lobes.some((o) => o !== L && Math.hypot(x - o.x, (y - o.y) / 0.85, z - o.z) < o.rad * 0.92)) continue;
        if (vnoise3(x * holes, y * holes, z * holes) < 0.38) continue;
        made++;
        const moon = Math.max(0, n[1] * 0.75 - n[0] * 0.45 - n[2] * 0.2);
        const got = caught(x, y, z, n) * 1.4;
        const shade = depth < 0.9 ? 0.55 : 1;
        put(c, x, y, z, { ink: got > 0.1 && r() < got * 2.4 ? leafLit : r() < 0.12 ? leaf[Math.floor(r() * 3)] : tone,
          light: clamp((0.22 + 0.7 * moon) * shade * (0.7 + 0.3 * h2(k, t.z)) + 1.4 * got, 0, 1),
          size: sized(1.5 + 0.5 * r(), z) });
      }
    });
  });

  // ---- the question --------------------------------------------------------------------------------------------------
  // The light at the path's end grows: in whole cells, an upright oval of light round where the end lands, breathing,
  // its heart feeding the wide glow; and more shining points in the light itself, on the wood's camera.
  const [ex, ey] = project(LAMP);
  const END_AT = [Math.floor(ex / CELL), Math.floor(ey / CELL)];
  // The light in cells at `most` of its full strength, `w` and `h` its half-width and half-height in cells.
  const endCells = (f, colour, most, w, h) => {
    const W = Math.ceil(w * 2), H = Math.ceil(h * 2);
    for (let dy = -H; dy <= H; dy++) for (let dx = -W; dx <= W; dx++) {
      const q = (dx * dx) / (w * w) + ((dy + h * 0.2) * (dy + h * 0.2)) / (h * h);
      // Held to nothing well inside the cells it walks, so it ends round and soft, never at the edge of its square.
      const l = most * (0.12 * Math.exp(-q * 2.2) + 0.36 * Math.exp(-q * 0.42)) * (1 - smooth(1.1, 3.2, q));
      const strength = Math.round(clamp(l, 0, 1) * 40) / 40;
      if (strength < 0.03) continue;
      const cell = { ink: colour, strength };
      if (q < 0.08) cell.glow = "wide";
      f.light(END_AT[0] + dx, END_AT[1] + dy, cell);
    }
  };
  g.loop("end-asking", { seconds: 4, every: 2 }, (f, k, t) => {
    const breath = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    endCells(f, ask, 0.6 + 0.4 * breath, 6.75, 12);
  }).when("asking");
  g.cloud("asking-light", { camera, unit: 1 / 1024, sizeAt: 78 }, (c) => {
    const r = mulberry(3), bell = () => Math.sqrt(-2 * Math.log(1 - r())) * Math.cos(TAU * r());
    for (let k = 0; k < 60; k++) {
      c.point(bell() * 0.6, Math.max(0.2, 1.8 + bell() * 0.9), 26.4 + r() * 1.6, { ink: pale, size: 3, light: 0.025, emit: true });
    }
  }).when("asking").emits({ strength: 1.4, reach: "wide" });

  // The urgency, over the question: the light beats once a second, wider and warmer, never under a floor that shows.
  g.loop("end-urgent", { seconds: 1, every: 1 }, (f, k, t) => {
    const beat = 0.5 - 0.5 * Math.cos(TAU * t);
    endCells(f, warm, 0.75 + 0.25 * beat, 6 + 1.5 * beat, 10 + 2 * beat);
  }).when("urgent");
  g.cloud("urgent-light", { camera, unit: 1 / 1024, sizeAt: 78 }, (c) => {
    const r = mulberry(4), bell = () => Math.sqrt(-2 * Math.log(1 - r())) * Math.cos(TAU * r());
    for (let k = 0; k < 60; k++) {
      c.point(bell() * 0.8, Math.max(0.2, 1.7 + bell() * 1.1), 25.8 + r() * 1.6, { ink: warm, size: 3, light: 0.05, emit: true });
    }
  }).when("urgent").emits({ strength: 1.4, reach: "wide" });
  return g.doc();
}

// The tree: a conifer of light on a dark ground, slowly turning, a sample scene of a point cloud. It stands in the strip
// right of the text, its foot on faint rings of snow, and turns once in 40 s under a light from the upper left that
// does not turn with it, so its lit side stays where it is and its far side stays dark. Its boughs droop in tiers, snow
// lies pale on their upper sides, and warm lights hang among them, shining into the glow, which lies on the needles
// about them. When the agent asks, a star of light cells comes on at the tree's top, on the axis it turns about, so it
// stands still while the tree turns under it, and more lights come on among the boughs; when the question is urgent the
// star beats once a second with its rays out and a ring of warm lights glows round the foot.
//
// Drawn anew for the real engine from the level probe's tree, whose calls were the probe's own. World units are metres:
// x to the right, y up, z away from the eye; the tree's foot at the origin, the eye 6.5 m before it. Cells are 3 pt,
// column 0 the canvas's left edge, of which the first OFF columns lie under the text and hold nothing but ink 0.

const TAU = Math.PI * 2;
const CELL = 3, COLS = 80, ROWS = 200, OFF = 48;  // the strip's columns and rows, and the canvas's columns left of it
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
// The theme's own seeded randomness: a small generator from a seed, and a hash of two numbers for value noise.
function mulberry(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const h2 = (a, b) => { const x = Math.sin(a * 127.1 + b * 311.7) * 43758.5453; return x - Math.floor(x); };
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf);
  const a = h2(xi, yi), b = h2(xi + 1, yi), c = h2(xi, yi + 1), d = h2(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
const hex = (rgb) => "#" + rgb.map((c) => clamp(Math.round(c), 0, 255).toString(16).padStart(2, "0")).join("");
const unit = (v) => { const l = Math.hypot(v[0], v[1], v[2]) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };

// ---- the light of the day ------------------------------------------------------------------------------------------
// The ground is dark at every hour: the day shows only as colour, the dark bluer and the needles greener and fresher by
// day, warmer at the golden hour, and the snow and the lights after them. Each ink is one colour a stop.
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "rising", name: "dawn" },
  { elevation: -4, side: "setting", name: "dusk" }, { elevation: 6, side: "setting", name: "gold" },
  { elevation: 12, side: "both", name: "day" },
];
// A colour at night, at the golden hour and by day; dawn and dusk lie between night and the other two.
const byStop = (night, gold, day) => ({
  night, dawn: night.map((v, k) => mix(v, day[k], 0.4)), dusk: night.map((v, k) => mix(v, gold[k], 0.4)), gold, day,
});
const DARK = byStop([4, 6, 11], [16, 12, 12], [16, 26, 38]);
const NEEDLES = [
  byStop([24, 98, 56], [70, 104, 40], [86, 136, 78]),
  byStop([42, 126, 70], [100, 128, 46], [118, 170, 98]),
  byStop([80, 160, 94], [146, 156, 64], [176, 208, 128]),
  byStop([34, 106, 90], [80, 108, 58], [96, 144, 92]),
];
const SNOW = byStop([208, 224, 246], [255, 224, 196], [234, 234, 220]);
const WOOD = byStop([112, 84, 62], [150, 100, 64], [126, 96, 72]);
// The lights: full at night, dimmer by day, when the daylight is on the tree; their hot hearts likewise.
const LAMP = [byStop([255, 196, 102], [255, 204, 118], [150, 128, 92]), byStop([255, 156, 82], [255, 166, 92], [150, 106, 72])];
const HEART = byStop([208, 224, 246], [255, 236, 210], [150, 154, 150]);
const FLOOR = byStop([136, 152, 184], [190, 152, 124], [150, 168, 186]);
const STAR = byStop([255, 230, 170], [255, 228, 170], [255, 236, 190]);

// ---- the tree's body -----------------------------------------------------------------------------------------------
const Y0 = 0.62, Y1 = 4.25;   // where the boughs begin, and the tree's top
// Its radius at a height: a cone a little full in the middle.
const envelope = (y) => { const f = clamp((y - Y0) / (Y1 - Y0), 0, 1); return 0.05 + 1.08 * Math.pow(1 - f, 1.08); };

// ---- the camera ----------------------------------------------------------------------------------------------------
// The eye a little under the middle of the tree, 6.5 m before it, looking a little up; the look lands on the strip's
// middle column, a little under the canvas's middle, so the tree stands in the strip with dark above it. It turns the
// tree once in 40 s about its own trunk.
const EYE = [0, 1.7, -6.5], LOOK = [0, 1.95, 0], FOV = 54, CENTRE = [(OFF + COLS / 2) * CELL, 112 * CELL];
// Where a point of the world lands on the canvas, in points from its top-left, at the authored pose: as the engine
// sees it (a left-handed camera, the focal length from the field of view over the canvas's height).
function project(p) {
  const f = unit(LOOK.map((v, k) => v - EYE[k]));
  const r = unit([f[2], 0, -f[0]]);                       // up × forward, with up [0, 1, 0]
  const u = [f[1] * r[2] - f[2] * r[1], f[2] * r[0] - f[0] * r[2], f[0] * r[1] - f[1] * r[0]];
  const v = p.map((c, k) => c - EYE[k]);
  const depth = v[0] * f[0] + v[1] * f[1] + v[2] * f[2];
  const focal = ROWS * CELL / 2 / Math.tan(FOV / 2 * Math.PI / 180);
  return [CENTRE[0] + (v[0] * r[0] + v[1] * r[1] + v[2] * r[2]) / depth * focal,
    CENTRE[1] - (v[0] * u[0] + v[1] * u[1] + v[2] * u[2]) / depth * focal];
}

// The star: on the tree's axis just over its top, so it stands still as the tree turns. Its cell, and the shape of
// its light in cells round it: five arms of light from a bright heart, the upper arm the longest.
const STAR_AT = (() => { const [x, y] = project([0, Y1 - 0.02, 0]); return [Math.floor(x / CELL), Math.floor(y / CELL)]; })();
// How much of the star's light lies at a cell `dx`, `dy` from its heart, with its arms `reach` cells long: the heart,
// then each arm falling off along it and narrow across it.
function starLight(dx, dy, reach) {
  const d = Math.hypot(dx, dy);
  if (d < 0.5) return 1;
  const a = Math.atan2(-dy, dx);   // up is +, as the cells' rows run down
  let best = 0;
  for (let k = 0; k < 5; k++) {
    const arm = TAU / 4 + k * TAU / 5, along = d * Math.cos(a - arm), across = Math.abs(d * Math.sin(a - arm));
    const length = reach * (k === 0 ? 1.25 : 1);
    if (along <= 0) continue;
    best = Math.max(best, (1 - along / length) * Math.exp(-across * across / 0.35));
  }
  return clamp(Math.max(best, Math.exp(-d * d / 1.2)), 0, 1);
}

function generate() {
  const g = cozy.glyphs({
    name: "tree", title: "Tree", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS + OFF, rows: ROWS, anchor: "top" },
  });
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));
  const ink = (colour) => g.ink(STOPS.map((s) => hex(colour[s.name])));
  ink(DARK);  // ink 0: the dark the tree stands in
  // The glow: near for the lights in the boughs, which it lays on the needles about them; wide for the star.
  g.glow({ near: { reach: 9, gain: 3 }, wide: { reach: 40, gain: 4 }, haze: 0.25 });

  const needle = NEEDLES.map(ink), snow = ink(SNOW), wood = ink(WOOD), lamp = LAMP.map(ink), floor = ink(FLOOR), heart = ink(HEART);
  const star = ink(STAR);

  const camera = g.camera({ eye: EYE, look: LOOK, fov: FOV, centre: CENTRE, motion: { turn: { period: 40 } } });
  // Lit low from the left and a little from before; what faces away from the light keeps little, what faces away
  // from the eye little more, and the glow lies on the needles by a third.
  const look = { camera, unit: 1 / 2048, sizeAt: 6.5, fog: [5, 9], light: [-0.9, 0.25, -0.35], ambient: 0.04, back: 0.12 };
  // A light's halo is a cloud of its own that keeps nothing turned away from the eye, so a light on the far side
  // of the tree is only its small dim heart, which keeps what the needles keep.
  const halos = Object.assign({}, look, { back: 0 });

  // A warm light hanging on a bough: its halo in one cloud, its hot heart in another, both shining.
  const halo = (c, p) => c.point(p.x, p.y, p.z, { ink: p.warm, light: 1, emit: true, size: p.size, normal: p.out });
  const core = (c, p) => c.point(p.x, p.y, p.z, { ink: heart, light: 0.9, emit: true, size: p.size * 0.34, normal: p.out });
  // The tree's lights, on the tips of boughs all round and up the tree, and the question's, between them.
  const LIGHTS = (() => {
    const r = mulberry(11), out = [];
    for (let k = 0; k < 26; k++) {
      const f = (k + 0.5) / 26, y = Y0 + 0.15 + (Y1 - Y0 - 0.5) * Math.pow(f, 0.85), a = k * 2.399963 + 0.4 * r();
      const rad = envelope(y) * (0.8 + 0.16 * r());
      out.push({ x: Math.cos(a) * rad, y: y - 0.22 * rad * rad, z: Math.sin(a) * rad, warm: lamp[k % 4 === 3 ? 1 : 0], size: 4.4,
        out: [Math.cos(a), 0.2, Math.sin(a)] });
    }
    return out;
  })();
  const ASKED = [];
  for (let k = 0; k < 16; k++) {
    const y = Y0 + 0.3 + (Y1 - Y0 - 0.6) * (k + 0.5) / 16, a = k * 2.399963 + 1.2, rad = envelope(y) * 0.86;
    ASKED.push({ x: Math.cos(a) * rad, y: y - 0.2 * rad * rad, z: Math.sin(a) * rad, warm: lamp[0], size: 3.8,
      out: [Math.cos(a), 0.2, Math.sin(a)] });
  }
  g.cloud("lights", halos, (c) => { for (const p of LIGHTS) halo(c, p); }).emits({ strength: 1.6, reach: "near" });

  g.cloud("tree", Object.assign({ lit: 0.35 }, look), (c) => {
    const r = mulberry(7);
    const gauss = () => Math.sqrt(-2 * Math.log(1 - r())) * Math.cos(TAU * r());

    // The lights' hearts.
    for (const p of LIGHTS) core(c, p);

    // The boughs: tiers up the trunk, each a whorl of fronds that droop; a frond is a spine with twigs both ways, its
    // needles thick toward the tip and thin and shaded toward the trunk, where the light of the tree hardly reaches.
    // The lowest tier is drawn in near the next one's width: at full width it read as a ledge on the ground.
    const tiers = 20;
    for (let i = 0; i < tiers; i++) {
      const f = i / (tiers - 1), y0 = Y0 + (Y1 - Y0 - 0.14) * Math.pow(f, 0.9);
      const R = envelope(y0) * (i === 0 ? 0.86 : i % 2 ? 0.84 : 1.0), boughs = Math.round(5 + 7 * (1 - f));
      for (let b = 0; b < boughs; b++) {
        const a = TAU * b / boughs + i * 0.618 * TAU + 0.14 * gauss(), L = R * (0.74 + 0.34 * r());
        const y = y0 + 0.05 * gauss();
        const d = [Math.cos(a), 0, Math.sin(a)], side = [-Math.sin(a), 0, Math.cos(a)];
        const count = Math.round((22 + 205 * L) * (1 + 1.6 * smooth(0.4, 1, f))), tone0 = needle[Math.floor(r() * 4)];
        const lift = 0.02 + 0.34 * f * f, droop = 0.27, snowy = r() * (0.4 + 0.6 * f);
        // Twigs along the spine, closer on the short boughs near the top so they read as one bough, not dashes.
        const twig = 0.065 * (1 - 0.55 * f);
        for (let k = 0; k < count; k++) {
          const root = Math.min(1, Math.round(Math.pow(r(), 0.62) * L / twig) * twig / L);
          const wide = L * 0.6 * (0.22 + root) * (1.06 - root), u = Math.pow(r(), 0.8), sgn = r() < 0.5 ? -1 : 1;
          const along = root * L + u * wide * 0.6, lateral = sgn * u * wide + 0.008 * gauss();
          const x = d[0] * along + side[0] * lateral, z = d[2] * along + side[2] * lateral;
          const yy = y + lift * along - droop * along * along - 0.22 * u * wide + (0.012 + 0.012 * f) * gauss();
          if (yy < 0.16) continue;
          const s = clamp(along / L, 0, 1);
          const nrm = unit([d[0] * 0.6 + side[0] * sgn * 0.35 * u + 0.22 * gauss(), 0.38 + 0.2 * gauss(),
            d[2] * 0.6 + side[2] * sgn * 0.35 * u + 0.22 * gauss()]);
          const inner = 0.2 + 0.8 * Math.pow(s, 1.5), tone = inner * (0.74 + 0.3 * r());
          // Snow lies in caps on the upper side, out along the bough.
          if (u < 0.6 && r() < snowy * smooth(0.4, 0.95, s) * 0.7) {
            c.point(x, yy + 0.02, z, { ink: snow, light: clamp(0.62 + 0.3 * r(), 0, 1), size: 1.6,
              normal: [nrm[0] * 0.3, 1, nrm[2] * 0.3] });
          } else {
            c.point(x, yy, z, { ink: s > 0.75 && r() < 0.45 ? needle[2] : tone0, light: clamp(tone, 0, 1),
              size: 1.0 + 0.45 * s, normal: nrm });
          }
        }
      }
    }

    // The trunk, seen under the lowest boughs and thinly inside them.
    for (let k = 0; k < 520; k++) {
      const y = Math.pow(r(), 1.8) * Y1 * 0.8, a = r() * TAU, rad = 0.12 * (1 - y / Y1) + 0.02;
      c.point(Math.cos(a) * rad, y, Math.sin(a) * rad, { ink: wood, light: y < Y0 ? 0.9 : 0.35, size: y < Y0 ? 1.6 : 1.2,
        normal: [Math.cos(a), 0, Math.sin(a)] });
    }
  }).emits({ strength: 1.6, reach: "near" });

  // The ground, a cloud of its own on the tree's camera: rings of snow round the foot, dim, darker under the boughs,
  // drifting in places and fading outward well before the strip's edges, so nothing of it reaches under the text.
  g.cloud("ground", look, (c) => {
    const r = mulberry(13);
    for (let rad = 0.2; rad < 2.3; rad += 0.085) {
      const n = Math.round(TAU * rad / 0.062), phase = r() * TAU;
      for (let k = 0; k < n; k++) {
        const a = phase + TAU * k / n, x = Math.cos(a) * rad, z = Math.sin(a) * rad;
        const under = 0.5 + 0.5 * smooth(0.3, 1.1, rad), fade = 1 - smooth(1.15, 2.25, rad);
        const drift = 0.55 + 0.45 * vnoise(x * 2.2 + 5, z * 2.2);
        const light = under * fade * drift;
        if (light < 0.03) continue;
        c.point(x, 0.03 * vnoise(x * 3, z * 3), z, { ink: floor, light, size: 1.05, normal: [0, 1, 0] });
      }
    }
  });

  // The question: more lights come on among the boughs, between the others, on the tree's own camera: their halos,
  // and their hearts.
  g.cloud("asking-lights", halos, (c) => { for (const p of ASKED) halo(c, p); })
    .when("asking").emits({ strength: 1.6, reach: "near" });
  g.cloud("asking-hearts", look, (c) => { for (const p of ASKED) core(c, p); })
    .when("asking").emits({ strength: 1.6, reach: "near" });

  // The star at the top, which shows the question in whole cells: light laid on the dark, its heart feeding the wide
  // glow, its five arms falling off along their length, and round it a soft halo laid on the sky, `halo` its strength
  // at the heart and `spread` its width in cells.
  const starCells = (f, most, reach, halo, spread) => {
    const R = Math.ceil(Math.max(reach * 1.25, spread * 2)) + 1;
    for (let dy = -R; dy <= R; dy++) for (let dx = -R; dx <= R; dx++) {
      const l = starLight(dx, dy, reach) * most;
      const h = halo * most * Math.exp(-(dx * dx + dy * dy) / (spread * spread));
      const strength = Math.round(clamp(l + h, 0, 1) * 40) / 40;
      if (strength < 0.03) continue;
      const cell = { ink: star, strength };
      if (l > 0.6) cell.glow = "wide";
      f.light(STAR_AT[0] + dx, STAR_AT[1] + dy, cell);
    }
  };
  g.loop("star", { seconds: 4, every: 2 }, (f, k, t) => {
    const breath = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    starCells(f, 0.8 + 0.2 * breath, 5, 0.42, 3.4);
  }).when("asking");

  // The urgency, over the question: the star beats once a second with its arms reaching out, never under a floor that
  // already shows, and a ring of warm lights glows round the foot.
  g.loop("star-urgent", { seconds: 1, every: 1 }, (f, k, t) => {
    const beat = 0.5 - 0.5 * Math.cos(TAU * t);
    starCells(f, 0.85 + 0.15 * beat, 8 + 2 * beat, 0.5 + 0.1 * beat, 5);
  }).when("urgent");
  g.cloud("urgent-ring", Object.assign({ lit: 0 }, look), (c) => {
    for (let k = 0; k < 28; k++) {
      const a = TAU * k / 28;
      // Each faces outward, so the far half of the ring, turned from the eye, is held down and it lies round the foot.
      c.point(Math.cos(a) * 0.9, 0.08, Math.sin(a) * 0.9, { ink: lamp[1], size: 3, light: 1, emit: true, normal: [Math.cos(a), 0, Math.sin(a)] });
    }
  }).when("urgent").emits({ strength: 1.6, reach: "near" });
  return g.doc();
}

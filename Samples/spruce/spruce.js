// The spruce: a conifer of points turning once in 40 s under a light that does not turn, gathered into letters of
// 4 × 6 pt, a sample scene of a cloud in characters. Each cell shows the character its nearest point's light has on a
// ramp from a space to "@", so the tree's lit side, to the upper left, is written in full letters and its shaded side
// in sparse ones, and a cell whose nearest point lies in the dark is empty yet hides what is behind it. Its boughs hang
// in seven deep tiers drooping at their tips, with snow on their upper sides; warm lights lie on the boughs, shining
// into the near glow, which lies on the letters about them; and its foot stands in a mound of snow between two
// drifts, their crests written in low strokes picked by the shape of the light they catch and their bodies a faint
// pale ground with specks, the tree's shadow over them to the right. When the agent asks, a star of strokes comes out
// at the tree's top, on the axis it turns about, so it stands still while the tree turns under it, and breathes; when
// the question is urgent the star burns red and beats once a second with its rays reaching out.
//
// Drawn anew as a scene of letters, not the step-2 tree with a switch: a cell takes one point, so the points are laid
// on the boughs' outer shell, about three a cell on the near side at density 1 (a cloud is the same in every density),
// and their own light, the cloud's light and the ramp's gain are chosen so the ramp's whole length is used. World units
// are metres: x to the right, y up, z away from the eye; the tree's foot at the origin, the eye 10 m before it. Units
// on the canvas are points of the strip: x from the strip's left edge (240 pt left of the window's right edge), y down
// from the core's top; the canvas reaches 40 pt left of the strip and 60 pt over the core, and is anchored at the
// bottom.

const TAU = Math.PI * 2;
const CW = 4, CH = 6, COLS = 70, ROWS = 110;           // density 1's cell and canvas
const OFFX = COLS * CW - 240, OFFY = ROWS * CH - 600;  // the canvas's points left of the strip and over the core
const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const mix = (a, b, t) => a + (b - a) * t;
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

// The theme's characters: the cloud's ramp, from a space to the fullest, then the snow's low strokes and the star's
// rays. No letter and no digit, which would read as words beside the terminal's text.
const RAMP = " .:-=+*#%@";
// The snow's crest is written in low strokes, its body in specks.
const SNOW_EDGE = " ._,-~'`", SNOW_BODY = " .,:'`";
const CHARS = RAMP + "_,'`~|/\\";

// ---- the light of the day ------------------------------------------------------------------------------------------
// The ground is dark at every hour: the day shows only in the letters' colours, the needles greener and fresher by day
// and warmer at the golden hour, the snow after them. Each ink is one colour a stop.
const STOPS = [
  { elevation: -12, side: "both", name: "night" }, { elevation: -4, side: "rising", name: "dawn" },
  { elevation: -4, side: "setting", name: "dusk" }, { elevation: 6, side: "setting", name: "gold" },
  { elevation: 12, side: "both", name: "day" },
];
// A colour at night, at the golden hour and by day; dawn and dusk lie between night and the other two.
const byStop = (night, gold, day) => ({
  night, dawn: night.map((v, k) => mix(v, day[k], 0.4)), dusk: night.map((v, k) => mix(v, gold[k], 0.4)), gold, day,
});
const DARK = byStop([4, 6, 10], [10, 8, 10], [8, 12, 18]);
// The needles, three greens a bough takes one of; the snow on them; the trunk.
const NEEDLES = [
  byStop([120, 200, 140], [176, 196, 110], [140, 214, 140]),
  byStop([96, 186, 150], [160, 186, 120], [118, 204, 150]),
  byStop([140, 214, 130], [196, 204, 104], [162, 226, 128]),
];
const SNOW = byStop([226, 236, 255], [255, 230, 204], [244, 248, 250]);
const WOOD = byStop([170, 120, 84], [204, 136, 86], [176, 130, 96]);
// The lights in the boughs, full at night, dimmer by day.
const LAMPS = [byStop([255, 196, 110], [255, 208, 140], [178, 160, 124]), byStop([255, 150, 84], [255, 170, 110], [176, 140, 112])];
// The snow on the ground, drawn twice, since a letter's ground is a share of its own ink in sevenths and so the share
// that matches a dim body (a seventh) cannot match a pale one. In the dark, one hue a stop: the body a ground of 7 to
// 11 % of it, about three times the dark beside it, a speck seven times its body's ground, so its own ground (a seventh
// of its ink) is the body's exactly, the crest's strokes 75 to 100 % of the hue on a seventh, a rim a little lighter
// than the body. In the light, a pale blue-white, the lightest thing in the scene: the body 50 to 60 % of it, a speck
// 1.4 times its body's ground on five sevenths of its ink, and the crest's strokes 92 to 100 % of it on six sevenths,
// so the rim stands whiter than the body under it.
const SNOW_HUE = byStop([214, 226, 255], [255, 228, 200], [236, 242, 250]);
const SNOW_DAY_HUE = { night: [70, 76, 96], dawn: [84, 90, 110], dusk: [84, 86, 104], gold: [255, 226, 200], day: [236, 244, 255] };
const scaled = (c, v) => ({ night: c.night.map((x) => x * v), dawn: c.dawn.map((x) => x * v), dusk: c.dusk.map((x) => x * v),
  gold: c.gold.map((x) => x * v), day: c.day.map((x) => x * v) });
const SNOW_STEPS = 6, BODY_STEPS = 8;
const SNOW_LOOKS = [
  { when: "dark", hue: SNOW_HUE, body: (k) => 0.07 + 0.04 * k / (BODY_STEPS - 1), speck: 7, crest: [0.75, 1], ground: 1 / 7, rim: 1 / 7 },
  { when: "!dark", hue: SNOW_DAY_HUE, body: (k) => 0.5 + 0.1 * k / (BODY_STEPS - 1), speck: 1.4, crest: [0.92, 1], ground: 5 / 7, rim: 6 / 7 },
];
// The star: gold, its heart nearly white; urgent, red and its heart orange.
const STAR = byStop([255, 214, 120], [255, 214, 130], [255, 222, 150]);
const STAR_HEART = byStop([255, 246, 214], [255, 244, 214], [255, 246, 222]);
const STAR_DIM = byStop([170, 132, 70], [170, 134, 76], [180, 148, 96]);
const URGENT_DIM = byStop([170, 50, 36], [170, 54, 40], [176, 62, 48]);
const URGENT = byStop([255, 70, 46], [255, 76, 50], [255, 84, 60]);
const URGENT_HEART = byStop([255, 170, 90], [255, 176, 100], [255, 184, 110]);

// ---- the camera ----------------------------------------------------------------------------------------------------
// The eye 10 m before the tree, a little under its middle, looking a little up; the tree's foot lands at the core's
// 548th point and its top near the 120th, its axis on the strip's middle. It turns the tree once in 40 s about its
// trunk, counter-clockwise seen from above, and the light, from the upper left and a little before the tree, stays.
const EYE = [0, 1.9, -10], LOOK = [0, 2.15, 0], FOV = 38;
const CENTRE = [OFFX + 122, OFFY + 342];
const LIGHT = [-0.55, 0.6, -0.58];
const L = unit(LIGHT);
const FOCAL = ROWS * CH / 2 / Math.tan(FOV / 2 * Math.PI / 180);
const FORWARD = unit(LOOK.map((v, k) => v - EYE[k]));
const RIGHT = unit([FORWARD[2], 0, -FORWARD[0]]);
const UP = [FORWARD[1] * RIGHT[2] - FORWARD[2] * RIGHT[1], FORWARD[2] * RIGHT[0] - FORWARD[0] * RIGHT[2],
  FORWARD[0] * RIGHT[1] - FORWARD[1] * RIGHT[0]];
// Where a point of the world lands on the canvas, in points from its top-left, at the authored pose, as the engine sees
// it (a left-handed camera, the focal length from the field of view over the canvas's height).
function project(p) {
  const v = p.map((c, k) => c - EYE[k]);
  const depth = v[0] * FORWARD[0] + v[1] * FORWARD[1] + v[2] * FORWARD[2];
  return [CENTRE[0] + (v[0] * RIGHT[0] + v[1] * RIGHT[1] + v[2] * RIGHT[2]) / depth * FOCAL,
    CENTRE[1] - (v[0] * UP[0] + v[1] * UP[1] + v[2] * UP[2]) / depth * FOCAL];
}
// ---- the tree's body -----------------------------------------------------------------------------------------------
// Seven deep tiers of boughs up a trunk, each a whorl whose upper side sags from the trunk out to a drooping skirt, the
// next one's skirt hanging over its inner part, as a spruce's whorls do; a short spire over the last. A tier's boughs
// stand out as lobes round it, the notches between them deep enough that the tier under shows through. A tier is
// {f, edge, radius, rise, boughs, phase}: its skirt's height, how far it reaches, how much higher it meets the trunk.
const TOP = 4.3, TIERS = 7, TOTAL = 9000;
const tier = (k) => {
  const f = k / (TIERS - 1);
  return { f, edge: 0.45 + 3.2 * Math.pow(f, 0.95), radius: 0.18 + 0.82 * Math.pow(1 - f, 1.0),
    rise: 0.95 - 0.35 * f, boughs: Math.round(8 + 5 * (1 - f)), phase: h2(k, 3.1) * TAU };
};
const TIER = Array.from({ length: TIERS }, (_, k) => tier(k));
// How far a tier reaches out at angle a, as a share of its radius: its boughs' lobes, a little noise between them.
const lobe = (t, a) => Math.pow(0.5 + 0.5 * Math.cos(t.boughs * (a - t.phase)), 1.6);
const reach = (t, a, k) => 0.8 + 0.28 * lobe(t, a) + 0.12 * (vnoise(a * 2.3 + k * 7.1, k * 1.7) - 0.5);
// The height of a tier's upper side at q, the share of the way from the trunk (0) out to its tip (1).
const upper = (t, q, a) => t.edge + t.rise * Math.pow(1 - q, 1.3)
  - (a === undefined ? 0 : q * q * (0.17 * lobe(t, a) + 0.08 * (h2(Math.round(t.boughs * (a - t.phase) / TAU), t.edge) - 0.5)));
// The tree's outline at a height, for the shadow it casts on the snow.
const envelope = (y) => y < 0.4 || y > TOP ? 0.06 : 0.08 + 0.9 * Math.pow(clamp(1 - (y - 0.4) / (TOP - 0.4), 0, 1), 1.05);

// The tree's points: the boughs' needles and snow, the trunk, and the warm lights apart. A point is {x, y, z, normal,
// kind, light}: kind 0..2 a green, 3 snow, 4 the trunk, 5..6 a light. A cloud is written once for every density, so
// the same points, about 9 470, serve both grids: about three a cell on the tree's near side at density 1 and one and
// a half at 1.5. Most lie on a tier's outer part, which shows; fewer inside, seen only through the notches. Their light
// is their own and smooth round the tree, so a cell whose nearest point changes as the tree turns mostly keeps its
// letter: the lit side is the light's, and a tier's inner part, under the next one's skirt, is shaded.
function treePoints() {
  const r = mulberry(29);
  const points = [];
  const weights = TIER.map((t) => Math.pow(t.radius, 1.15));
  const sum = weights.reduce((a, b) => a + b, 0);
  TIER.forEach((t, k) => {
    const next = TIER[k + 1];
    const n = Math.round(TOTAL * weights[k] / sum);
    for (let i = 0; i < n; i++) {
      const a = r() * TAU, ca = Math.cos(a), sa = Math.sin(a), out = reach(t, a, k);
      // Out along the bough: mostly its outer half, a sixth anywhere.
      const q = r() < 0.17 ? 0.15 + 0.85 * r() : 1 - 0.55 * Math.pow(r(), 1.4);
      const rad = t.radius * out * q;
      // Under the next tier's skirt the light hardly reaches.
      const under = next ? 1 - 0.45 * (1 - smooth(0.7, 1.08, rad / (next.radius * reach(next, a, k + 1)))) : 1;
      const tip = 0.9 + 0.1 * lobe(t, a);
      if (r() < 0.13 && q > 0.72) {
        // The skirt's underside, a dark lip under the tier, seen where the tier stands over the eye.
        const y = upper(t, q, a) - 0.05 - 0.18 * (1 - q);
        points.push({ x: ca * rad, y, z: sa * rad, normal: [0.45 * ca, -0.9, 0.45 * sa], kind: Math.floor(h2(k, 9) * 3), light: 0.55 });
        continue;
      }
      const y = upper(t, q, a);
      // Snow lies in patches on the boughs' outer part where the sky is open over it.
      const patch = vnoise(a * t.boughs / 2.4 + k * 3.7, q * 3 + k);
      if (q > 0.5 && q < 0.97 && under > 0.9 && patch > (k < 2 ? 0.5 : 0.6 - 0.06 * t.f)) {
        points.push({ x: ca * rad, y: y + 0.02, z: sa * rad, normal: [0.3 * ca, 1, 0.3 * sa], kind: 3, light: 0.98 });
        continue;
      }
      const bough = Math.round(t.boughs * (a - t.phase) / TAU);
      const kind = Math.floor(h2(bough + 13 * k, k) * 3);
      points.push({ x: ca * rad, y, z: sa * rad, normal: [ca, 0.5 + 0.4 * (1 - q), sa], kind, light: clamp(under * tip, 0, 1) });
    }
  });
  // The spire over the last tier.
  const last = TIER[TIERS - 1], spireFrom = upper(last, 0.3);
  for (let i = 0; i < 110; i++) {
    const s = r(), a = r() * TAU, y = spireFrom + (TOP - spireFrom) * s, rad = 0.06 * (1 - s) + 0.012;
    points.push({ x: Math.cos(a) * rad, y, z: Math.sin(a) * rad, normal: [Math.cos(a), 0.5, Math.sin(a)], kind: 0, light: 0.95 });
  }
  // The trunk, seen under the lowest tier.
  for (let i = 0; i < 360; i++) {
    const y = 0.12 + r() * 0.68, a = r() * TAU, rad = 0.1 - 0.02 * y;
    points.push({ x: Math.cos(a) * rad, y, z: Math.sin(a) * rad, normal: [Math.cos(a), 0, Math.sin(a)], kind: 4,
      light: 0.5 + 0.4 * smooth(0, 0.3, 0.45 - y) });
  }
  return points;
}

// The warm lights, on the upper side of boughs all round and up the tree, a little in from the tips, so none stands
// outside the outline at the flanks, and lying a little over the needles, so each wins its cell where it faces the
// eye: {x, y, z, normal, kind 5 or 6}.
// A light's normal is turned LEAD ahead of where it hangs, so it faces the eye most on the lit left and has gone dark
// before it comes round the shaded right flank, where no lit needles stand about it.
const LEAD = Math.PI / 6;
const LIGHTS = (() => {
  const out = [];
  for (let k = 0; k < TIERS - 1; k++) {
    const t = TIER[k], count = k < 3 ? 4 : k < 5 ? 3 : 2;
    for (let i = 0; i < count; i++) {
      const b = Math.floor(h2(k, i + 5) * t.boughs) + i * Math.floor(t.boughs / count);
      const a = t.phase + TAU * b / t.boughs, q = 0.8;
      const rad = t.radius * reach(t, a, k) * q;
      out.push({ x: Math.cos(a) * rad, y: upper(t, q, a) + 0.035, z: Math.sin(a) * rad, normal: [Math.cos(a + LEAD), 0.2, Math.sin(a + LEAD)],
        kind: (k + i) % 3 === 2 ? 6 : 5 });
    }
  }
  return out;
})();

// ---- the snow on the ground ----------------------------------------------------------------------------------------
// The snow is drawn on the canvas, in strip points: a mound under the trunk that the tree stands in, drifts either
// side of it, and the ground before it down to the window's foot, its top ragged and its ends ragged short of the
// strip's edges. The tree's foot, where its axis meets the ground, in strip points.
const FOOT = (() => { const [x, y] = project([0, 0, 0]); return [x - OFFX, y - OFFY]; })();
// How high the snow stands over the foot's row at x: the mound, a drift each side, and a small unevenness.
const mound = (x) => 15 * Math.exp(-(((x - FOOT[0]) / 34) ** 2)) + 7 * Math.exp(-(((x - FOOT[0] + 58) / 26) ** 2))
  + 5 * Math.exp(-(((x - FOOT[0] - 52) / 22) ** 2)) + 4 * (vnoise(x / 11, 2.5) - 0.5);
const snowTop = (x) => FOOT[1] - mound(x);
// How far the snow reaches each side of the axis at a depth under its top: wider toward the window's foot, ragged,
// and never nearer than 26 pt to the strip's edges.
const snowHalf = (y, side) => Math.min(side < 0 ? FOOT[0] - 26 : 214 - FOOT[0],
  50 + 2.4 * Math.max(0, y - FOOT[1] + 14)) - 12 * vnoise(y / 6.5, side * 3.1 + 7);
// The light the snow catches at a point of the strip, 0...1, or -1 off the snow: its crest catches the light where the
// mound turns to it (the left), less in the tree's shadow to the right; its body is pale, faint in the dark and the
// lightest thing in the scene by day, with specks of light that grow sparser toward its ends and the window's foot.
function snowAt(x, y) {
  const top = snowTop(x), d = x - FOOT[0];
  if (y < top || Math.abs(d) > snowHalf(y, Math.sign(d) || 1)) return -1;
  const slope = (mound(x + 2) - mound(x - 2)) / 4;
  const shade = 1 - 0.45 * smooth(4, 30, d) * (1 - smooth(60, 100, d));
  const crestLight = (0.62 + 0.5 * clamp(slope, -0.6, 0.6)) * shade;
  const under = y - top;
  if (under < 3) return clamp(crestLight * (0.7 + 0.3 * vnoise(x / 3.5, 9.1)), 0.45, 1) + 2;
  // A speck: one small patch in about fourteen, a point and a half across and high, fewer away from the mound.
  const fewer = (1 - smooth(0.6, 1, Math.abs(d) / snowHalf(y, Math.sign(d) || 1))) * (1 - 0.5 * smooth(0, 50, under));
  return h2(Math.floor(x / 1.4) + 0.5, Math.floor(y / 1.6) + 0.5) > 1 - 0.07 * fewer ? 1 : 0;
}

function generate() {
  const g = cozy.glyphs({
    name: "spruce", title: "Spruce", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "bottom", cell: [CW, CH], densities: [1, 1.5] },
    chars: CHARS,
  });
  g.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));
  // The near reach for the lights in the boughs, which lies on the letters about them; the wide one for the star.
  g.glow({ near: { reach: 9, gain: 3 }, wide: { reach: 40, gain: 4 }, haze: 0.2 });

  // ---- the inks, every one made before anything is drawn, in one order, so each density's file holds the same ----
  const ink = (colour) => g.ink(STOPS.map((s) => hex(colour[s.name])));
  ink(DARK);  // ink 0: the dark the tree stands in
  const needle = NEEDLES.map(ink), snow = ink(SNOW), wood = ink(WOOD), lamp = LAMPS.map(ink);
  const snowSets = SNOW_LOOKS.map((look) => ({
    when: look.when, ground: look.ground, rim: look.rim,
    crest: Array.from({ length: SNOW_STEPS }, (_, k) => ink(scaled(look.hue, mix(look.crest[0], look.crest[1], k / (SNOW_STEPS - 1))))),
    body: Array.from({ length: BODY_STEPS }, (_, k) => ink(scaled(look.hue, look.body(k)))),
    speck: Array.from({ length: BODY_STEPS }, (_, k) => ink(scaled(look.hue, look.speck * look.body(k)))),
  }));
  const star = ink(STAR), starHeart = ink(STAR_HEART), starDim = ink(STAR_DIM);
  const urgent = ink(URGENT), urgentDim = ink(URGENT_DIM), urgentHeart = ink(URGENT_HEART);
  const inkOf = [needle[0], needle[1], needle[2], snow, wood, lamp[0], lamp[1]];

  // The grid of this density: a cell's sides in points.
  const cw = g.cell.width, ch = g.cell.height;

  // ---- the snow on the ground: a still under the tree, one for the dark and one for the light. Every cell of it is a
  // put: its body a space on its ground, its crest and specks the stroke nearest the shape of their light; no row holds
  // one stroke for more than five cells, the sixth taking the next nearest ----
  const drawSnow = (set) => (f) => {
    for (let j = 0; j < g.rows; j++) {
      let last = null, run = 0;
      for (let i = 0; i < g.columns; i++) {
        const x0 = i * cw - OFFX, y0 = j * ch - OFFY;
        const middle = snowAt(x0 + cw / 2, y0 + ch / 2);
        const samples = [];
        for (let b = 0; b < 6; b++) samples.push(snowAt(x0 + (b % 2 + 0.5) * cw / 2, y0 + (Math.floor(b / 2) + 0.5) * ch / 3));
        if (middle < 0 && Math.max(...samples) < 0) { last = null; run = 0; continue; }
        // A crest's samples come back over 2: the cell is written in the crest's strokes.
        const edge = samples.some((v) => v < 0 || v > 1.5);
        const light = samples.map((v) => clamp(v > 1.5 ? v - 2 : v, 0, 1)), most = Math.max(...light);
        const among = edge ? SNOW_EDGE : SNOW_BODY;
        let char = most < 0.1 ? " " : g.chars.nearest(light, { among });
        if (char !== " " && char === last && run >= 5) {
          char = g.chars.nearest(light, { among: Array.from(among).filter((c) => c !== last).join("") });
        }
        run = char === last ? run + 1 : 1;
        last = char;
        const away = 0.5 * (Math.abs(x0 + cw / 2 - FOOT[0]) / 110 + Math.max(0, y0 - FOOT[1]) / 90);
        const level = clamp(Math.round((1 - away) * (BODY_STEPS - 1)), 0, BODY_STEPS - 1);
        if (char === " ") { f.put(i, j, { mark: "char", char, ink: set.body[level], ground: 1 }); continue; }
        if (!edge) { f.put(i, j, { mark: "char", char, ink: set.speck[level], ground: set.ground }); continue; }
        const step = clamp(Math.round(most * SNOW_STEPS) - 1, 0, SNOW_STEPS - 1);
        f.put(i, j, { mark: "char", char, ink: set.crest[step], ground: set.rim });
      }
    }
  };
  g.still("snow", drawSnow(snowSets[0])).when("dark");
  g.still("snow-day", drawSnow(snowSets[1])).when("!dark");

  // ---- the tree: one cloud of needles, snow and trunk, and the lights in a cloud of their own ----
  const camera = g.camera({ eye: EYE, look: LOOK, fov: FOV, centre: CENTRE, motion: { turn: { period: 40 } } });
  // The ramp: a dark point empty, the lit side full; the gain takes the brightest lit needles to the last letters.
  const chars = { among: RAMP, gain: 1.04, dim: 0.22 };
  // Lit from the upper left and a little before; what faces away from the light keeps a little, enough for a sparse
  // letter; what faces away from the eye, seen through a notch, keeps half.
  const look = { camera, unit: 1 / 2048, sizeAt: 10, fog: [8.6, 14], light: LIGHT, ambient: 0.16, back: 0.5, chars };
  g.cloud("tree", look, (c) => {
    for (const p of treePoints()) {
      c.point(p.x, p.y, p.z, { ink: inkOf[p.kind], light: p.light, size: 1, normal: p.normal });
    }
  });
  // A light keeps nothing turned from the eye, so one on the far side neither shows nor feeds the glow.
  g.cloud("lights", Object.assign({}, look, { back: 0 }), (c) => {
    for (const p of LIGHTS) c.point(p.x, p.y, p.z, { ink: inkOf[p.kind], light: 0.66, size: 3, normal: p.normal, emit: true });
  }).emits({ strength: 2.2, reach: "near" });

  // ---- the question: a star of strokes at the tree's top, on its axis, so it stands still as the tree turns ----
  const [topX, topY] = project([0, TOP + 0.16, 0]);
  const HI = Math.floor(topX / cw), HJ = Math.floor(topY / ch);
  // Its rays, in points from the heart: up and down by rows, across by columns, the diagonals each a stroke a cell;
  // `reach` the rays' length in points, the up one the longest.
  function starCells(reach) {
    const cells = [];
    const rows = (len) => Math.max(1, Math.round(len / ch)), cols = (len) => Math.max(1, Math.round(len / cw));
    for (let k = 1; k <= rows(reach * 1.25); k++) cells.push([0, -k, "|", k / rows(reach * 1.25)]);
    for (let k = 1; k <= rows(reach * 0.75); k++) cells.push([0, k, "|", k / rows(reach * 0.75)]);
    for (let k = 1; k <= cols(reach); k++) { cells.push([-k, 0, "-", k / cols(reach)]); cells.push([k, 0, "-", k / cols(reach)]); }
    const diag = Math.max(1, Math.round(reach * 0.5 / Math.hypot(cw, ch)));
    for (let k = 1; k <= diag; k++) {
      const far = k / (diag + 0.5);
      cells.push([k, -k, "/", far], [-k, k, "/", far], [-k, -k, "\\", far], [k, k, "\\", far]);
    }
    return cells;
  }
  // The star at `grow` 0...1 of its size, `heat` 0 gold to 1 red, with a halo laid on the dark `halo` strong.
  function drawStar(f, grow, heat, halo) {
    if (grow <= 0) return;
    const reach = 26 * grow * (1 + 0.5 * heat);
    const spread = (12 + 10 * heat) * grow, R = Math.ceil(spread * 2.2 / Math.min(cw, ch)) + 1;
    const rays = new Map(starCells(reach).map(([dx, dy, char, far]) => [dx + "," + dy, { char, far }]));
    for (let dy = -R; dy <= R; dy++) for (let dx = -R; dx <= R; dx++) {
      const i = HI + dx, j = HJ + dy, key = dx + "," + dy;
      const d = Math.hypot(dx * cw, dy * ch);
      if (dx === 0 && dy === 0) {
        f.put(i, j, { mark: "char", char: "*", ink: heat > 0.5 ? urgentHeart : starHeart, ground: 3 / 7, emit: true });
        continue;
      }
      const ray = rays.get(key);
      if (ray !== undefined) {
        // A ray's far end fades into the halo rather than stopping in a box: its outer letters dimmer.
        const end = ray.far > 0.7;
        f.put(i, j, { mark: "char", char: ray.char, ink: end ? (heat > 0.5 ? urgentDim : starDim) : heat > 0.5 ? urgent : star,
          emit: ray.far <= 0.5 });
        continue;
      }
      const strength = Math.round(halo * Math.exp(-(d * d) / (spread * spread)) * 40) / 40;
      if (strength >= 0.03) f.light(i, j, { ink: heat > 0.5 ? urgent : star, strength });
    }
  }
  const OPEN_SECONDS = 0.75, OPEN_EVERY = 2;
  const opening = (t) => smooth(0, 1, t / OPEN_SECONDS);
  g.clip("star-rises", { seconds: OPEN_SECONDS, every: OPEN_EVERY }, (f, k, t) => drawStar(f, opening(t + OPEN_EVERY / 24), 0, 0.3))
    .emits({ strength: 0.8, reach: "wide" });
  g.clip("star-sets", { seconds: OPEN_SECONDS, every: OPEN_EVERY }, (f, k, t) => drawStar(f, 1 - opening(t + OPEN_EVERY / 24), 0, 0.3))
    .emits({ strength: 0.8, reach: "wide" });
  g.still("star", (f) => drawStar(f, 1, 0, 0.3)).when("asking").enter("star-rises").exit("star-sets")
    .emits({ strength: 0.8, reach: "wide" });
  // While the question stands the star breathes: more light swells and sinks round its heart over four seconds.
  g.loop("star-breath", { seconds: 4, every: 2 }, (f, k, t) => {
    const breath = 0.5 - 0.5 * Math.cos(TAU * t / 4);
    for (let dy = -3; dy <= 3; dy++) for (let dx = -4; dx <= 4; dx++) {
      if (dx === 0 && dy === 0) continue;
      const d = Math.hypot(dx * cw, dy * ch), strength = Math.round(0.16 * breath * Math.exp(-(d * d) / 140) * 40) / 40;
      if (strength >= 0.03) f.light(HI + dx, HJ + dy, { ink: star, strength });
    }
  }).when("asking", "!urgent");

  // ---- the urgency: the star burns red and beats once a second, its size, its rays' reach and its halo
  // swelling with each beat; it is the urgency's only sign ----
  g.loop("star-urgent", { seconds: 1, every: 2 }, (f, k, t) => {
    const beat = 0.5 - 0.5 * Math.cos(TAU * t);
    drawStar(f, 0.85 + 0.15 * beat, 1, 0.42 + 0.18 * beat);
  }).when("urgent").emits({ strength: 1.2, reach: "wide" });

  return g.doc();
}

// A vision, "Mountain Hut": a hut of tarred timber on a shelf of snow and rock above the tree line. One stands on the
// snowfield a little below it and looks up at it; behind its shoulder the far peaks stand pale, rank behind rank,
// and dissolve under the text. He reads on the bench by the door; when Claude asks he steps to the window, and the
// window is what lights. x counts from the window's RIGHT edge, negative leftward; y is up from the horizon row.

const SKY_STOPS = [
  {elevation: -90, top: "#03060f", middle: "#071226", horizon: "#0e2638"},
  {elevation: -18, top: "#040818", middle: "#0a1834", horizon: "#143450"},
  {elevation: -12, top: "#0a1238", middle: "#1c2a5c", horizon: "#3a4c7c"},
  {elevation: -6, top: "#14285e", middle: "#4c4488", horizon: "#b06c90"},
  {elevation: -3, top: "#1c3878", middle: "#8c5e98", horizon: "#f6a890"},
  {elevation: 0, top: "#24468c", middle: "#c07aa0", horizon: "#ffd0a0"},
  {elevation: 3, top: "#2c5aa4", middle: "#d8a4aa", horizon: "#ffe2b4"},
  {elevation: 8, top: "#346cb0", middle: "#aecce0", horizon: "#f4f0da"},
  {elevation: 15, top: "#3068b2", middle: "#90bede", horizon: "#e2f0ea"},
  {elevation: 30, top: "#2c64b2", middle: "#82b6dc", horizon: "#dcefec"},
  {elevation: 90, top: "#2a60b0", middle: "#7ab0da", horizon: "#d8eeec"},
];
const sky = makeSky(SKY_STOPS, 1.35);

const HORIZON = 0.36, HORIZON_ROW = 1 - HORIZON;
// The strip that is the theme's own: the text ends 240 pt from the right edge in a window 960 wide. The far peaks
// are whole to FADE.full and gone by each rank's own `gone`, the palest reaching furthest (640).
const FADE = {full: -252};
// The snow's edge toward the text: from the shelf's brow down to under a full screen's lower edge.
const EDGE = landEdge([-266, -8], [-372, -366], 26, 84, 0.42);
// The hut's middle, and the terrace's floor that his feet stand on.
const HUT = {x: -128, floor: 14};

// A range of far peaks in a canvas. The ridge is the highest of its peaks' two slopes over a base line, a little
// broken; each peak's right side, from a spur that zigzags down from its top, lies in shade. Both sides are toned in
// rows from the tops down to `foot`, where they are the mist. o: {x0, x1, base, foot, top, peaks: [[x, y, wl, wr]],
// seed, curve, full, gone, lift}; I: {lit: [N + 1 inks], shade: [N + 1 inks]}.
// It dissolves through a halftone two ways: toward the text, whole right of `full` and gone by `gone`, and over its
// lowest `lift` rows down to nothing at its foot. The inks alone cannot hide a foot: they are worked out from the
// sky's stops, and the engine's sky at a low sun is pinker and has the sun's glow in it, so a foot in "the sky's
// colour" shows there as a level line.
function massif(c, o, I) {
  const N = I.lit.length - 1;
  const tri = (x, p) => o.base + (p[1] - o.base) * Math.pow(Math.max(0, 1 - (x < p[0] ? (p[0] - x) / p[2] : (x - p[0]) / p[3])), 1.28);
  const rough = (x) => 2.4 * Math.sin(x / 7.1 + o.seed) + 1.7 * Math.sin(x / 3.3 + 2 * o.seed) + 2.2 * Math.sin(x / 17 + 3 * o.seed);
  const ridge = (x) => {
    let y = o.base, apex = false;
    for (const p of o.peaks) {
      const q = tri(x, p);
      if (q > y) { y = q; apex = Math.abs(x - p[0]) < 3; }
    }
    return y + (apex ? 0 : rough(x) * Math.min(1, (y - o.base) / 26));
  };
  const xs = [];
  for (let x = o.x0; x <= o.x1; x += 5) xs.push(x);
  for (const p of o.peaks) if (p[0] > o.x0 && p[0] < o.x1) xs.push(p[0]);
  xs.sort((a, b) => a - b);
  const toneAt = (y) => Math.max(0, Math.min(N, Math.round(N * Math.pow(Math.max(0, (o.top - y) / (o.top - o.foot)), o.curve || 1))));
  const lift = o.foot + o.lift, wide = o.full - o.gone;
  const toText = fadeScreen(c, o.full, o.gone);
  const toFoot = cozy.screen(3, 45, 1, {x0: 0, y0: c.Y(lift), x1: 0, y1: c.Y(o.foot), to: 0});
  // Under the text and near the foot at once: the level falls by both, so it is one ramp along their sum, which is
  // the kit's leaning screen at the angle whose tangent is the one fade's length over the other's.
  const both = leanScreen(c, o.full, o.gone, lift, Math.atan2(wide, o.lift) * 180 / Math.PI);
  const run = (pts, inks, sc, y0, y1) => { if (pts.length >= 3) toned(screened(c, sc), pts, 1, y0, y1, toneAt, (q) => inks[q]); };
  const rows = (pts, inks) => {
    run(clipPolygon(pts, 1, lift, 1), inks, toText, lift, o.top + 2);
    const low = clipPolygon(pts, 1, lift, -1);
    run(clipPolygon(low, 0, o.full, 1), inks, toFoot, o.foot, lift);
    run(clipPolygon(low, 0, o.full, -1), inks, both, o.foot, lift);
  };
  // The lit body, in lengths of at most 34 points.
  for (let a = 0; a < xs.length - 1; a += 33) {
    const part = xs.slice(a, a + 34).map((x) => [x, ridge(x)]);
    rows([[part[0][0], o.foot], ...part, [part[part.length - 1][0], o.foot]], I.lit);
  }
  // The shade under each top's right side.
  const r = rng(o.seed * 13 + 5);
  for (const p of o.peaks) {
    const right = [];
    let x = p[0], last = p[1] + 1;
    while (x <= Math.min(o.x1, p[0] + p[3])) {
      const y = ridge(x);
      if (y > last + 2.5) break;
      right.push([x, y]);
      last = Math.min(last, y);
      x += 5;
    }
    if (right.length < 2) continue;
    const end = right[right.length - 1];
    const spur = [];
    const steps = Math.max(3, Math.round((p[1] - o.foot) / 14));
    for (let k = 1; k <= steps; k++) {
      const f = k / steps;
      const zig = (k % 2 ? 1 : -0.6) * (3 + 7 * r()) * (0.4 + f);
      spur.push([p[0] + (end[0] - p[0]) * 0.3 * f + zig, p[1] - (p[1] - o.foot) * f]);
    }
    const pts = [...right, [end[0] + 16, o.foot], ...spur.reverse()];
    rows(pts, I.shade);
  }
}

// A field of snow down a canvas: drifts in bands from the far crest lines to the near. Each band is a body in its
// ink; where its crest climbs toward the right the snow faces the light (which comes from the left) and has a lit
// lens along the crest, and where it falls away it has a crescent of shade in its lee, deeper at its heart. So no
// line runs across the window. bands: [{y, amp, len, seed, body, lit, shade, deep, sp, bottom, shape}], far to near;
// every band ends at the land's edge E in a fringe, and the lenses keep inside it.
function snowfield(c, x0, x1, bands, E) {
  for (const b of bands) {
    const r = rng(b.seed);
    const ph = [r() * 6.28, r() * 6.28, r() * 6.28];
    const at = (x) => b.y + b.amp * (0.62 * Math.sin(x / b.len + ph[0]) + 0.38 * Math.sin(x / (b.len * 0.41) + ph[1])) + (b.shape ? b.shape(x) : 0);
    b.at = at;
    const n = 52, pts = [];
    for (let q = 0; q <= n; q++) {
      const x = x0 + (x1 - x0) * q / n;
      pts.push([x, Math.max(b.bottom + 0.5, at(x))]);
    }
    fadePoly(c, [[x0, b.bottom], ...pts, [x1, b.bottom]], b.body, E);
    // The crest's turns: where it stops climbing and where it stops falling.
    const turns = [];
    let dir = 0;
    for (let x = x0 + 3; x <= x1; x += 3) {
      const d = at(x) > at(x - 3) ? 1 : -1;
      if (dir !== 0 && d !== dir) turns.push([x - 3, dir]);
      dir = d;
    }
    turns.push([x1, dir]);
    let from = x0;
    for (const [to, was] of turns) {
      const len = to - from, drop = Math.abs(at(to) - at(from));
      const mid = (from + to) / 2;
      if (len >= 14 && drop >= 1.5 && edgeOut(E, mid, at(mid)) < -Math.max(24, len * 0.5) && edgeOut(E, from - len * 0.04, at(from)) < -16) {
        const lens = (a, e, thick, skew, lift) => {
          const top = [], under = [];
          for (let k = 0; k <= 10; k++) {
            const u = k / 10, x = a + (e - a) * u;
            top.push([x, at(x) + lift]);
            under.push([x, Math.max(b.bottom + 0.5, at(x) + lift - thick * Math.pow(Math.sin(Math.PI * Math.pow(u, skew)), 0.8))]);
          }
          return [...top, ...under.reverse()];
        };
        if (was > 0) {
          // Climbing toward the right: lit along the crest.
          c.poly(lens(from + len * 0.1, to + len * 0.12, Math.min(b.sp * 0.2, 1.5 + drop * 0.5), 1.25, 0.2), b.lit);
        } else {
          // Falling away: the lee, in shade, the shade lying deepest a little down from the crest.
          const thick = Math.min(b.sp * 0.5, 3 + drop * 1.1) * (0.8 + 0.4 * r());
          c.poly(lens(from - len * 0.04, to + len * 0.1, thick, 0.8, -1), b.shade);
          if (thick > 7) c.poly(lens(from + len * 0.2, to - len * 0.06, thick * 0.5, 0.85, -1 - thick * 0.22), b.deep);
        }
      }
      from = to;
    }
  }
}

// An outcrop of rock standing out of the snow, its foot at (x, y): w wide and h tall, an angular block with its lit
// planes to the left and its right in shade, a crack or two, and a cap of snow lying on it. form: "block" (a flat
// top and steep sides), "wedge" (a point to the left and a long back) or "slab" (low, its top a table).
// I: {key, k0 ... k6, crack, snow, snowLit, snowShade, lichen}.
const OUTCROPS = {
  block: {p: [[-0.5, 0], [-0.47, 0.5], [-0.36, 0.93], [-0.04, 1], [0.28, 0.88], [0.41, 0.52], [0.5, 0]], top: 3, cap: [2, 4]},
  wedge: {p: [[-0.5, 0], [-0.44, 0.6], [-0.3, 1], [-0.12, 0.93], [0.16, 0.62], [0.42, 0.3], [0.56, 0]], top: 2, cap: [2, 4]},
  slab: {p: [[-0.5, 0], [-0.48, 0.62], [-0.4, 1], [0.08, 0.95], [0.34, 0.8], [0.45, 0.42], [0.52, 0]], top: 2, cap: [2, 4]},
};
function outcrop(c, x, y, w, h, seed, I, form) {
  const r = rng(seed);
  const F = OUTCROPS[form || "block"];
  const out = F.p.map(([fx, fy], k) => [x + w * fx * (k === 0 || k === F.p.length - 1 ? 1 : 0.9 + 0.2 * r()), y + h * fy * (fy === 0 ? 1 : 0.9 + 0.14 * r())]);
  const top = out[F.top], n = out.length;
  c.poly(shift(out, 1.5, -1), I.key);
  c.poly(out, I.k3);
  // The lit planes: the left face, and a paler facet at its upper edge.
  c.poly([...out.slice(0, F.top + 1), [top[0] + w * 0.05, y + h * 0.5], [x - w * 0.16, y]], I.k1);
  c.poly([...out.slice(1, F.top + 1), [top[0] - w * 0.05, top[1] - h * 0.3], [out[1][0] + w * 0.13, out[1][1] - h * 0.04]], I.k0);
  // The shade: the right face, and its deepest toward the foot.
  c.poly([...out.slice(F.top + 2), [x + w * 0.2, y], [out[F.top + 2][0] - w * 0.12, y + h * 0.48]], I.k5);
  c.poly([out[n - 2], out[n - 1], [x + w * 0.3, y], [out[n - 2][0] - w * 0.1, out[n - 2][1] - h * 0.02]], I.k6);
  // A crack down the front, and one in the lit face.
  if (h >= 14) {
    const cx = Math.round(top[0] + w * (0.1 + 0.08 * r()));
    c.box(cx, y + h * 0.16, cx + 1, y + h * 0.7, I.crack);
    c.box(Math.round(x - w * 0.24), y + h * 0.1, Math.round(x - w * 0.24) + 1, y + h * 0.36, I.k3);
    if (w >= 60) c.box(Math.round(x + w * 0.3), y + h * 0.08, Math.round(x + w * 0.3) + 1, y + h * 0.4, I.crack);
  }
  if (I.lichen && w >= 30) {
    c.box(Math.round(x - w * 0.3), Math.round(y + h * 0.3), Math.round(x - w * 0.3) + 3, Math.round(y + h * 0.3) + 2, I.lichen);
    c.box(Math.round(x - w * 0.14), Math.round(y + h * 0.16), Math.round(x - w * 0.14) + 2, Math.round(y + h * 0.16) + 1, I.lichen);
  }
  // The snow on top: along its upper edges, thick in the middle, hanging a little over the lit side.
  const t = Math.max(2.5, h * 0.17);
  const [a, b] = F.cap;
  const run = out.slice(a, b + 1);
  const over = run.map(([px, py], k) => [px + (k === 0 ? -1.5 : k === run.length - 1 ? 1.5 : 0), py + t * (k === 0 || k === run.length - 1 ? 0.55 : 1)]);
  const under = run.map(([px, py], k) => [px + (k === 0 ? -2 : k === run.length - 1 ? 2 : 0), py - 1.5]).reverse();
  c.poly([...over, ...under], I.snow);
  c.poly([over[run.length - 2], over[run.length - 1], under[0], under[1]], I.snowShade);
  c.poly([under[under.length - 1], over[0], over[1], [run[1][0], run[1][1] + t * 0.4], [run[0][0], run[0][1] + t * 0.05]], I.snowLit);
  // The snow drifted against its foot.
  c.ellipse(x - w * 0.1, y, w * 0.66, Math.max(1.5, h * 0.09), I.snow);
  c.ellipse(x - w * 0.26, y + 0.6, w * 0.3, Math.max(1, h * 0.05), I.snowLit);
}

// A pole of the winter trail with its red cross, its foot at (x, y), h tall.
function trailCross(c, x, y, h, I) {
  c.box(x + 1, y - 1, x + 3, y + h - 1, I.key);
  c.box(x, y, x + 2, y + h, I.pole);
  c.box(x + 1, y, x + 2, y + h, I.poleShade);
  const cy = y + h - 7, s = 6, w = 1.7, mx = x + 1;
  c.poly([[mx - s + 1, cy + s - w - 1], [mx - s + w + 1, cy + s - 1], [mx + s + 1, cy - s + w - 1], [mx + s - w + 1, cy - s - 1]], I.key);
  c.poly([[mx - s, cy + s - w], [mx - s + w, cy + s], [mx + s, cy - s + w], [mx + s - w, cy - s]], I.red);
  c.poly([[mx + s, cy + s - w], [mx + s - w, cy + s], [mx - s, cy - s + w], [mx - s + w, cy - s]], I.redLit);
  c.ellipse(x + 1, y, 5, 1.6, I.snow);
}

function generate(input) {
  const t = cozy.theme({name: "mountain-hut", title: "Mountain Hut", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {ink, key, mix, scale, tone, pale, warm} = sky;
  const smooth = sky.smoothstep;
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);

  // ---- inks ----
  // Snow is the lightest thing a theme can draw, and at night it would glow with `ink` alone. So every ink here is
  // the kit's `pale`: `ink` by day, and from sunset down it turns into the night sky that stands beside it at `v`,
  // times a lift. The snow is lifted over the sky (1.6 at night: moonlit, and R2 warns for it by name), the far
  // peaks a little less through their haze, and what stands on the snow (rock, timber, his things) is held under
  // the sky, so the hut is a dark shape with a pale roof on a pale field: three darknesses, not one.
  // The snow's lift grows with the night, from 1.2 in the hour after sunset: the sky is still light then, and 1.6
  // times it is a field that glows violet.
  const snowy = (c, v, haze) => {
    const dusk = pale(c, v, haze, 1.2), night = pale(c, v, haze, 1.6);
    return (e) => mix(dusk(e), night(e), sky.night(e));
  };
  const dim = (c, v, haze, lift) => pale(c, v, haze, lift === undefined ? 0.9 : lift);
  // The reds (door, sledge, crosses) are the low sun's own hue and stay as they are under it; the blue skis are its
  // complement and keep their day blue with `pale` alone, so they take the kit's `warm`.

  // The far peaks: three ranks, each with a palette of its own. Twelve steps from the tops down into the mist, for
  // the sunlit snow and for the shade.
  const TONES = 12;
  const SNOW = [0.95, 0.96, 1.0], SHADE = [0.50, 0.60, 0.86];
  const RANK_HAZE = [0.64, 0.54, 0.44], SHADE_HAZE = [0.86, 0.78, 0.68];
  // Each rank's top, foot and curve, as massif tones it. The feet stand near the horizon row, the one row whose sky
  // is the same in every window: lower down, a foot that is the sky's colour at 600 points' height is not at 982.
  const RANK_SPAN = [[172, -6, 1.15], [104, -16, 1.2], [62, -26, 1.3]];
  const rankInks = [];
  for (let r = 0; r < 3; r++) {
    const [top, foot, curve] = RANK_SPAN[r];
    const defs = [];
    for (let k = 0; k <= TONES; k++) {
      const f = Math.pow(k / TONES, 0.85);
      // The row this tone lies on, and the sky that stands behind that row: what the peak fades into there.
      const y = top - (top - foot) * Math.pow(k / TONES, 1 / curve);
      const fog = (e) => sky.at(e, HORIZON_ROW - y / 760);
      // The row's own height in a window 600 tall: the night sky the peak is lifted from there.
      const lit = snowy(SNOW, HORIZON_ROW - y / 600, RANK_HAZE[r]), shade = snowy(SHADE, HORIZON_ROW - y / 600, SHADE_HAZE[r]);
      defs.push(["l" + k, (e) => mix(lit(e), fog(e), f)]);
      defs.push(["s" + k, (e) => mix(shade(e), fog(e), f)]);
    }
    const P = inkSet(t, sky, "far" + r, defs);
    rankInks.push({lit: Array.from({length: TONES + 1}, (_, k) => P["l" + k]), shade: Array.from({length: TONES + 1}, (_, k) => P["s" + k])});
  }

  // The snowfield: five tones from the sunlit crest to the blue hollow, in four depths from the shelf to the near
  // snow, the far ones a little hazed.
  const SNOW_TONES = [[1.1, 1.1, 1.12], [0.96, 0.98, 1.05], [0.80, 0.87, 1.0], [0.62, 0.72, 0.93], [0.50, 0.61, 0.88]];
  const DEPTH_HAZE = [0.2, 0.12, 0.06, 0.02], DEPTH_V = [0.64, 0.69, 0.77, 0.86];
  const snowDefs = [];
  for (let g = 0; g < 4; g++) for (let k = 0; k < 5; k++) snowDefs.push(["g" + g + "t" + k, snowy(SNOW_TONES[k], DEPTH_V[g], DEPTH_HAZE[g])]);
  // The ski track and the prints, an ink for each depth: by day one colour all the way down (as it was drawn), and
  // from sunset the night sky at the depth's own height, so that a groove is a little darker than the moonlit snow
  // it lies in at the shelf as well as near the eye.
  const groove = (c, v) => {
    const day = snowy(c, 0.8, 0.04), night = snowy(c, v, 0.04);
    return (e) => (e > 1 ? day(e) : night(e));
  };
  for (let g = 0; g < 4; g++) snowDefs.push(["track" + g, groove([0.58, 0.69, 0.92], DEPTH_V[g])], ["print" + g, groove([0.60, 0.70, 0.92], DEPTH_V[g])]);
  // The rows where the snow's depths meet (the crests of the third, fifth and seventh drift).
  const DEPTH_ROWS = [-52, -128, -232];
  const depthOf = (y) => (y > DEPTH_ROWS[0] ? 0 : y > DEPTH_ROWS[1] ? 1 : y > DEPTH_ROWS[2] ? 2 : 3);
  const Sn = inkSet(t, sky, "snow", snowDefs);

  // The rock and what stands in the snow.
  const ROCK = [[0.74, 0.70, 0.70], [0.27, 0.27, 0.42]];
  const rockDefs = [];
  for (let q = 0; q < 8; q++) rockDefs.push(["k" + q, dim(mixc(ROCK[0], ROCK[1], q / 7), 0.62, 0.04)]);
  rockDefs.push(
    ["crack", dim([0.20, 0.19, 0.33], 0.62, 0.03)], ["ledge", dim([0.84, 0.80, 0.78], 0.62, 0.04)],
    ["lichen", dim([0.78, 0.72, 0.30], 0.62, 0.03)], ["lichenRed", dim([0.76, 0.42, 0.26], 0.62, 0.03)],
    ["snow", snowy([0.96, 0.98, 1.05], 0.62, 0.03)], ["snowLit", snowy([1.08, 1.08, 1.1], 0.62, 0.03)], ["snowShade", snowy([0.62, 0.72, 0.93], 0.62, 0.03)],
    ["snowDeep", snowy([0.50, 0.61, 0.88], 0.62, 0.03)],
    ["grass", dim([0.80, 0.66, 0.34], 0.62, 0.03)], ["grassDark", dim([0.52, 0.40, 0.28], 0.62, 0.03)],
    ["twig", dim([0.34, 0.24, 0.26], 0.62, 0.03)],
    ["pole", dim([0.62, 0.46, 0.32], 0.62, 0.03)], ["poleShade", dim([0.36, 0.26, 0.26], 0.62, 0.03)],
    ["red", dim([0.80, 0.20, 0.18], 0.62, 0.03)], ["redLit", dim([0.94, 0.34, 0.24], 0.62, 0.03)],
    ["sled", dim([0.82, 0.24, 0.18], 0.62, 0.03)], ["sledShade", dim([0.50, 0.16, 0.18], 0.62, 0.03)],
    ["rope", dim([0.40, 0.32, 0.30], 0.62, 0.03)],
    ["key", key(0.58)],
  );
  const K = inkSet(t, sky, "rock", rockDefs);
  // The tor behind the hut: the same rock, a step further off.
  const torDefs = [];
  for (let q = 0; q < 8; q++) torDefs.push(["k" + q, dim(mixc(ROCK[0], ROCK[1], q / 7), 0.3, 0.16)]);
  torDefs.push(
    ["crack", dim([0.22, 0.21, 0.36], 0.3, 0.14)], ["ledge", dim([0.84, 0.80, 0.78], 0.3, 0.16)],
    ["snow", snowy([0.90, 0.93, 1.0], 0.3, 0.12)], ["snowLit", snowy([1.08, 1.08, 1.1], 0.3, 0.12)], ["snowShade", snowy([0.62, 0.72, 0.93], 0.3, 0.12)],
    ["lichen", dim([0.76, 0.70, 0.32], 0.3, 0.14)],
    ["key", key(0.3)],
    // The raven on the crag's ledge: black by day, and the kit's plain `ink`, so that the night takes it.
    ["raven", ink([0.07, 0.07, 0.12], 0.47, 0.02)], ["ravenLit", ink([0.27, 0.28, 0.40], 0.47, 0.02)],
  );
  const T = inkSet(t, sky, "tor", torDefs);

  // The hut: tarred timber toned from lit to shade, a red door, white frames, the stone it stands on.
  const TAR = [[0.60, 0.38, 0.26], [0.25, 0.15, 0.20]];
  const WHITE = [0.95, 0.94, 0.90];
  const hutDefs = [];
  for (let q = 0; q < 8; q++) hutDefs.push(["w" + q, dim(mixc(TAR[0], TAR[1], q / 7), 0.58, 0.03)]);
  hutDefs.push(
    ["seam", dim([0.19, 0.11, 0.18], 0.58, 0.03)],
    ["white", snowy(WHITE, 0.58, 0.03)], ["whiteShade", snowy([0.66, 0.70, 0.82], 0.58, 0.03)],
    ["door", dim([0.76, 0.22, 0.18], 0.58, 0.03)], ["doorDark", dim([0.50, 0.14, 0.17], 0.58, 0.03)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", dim([0.96, 0.70, 0.20], 0.58, 0.03)],
    ["stone", dim([0.60, 0.59, 0.61], 0.58, 0.03)], ["stoneB", dim([0.52, 0.51, 0.57], 0.58, 0.03)], ["stoneC", dim([0.43, 0.43, 0.52], 0.58, 0.03)],
    ["stoneShade", dim([0.34, 0.34, 0.46], 0.58, 0.03)], ["stoneLit", dim([0.78, 0.76, 0.74], 0.58, 0.03)], ["joint", dim([0.26, 0.26, 0.38], 0.58, 0.03)],
    ["wood", dim([0.74, 0.56, 0.38], 0.58, 0.03)], ["woodLit", dim([0.90, 0.74, 0.50], 0.58, 0.03)], ["woodShade", dim([0.42, 0.29, 0.27], 0.58, 0.03)],
    ["ski", warm(dim([0.20, 0.50, 0.74], 0.58, 0.03), 0.5)], ["skiDark", warm(dim([0.14, 0.30, 0.52], 0.58, 0.03), 0.5)],
    ["snow", snowy([0.96, 0.98, 1.05], 0.58, 0.03)], ["snowLit", snowy([1.08, 1.08, 1.1], 0.58, 0.03)], ["snowShade", snowy([0.62, 0.72, 0.93], 0.58, 0.03)],
    ["key", key(0.56)],
  );
  const H = inkSet(t, sky, "hut", hutDefs);
  // The roof: the snow lying on it, toned from its lit end to its shade, the boards under it, the chimney.
  const roofDefs = [];
  for (let q = 0; q < 6; q++) roofDefs.push(["s" + q, snowy(mixc([1.08, 1.08, 1.1], [0.60, 0.70, 0.93], q / 5), 0.5, 0.03)]);
  roofDefs.push(
    ["lip", snowy([0.48, 0.58, 0.86], 0.5, 0.03)], ["timber", dim([0.22, 0.14, 0.19], 0.5, 0.03)], ["board", dim([0.44, 0.29, 0.26], 0.5, 0.03)],
    ["stone", dim([0.60, 0.58, 0.60], 0.5, 0.03)], ["stoneShade", dim([0.35, 0.34, 0.46], 0.5, 0.03)], ["stoneLit", dim([0.80, 0.77, 0.74], 0.5, 0.03)],
    ["ice", snowy([0.78, 0.88, 0.98], 0.5, 0.03)],
    ["key", key(0.5)],
  );
  const R = inkSet(t, sky, "roof", roofDefs);

  // ---- the far peaks: pale, toothed, each rank dissolving toward the text, the palest reaching furthest ----
  const far = [];
  const RANKS = [
    {top: 172, foot: -6, base: 34, gone: -610, seed: 3, curve: 1.15,
      peaks: [[-152, 168, 96, 104], [-196, 132, 40, 60], [-36, 116, 70, 80], [-296, 112, 70, 84], [-414, 136, 96, 80], [-372, 104, 30, 44], [-532, 98, 78, 80], [-620, 80, 60, 70]]},
    {top: 104, foot: -16, base: 12, gone: -540, seed: 5, curve: 1.2,
      peaks: [[-84, 82, 84, 90], [12, 100, 90, 60], [-246, 90, 84, 78], [-212, 70, 30, 40], [-378, 62, 72, 84], [-492, 74, 80, 70]]},
    {top: 62, foot: -26, base: -2, gone: -470, seed: 8, curve: 1.3,
      peaks: [[-30, 54, 100, 70], [-206, 44, 80, 90], [-324, 58, 86, 80], [-290, 44, 26, 40], [-440, 38, 70, 70]]},
  ];
  RANKS.forEach((o, r) => {
    const W = 664, Hh = o.top + 4 - o.foot;
    const s = stand(t, "rank" + r, "far" + r, W, Hh, W, o.top + 4);
    massif(s.c, Object.assign({x0: -660, x1: 0, full: FADE.full, lift: 26}, o), rankInks[r]);
    far.push(s.item("rank" + r, 0, 0));
  });

  // ---- the tor: the crag the hut stands in the lee of, at the window's right edge ----
  const tor = stand(t, "tor", "tor", 150, 258, 150, 234);
  {
    const c = tor.c;
    const P = [[0, 228], [-9, 224], [-15, 207], [-27, 200], [-32, 178], [-44, 170], [-47, 147], [-58, 135], [-56, 117], [-68, 105], [-73, 85], [-86, 73],
      [-84, 58], [-96, 45], [-101, 29], [-114, 15], [-120, -22], [0, -22]];
    c.poly(shift(P, 1.5, -1), T.key);
    c.poly(P, T.k3);
    // It turns from its lit edge into its shade in runs of inks that follow the edge.
    c.poly(P, T.k2);
    for (const [dx, a] of [[9, T.k3], [21, T.k4], [35, T.k5], [52, T.k6]]) c.poly(P.map(([x, y]) => [Math.min(0, x + dx), y - dx * 0.25]), a);
    // The lit facets under each step of its edge.
    for (const [a, d, e] of [[1, 12, 7], [3, 15, 8], [5, 13, 6], [7, 12, 9], [9, 16, 7], [11, 13, 8], [13, 17, 7], [15, 16, 6]]) {
      const A = P[a], B = P[a + 1];
      c.poly([A, B, [B[0] + d, B[1] - e * 0.4], [A[0] + d * 0.8, A[1] - e]], T.k1);
      c.poly([A, B, [B[0] + 3.5, B[1] - 1], [A[0] + 3.5, A[1] - 2.5]], T.k0);
    }
    // Ledges across the face, dipping to the right: a wedge of shadow under each, and snow lying on it.
    for (const [x0, y, len] of [[-38, 156, 30], [-62, 96, 52], [-26, 62, 22], [-90, 46, 38], [-44, 24, 40]]) {
      const x1 = Math.min(-2, x0 + len), y1 = y - (x1 - x0) * 0.18;
      c.poly([[x0, y], [x1, y1], [x1 - 3, y1 - 2], [x0 + 6, y - 8], [x0 + 1, y - 5]], T.crack);
      c.poly([[x0 - 1, y], [x1, y1], [x1 - 2, y1 + 2.4], [x0 + 5, y + 3], [x0, y + 1.5]], T.snow);
      c.poly([[x0 - 1, y], [x0 + len * 0.4, y - len * 0.4 * 0.18], [x0 + len * 0.36, y + 2.4], [x0, y + 1.5]], T.snowLit);
    }
    const r = rng(21);
    for (let q = 0; q < 16; q++) {
      const y = 4 + 190 * r(), len = 8 + 22 * r();
      const x = Math.round(-112 + (112 - 4) * (y + 22) / 250 + (4 + 0.4 * (228 - y)) * r());
      if (x > -3) continue;
      c.box(x, y - len, x + 1, y, T.crack);
    }
    // The snow on its steps and its top.
    for (const a of [0, 2, 4, 6, 8, 10, 12, 14]) {
      const [x1, y1] = P[a], [x0, y0] = P[a + 1];
      c.poly([[x0 - 2, y0 - 1], [x0 - 1.5, y0 + 2.5], [(x0 + x1) / 2, (y0 + y1) / 2 + 3.6], [x1 + 0.5, y1 + 3], [x1 + 2, y1 - 1]], T.snow);
      c.poly([[x0 - 2, y0 - 1], [x0 - 1.5, y0 + 2.5], [(x0 + x1) / 2, (y0 + y1) / 2 + 3.6], [(x0 + x1) / 2, (y0 + y1) / 2 + 1.2]], T.snowLit);
    }
    c.box(-70, 40, -67, 42, T.lichen);
    c.box(-52, 96, -50, 97, T.lichen);
    c.box(-92, 14, -89, 15, T.lichen);
  }

  // ---- what moves on the mountain: a raven on the crag's lowest ledge over the roof ----
  // It stands on the ledge's snow facing the valley, and in a loop of twelve seconds it flicks its tail, looks back
  // over its shoulder and calls three times. Four drawings on whole pixels, a pixel between two of them at most.
  const RAVEN = {x: -55, y: 98};
  const raven = flip(t, "raven", "tor", 20, 12, 9, 11, 74, (k, c) => {
    const pose = (k >= 18 && k < 20) || (k >= 22 && k < 24) ? "flick" : k >= 40 && k < 54 ? "back"
      : (k >= 60 && k < 62) || (k >= 64 && k < 66) || (k >= 67 && k < 69) ? "call" : "sit";
    // Its legs, its belly and its body, heavier toward the breast.
    c.box(-1, 0, 0, 2, T.raven);
    c.box(1, 0, 2, 2, T.raven);
    c.box(-2, 2, 4, 3, T.raven);
    c.box(-3, 3, 6, 4, T.raven);
    c.box(-4, 4, 4, 5, T.raven);
    c.box(-4, 5, 2, 6, T.raven);
    c.box(-2, 5, 1, 6, T.ravenLit);
    // Its tail, out over the ledge or flicked up.
    if (pose === "flick") { c.box(4, 3, 8, 4, T.raven); c.box(6, 4, 9, 5, T.raven); }
    else { c.box(4, 2, 8, 3, T.raven); c.box(6, 1, 9, 2, T.raven); }
    // Its neck and head, raised when it calls, and the heavy beak: toward the valley, over its shoulder, or open.
    const up = pose === "call" ? 1 : 0;
    c.box(-5, 6, -1, 7 + up, T.raven);
    c.box(-6, 7 + up, -2, 9 + up, T.raven);
    c.box(-5, 9 + up, -3, 10 + up, T.raven);
    if (pose === "back") c.box(-2, 7, 0, 8, T.ravenLit);
    else if (pose === "call") { c.box(-8, 9, -6, 10, T.ravenLit); c.box(-8, 7, -6, 8, T.ravenLit); }
    else c.box(-8, 7, -6, 8, T.ravenLit);
  }, {fps: 6});

  // ---- the snow: the shelf the hut stands on, and the field falling from it toward the eye ----
  // The shelf's own line: level under the hut, a drift against the tor, and falling away at its brow.
  const shelf = (x) => 8 * smooth(-46, 0, x) - 40 * smooth(-236, -300, x);
  const LINE_Y = [13, -22, -52, -88, -128, -176, -232, -296];
  const AMP = [1.2, 8, 10, 12, 14, 17, 19, 21], LEN = [40, 42, 54, 68, 84, 102, 124, 150];
  const GROUP = [0, 0, 1, 1, 2, 2, 3, 3];
  const bands = [];
  const ground = stand(t, "ground", "snow", 470, 392, 470, 26);
  {
    const c = ground.c;
    for (let j = 0; j < LINE_Y.length; j++) {
      const sp = j + 1 < LINE_Y.length ? LINE_Y[j] - LINE_Y[j + 1] : 70, g = "g" + GROUP[j];
      bands.push({y: LINE_Y[j], amp: AMP[j], len: LEN[j], seed: 140 + 3 * j, shape: j === 0 ? shelf : null, sp,
        body: Sn[g + "t1"], lit: Sn[g + "t0"], shade: Sn[g + "t3"], deep: Sn[g + "t4"],
        bottom: j + 1 < LINE_Y.length ? LINE_Y[j + 1] - AMP[j + 1] - 3 - (j === 0 ? 44 : 0) : -366});
    }
    snowfield(c, -470, 0, bands, EDGE);
    // What the wind has cut in the snow: short level streaks, lit above and shaded under, larger toward the eye.
    {
      const r = rng(77);
      for (let q = 0; q < 34; q++) {
        const y = -14 - 340 * Math.pow(r(), 0.9), x = -330 + 326 * r();
        if (!inside(x, y, 34)) continue;
        const big = 0.6 + 1.1 * (-y / 340), w = (7 + 12 * r()) * big, g = "g" + Math.min(3, Math.floor(-y / 90));
        c.ellipse(x + w * 0.2, y - 1, w * 0.8, 0.6 + 0.5 * big, Sn[g + "t2"]);
        c.ellipse(x, y, w, 0.7 + 0.5 * big, Sn[g + "t0"]);
      }
    }
    // The ski track from the terrace's steps down toward the eye: two grooves, one width all the way, and the
    // poles' marks beside them.
    const way = (f) => [-210 + 64 * f + 30 * Math.sin(f * 3.3), 9 - 384 * f];
    for (const off of [-2.5, 2.5]) {
      const a = [], b = [];
      for (let q = 0; q <= 28; q++) {
        const [x, y] = way(q / 28);
        a.push([x + off - 0.8, y]);
        b.push([x + off + 0.8, y]);
      }
      // One strip, cut at the rows where the snow's depth changes.
      const strip = [...a, ...b.reverse()], cuts = [40, ...DEPTH_ROWS, -400];
      for (let g = 0; g < 4; g++) {
        const part = clipBand(strip, 1, cuts[g + 1], cuts[g]);
        if (part) c.poly(part, Sn["track" + g]);
      }
    }
    for (let q = 1; q < 30; q++) {
      const [x, y] = way(q / 30);
      const sx = q % 2 ? -7 : 7;
      c.box(Math.round(x + sx), Math.round(y), Math.round(x + sx) + 1, Math.round(y) + 1, Sn["print" + depthOf(y)]);
    }
    // A hare's trail across the field: pairs of prints.
    for (let q = 0; q < 34; q++) {
      const f = q / 33, x = -244 + 226 * f, y = -40 - 96 * f + 16 * Math.sin(f * 5.2);
      if (!inside(x, y, 10)) continue;
      c.box(Math.round(x), Math.round(y), Math.round(x) + 2, Math.round(y) + 1, Sn["print" + depthOf(y)]);
      if (q % 2) c.box(Math.round(x) + 1, Math.round(y) + 2, Math.round(x) + 2, Math.round(y) + 3, Sn["print" + depthOf(y)]);
    }
  }
  // What stands in the snow: outcrops and boulders with snow on them, drifts, dry grass through the snow, the
  // trail's crosses, the cairn at the brow, his sled. The largest stand lowest.
  // They are more than a plate holds (256 shapes), so they are drawn through the kit's pager, which begins a new
  // plate when one is nearly full.
  const scatter = pager(t, "scatter", "rock", -470, 0, -366, 38);
  {
    const c = scatter, r = rng(9);
    const drift = (x, y, rx, ry) => hummock(c, x, y, rx, ry, {deep: K.snowShade, body: K.snow, lit: K.snowLit});
    const spot = (y0, y1) => {
      for (let tries = 0; tries < 60; tries++) {
        const x = -400 + 396 * r(), y = y0 + (y1 - y0) * r();
        if (inside(x, y, 26)) return [x, y];
      }
      return [-60, (y0 + y1) / 2];
    };
    // Drifts first, behind everything else.
    for (let q = 0; q < 16; q++) {
      const [x, y] = spot(-30, -350), big = 0.5 + 0.7 * (-y / 330);
      drift(x, y, (9 + 12 * r()) * big + 3, (2.5 + 2.5 * r()) * big + 1);
    }
    // The brow at the shelf's end, with the cairn on it.
    outcrop(c, -246, -16, 46, 30, 31, K, "block");
    {
      const cx = -243, cy = 15;
      for (const [dx, dy, rx, ry, a] of [[0, 0, 8, 3, K.k4], [-1, 4, 6.5, 2.6, K.k2], [1, 8, 5, 2.4, K.k5], [0, 11.5, 3.6, 2, K.k1], [0.5, 14.5, 2.4, 1.6, K.k3]]) {
        c.ellipse(cx + dx + 1, cy + dy - 1, rx, ry, K.key);
        c.ellipse(cx + dx, cy + dy, rx, ry, a);
        c.ellipse(cx + dx - rx * 0.3, cy + dy + ry * 0.4, rx * 0.5, ry * 0.4, K.k0);
      }
      c.ellipse(cx + 0.5, cy + 16.4, 2.6, 1.4, K.snow);
    }
    // Outcrops down the field.
    for (const [x, y, w, h, seed, form] of [[-52, -52, 56, 16, 32, "slab"], [-204, -84, 36, 22, 33, "wedge"], [-96, -138, 68, 26, 34, "slab"],
      [-236, -168, 46, 30, 35, "block"], [-34, -214, 80, 46, 36, "wedge"], [-190, -278, 104, 40, 37, "slab"], [-318, -318, 70, 40, 38, "block"],
      [-70, -338, 96, 52, 39, "wedge"]]) {
      outcrop(c, x, y, w, h, seed, K, form);
    }
  }
  // The smaller things.
  {
    const c = scatter, r = rng(10);
    // Boulders, round under their snow.
    const boulder = {key: K.key, stone: K.k3, stoneShade: K.k6, stoneLit: K.k1, moss: K.snow, mossLit: K.snowLit};
    for (const [x, y, rx, ry] of [[-158, -40, 7, 5], [-20, -96, 10, 7], [-150, -116, 9, 6], [-262, -118, 8, 5], [-170, -186, 14, 9],
      [-116, -232, 12, 8], [-292, -246, 13, 8], [-246, -300, 15, 10], [-20, -288, 16, 11]]) {
      stone(c, x, y, rx, ry, boulder, 0.5);
      c.ellipse(x - rx * 0.2, y, rx * 1.3, 1.6, K.snow);
    }
    // Dry grass and bare twigs through the snow, mostly by the rocks.
    for (const [x, y, n] of [[-80, -53, 3], [-28, -53, 2], [-226, -85, 2], [-134, -139, 3], [-60, -139, 2], [-212, -169, 2], [-84, -215, 4], [2, -215, 2],
      [-250, -279, 3], [-132, -279, 3], [-120, -339, 3], [-180, -60, 1], [-40, -160, 2], [-150, -210, 2]]) {
      for (let q = 0; q < n; q++) {
        const tx = x + (q - n / 2) * 6 + 3 * r(), sz = 3.5 + 3 * r() + 3 * (-y / 330);
        tuft(c, tx + 1, y - 1, sz, 300 + q + Math.round(x), K.grassDark);
        tuft(c, tx, y, sz, 300 + q + Math.round(x), K.grass);
      }
    }
    for (const [x, y] of [[-10, -62], [-176, -98], [-270, -150], [-140, -252], [-12, -150]]) {
      for (let q = 0; q < 4; q++) {
        const tx = Math.round(x + q * 3 + 2 * r()), h = 4 + 5 * r();
        c.box(tx, y, tx + 1, y + h, K.twig);
        if (q % 2) c.box(tx + 1, y + h - 2, tx + 2, y + h - 1, K.twig);
      }
    }
    // The winter trail's crosses, one size at every depth, beside the track.
    for (const [x, y, h] of [[-222, 9, 34], [-176, -112, 34], [-128, -236, 34], [-166, -330, 34]]) trailCross(c, x, y, h, K);
    // His sledge, pulled up below the terrace: two runners turned up at the front, a deck of red slats on posts.
    {
      const x = -176, y = -10;
      c.ellipse(x, y, 15, 1.8, K.snowShade);
      c.box(x - 10, y, x + 10, y + 1, K.twig);
      c.box(x - 11, y + 1, x - 10, y + 2, K.twig);
      c.box(x - 12, y + 2, x - 11, y + 5, K.twig);
      c.box(x - 11, y + 5, x - 9, y + 6, K.twig);
      for (const px of [-6, 1, 8]) c.box(x + px, y + 1, x + px + 1, y + 4, K.twig);
      c.box(x - 9, y + 4, x + 10, y + 7, K.sledShade);
      c.box(x - 9, y + 5, x + 10, y + 7, K.sled);
      c.box(x - 9, y + 6, x + 4, y + 7, K.redLit);
      c.line(x - 12, y + 4, x - 21, y + 0.5, 1, K.rope);
    }
  }

  // ---- the hut ----
  // Its canvas: x from its middle, y up from the terrace's floor. The wall is 112 wide: the bench at its lit end,
  // the door, room for him between the door and the window, and the window.
  const HW = 56, WALL = 30, EAVE = 30, RIDGE = 56;
  const DOOR = {x0: -26, x1: -2, top: 27};
  const WIN = {x0: 34, y0: 9, x1: 52, y1: 26};
  const hut = stand(t, "hut", "hut", 184, 110, 92, 96);
  {
    const c = hut.c;
    // The terrace: dry stone, swept, its top the floor.
    c.box(-74 + 1, -9, 74 + 1, -1, H.key);
    toned(c, [[-74, -8], [74, -8], [74, 0], [-74, 0]], 0, -74, 74, (x) => Math.round(3 * smooth(-10, 66, x)), (q) => [H.stone, H.stoneB, H.stoneC, H.stoneShade][q]);
    for (const [x, y, w] of [[-70, -4, 9], [-58, -4, 13], [-42, -4, 8], [-31, -4, 12], [-16, -4, 10], [-3, -4, 9], [9, -4, 12], [24, -4, 8], [35, -4, 13], [51, -4, 9], [63, -4, 9],
      [-66, -8, 12], [-51, -8, 9], [-39, -8, 13], [-23, -8, 9], [-11, -8, 12], [4, -8, 10], [17, -8, 12], [32, -8, 9], [44, -8, 12], [59, -8, 12]]) {
      c.box(x + w, y, x + w + 1, y + 4, H.joint);
    }
    c.box(-74, -5, 74, -4, H.joint);
    c.box(-74, -1, 74, 0, H.stoneLit);
    // The step down to the snow at its lit end.
    c.box(-84, -8, -74, -4, H.stone);
    c.box(-84, -5, -74, -4, H.stoneLit);
    // The key along the wall's shade end.
    c.box(HW + 3, 0, HW + 4, WALL - 1, H.key);
    // The wall of logs, toned across in whole columns, round the window's hole.
    const toneAt = (x) => Math.round(7 * smooth(-34, HW, x));
    wall(c, -HW, 0, HW, WALL, [WIN], toneAt, (q) => H["w" + q]);
    for (let y = 5; y < WALL - 2; y += 5) {
      c.box(-HW, y, DOOR.x0 - 2, y + 1, H.seam);
      c.box(DOOR.x1 + 2, y, WIN.x0 - 2, y + 1, H.seam);
      c.box(WIN.x1 + 2, y, HW, y + 1, H.seam);
      if (y < WIN.y0 - 2 || y > WIN.y1 + 2) c.box(WIN.x0 - 2, y, WIN.x1 + 2, y + 1, H.seam);
    }
    // The eave's shadow on the wall.
    c.box(-HW, WALL - 3, WIN.x0 - 2, WALL, H.seam);
    c.box(WIN.x1 + 2, WALL - 3, HW, WALL, H.seam);
    c.box(WIN.x0 - 2, WIN.y1 + 2, WIN.x1 + 2, WALL, H.seam);
    // The logs' ends at the corners.
    for (let y = 0; y < WALL - 2; y += 5) {
      c.box(-HW - 3, y + 1, -HW, y + 5, H.wood);
      c.box(-HW - 3, y + 1, -HW, y + 2, H.w2);
      c.box(HW, y + 1, HW + 3, y + 5, H.w7);
    }
    // The door: red, in a white frame, with a small pane.
    door(c, DOOR.x0, DOOR.x1, 0, DOOR.top, {frame: H.white, leaf: H.door, leafDark: H.doorDark, glass: H.glass, brass: H.brass}, {pane: true, handle: "right"});
    // The bench by the door, 3 tall, at the wall's lit end.
    c.box(-HW + 1, 0, -HW + 3, 2, H.woodShade);
    c.box(DOOR.x0 - 6, 0, DOOR.x0 - 4, 2, H.woodShade);
    c.box(-HW, 2, DOOR.x0 - 3, 3, H.woodShade);
    c.box(-HW, 3, DOOR.x0 - 3, 4, H.woodLit);
    // The window: a white frame round the hole, a cross of bars, a sill with snow on it.
    windowFrame(c, WIN.x0, WIN.y0, WIN.x1, WIN.y1, {frame: H.white, frameShade: H.whiteShade}, {bars: [1, 1]});
    c.box(WIN.x0 - 4, WIN.y0 - 4, WIN.x1 + 4, WIN.y0 - 2, H.woodShade);
    c.box(WIN.x0 - 4, WIN.y0 - 3, WIN.x1 + 4, WIN.y0 - 2, H.snow);
    c.box(WIN.x0 - 3, WIN.y0 - 2, WIN.x0 + 4, WIN.y0 - 1, H.snowLit);
    // His skis and poles, stood in the snow at the terrace's lit end: two skis with their tips turned out and a
    // binding each, two poles with their baskets.
    for (const [x, top, a, d] of [[-82, 33, H.ski, -1], [-77, 31, H.ski, 1]]) {
      c.box(x, -6, x + 3, top, a);
      c.box(x + 2, -6, x + 3, top, H.skiDark);
      c.poly([[x, top], [x + 3, top], [x + 1.5 + d * 2.5, top + 5], [x + 1.5 + d * 3.5, top + 5], [x + 1.5 + d * 3.5, top + 4]], a);
      c.box(x, 10, x + 3, 13, H.seam);
    }
    for (const x of [-88, -72]) {
      c.box(x, -5, x + 1, 22, H.woodShade);
      c.box(x - 1, -2, x + 2, -1, H.seam);
      c.box(x, 22, x + 1, 25, H.door);
    }
    // The woodpile under the eave at the wall's shade end, snow on it.
    c.box(HW + 4, 0, HW + 26, 17, H.woodShade);
    for (let row = 0; row < 4; row++) {
      for (let col = 0; col < 5; col++) {
        const x = HW + 6.5 + col * 4.4 + (row % 2) * 2, y = 2.5 + row * 4;
        if (x > HW + 24) continue;
        c.ellipse(x, y, 2.1, 2.1, col < 2 ? H.woodLit : H.wood);
        c.box(Math.round(x) - 0.5, Math.round(y) - 0.5, Math.round(x) + 0.5, Math.round(y) + 0.5, H.woodShade);
      }
    }
    c.box(HW + 3, 0, HW + 4, 19, H.seam);
    c.box(HW + 26, 0, HW + 27, 19, H.seam);
    c.poly([[HW + 2, 17], [HW + 28, 17], [HW + 27, 20], [HW + 20, 21.5], [HW + 9, 21.5], [HW + 3, 20]], H.snow);
    c.poly([[HW + 2, 17], [HW + 12, 17], [HW + 9, 21.5], [HW + 3, 20]], H.snowLit);
    c.box(HW + 18, 17, HW + 28, 18, H.snowShade);
    // Snow swept up against the terrace's ends and along the wall's foot.
    c.ellipse(-80, -8, 12, 3, H.snow);
    c.ellipse(-84, -7.4, 6, 1.4, H.snowLit);
    c.ellipse(70, -1, 16, 4, H.snow);
    c.ellipse(64, 0.4, 8, 1.6, H.snowLit);
    c.ellipse(80, -1.6, 8, 2, H.snowShade);
  }
  const roofPlate = stand(t, "roof", "roof", 184, 110, 92, 96);
  {
    const c = roofPlate.c;
    // The chimney behind the ridge: stone, lit to the left, a slab on it and snow on the slab.
    c.box(15, RIDGE - 4, 31, 76, R.key);
    c.box(14, RIDGE - 4, 22, 76, R.stone);
    c.box(22, RIDGE - 4, 30, 76, R.stoneShade);
    c.box(14, RIDGE - 4, 16, 76, R.stoneLit);
    for (const y of [64, 70]) c.box(14, y, 30, y + 1, R.stoneShade);
    c.box(18, 66, 19, 70, R.stoneShade);
    c.box(25, 60, 26, 64, R.stone);
    c.box(12, 76, 32, 78, R.timber);
    c.poly([[12, 78], [32, 78], [31, 80], [26, 81.5], [17, 81.5], [13, 80]], R.s2);
    c.poly([[12, 78], [20, 78], [17, 81.5], [13, 80]], R.s0);
    // The roof's own boards, where they show at its ends, and the board along the eave.
    c.poly([[-HW - 8, EAVE - 2], [-HW - 4, EAVE - 2], [-HW - 1, RIDGE + 1], [-HW - 5, RIDGE + 1]], R.board);
    c.poly([[HW + 8, EAVE - 2], [HW + 4, EAVE - 2], [HW + 1, RIDGE + 1], [HW + 5, RIDGE + 1]], R.timber);
    c.box(-HW - 7 + 1, EAVE - 4, HW + 7 + 1, EAVE - 1, R.key);
    c.box(-HW - 7, EAVE - 3, HW + 7, EAVE, R.timber);
    c.box(-HW - 7, EAVE - 1, 20, EAVE, R.board);
    // The snow on the roof: a thick slab from the eave to over the ridge, rounded at its lip and its top.
    const slab = [
      [-HW - 9, EAVE + 1], [-HW - 10, EAVE + 4], [-HW - 7, RIDGE - 4], [-HW - 3, RIDGE + 3], [-40, RIDGE + 5.5], [-20, RIDGE + 6], [2, RIDGE + 5.4], [24, RIDGE + 6.2],
      [44, RIDGE + 5.2], [HW + 2, RIDGE + 3.4], [HW + 6, RIDGE - 3], [HW + 10, EAVE + 4], [HW + 9, EAVE + 1], [40, EAVE - 0.2], [10, EAVE + 0.8], [-22, EAVE - 0.4], [-46, EAVE + 0.6],
    ];
    c.poly(shift(slab, 1.5, -1.5), R.key);
    toned(c, slab, 0, -HW - 10, HW + 10, (x) => Math.round(5 * smooth(-30, HW + 10, x)), (q) => R["s" + q]);
    // Its lip in shade over the eave, and what the wind has done to its top.
    c.poly([[-HW - 9, EAVE + 1], [-46, EAVE + 0.6], [-22, EAVE - 0.4], [10, EAVE + 0.8], [40, EAVE - 0.2], [HW + 9, EAVE + 1], [HW + 9, EAVE + 2.6], [40, EAVE + 1.6], [10, EAVE + 2.6], [-22, EAVE + 1.6], [-46, EAVE + 2.4], [-HW - 9, EAVE + 2.6]], R.lip);
    c.ellipse(-30, RIDGE - 5, 22, 2, R.s0);
    c.ellipse(-22, RIDGE - 7.6, 24, 1, R.s2);
    c.ellipse(34, RIDGE - 9, 18, 1.6, R.s3);
    c.ellipse(30, RIDGE - 11, 20, 0.9, R.s5);
    c.ellipse(-44, EAVE + 9, 10, 1.2, R.s2);
    // Icicles along the eave: whole columns, uneven, none over the window or where he stands.
    const r = rng(41);
    for (let x = -HW - 5; x < HW + 6; x += 3 + Math.round(4 * r())) {
      const len = 2 + Math.round(4 * r());
      if (x > 2 && x < 56) continue;
      c.box(x, EAVE - 3 - Math.min(len, x < -27 ? 4 : 6), x + 1, EAVE - 3, R.ice);
    }
  }

  // ---- places, the routine, the alarm ----
  const at = (x, y) => ({x: Math.round(-(HUT.x + x)), y: HUT.floor + y, fromRight: true});
  t.place("bench", at(-53, 0));
  t.place("window", at(2, 0));
  t.place("chimney", {x: -(HUT.x + 22), y: HUT.floor + 83, fromRight: true});
  // The door's small pane, which glows faintly in the dark: its middle (the kit's door puts it 0.58 of the way up).
  t.place("pane", {x: -(HUT.x + (DOOR.x0 + DOOR.x1) / 2), y: HUT.floor + Math.round(DOOR.top * 0.58) + 3, fromRight: true});
  const lamp = windowLamp(t, "glass", "hut", WIN, HUT.x, HUT.floor, {glass: H.glass, glassLit: H.glassLit});
  t.path("bench", "window", "walk");
  t.routine([{name: "idle", when: "always", place: "bench", pose: "sit", facingRight: false}]);
  t.alarm({place: "window", pose: "lantern", beamLayer: "beam"});

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "behind", kind: "eventsBehind", cadence: 1});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [...far, tor.item("tor", 0, 0), ground.item("ground", 0, 0), ...scatter.items]});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: lamp.beam});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [lamp.glassItem, hut.item("hut", HUT.x, HUT.floor), roofPlate.item("roof", HUT.x, HUT.floor)]});
  t.layer({name: "lights", kind: "lights", cadence: 2, params: {fade: 4, lights: [
    {at: "pane", color: "#ffb860", radius: 9, strength: 0.34, breath: {seconds: 13.5, depth: 0.3}, when: ["dark"]},
  ]}});
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "chimney", size: 9, strength: 0.7}});
  t.layer({name: "life", kind: "sprites", cadence: 4, items: [raven.item("raven", RAVEN.x, RAVEN.y)]});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}

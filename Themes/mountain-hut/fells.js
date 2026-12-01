// The mountain: the far peaks, pale, toothed, each rank dissolving toward the text; the tor the hut stands in the lee
// of; the snow of the shelf and the field falling from it toward the eye, with its edge toward the text; and what
// stands in the snow (drifts, outcrops, boulders, dry grass, twigs, the cairn at the brow). The slope's track and
// gates and his sledge are drawn into the same plates by the parts that own them (slope.js, things.js).

// A range's ridge over its base line at x: the highest of its peaks' two slopes, a little broken.
function massifRidge(o) {
  const tri = (x, p) => o.base + (p[1] - o.base) * Math.pow(Math.max(0, 1 - (x < p[0] ? (p[0] - x) / p[2] : (x - p[0]) / p[3])), 1.28);
  const rough = (x) => 2.4 * Math.sin(x / 7.1 + o.seed) + 1.7 * Math.sin(x / 3.3 + 2 * o.seed) + 2.2 * Math.sin(x / 17 + 3 * o.seed);
  return (x) => {
    let y = o.base, apex = false;
    for (const p of o.peaks) {
      const q = tri(x, p);
      if (q > y) { y = q; apex = Math.abs(x - p[0]) < 3; }
    }
    return y + (apex ? 0 : rough(x) * Math.min(1, (y - o.base) / 26));
  };
}
// The x the ridge is drawn through, every 5 points and at each top: between them its line is straight.
function massifXs(o) {
  const xs = [];
  for (let x = o.x0; x <= o.x1; x += 5) xs.push(x);
  for (const p of o.peaks) if (p[0] > o.x0 && p[0] < o.x1) xs.push(p[0]);
  return xs.sort((a, b) => a - b);
}
// The ridge as the plate draws it: straight between the x it is drawn through.
function drawnRidge(o) {
  const ridge = massifRidge(o), xs = massifXs(o);
  return (x) => {
    let k = 0;
    while (k + 2 < xs.length && xs[k + 1] <= x) k++;
    const a = xs[k], b = xs[k + 1], f = Math.max(0, Math.min(1, (x - a) / (b - a)));
    return ridge(a) + (ridge(b) - ridge(a)) * f;
  };
}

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
  const ridge = massifRidge(o), xs = massifXs(o);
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

// The mountain's plates, back to front: the three far ranks, the tor, the snow and the scatter. `slope` draws the
// track into the snow and the gates into the scatter; `things` draws the bare patch and the sledge into the scatter.
function fellParts(t, ctx, slope, things) {
  const {EDGE, FADE} = ctx;
  const {rankInks, Sn, K, T} = ctx.I;
  const smooth = ctx.sky.smoothstep;
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);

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
  const ridges = [];
  RANKS.forEach((o, r) => {
    const W = 664, Hh = o.top + 4 - o.foot;
    const s = stand(t, "rank" + r, "far" + r, W, Hh, W, o.top + 4);
    const range = Object.assign({x0: -660, x1: 0, full: FADE.full, lift: 26}, o);
    massif(s.c, range, rankInks[r]);
    ridges.push(drawnRidge(range));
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
    slope.track(c);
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
    // The bare patch below the terrace, lying on the snow.
    things.patch(c);
    // The brow at the shelf's end, with the cairn on it, left of where he stands at the slope's crest (routine.js,
    // `skis`): its right edge 2 or more clear of him on every row he covers.
    outcrop(c, -260, -16, 46, 30, 31, K, "block");
    {
      const cx = -257, cy = 15;
      for (const [dx, dy, rx, ry, a] of [[0, 0, 8, 3, K.k4], [-1, 4, 6.5, 2.6, K.k2], [1, 8, 5, 2.4, K.k5], [0, 11.5, 3.6, 2, K.k1], [0.5, 14.5, 2.4, 1.6, K.k3]]) {
        c.ellipse(cx + dx + 1, cy + dy - 1, rx, ry, K.key);
        c.ellipse(cx + dx, cy + dy, rx, ry, a);
        c.ellipse(cx + dx - rx * 0.3, cy + dy + ry * 0.4, rx * 0.5, ry * 0.4, K.k0);
      }
      c.ellipse(cx + 0.5, cy + 16.4, 2.6, 1.4, K.snow);
    }
    // Outcrops down the field. Those under 960 x 600's lower edge (seen at full screen) stand clear of his way out
    // to the lift's foot and of the lift's line (slope.js); so do the boulders, tufts and twigs below.
    for (const [x, y, w, h, seed, form] of [[-52, -52, 56, 16, 32, "slab"], [-204, -84, 36, 22, 33, "wedge"],
      [-236, -168, 46, 30, 35, "block"], [-34, -214, 80, 46, 36, "wedge"], [-108, -264, 104, 40, 37, "slab"], [-156, -352, 70, 40, 38, "block"],
      [-70, -338, 96, 52, 39, "wedge"]]) {
      outcrop(c, x, y, w, h, seed, K, form);
    }
    // The jump he lands on from the roof, built of planks like the hut where a slab of rock stood: two posts and a
    // brace under a plank deck that runs back up the slope, snow packed on its upper half, and a red flag beside it.
    // Its lip is the deck's near edge, 11 over its foot; his line comes straight down onto it from the roof's eave.
    {
      const x = -96, y = -137;
      c.ellipse(x + 3, y - 1, 25, 3, K.snowShade);
      c.poly([[x - 17, y], [x + 17, y], [x + 16, y + 12], [x - 16, y + 12]], K.snowDeep);
      c.box(x - 18, y, x - 15, y + 12, K.poleShade);
      c.box(x + 15, y, x + 18, y + 12, K.poleShade);
      c.poly([[x - 15, y + 1], [x - 13, y + 1], [x + 15, y + 10], [x + 15, y + 12]], K.poleShade);
      c.poly([[x - 18, y + 11], [x + 18, y + 11], [x + 11, y + 27], [x - 11, y + 27]], K.pole);
      for (const [py, half] of [[15, 16.2], [18, 14.9], [21, 13.6], [24, 12.3]]) c.box(x - half, y + py, x + half, y + py + 1, K.poleShade);
      c.poly([[x - 14.5, y + 19], [x + 14.5, y + 19], [x + 11, y + 27], [x - 11, y + 27]], K.snow);
      c.poly([[x - 14.5, y + 19], [x - 7, y + 19], [x - 5, y + 27], [x - 11, y + 27]], K.snowLit);
      c.box(x - 18, y + 11, x + 18, y + 13, K.ledge);
      c.box(x - 18, y + 11, x + 18, y + 12, K.pole);
      c.box(x + 26, y, x + 27, y + 20, K.poleShade);
      c.poly([[x + 27, y + 20], [x + 34, y + 17.5], [x + 27, y + 15]], K.red);
      c.poly([[x + 27, y + 20], [x + 31, y + 18.5], [x + 27, y + 17.5]], K.redLit);
    }
  }
  // The smaller things.
  {
    const c = scatter, r = rng(10);
    // Boulders, round under their snow.
    const boulder = {key: K.key, stone: K.k3, stoneShade: K.k6, stoneLit: K.k1, moss: K.snow, mossLit: K.snowLit};
    for (const [x, y, rx, ry] of [[-158, -40, 7, 5], [-20, -96, 10, 7], [-150, -116, 9, 6], [-228, -112, 8, 5], [-232, -198, 14, 9],
      [-170, -300, 12, 8], [-250, -246, 13, 8], [-215, -340, 15, 10], [-20, -288, 16, 11]]) {
      stone(c, x, y, rx, ry, boulder, 0.5);
      c.ellipse(x - rx * 0.2, y, rx * 1.3, 1.6, K.snow);
    }
    // Dry grass and bare twigs through the snow, mostly by the rocks; the tufts by the slab under the hut stand right
    // of his line down from the roof's eave to the jump (his left edge at -108, 23 wide).
    for (const [x, y, n] of [[-66, -53, 3], [-28, -53, 2], [-214, -88, 2], [-134, -139, 3], [-60, -139, 2], [-212, -169, 2], [-84, -215, 4], [2, -215, 2],
      [-266, -288, 3], [-132, -279, 3], [-120, -339, 3], [-160, -48, 1], [-40, -160, 2], [-128, -212, 2]]) {
      for (let q = 0; q < n; q++) {
        const tx = x + (q - n / 2) * 6 + 3 * r(), sz = 3.5 + 3 * r() + 3 * (-y / 330);
        tuft(c, tx + 1, y - 1, sz, 300 + q + Math.round(x), K.grassDark);
        tuft(c, tx, y, sz, 300 + q + Math.round(x), K.grass);
      }
    }
    for (const [x, y] of [[-10, -62], [-152, -95], [-246, -130], [-150, -272], [-12, -150]]) {
      for (let q = 0; q < 4; q++) {
        const tx = Math.round(x + q * 3 + 2 * r()), h = 4 + 5 * r();
        c.box(tx, y, tx + 1, y + h, K.twig);
        if (q % 2) c.box(tx + 1, y + h - 2, tx + 2, y + h - 1, K.twig);
      }
    }
    slope.gates(c);
    things.sled(c);
  }

  // The ranks' ridges as drawn, nearest last, for what goes behind them (neighbours.js, the fox).
  return {items: [...far, tor.item("tor", 0, 0), ground.item("ground", 0, 0), ...scatter.items], ridges};
}

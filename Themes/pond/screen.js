// The pond over a whole screen, the still cove: the same pond as the strip's, its motifs at the strip's size, as a
// layout with layout.js's keys, LAYOUTS.screen. This source runs after layout.js, so it may use pond.js's helpers as
// it is read.
//
// The screen's canvas is 576 × 376 cells of 3 pt, 1 728 × 1 128 pt, which is 7.2 × 4.7 strip widths: x runs from the
// canvas's left edge (origin "left") and y down from its top, in strip widths of 240 pt as everywhere in the pond. The
// focus is the lotus's centre, so a view of any size keeps the lotus at the same share of itself as of the canvas.

// A shore's margin of pads round a centre, between the angles a0 and a1 (radians, y down, so a quarter turn points
// down the screen): `count` pads at seeded places, each between the inner edge `inner(a)` and the outer `outer(a)`, the
// outer cut where the canvas ends a little beyond its edge, so that the margin runs on out of sight. They lie thickest
// toward the outer edge, the shore, and are larger there, thinning and growing smaller toward the open water; no
// pad lies over another by more than the margin lets it (more at the shore, less toward the water), so its edges are
// ragged and water shows between its pads, and none lies over the water `open` keeps clear ({x, y, r} each). A margin
// that cannot hold its count stops the bake.
function marginBed(seed, centre, a0, a1, count, inner, outer, open = []) {
  const r = mulberry(seed), out = [], W = 7.2, H = 4.7;
  // How far from the centre the canvas ends along an angle, and a little more.
  const edge = (a) => {
    const c = Math.cos(a), s = Math.sin(a);
    const tx = c > 1e-6 ? (W - centre[0]) / c : c < -1e-6 ? -centre[0] / c : 1e9;
    const ty = s > 1e-6 ? (H - centre[1]) / s : s < -1e-6 ? -centre[1] / s : 1e9;
    return Math.min(tx, ty) + 0.12;
  };
  for (let tries = 0; out.length < count && tries < 40000; tries++) {
    const a = a0 + (a1 - a0) * r(), lo = inner(a), hi = Math.min(outer(a), edge(a));
    if (hi <= lo) continue;
    const u = Math.pow(r(), 0.3), rho = lo + (hi - lo) * u;
    const pad = { x: centre[0] + Math.cos(a) * rho, y: centre[1] + Math.sin(a) * rho,
      r: Math.round((0.075 + 0.035 * u + (0.03 + 0.03 * u) * r()) * 1000) / 1000, n: Math.round(r() * TAU * 10) / 10 };
    // At the shore the pads crowd and lie partly over each other; toward the water they keep apart.
    const near = 0.95 - 0.27 * u;
    if (out.some((o) => Math.hypot(o.x - pad.x, o.y - pad.y) < near * (o.r + pad.r))) continue;
    if (open.some((o) => Math.hypot(o.x - pad.x, o.y - pad.y) < o.r + 0.6 * pad.r)) continue;
    out.push(pad);
  }
  if (out.length < count) throw new Error("pond: a margin of " + count + " pads found room for " + out.length);
  // Outer first, the shore's old pads under the younger ones that reach into the water.
  return out.sort((p, q) => Math.hypot(q.x - centre[0], q.y - centre[1]) - Math.hypot(p.x - centre[0], p.y - centre[1]));
}

// The still cove. The lotus lies at (38 %, 46 %), in the lee under the willow, where the willow's shade gives way to
// open water, on four pads of its own with the buds. Round it the pads close in a crescent: the margin of the cove's
// shore, which runs down the left edge under the willow, along the bottom, and hooks back up toward (50 %, 60 %),
// thick at the shore and thinning toward the lotus, with two openings of water into it; the cove's mouth opens up and
// to the right, onto the open half of the pond. A few pads lie low on the right. The willow hangs over the left third,
// longest over the shore, and a few short twigs reach out toward the middle. The red koi comes out of the cove through
// its mouth and goes a wide round in the open water; the gold follows the crescent's inside, there and back; the grey
// goes a long low round on the right, under the pads there and in at the hook's outer edge, clear of the way the
// event's pair swim below the lotus, so that it never crosses them whenever the pair come.
LAYOUTS.screen = (() => {
  const W = 7.2, H = 4.7;
  const lotus = { x: 0.38 * W, y: 0.46 * H, r: .125 };
  const C = [lotus.x, lotus.y], deg = Math.PI / 180;
  // The crescent runs from the upper left (a 207°, under the willow) round the left and the bottom to its hook at 32°,
  // reaching toward (50 %, 60 %).
  const A0 = 32 * deg, A1 = 207 * deg;
  // Its inner edge: nearest the lotus below and to the left of it, farther at the hook and under the willow.
  const inner = (a) => {
    const d = a / deg;
    return 0.78 + 0.32 * smooth(150, 207, d) + 0.18 * (1 - smooth(32, 75, d)) + 0.22 * vnoise(d / 14, 3.7);
  };
  // Its outer edge, the shore, out to the canvas's edge round the left and the bottom; the hook is a narrow tongue.
  const outer = (a) => inner(a) + 0.32 + 2.2 * smooth(40, 105, a / deg);
  // A point on the crescent's inside, `by` in from its inner edge, for the gold's way.
  const inside = (d, by) => {
    const a = d * deg, rho = inner(a) - by;
    return [Math.round((C[0] + Math.cos(a) * rho) * 100) / 100, Math.round((C[1] + Math.sin(a) * rho) * 100) / 100];
  };
  return {
    canvas: { columns: 576, rows: 376, focus: [0.38, 0.46], densities: [1, 1.5] },
    origin: "left",
    pads: [
      // The crescent, the shore's pads first; two openings of water lie in it, below the lotus and at its left.
      ...marginBed(71, C, A0, A1, 130, inner, outer, [{ x: 2.05, y: 3.30, r: .20 }, { x: 1.30, y: 2.45, r: .17 }]),
      // A few low on the right.
      { x: 5.40, y: 3.40, r: .12, n: 3.9 }, { x: 5.68, y: 3.62, r: .10, n: 1.2 }, { x: 5.98, y: 3.36, r: .14, n: 5.1 },
      { x: 6.20, y: 3.70, r: .11, n: 2.4 }, { x: 5.86, y: 3.90, r: .13, n: .5 },
      // The lotus's four: one under each bud, one below, and last the one it stands on.
      { x: lotus.x - .27, y: lotus.y + .10, r: .11, n: 5.0 }, { x: lotus.x + .22, y: lotus.y + .27, r: .12, n: .8 },
      { x: lotus.x - .08, y: lotus.y + .40, r: .10, n: 3.6 }, { x: lotus.x - .02, y: lotus.y + .13, r: .17, n: 2.2 },
    ],
    lotus,
    buds: [{ x: lotus.x - .25, y: lotus.y + .06, r: .036 }, { x: lotus.x + .20, y: lotus.y + .22, r: .042 }],
    // Twenty-one stems over the left third, longest over the shore, some down to 32 % of the height, and three short
    // twigs reaching toward the middle. None reaches the lit lotus's light or the urgency's rings.
    willow: (() => {
      const r = mulberry(17), out = [];
      for (let i = 0; i < 21; i++) {
        const x = 0.05 + 2.25 * (i + 0.2 + 0.6 * r()) / 21, crown = Math.exp(-Math.pow((x - 0.95) / 0.85, 2));
        out.push({ x, len: 0.42 + 1.18 * crown * (0.6 + 0.4 * r()), ph: r() * TAU, tone: r() });
      }
      for (let i = 0; i < 3; i++) {
        const x = 2.45 + 0.85 * (i + 0.2 + 0.6 * r()) / 3;
        out.push({ x, len: 0.22 + 0.22 * r(), ph: r() * TAU, tone: r() });
      }
      return out;
    })(),
    // Deepest first, the order they are drawn in. Each is the strip's fish on a longer path, once round in at most
    // 290 s.
    koi: [
      { name: "koi-grey", coat: "grey", len: .22, wid: .030, beat: 1.25, speed: .070, depth: .46, seed: 9.3, start: 1.1,
        pts: [[4.20, 3.64], [4.90, 3.62], [5.50, 3.60], [6.05, 3.66], [6.42, 3.86], [6.25, 4.10], [5.60, 4.20],
          [4.90, 4.16], [4.30, 4.08], [3.98, 3.88]] },
      { name: "koi-gold", coat: "yamabuki", len: .28, wid: .040, beat: 1.05, speed: .060, depth: .30, seed: 4.1, start: 0.4,
        // Along the crescent's inside and back; at each end it turns in a round of about half its length across, open
        // water above the hook and under the willow, so its body bends in a C and never folds back on itself.
        pts: [[1.58, 1.84], [1.65, 2.08], inside(170, .02), inside(140, -.04), inside(110, -.04), inside(80, -.02),
          [3.28, 2.90], [3.46, 2.76], [3.49, 2.60], [3.40, 2.48], [3.25, 2.46], [3.10, 2.56], [2.86, 2.76],
          inside(105, .22), inside(135, .24), inside(165, .28), [1.98, 2.06], [1.97, 1.84], [1.92, 1.66], [1.81, 1.55],
          [1.67, 1.55], [1.58, 1.66]] },
      { name: "koi-red", coat: "kohaku", len: .34, wid: .046, beat: .95, speed: .085, depth: .16, seed: 1.7, start: 2.6,
        pts: [[2.10, 2.05], [2.35, 2.62], [2.95, 2.80], [3.55, 2.62], [4.20, 3.05], [5.00, 3.40], [5.95, 3.20],
          [6.30, 2.70], [6.32, 1.95], [5.95, 1.30], [5.25, .98], [4.30, 1.08], [3.60, 1.40], [3.00, 1.52],
          [2.45, 1.62]] },
    ],
    perch: [lotus.x + 0.065, lotus.y - 0.055],
    // It comes in from above the canvas's top, over the open water right of the willow, and bends down to the lotus.
    flyIn: [[3.70, -0.15], [3.40, 1.20]],
    rain: 1015,
    halo: 2.7,
    // The small event: a pair of young koi come out from under the hook of pads below the lotus, where each lies wholly
    // hidden, at a koi's pace, `pace` points a second. The kohaku rises from the hook's lower part heading north; the
    // gold waits `delay` seconds and comes out of the hook's upper end heading west. They meet below the lotus and swim
    // side by side for a few seconds, then part: the kohaku turns down first into the shore's pads, and the gold swims
    // on and goes in after it. Each rises over `rise` seconds and sinks over its last `sinks`; each path's first and
    // last points only bend its ends.
    pair: { seconds: 30, pace: 14.9, depth: .22, fish: [
      { coat: "kohaku", len: .25, wid: .034, beat: .95, depth: .2, seed: 2.3, delay: 0, rise: 2, sinks: 2,
        pts: [[3.485, 4.338], [3.443, 4.041], [3.394, 3.694], [3.377, 3.575], [3.33, 3.45], [3.22, 3.37],
          [3.08, 3.34], [2.97, 3.36], [2.89, 3.41], [2.85, 3.50], [2.85, 3.66], [2.846, 3.893],
          [2.542, 4.067], [2.439, 4.127]] },
      { coat: "yamabuki", len: .24, wid: .032, beat: 1.05, depth: .24, seed: 5.2, delay: 2.2, rise: 2, sinks: 2,
        pts: [[4.055, 3.119], [3.755, 3.119], [3.419, 3.119], [3.299, 3.119], [3.18, 3.17], [3.04, 3.21],
          [2.90, 3.25], [2.78, 3.32], [2.66, 3.45], [2.525, 3.695], [2.287, 3.933], [2.202, 4.017]] },
    ] },
  };
})();

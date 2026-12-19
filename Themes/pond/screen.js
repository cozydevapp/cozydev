// The pond over a whole screen: compositions of the same pond, its motifs at the strip's size, each a layout with
// layout.js's keys, and LAYOUTS.screen the one the value `composition` names. This source runs after layout.js, so it
// may use pond.js's helpers as it is read.
//
// The screen's canvas is 576 × 376 cells of 3 pt, 1 728 × 1 128 pt, which is 7.2 × 4.7 strip widths: x runs from the
// canvas's left edge (origin "left") and y down from its top, in strip widths of 240 pt as everywhere in the pond. The
// focus is the lotus's centre, so a view of any size keeps the lotus at the same share of itself as of the canvas.
const COMPOSITIONS = {};

// A bed of pads grown from its root toward its tip: `count` pads at seeded places along the way, each within the bed's
// half width at that share of the way (`halfWidth(t)`, t 0 at the root and 1 at the tip), smaller toward the tip, and
// none lying more than a little over another, so the bed's edges are ragged and water shows between its pads; no pad
// lies over the water `open` keeps clear ({x, y, r} each). Root first, the order they are drawn in. A bed that cannot
// hold its count stops the bake rather than come out thinner than asked.
function bed(seed, root, tip, count, halfWidth, open = []) {
  const r = mulberry(seed), out = [];
  const dx = tip[0] - root[0], dy = tip[1] - root[1], len = Math.hypot(dx, dy), ux = dx / len, uy = dy / len;
  for (let tries = 0; out.length < count && tries < 4000; tries++) {
    const t = Math.pow(out.length / (count - 1), 0.85) * (0.9 + 0.1 * r()), side = (r() * 2 - 1) * halfWidth(t);
    const pad = { x: root[0] + dx * t - uy * side, y: root[1] + dy * t + ux * side,
      r: Math.round((0.08 + (0.1 - 0.04 * t) * r()) * 1000) / 1000, n: Math.round(r() * TAU * 10) / 10 };
    if (out.some((o) => Math.hypot(o.x - pad.x, o.y - pad.y) < 0.82 * (o.r + pad.r))) continue;
    if (open.some((o) => Math.hypot(o.x - pad.x, o.y - pad.y) < o.r + 0.6 * pad.r)) continue;
    out.push(pad);
  }
  if (out.length < count) throw new Error("pond: a bed of " + count + " pads found room for " + out.length);
  return out;
}

// The diagonal pond. The lotus lies at (61 %, 38 %) on the tip of a spit of pads that grows in from the upper right
// corner, the buds behind it; a smaller bed comes in from the lower left corner along the bottom, bent away from the
// spit's line, and three lone pads lie far from both and off that line. In front of the lotus the water opens down and
// to the left. The willow hangs over the left part, with a gap where the sky shows in the water. The red koi swims a
// long S from the lower left past the lotus to under the spit and comes back lower down; the gold a shorter bow the
// other way through the middle; the grey keeps deeper, in the lower right quarter. The spit swells past its middle
// and holds a pool of open water, the beds' outer edges are ragged and water opens inside them, so the diagonal does
// not read as a stream.
COMPOSITIONS.diagonal = () => {
  const W = 7.2, H = 4.7;
  const lotus = { x: 0.61 * W, y: 0.38 * H, r: .125 };
  return {
    canvas: { columns: 576, rows: 376, focus: [0.61, 0.38], densities: [1, 1.5] },
    origin: "left",
    pads: [
      // The spit, from its root in the upper right corner to its tip under the lotus, root first so that the pads
      // nearer the lotus lie over those behind them; then the pad the lotus stands on.
      // Its half width swells again past its middle, and a pool of open water lies inside it nearer the root.
      ...bed(31, [7.05, .10], [lotus.x + .11, lotus.y - .06], 30,
        (t) => .14 + .62 * Math.pow(1 - t, 1.2) + .26 * Math.exp(-Math.pow((t - .55) / .14, 2)),
        [{ x: 6.20, y: .62, r: .20 }]),
      { x: lotus.x - .02, y: lotus.y + .13, r: .17, n: 2.2 },
      // The bed from the lower left corner, bent along the bottom away from the spit's line.
      ...bed(47, [.15, 4.45], [2.40, 4.00], 19, (t) => .16 + .42 * Math.pow(1 - t, 1.1)),
      // Three alone in the open water, off the line the spit points along.
      { x: 1.80, y: 2.05, r: .10, n: 4.2 }, { x: 6.30, y: 2.50, r: .12, n: 1.3 }, { x: 3.32, y: 3.62, r: .085, n: 2.6 },
    ],
    lotus,
    buds: [{ x: lotus.x + .22, y: lotus.y - .16, r: .036 }, { x: lotus.x + .34, y: lotus.y - .02, r: .042 }],
    // Eighteen stems between 8 % and 39 % of the width, longest at the left, with a gap between 22 % and 27 %.
    willow: (() => {
      const r = mulberry(11), out = [];
      const spans = [[0.08 * W, 0.22 * W, 10], [0.27 * W, 0.39 * W, 8]];
      for (const [from, to, n] of spans) {
        for (let i = 0; i < n; i++) {
          const x = from + (to - from) * (i + 0.2 + 0.6 * r()) / n, along = (x - 0.08 * W) / (0.31 * W);
          out.push({ x, len: 0.55 + (1 - 0.55 * along) * (0.4 + 0.65 * r()), ph: r() * TAU, tone: r() });
        }
      }
      return out;
    })(),
    // Deepest first, the order they are drawn in. Each is the strip's fish on a longer path, once round in at most
    // 290 s.
    koi: [
      { name: "koi-grey", coat: "grey", len: .22, wid: .030, beat: 1.25, speed: .070, depth: .46, seed: 9.3, start: 1.1,
        pts: [[4.40, 3.20], [5.00, 2.86], [5.80, 2.96], [6.40, 2.70], [6.82, 3.10], [6.60, 3.70], [6.00, 3.62],
          [5.50, 3.96], [5.90, 4.30], [5.20, 4.36], [4.50, 4.06], [4.06, 3.66]] },
      { name: "koi-gold", coat: "yamabuki", len: .28, wid: .040, beat: 1.05, speed: .060, depth: .30, seed: 4.1, start: 0.4,
        pts: [[2.20, 1.45], [2.90, 1.86], [3.50, 2.40], [4.20, 2.86], [5.00, 3.00], [5.45, 2.75], [5.20, 2.46],
          [4.40, 2.50], [3.75, 2.06], [3.20, 1.50], [2.65, 1.18], [2.25, 1.18]] },
      { name: "koi-red", coat: "kohaku", len: .34, wid: .046, beat: .95, speed: .085, depth: .16, seed: 1.7, start: 2.6,
        pts: [[1.08, 3.29], [1.60, 2.80], [2.45, 2.90], [3.10, 2.78], [3.67, 2.44], [4.15, 2.30], [4.85, 2.35],
          [5.45, 2.00], [5.75, 1.45], [6.05, 1.08], [6.45, .95], [6.70, 1.25], [6.55, 1.85], [6.00, 2.55],
          [5.20, 3.05], [4.30, 3.25], [3.40, 3.45], [2.50, 3.75], [1.70, 3.85], [1.15, 3.75], [.85, 3.50]] },
    ],
    perch: [lotus.x + 0.065, lotus.y - 0.055],
    // It comes in from above the canvas's top, over the spit, and bends down to the lotus.
    flyIn: [[4.95, -0.15], [4.10, 0.95]],
    rain: 1015,
    halo: 2.7,
    // The small event's two motion tests, in this pond's places (units as above).
    events: {
      // The gust: its patch's middle crosses at `y`, bending by `bend`, at `speed` a second; `along` and `across` its
      // half measures; `leaves` let go of the willow and are carried at about `carry` a second.
      gust: { seconds: 18, speed: .6, y: 1.5, bend: .1, along: .65, across: .62, leaves: 9, carry: .55 },
      // The pair: out from under the spit's middle, along its lower edge side by side; the kohaku turns up in under the
      // pads above and sinks there, the gold swims on over the right edge. Each path's first and last points only bend
      // its ends.
      pair: { seconds: 30, fish: [
        { coat: "kohaku", len: .30, wid: .041, beat: .95, depth: .2, seed: 2.3, rise: 3, slows: 11, sinks: 5,
          pts: [[5.22, 1.20], [5.42, 1.24], [5.62, 1.28], [5.84, 1.34], [6.00, 1.40], [6.26, 1.50], [6.46, 1.54],
            [6.58, 1.42], [6.50, 1.20], [6.40, 1.00], [6.34, .91], [6.30, .85], [6.27, .77]] },
        { coat: "yamabuki", len: .27, wid: .038, beat: 1.05, depth: .24, seed: 5.2, rise: 3,
          pts: [[5.26, 1.40], [5.46, 1.43], [5.66, 1.45], [5.88, 1.49], [6.04, 1.56], [6.30, 1.66], [6.58, 1.75],
            [6.90, 1.82], [7.24, 1.86], [7.60, 1.88], [7.86, 1.89]] },
      ] },
    },
  };
};

// A shore's margin of pads round a centre, between the angles a0 and a1 (radians, y down, so a quarter turn points
// down the screen): `count` pads at seeded places, each between the inner edge `inner(a)` and the outer `outer(a)`, the
// outer cut where the canvas ends a little beyond its edge, so that the margin runs on out of sight. They lie thickest
// toward the outer edge, the shore, and are larger there, thinning and growing smaller toward the open water; as in
// bed(), no pad lies over another by more than the margin lets it (more at the shore, less toward the water) and
// none over the water `open` keeps clear. A margin that cannot hold its count stops the bake.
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
// goes almost level across the lower half, under the hook and the pads on the right.
COMPOSITIONS.cove = () => {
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
        pts: [[1.75, 3.55], [2.50, 3.42], [3.30, 3.46], [4.20, 3.38], [5.10, 3.50], [5.80, 3.46], [6.20, 3.70],
          [5.90, 3.98], [5.00, 3.96], [4.10, 3.86], [3.20, 3.92], [2.40, 3.84], [1.85, 3.78]] },
      { name: "koi-gold", coat: "yamabuki", len: .28, wid: .040, beat: 1.05, speed: .060, depth: .30, seed: 4.1, start: 0.4,
        pts: [inside(200, .10), inside(170, .02), inside(140, -.04), inside(110, -.04), inside(80, -.02), inside(50, .04),
          inside(35, .10), inside(45, .26), inside(75, .24), inside(105, .22), inside(135, .24), inside(165, .28),
          inside(195, .36)] },
      { name: "koi-red", coat: "kohaku", len: .34, wid: .046, beat: .95, speed: .085, depth: .16, seed: 1.7, start: 2.6,
        pts: [[2.10, 2.05], [2.35, 2.62], [2.95, 2.80], [3.55, 2.62], [4.20, 3.05], [5.00, 3.40], [5.95, 3.20],
          [6.50, 2.70], [6.55, 1.95], [6.10, 1.30], [5.25, .98], [4.30, 1.08], [3.60, 1.40], [3.00, 1.52],
          [2.45, 1.62]] },
    ],
    perch: [lotus.x + 0.065, lotus.y - 0.055],
    // It comes in from above the canvas's top, over the open water right of the willow, and bends down to the lotus.
    flyIn: [[3.70, -0.15], [3.40, 1.20]],
    rain: 1015,
    halo: 2.7,
  };
};


const COMPOSITION = cozy.value("composition", "diagonal");
if (!COMPOSITIONS[COMPOSITION]) throw new Error("pond: no composition " + JSON.stringify(COMPOSITION));
// Only the chosen composition is built, so that nothing in another can stop this one's bake.
LAYOUTS.screen = COMPOSITIONS[COMPOSITION]();

// The small event as a motion test, `gust` or `pair` (none by default), drawn in the screen form alone.
const EVENT = cozy.value("event", "none");
if (EVENT !== "none") {
  const places = (LAYOUTS.screen.events || {})[EVENT];
  if (!places) throw new Error("pond: no event " + JSON.stringify(EVENT) + " in the composition " + COMPOSITION);
  LAYOUTS.screen.event = Object.assign({ name: EVENT }, places);
}
// The lit lotus's reach: `near`, today's 2.7 lotus radii, or `far`, 4.5.
const LIGHT = cozy.value("light", "near");
if (LIGHT !== "near" && LIGHT !== "far") throw new Error("pond: no light " + JSON.stringify(LIGHT));
if (LIGHT === "far") LAYOUTS.screen.halo = 4.5;

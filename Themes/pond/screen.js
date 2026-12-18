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
COMPOSITIONS.diagonal = (() => {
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
  };
})();

// A bed of pads along a bow, the quadratic curve from p0 through the control c to p2, between its shares t0 and t1:
// `count` pads at seeded places along it, each within the bed's half width at that share (`halfWidth(t)`), lying more
// on the bow's outer side, where the shore is, than on its inner, and smaller toward the bow's ends; as in bed(), none
// lies more than a little over another and none over the water `open` keeps clear. A bow that cannot hold its count
// stops the bake.
function bowBed(seed, [p0, c, p2], t0, t1, count, halfWidth, open = []) {
  const r = mulberry(seed), out = [];
  const at = (t) => [(1 - t) * (1 - t) * p0[0] + 2 * t * (1 - t) * c[0] + t * t * p2[0],
    (1 - t) * (1 - t) * p0[1] + 2 * t * (1 - t) * c[1] + t * t * p2[1]];
  for (let tries = 0; out.length < count && tries < 4000; tries++) {
    const t = t0 + (t1 - t0) * (out.length + 0.2 + 0.6 * r()) / count;
    const tx = 2 * (1 - t) * (c[0] - p0[0]) + 2 * t * (p2[0] - c[0]), ty = 2 * (1 - t) * (c[1] - p0[1]) + 2 * t * (p2[1] - c[1]);
    const l = Math.hypot(tx, ty), side = (r() * 1.6 - 0.6) * halfWidth(t), p = at(t);
    const pad = { x: p[0] - ty / l * side, y: p[1] + tx / l * side,
      r: Math.round((0.075 + (0.05 + 0.06 * Math.sin(Math.PI * t)) * r()) * 1000) / 1000, n: Math.round(r() * TAU * 10) / 10 };
    if (out.some((o) => Math.hypot(o.x - pad.x, o.y - pad.y) < 0.82 * (o.r + pad.r))) continue;
    if (open.some((o) => Math.hypot(o.x - pad.x, o.y - pad.y) < o.r + 0.6 * pad.r)) continue;
    out.push(pad);
  }
  if (out.length < count) throw new Error("pond: a bow of " + count + " pads found room for " + out.length);
  return out;
}

// The still cove. The lotus lies at (38 %, 46 %), in the lee under the willow, where the willow's shade gives way to
// open water, on four pads of its own with the buds. Round it from the upper left to the lower middle the pads lie in
// a broken crescent along the cove's shore, thick on the shore's side and thinning toward the water, in three runs
// with water between them; five more lie low on the right. The willow hangs over the left third, longest over the
// crescent's top, and a few short twigs reach out toward the middle. The whole right half is open water. The red koi
// leaves the cove and goes a wide round out there; the gold follows the crescent's inside, there and back; the grey
// goes almost level across the lower half, under the crescent's end and the pads on the right.
COMPOSITIONS.cove = (() => {
  const W = 7.2, H = 4.7;
  const lotus = { x: 0.38 * W, y: 0.46 * H, r: .125 };
  // The crescent's bow: from (8 %, 24 %) through (23 %, 58 %) at its middle to (44 %, 72 %).
  const p0 = [0.08 * W, 0.24 * H], mid = [0.23 * W, 0.58 * H], p2 = [0.44 * W, 0.72 * H];
  const bow = [p0, [2 * mid[0] - (p0[0] + p2[0]) / 2, 2 * mid[1] - (p0[1] + p2[1]) / 2], p2];
  // Thickest where the shore lies under the willow, thinning toward the crescent's end in the open.
  const thick = (t) => .12 + .30 * Math.sin(Math.PI * t) + .14 * (1 - t);
  // A point on the bow and its inner side's normal, for the gold's way along the crescent's inside.
  const inside = (t, by) => {
    const [a, c, b] = bow, tx = 2 * (1 - t) * (c[0] - a[0]) + 2 * t * (b[0] - c[0]), ty = 2 * (1 - t) * (c[1] - a[1]) + 2 * t * (b[1] - c[1]);
    const l = Math.hypot(tx, ty), x = (1 - t) * (1 - t) * a[0] + 2 * t * (1 - t) * c[0] + t * t * b[0];
    const y = (1 - t) * (1 - t) * a[1] + 2 * t * (1 - t) * c[1] + t * t * b[1];
    return [Math.round((x + ty / l * by) * 100) / 100, Math.round((y - tx / l * by) * 100) / 100];
  };
  return {
    canvas: { columns: 576, rows: 376, focus: [0.38, 0.46], densities: [1, 1.5] },
    origin: "left",
    pads: [
      // The crescent, in three runs from its top to its end.
      ...bowBed(61, bow, 0, .30, 13, thick),
      ...bowBed(62, bow, .37, .70, 12, thick),
      ...bowBed(63, bow, .78, 1, 7, thick),
      // Five low on the right.
      { x: 5.55, y: 3.92, r: .12, n: 3.9 }, { x: 5.82, y: 4.12, r: .10, n: 1.2 }, { x: 6.12, y: 3.86, r: .14, n: 5.1 },
      { x: 6.44, y: 4.10, r: .11, n: 2.4 }, { x: 5.98, y: 4.38, r: .13, n: .5 },
      // The lotus's four, a little inside the bow: one under each bud, one below, and last the one it stands on.
      { x: lotus.x - .27, y: lotus.y + .10, r: .11, n: 5.0 }, { x: lotus.x + .22, y: lotus.y + .27, r: .12, n: .8 },
      { x: lotus.x - .08, y: lotus.y + .40, r: .10, n: 3.6 }, { x: lotus.x - .02, y: lotus.y + .13, r: .17, n: 2.2 },
    ],
    lotus,
    buds: [{ x: lotus.x - .25, y: lotus.y + .06, r: .036 }, { x: lotus.x + .20, y: lotus.y + .22, r: .042 }],
    // Twenty-one stems over the left third, longest over the crescent's top, some down to 32 % of the height, and three
    // short twigs reaching toward the middle. None reaches the lit lotus's light or the urgency's rings.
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
        pts: [inside(.08, .40), inside(.25, .42), inside(.42, .44), inside(.60, .44), inside(.78, .40), inside(.95, .36),
          inside(.98, .62), inside(.80, .66), inside(.60, .70), inside(.40, .70), inside(.22, .66), inside(.06, .60)] },
      { name: "koi-red", coat: "kohaku", len: .34, wid: .046, beat: .95, speed: .085, depth: .16, seed: 1.7, start: 2.6,
        pts: [[1.95, 2.40], [2.45, 2.80], [3.20, 2.95], [3.90, 3.40], [4.80, 3.70], [5.80, 3.55], [6.45, 2.95],
          [6.55, 2.15], [6.10, 1.40], [5.25, 1.05], [4.35, 1.15], [3.70, 1.55], [3.10, 1.62], [2.45, 1.70],
          [2.00, 1.95]] },
    ],
    perch: [lotus.x + 0.065, lotus.y - 0.055],
    // It comes in from above the canvas's top, over the open water right of the willow, and bends down to the lotus.
    flyIn: [[3.70, -0.15], [3.40, 1.20]],
    rain: 1015,
    halo: 2.7,
  };
})();

const COMPOSITION = cozy.value("composition", "diagonal");
if (!COMPOSITIONS[COMPOSITION]) throw new Error("pond: no composition " + JSON.stringify(COMPOSITION));
LAYOUTS.screen = COMPOSITIONS[COMPOSITION];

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

const COMPOSITION = cozy.value("composition", "diagonal");
if (!COMPOSITIONS[COMPOSITION]) throw new Error("pond: no composition " + JSON.stringify(COMPOSITION));
LAYOUTS.screen = COMPOSITIONS[COMPOSITION];

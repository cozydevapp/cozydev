// Where the pond's things lie, a layout a form: LAYOUTS.strip here, and LAYOUTS.screen when a source listed after this
// one sets it. pond.js reads the layout of the form its run builds (LAYOUTS[g.form]) and nothing else of where things
// lie. This source runs after pond.js, so it may use pond.js's helpers (mulberry, TAU) as it is read.
//
// A layout's units are pond.js's: strip widths of 240 pt, x to the right and y down from the canvas's top. `origin`
// says where x = 0 lies: "right", 240 pt in from the canvas's right edge (the strip's first column), or "left", the
// canvas's left edge. A motif's size (a pad's r, the lotus's, a koi's len and wid) is in the same unit in every form.
//
// canvas: what cozy.glyphs takes for the form; pads: {x, y, r, n}, n the notch's angle; lotus: {x, y, r}; buds:
// {x, y, r}; willow: the stems hanging in from above, {x, len, ph, tone}; koi: each {name, coat, len, wid, beat, speed,
// depth, seed, start, pts}, pts its closed path; perch: where the dragonfly rests; flyIn: the two points its way in
// bends through before the perch; rain: the drops over the canvas; halo: the lit lotus's light in lotus radii.
const LAYOUTS = {};

LAYOUTS.strip = (() => {
  const lotus = { x: .76, y: .53, r: .125 };
  return {
    canvas: { columns: 128, rows: 400, anchor: "top", densities: [1, 1.5] },
    origin: "right",
    pads: [
      // The test's eight.
      { x: .74, y: .66, r: .17, n: 2.2 }, { x: .55, y: .87, r: .11, n: .6 }, { x: .90, y: 1.0, r: .13, n: 4.0 },
      { x: .28, y: .36, r: .085, n: 1.1 }, { x: .20, y: 1.72, r: .15, n: 5.2 }, { x: .44, y: 1.99, r: .10, n: 3.3 },
      { x: .84, y: 2.17, r: .16, n: .9 }, { x: .14, y: 2.37, r: .09, n: 2.7 },
      // Left of the core and below it.
      { x: -.30, y: .30, r: .12, n: 1.9 }, { x: -.12, y: .98, r: .09, n: 4.4 }, { x: -.42, y: 1.28, r: .14, n: .3 },
      { x: -.20, y: 2.05, r: .11, n: 3.0 }, { x: -.47, y: 2.80, r: .10, n: 5.6 }, { x: .62, y: 2.88, r: .14, n: 2.4 },
      { x: .28, y: 3.32, r: .12, n: 4.8 }, { x: .86, y: 3.58, r: .15, n: 1.4 }, { x: -.25, y: 3.78, r: .13, n: .8 },
      { x: .50, y: 4.12, r: .10, n: 3.6 }, { x: .12, y: 4.56, r: .14, n: 5.0 }, { x: .80, y: 4.62, r: .11, n: 2.0 },
      { x: -.45, y: 4.42, r: .09, n: 4.1 },
    ],
    lotus,
    buds: [{ x: .52, y: .80, r: .036 }, { x: .93, y: .92, r: .042 }],
    // Ten stems along the core's top, the short ones over the lotus on the right.
    willow: (() => {
      const r = mulberry(5), out = [];
      for (let i = 0; i < 10; i++) {
        const x = 0.05 + 0.9 * (i + 0.2 + 0.6 * r()) / 10;
        out.push({ x, len: (x > 0.58 ? 0.14 + 0.16 * r() : 0.35 + 0.6 * r()), ph: r() * TAU, tone: r() });
      }
      return out;
    })(),
    // The test's three, each path the test's with a reach out of the core and back: the grey's below it, the gold's
    // to its left, the red's below and to the left. Deepest first, the order they are drawn in.
    koi: [
      { name: "koi-grey", coat: "grey", len: .22, wid: .030, beat: 1.25, speed: .070, depth: .46, seed: 9.3, start: 1.1,
        pts: [[.24, 2.30], [.30, 2.16], [.22, 1.96], [.30, 1.75], [.55, 1.62], [.62, 1.30], [.40, 1.12], [.18, 1.30], [.12, 1.62],
          [.40, 1.86], [.70, 2.02], [.74, 2.40], [.62, 2.80], [.34, 3.08], [.02, 3.00], [-.14, 2.70], [.04, 2.44]] },
      { name: "koi-gold", coat: "yamabuki", len: .28, wid: .040, beat: 1.05, speed: .060, depth: .30, seed: 4.1, start: 0.4,
        pts: [[.76, 1.62], [.86, 1.22], [.62, 1.04], [.32, 1.22], [.06, 1.30], [-.24, 1.10], [-.46, 1.40],
          [-.40, 1.86], [-.10, 1.84], [.16, 1.70], [.30, 1.98], [.60, 2.10], [.86, 1.96]] },
      { name: "koi-red", coat: "kohaku", len: .34, wid: .046, beat: .95, speed: .085, depth: .16, seed: 1.7, start: 2.6,
        pts: [[.40, 2.20], [.20, 1.80], [.30, 1.30], [.55, .96], [.45, .56], [.25, .32], [.54, .19], [.80, .40],
          [.70, .90], [.80, 1.40], [.66, 1.90], [.60, 2.30], [.68, 2.76], [.40, 3.04], [.04, 3.02],
          [-.18, 2.74]] },
    ],
    // Beside the lotus, up and to its right; it comes in from above the window's right edge.
    perch: [lotus.x + 0.065, lotus.y - 0.055],
    flyIn: [[1.16, -0.14], [0.50, 0.12]],
    rain: 240,
    halo: 2.7,
  };
})();

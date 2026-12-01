// The spit's sand, the boulders at its tip, and the garden's ground before the great boulder.

// The garden: its ground lies on the sand before the great boulder's foot, its two ends on one row (x from the right
// edge, negative leftward, as the scene's; y over the horizon). The mushrooms come up between the ends.
const GARDEN = {left: -208, right: -190, row: WALK};

// The two boulders: each stands on the row `foot`, rx its half width, h its height, `lean` shifting its top (in rx);
// the rain lands on their crowns (main.js), so their outline is worked out here once for both.
const BOULDERS = [
  {cx: -208, foot: GROUND - 1, rx: 21, h: 43, lean: -0.1, seed: 3, wet: 0},
  {cx: -228, foot: -19, rx: 12, h: 21, lean: 0.12, seed: 8, wet: 2.5},
];
const BOULDER_N = 26;
// The outline's k-th point, k from 0 at its right foot to BOULDER_N at its left.
const boulderPoint = (b, k) => {
  const a = Math.PI * k / BOULDER_N, ex = Math.cos(a), ey = Math.max(0, Math.sin(a));
  return [b.cx + b.rx * Math.sign(ex) * Math.pow(Math.abs(ex), 0.84) + b.lean * b.rx * Math.pow(ey, 1.5),
    b.foot + b.h * Math.pow(ey, 0.74) * (1 - 0.04 * Math.cos(a * 2 + b.seed))];
};

function drawSpit(ctx) {
  const {patch} = ctx;
  const {Sa, Ro} = ctx.I;
  // ---- the spit: sand toned in rows from its far shore to the wet rim at the lagoon ----
  const spit = patch("spit", "sand", -264, -40, 0, 2);
  {
    const c = spit.c, r = rng(9);
    const far = [], near = [];
    for (let k = 0; k <= 29; k++) {
      const x = TIP * (1 - k / 29);
      far.push([x, spitFar(x)]);
      near.push([x, spitNear(x)]);
    }
    const outline = [...far, ...near.slice().reverse()];
    toned(c, outline, 1, -40, 0, (y) => (y > -8 ? 2 : y > -13 ? 1 : y > -24 ? 0 : 1), (q) => Sa["s" + q]);
    // The damp sand and the wet rim along the near shore, following it.
    const rim = (up, i) => c.poly([...near.map(([x, y]) => [x, Math.min(spitFar(x), y + up)]), ...near.slice().reverse()], i);
    rim(4.2, Sa.damp);
    rim(1.8, Sa.wet);
    // The shade under the hut's floor and at the feet of the palm and the boulders.
    c.poly([[HUT.x + 2, GROUND + 1], [HUT.x + 80, GROUND + 1], [HUT.x + 90, GROUND - 5], [HUT.x + 10, GROUND - 5]], Sa.shade);
    c.ellipse(PALM.bx + 5, GROUND - 1.5, 9, 1.8, Sa.shade);
    c.ellipse(-196, GROUND - 2.5, 18, 2, Sa.shade);
    // Beach grass along the far shore, behind everything.
    for (const [x, n] of [[-58, 3], [-116, 4], [-160, 3], [-8, 2]]) {
      for (let q = 0; q < n; q++) tuft(c, x + q * 5 + 2 * r(), spitFar(x) - 1.5, 4 + 3 * r(), 20 + q - x, q % 2 ? Sa.grassLit : Sa.grass);
    }
    // Where two blades of a tuft meet over the water a pixel apart, no pixel between them is whole or empty (check
    // M2): those pixels (scene coordinates at 960 × 600) are laid whole in the grass's ink, as Deepwood's pins.
    for (const [x, y] of [[806, 399], [846, 400], [847, 400], [848, 400]]) pixelBox(c, x, y, 1, 1, Sa.grass);
    // Dents in the sand: his prints along the row he walks, and a few hollows.
    for (let x = -160; x < -52; x += 9 + Math.round(3 * r())) {
      c.box(x, WALK - 2 - (x % 2 ? 1 : 0), x + 2, WALK - 1 - (x % 2 ? 1 : 0), Sa.dent);
    }
    for (const [x, y, w] of [[-30, -22, 5], [-104, -21, 4], [-150, -19, 6], [-12, -17, 4], [-190, -16, 4]]) c.box(x, y, x + w, y + 1, Sa.dent);
    // Two fallen coconuts and a few shells.
    for (const [x, y] of [[-118, -20], [-111, -22]]) {
      c.ellipse(x, y, 3, 2.5, Sa.nut);
      c.ellipse(x - 0.8, y + 0.8, 1.4, 1, Sa.nutLit);
    }
    for (const [x, y] of [[-76, -24], [-22, -24], [-146, -22], [-172, -18]]) c.box(x, y, x + 2, y + 1, Sa.shell);
  }

  // ---- the boulders at the spit's tip: rounded granite, toned across, grooved by the rain ----
  const boulder = (c, b) => {
    const {cx, foot, rx, h, lean, seed, wet} = b;
    const r = rng(seed);
    const pts = [];
    const topAt = [];
    for (let k = 0; k <= BOULDER_N; k++) {
      const [x, y] = boulderPoint(b, k);
      pts.push([x, y]);
      topAt.push([x, y]);
    }
    const top = (x) => {
      let best = foot;
      for (let k = 0; k + 1 < topAt.length; k++) {
        const [xa, ya] = topAt[k + 1], [xb, yb] = topAt[k];
        if (x >= xa && x <= xb && xb > xa) best = Math.max(best, ya + (yb - ya) * (x - xa) / (xb - xa));
      }
      return best;
    };
    c.poly(shift(pts, 1.5, -1), Ro.key);
    const tone = (x) => Math.max(0, Math.min(7, Math.round(7 * Math.pow(Math.max(0, (x - (cx - rx * 0.9)) / (rx * 1.8)), 0.8))));
    toned(c, pts, 0, cx - rx - 2, cx + rx + 2, tone, (q) => Ro["g" + q]);
    // The light on its crown.
    c.ellipse(cx - rx * 0.3 + lean * rx * 0.7, foot + h * 0.8, rx * 0.36, h * 0.09, Ro.top);
    c.ellipse(cx - rx * 0.52 + lean * rx * 0.5, foot + h * 0.62, rx * 0.16, h * 0.12, Ro.top);
    // Grooves down its face from the crown, uneven: dark, each with a lit lip on its left.
    const grooves = Math.max(2, Math.round(rx / 5.5));
    for (let q = 0; q < grooves; q++) {
      const x = Math.round(cx - rx * 0.78 + 1.6 * rx * (q + 0.2 + 0.6 * r()) / grooves);
      const y1 = top(x) - 3 - 4 * r(), len = h * (0.22 + 0.4 * r());
      if (y1 - len < foot + 2) continue;
      c.box(x, y1 - len, x + 1, y1, x > cx + rx * 0.3 ? Ro.groove : Ro.g6);
      if (x < cx + rx * 0.2) c.box(x - 1, y1 - len * 0.7, x, y1 - 1, Ro.grooveLit);
    }
    // A crack across its shoulder, in level runs.
    runs(c, Math.round(cx - rx * 0.1), Math.round(cx + rx * 0.82), (x) => foot + h * 0.4 + (x - cx) * 0.22 + 1.5 * Math.sin(x / 3), 1, Ro.groove);
    // The dark band where the water has been.
    if (wet) c.poly(clipPolygon(clipPolygon(pts, 1, foot + wet, -1), 1, foot, 1), Ro.foot);
  };
  const rocks = patch("rocks", "rock", -250, -24, -180, 40);
  for (const b of BOULDERS) boulder(rocks.c, b);

  // ---- the garden's ground: a low bed of beach grass before the great boulder's foot, on the dry sand, a little
  // wider than the row the mushrooms come up on ----
  const garden = patch("garden", "sand", GARDEN.left - 6, GARDEN.row - 3, GARDEN.right + 6, GARDEN.row + 4);
  {
    const c = garden.c, r = rng(17), y = GARDEN.row;
    c.poly([[GARDEN.left - 5, y - 1], [GARDEN.left - 3, y - 2.5], [GARDEN.right + 3, y - 2.5], [GARDEN.right + 5, y - 1], [GARDEN.right + 3, y + 0.5], [GARDEN.left - 3, y + 0.5]], Sa.dent);
    c.box(GARDEN.left - 3, y - 1, GARDEN.right + 3, y + 1, Sa.grass);
    for (let x = GARDEN.left - 3; x <= GARDEN.right + 3; x += 3 + Math.round(2 * r())) {
      tuft(c, x + 0.5, y + 0.5, 2.5 + 1.5 * r(), 40 + x, r() < 0.5 ? Sa.grassLit : Sa.grass);
    }
  }
  return [spit.item(), rocks.item(), garden.item()];
}

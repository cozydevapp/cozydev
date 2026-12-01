// The hammock between the palm's trunk and the hut's corner post, the same hammock sat on and sunk under him, the near
// edge of each that he is under, and the knots its cords are tied with.

// The hammock loaded with him, in two drawings: `SIT` as he sits on its near edge, `SUNK` as he lies in it (x from the
// right edge, negative leftward; y over the horizon). Each is the swinging cloth opened toward you under his weight:
// its near edge's top is `edge` at its middle and `corner.edge` at its corners `c0` and `c1`, where the cords take it,
// and its lowest row's foot `belly` at its middle and `corner.belly` at the corners; `steep` and `flat` say how the
// two curves rise from the middle to the corners. Sunk, it is a sling wider than deep: 36 across, 13 rows from its
// corners' top to its foot (row 399), its foot two rows under him. Sat on, it is the swinging cloth's own span, its
// foot a row lower at the middle and the cloth opened toward you under him, its near edge across his legs. `rest` is the row his lowest pixels lie on, and
// his place's row, in both: he sits and lies on one pixel, so nothing but his pose changes between the two.
const SUNK = {c0: -127, c1: -91, rest: -1, edge: 5, belly: -3, corner: {edge: 10, belly: 7}, steep: 2, flat: 3};
const SIT = {c0: -125, c1: -93, rest: -1, edge: 3, belly: -2, corner: {edge: 11, belly: 9}, steep: 2, flat: 2};
SUNK.feet = SUNK.rest;

// How far a loaded cloth has risen at x, from 0 at its middle to 1 at a corner.
const loadRise = (L, x, p) => Math.pow(Math.min(1, Math.abs(2 * (x - (L.c0 + L.c1) / 2) / (L.c1 - L.c0))), p);
// A loaded cloth's near edge's top and its lowest row's foot at x, on whole rows.
const loadEdge = (L) => (x) => Math.round(L.edge + (L.corner.edge - L.edge) * loadRise(L, x, L.steep));
const loadBelly = (L) => (x) => Math.round(L.belly + (L.corner.belly - L.belly) * loadRise(L, x, L.flat));

// A band of cloth between two curves of whole rows, from x0 to x1, as one shape with its outline stepped on whole
// pixels: up(x) its top, low(x) its foot, both rows over the horizon.
function clothBand(c, x0, x1, up, low, i) {
  const path = (f) => {
    const pts = [];
    for (let x = x0; x < x1; x++) {
      const y = f(x + 0.5);
      if (pts.length && pts[pts.length - 1][1] === y) pts[pts.length - 1][0] = x + 1;
      else pts.push([x, y], [x + 1, y]);
    }
    return pts;
  };
  c.poly([...path(up), ...path(low).reverse()], i);
}

// A loaded cloth's stripes between its near edge's top and `foot(x)`, the swinging cloth's own in its own order from
// the top: a cream edge, red, a yellow stripe, red, a teal one, and red on down; the whole cloth (`belly`) has a teal
// stripe along its foot too, as the swinging one has along its belly. A stripe is drawn only where it lies above the
// foot.
// Each band is drawn in two halves, either side of the middle, so that no outline passes a shape's 64 points.
function loadedStripes(c, L, x0, x1, foot, I, belly) {
  const top = loadEdge(L), mid = Math.round((x0 + x1) / 2);
  for (const [xa, xb] of [[x0, mid], [mid, x1]]) {
    clothBand(c, xa, xb, top, foot, I.red);
    for (const [k, ink] of [[0, I.cream], [2, I.yellow], [4, I.teal]]) {
      clothBand(c, xa, xb, (x) => Math.max(foot(x), top(x) - k), (x) => Math.max(foot(x), top(x) - k - 1), ink);
    }
    if (belly) clothBand(c, xa, xb, (x) => foot(x) + 1, foot, I.teal);
  }
}

// A loaded hammock as a plate: its cords drawn down from the knots to its corners, and its cloth.
function loadedHammock(patch, name, L, Tg) {
  const belly = loadBelly(L), edge = loadEdge(L);
  const plate = patch(name, "things", HAM.x0 - 1, L.belly - 1, HAM.x1 + 1, HAM.y + 1);
  const c = plate.c;
  for (const [xa, xb, sgn] of [[HAM.x0, L.c0, 1], [HAM.x1, L.c1, -1]]) {
    const ya = HAM.y, yT = edge(xb + sgn * 0.5), yB = belly(xb + sgn * 0.5) + 1;
    for (const [yb, i] of [[yT, Tg.rope], [yB, Tg.ropeShade]]) {
      const lo = Math.min(xa, xb), hi = Math.max(xa, xb);
      runs(c, lo, hi, (x) => ya + (yb - ya) * (x - xa) / (xb - xa), 1, i);
    }
    c.box(xb - (sgn > 0 ? 0 : 1), yB - 1, xb + (sgn > 0 ? 1 : 0), yT, Tg.woodShade);
  }
  loadedStripes(c, L, L.c0 + 1, L.c1 - 1, belly, Tg, true);
  return plate;
}

// A loaded hammock's near edge, over him: the same stripes from the cloth's top down to his lowest pixels' row, so the
// cloth runs across his lower body (or, sat on, his legs) and he is in it, not on it or before it.
function loadedLip(patch, name, L, Tg) {
  const belly = loadBelly(L);
  const lip = patch(name, "things", L.c0, L.rest - 2, L.c1, L.corner.edge + 1);
  loadedStripes(lip.c, L, L.c0 + 1, L.c1 - 1, (x) => Math.max(belly(x) + 1, L.rest), Tg);
  return lip;
}

function drawHammock(ctx) {
  const {patch, book} = ctx;
  const {Tg} = ctx.I;
  // ---- the hammock: striped cloth on two fans of cord, its belly rising and sinking a pixel as it swings ----
  const HN = 26;
  const hammock = book("hammock", "things", HAM.x0 - 3, HAM.y - HAM.sag - 12, HAM.x1 + 3, HAM.y + 3, HN, (k, c) => {
    const s = Math.sin(2 * Math.PI * k / HN), sag = HAM.sag + (s > 0.5 ? 1 : s < -0.5 ? -1 : 0);
    const u = (x) => 2 * (x - HAM.c0) / (HAM.c1 - HAM.c0) - 1;
    const top = (x) => Math.round(HAM.y - 3 - sag * (1 - u(x) * u(x)));
    const th = (x) => 2 + Math.round(3.2 * (1 - u(x) * u(x)));
    // The cords, each a few level runs: two to the cloth's corners at either end.
    for (const [xa, xb, sgn] of [[HAM.x0, HAM.c0, 1], [HAM.x1, HAM.c1, -1]]) {
      const ya = HAM.y, yT = top(xb + sgn * 0.5), yB = yT - th(xb + sgn * 0.5) + 1;
      for (const [yb, i] of [[yT, Tg.rope], [yB, Tg.ropeShade]]) {
        const lo = Math.min(xa, xb), hi = Math.max(xa, xb);
        runs(c, lo, hi, (x) => ya + (yb - ya) * (x - xa) / (xb - xa), 1, i);
      }
      c.box(xb - (sgn > 0 ? 0 : 1), yB, xb + (sgn > 0 ? 1 : 0), yT + 1, Tg.woodShade);
    }
    // The cloth, each stripe one shape with its outline stepped on whole pixels: red, a cream edge on top, a
    // yellow stripe and a teal one along its belly.
    const midX = Math.round((HAM.c0 + HAM.c1) / 2);
    for (const [xa, xb] of [[HAM.c0 + 1, midX], [midX, HAM.c1 - 1]]) {
      clothBand(c, xa, xb, (x) => top(x) + 1, (x) => top(x) + 1 - th(x), Tg.red);
      clothBand(c, xa, xb, (x) => top(x) + 1, (x) => top(x), Tg.cream);
      clothBand(c, xa, xb, (x) => top(x) - 1, (x) => Math.max(top(x) - 2, top(x) + 2 - th(x)), Tg.yellow);
      clothBand(c, xa, xb, (x) => top(x) + 2 - th(x), (x) => top(x) + 1 - th(x), Tg.teal);
    }
  }, {fps: 6});
  // The knots where the hammock's cords are tied: on the trunk and on the hut's post.
  const knots = patch("knots", "things", HAM.x0 - 6, HAM.y - 3, HAM.x1 + 6, HAM.y + 4);
  {
    const c = knots.c;
    c.box(HAM.x0 - 5, HAM.y - 1, HAM.x0 + 2, HAM.y + 2, Tg.ropeShade);
    c.box(HAM.x0 - 5, HAM.y, HAM.x0 + 2, HAM.y + 1, Tg.rope);
    c.box(HAM.x1 - 1, HAM.y - 1, HAM.x1 + 4, HAM.y + 2, Tg.ropeShade);
    c.box(HAM.x1 - 1, HAM.y, HAM.x1 + 4, HAM.y + 1, Tg.rope);
  }
  // ---- the same hammock loaded with him: sat on (`hammockSit`) and sunk under him (`hammockSunk`), each with its
  // near edge over him in `front` (`hammockSitLip`, `hammockLip`). On his way in and out, whoever sends him, the
  // scripts `lieDown`, `getUp` and `getUpQuick` (life.js) show them a step at a time, so that his pose and the cloth
  // never change on one tick; while he lies there (`at:hammock`) the sunk one shows, on the pixels the way in left
  // the script's own sunk one on ----
  const sunk = loadedHammock(patch, "hammockSunk", SUNK, Tg);
  const lip = loadedLip(patch, "hammockLip", SUNK, Tg);
  const sit = loadedHammock(patch, "hammockSit", SIT, Tg);
  const sitLip = loadedLip(patch, "hammockSitLip", SIT, Tg);
  return {
    hammock: Object.assign(hammock, {when: ["not-at:hammock"]}),
    knots: knots.item(),
    sunk: sunk.item({when: ["at:hammock"]}),
    lip: lip.item({when: ["at:hammock"]}),
    // The way's: the same plates, each shown only by the scripts `lieDown`, `getUp` and `getUpQuick`.
    restSunk: sunk.item({id: "restSunk", hidden: true}),
    restLip: lip.item({id: "restLip", hidden: true}),
    sit: sit.item({hidden: true}),
    sitLip: sitLip.item({hidden: true}),
  };
}

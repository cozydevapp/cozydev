// The palm: its trunk, its crown's three flipbooks, the paper lantern on its bamboo arm (the palm's lantern, the
// evening's light), and the basket at its foot the alarm's lanterns are taken from.

// The trunk's middle at the row y: it leans out from its foot toward the crown.
const trunkX = (y) => PALM.bx + (PALM.tx - PALM.bx) * Math.pow(Math.max(0, Math.min(1, (y - GROUND) / PALM.h)), 1.5);
// The palm's lantern: a paper lantern on a cord from a bamboo arm lashed to the trunk, over where he stands.
const LAN = {x0: -170, x1: -155, y0: WALK + 34, y1: WALK + 52, arm: WALK + 58};
// The basket's foot: six rows nearer than his walk, so that the bundle's top on it is where his hand is as he opens
// and lights a lantern standing on it (lanterns.js): `hold`'s front hand on the ring, `light`'s two rows under it.
const BASKET_Y = WALK - 6;

// One frond, from the crown's heart: `a` the angle it leaves at (degrees), len its length, droop how far its tip
// falls (in len), L its longest leaflet, up the share of that on its upper side.
const frondAt = (o) => {
  const A = o.a * Math.PI / 180, ca = Math.cos(A), sa = Math.sin(A);
  const P = (u) => [o.len * u * ca, o.len * (u * sa - o.droop * u * u)];
  const T = (u) => { const x = ca, y = sa - 2 * o.droop * u, m = Math.hypot(x, y); return [x / m, y / m]; };
  const norm = (v) => { const m = Math.hypot(v[0], v[1]) || 1; return [v[0] / m, v[1] / m]; };
  // The side of the rib that faces down, and the one that faces up.
  const sides = (u) => {
    const tt = T(u);
    let lo = [tt[1], -tt[0]];
    if (lo[1] > 0 || (Math.abs(lo[1]) < 0.02 && o.flip)) lo = [-lo[0], -lo[1]];
    const hi = [-lo[0], -lo[1]];
    const hang = o.hang === undefined ? 0.8 : o.hang;
    return [norm([lo[0] * 0.55 + tt[0] * 0.3, lo[1] * 0.55 + tt[1] * 0.3 - hang]), norm([hi[0] * 0.75 + tt[0] * 0.6, hi[1] * 0.75 + tt[1] * 0.6 - 0.15])];
  };
  const Lp = (u) => o.L * (0.4 + 0.6 * Math.sin(Math.PI * Math.min(1, 0.12 + 0.9 * u))) * (1 - 0.9 * smooth(0.8, 1, u));
  return {P, T, sides, Lp};
};
const CUTS = [0, 0.24, 0.46, 0.65, 0.82, 1];
// How deep the notch between two leaflets of the crown's fronds is, from the rib, in the leaflets' length
// (frondPieces); the fallen fronds on the beach keep the deeper cut they were drawn with (0.3 over the rib, 0.34 under).
const NOTCH = 0.55;
// The crown's pockets: pixels (scene coordinates at 960 × 600: x, y down from the top, w, h) where, as the three books
// swing over each other, a slit of sky a pixel wide is left between two fronds and no pixel round it is whole or
// empty (check M2). Each book has a book of shade of its own (`crownShade`, just behind it, in step with it) that
// lays a pocket whole, in the ink its fronds show most round it, only on the drawings where they reach into
// POCKET_HELD of its eight neighbours: the slit is closed in the frond's own colour while the fronds are there, and
// it never stands alone in the sky once they have swung away. Found with M2's own measure over the books' 231 s, which
// LagoonMomentsTests' thePalmsCrownIsPrintedAndLeavesNoSpeck holds; a change to a frond's numbers finds them again.
const POCKETS = [[745, 266, 1, 2], [749, 247, 1, 1], [752, 226, 1, 3], [753, 228, 2, 1], [755, 227, 1, 1], [756, 229, 1, 1],
  [781, 223, 1, 1], [797, 225, 1, 1], [800, 221, 1, 1], [800, 236, 2, 1], [802, 234, 1, 2], [802, 256, 2, 1], [817, 250, 1, 1]];
const POCKET_HELD = 3;
// Where a neighbour pixel is sampled across, in its width (to its very edges, since a slit is left by slivers).
const GRID = [0.04, 0.27, 0.5, 0.73, 0.96];
// The pieces of a frond as polygons: its outline toothed on both sides, `share` of the leaflets' length, the notches
// between the leaflets `notch` of it from the rib (by default 0.3 over the rib and 0.34 under it).
const frondPieces = (o, share, notch) => {
  const nu = notch === undefined ? 0.3 : notch, nl = notch === undefined ? 0.34 : notch;
  const F = frondAt(o), du = 4.4 / o.len, out = [];
  for (let j = 0; j + 1 < CUTS.length; j++) {
    const ua = Math.max(0, CUTS[j] - 1.6 / o.len), ub = CUTS[j + 1];
    const upper = [], lower = [];
    for (let u = ua; u < ub + du * 0.5; u += du) {
      const uu = Math.min(1, u), p = F.P(uu), [lo, hi] = F.sides(uu), L = F.Lp(uu) * share;
      const um = Math.min(1, uu + du * 0.5), pm = F.P(um);
      // No leaflet is thinner than a pixel and a half, so that the frond's tip leaves no row of half-covered pixels;
      // and in the crown the notch between two leaflets is cut only to a little over half their length (NOTCH), so
      // that their free tips are short: long thin tips hanging side by side a pixel apart left bands where no pixel was
      // whole and none was empty, a fade by alpha (check M2).
      const Lu = Math.max(1.6, L * o.up), Ll = Math.max(2.4, L);
      upper.push([p[0] + hi[0] * Lu, p[1] + hi[1] * Lu], [pm[0] + hi[0] * Math.max(1, Lu * nu), pm[1] + hi[1] * Math.max(1, Lu * nu)]);
      lower.push([p[0] + lo[0] * Ll, p[1] + lo[1] * Ll], [pm[0] + lo[0] * Math.max(1.2, Ll * nl), pm[1] + lo[1] * Math.max(1.2, Ll * nl)]);
    }
    const a = F.P(ua), b = F.P(ub);
    out.push([a, ...upper, b, ...lower.reverse()]);
  }
  return out;
};

function drawPalm(ctx) {
  const {t, patch, book} = ctx;
  const {Pa, Tg} = ctx.I;
  // ---- the palm's trunk: leaning out from its foot, ringed, lit from the left ----
  const trunk = patch("trunk", "palm", PALM.tx - 12, GROUND - 3, PALM.bx + 14, GROUND + PALM.h + 4);
  {
    const c = trunk.c;
    const hw = (y) => 2.1 + 1.9 * Math.pow(1 - Math.min(1, (y - GROUND) / PALM.h), 1.4) + 2.4 * Math.exp(-(y - GROUND) / 5);
    const segs = 23, ya = (k) => GROUND + PALM.h * k / segs;
    for (let pass = 0; pass < 2; pass++) {
      for (let k = 0; k < segs; k++) {
        const y0 = ya(k), y1 = ya(k + 1) + 0.4, xa = trunkX(y0), xb = trunkX(y1), wa = hw(y0), wb = hw(y1);
        const strip = (f0, f1) => [[xa - wa + 2 * wa * f0, y0], [xa - wa + 2 * wa * f1, y0], [xb - wb + 2 * wb * f1, y1], [xb - wb + 2 * wb * f0, y1]];
        if (pass === 0) c.poly(shift(strip(0, 1), 1.5, -1), Pa.keyLow);
        else {
          c.poly(strip(0, 1), Pa.t2);
          c.poly(strip(0, 0.34), Pa.t0);
          c.poly(strip(0.62, 1), Pa.t4);
          c.poly(strip(0.86, 1), Pa.t5);
        }
      }
    }
    // Its rings: the scars of old fronds, a pixel each, closer together toward the crown.
    for (let y = GROUND + 4; y < GROUND + PALM.h - 4; y += 5 - (y > GROUND + 80 ? 1 : 0)) {
      const x = trunkX(y), w = hw(y);
      c.box(Math.round(x - w), Math.round(y), Math.round(x + w), Math.round(y) + 1, Pa.ring);
    }
    // Roots: the swollen foot in the sand.
    c.ellipse(PALM.bx - 1, GROUND + 0.5, 6.5, 2.2, Pa.t3);
    c.ellipse(PALM.bx - 3, GROUND + 1.2, 3, 1, Pa.t1);
  }

  // ---- the crown: fronds in pieces that swing by whole pixels, in three flipbooks of different lengths ----
  const CROWN = {x: PALM.tx, y: GROUND + PALM.h};
  // The fronds, back to front. `book` is the flipbook each is in: 0 the ones behind, 1 the sides, 2 the front and top.
  const FRONDS = [
    {a: 152, len: 52, droop: 0.3, L: 13, up: 0.3, book: 0, tier: "back", amp: 2, phase: 0.1},
    {a: 100, len: 48, droop: 0.1, L: 10, up: 0.75, book: 0, tier: "back", amp: 2, phase: 0.75, hang: 0.25},
    {a: 56, len: 50, droop: 0.34, L: 12, up: 0.3, book: 0, tier: "back", amp: 2, phase: 0.45},
    {a: 18, len: 46, droop: 0.5, L: 12, up: 0.25, book: 0, tier: "back", amp: 2, phase: 0.3},
    {a: 202, len: 46, droop: 0.4, L: 14, up: 0.2, book: 1, tier: "left", amp: 3, phase: 0.2},
    {a: -14, len: 46, droop: 0.44, L: 14, up: 0.2, book: 1, tier: "right", amp: 3, phase: 0.6},
    {a: 122, len: 54, droop: 0.16, L: 12, up: 0.6, book: 1, tier: "left", amp: 2, phase: 0.9, hang: 0.4},
    {a: 74, len: 52, droop: 0.22, L: 12, up: 0.6, book: 1, tier: "right", amp: 2, phase: 0.05, hang: 0.4, flip: true},
    {a: 176, len: 58, droop: 0.3, L: 16, up: 0.26, book: 2, tier: "left", amp: 3, phase: 0.0},
    {a: 144, len: 58, droop: 0.24, L: 14, up: 0.36, book: 2, tier: "left", amp: 2, phase: 0.3, hang: 0.6},
    {a: 30, len: 58, droop: 0.38, L: 16, up: 0.26, book: 2, tier: "right", amp: 3, phase: 0.55},
  ];
  const TIER = {
    back: {body: Pa.bDeep, top: Pa.bMid, rib: Pa.bLit},
    left: {body: Pa.mid, top: Pa.lit, rib: Pa.rib},
    right: {body: Pa.deep, top: Pa.shade, rib: Pa.mid},
  };
  const BOOK_FRAMES = [22, 18, 14];
  const crown = [];
  for (let bk = 0; bk < 3; bk++) {
    const list = FRONDS.filter((o) => o.book === bk).map((o) => ({o, F: frondAt(o), body: frondPieces(o, 1, NOTCH), top: frondPieces(o, 0.46, NOTCH)}));
    const N = BOOK_FRAMES[bk];
    // This drawing's fronds, back to front, as [polygon, ink] in the crown's coordinates.
    const drawnPolys = (k) => {
      const polys = [];
      for (const f of list) {
        const s = Math.sin(2 * Math.PI * (k / N + f.o.phase));
        // The way its tip swings: across the rib where it ends.
        const [, hi] = f.F.sides(1), tt = f.F.T(1), sw = [-tt[1], tt[0]];
        const off = CUTS.slice(1).map((u) => { const g = u * u * f.o.amp * s; return [Math.round(sw[0] * g), Math.round(sw[1] * g)]; });
        const I = TIER[f.o.tier];
        if (bk > 0) f.body.forEach((pts, j) => polys.push([shift(pts, off[j][0] + 1, off[j][1] - 1.5), Pa.key]));
        f.body.forEach((pts, j) => polys.push([shift(pts, off[j][0], off[j][1]), I.body]));
        f.top.forEach((pts, j) => polys.push([shift(pts, off[j][0], off[j][1]), I.top]));
      }
      return polys;
    };
    // Each drawing's polygons once, for its pockets' shade and its fronds alike.
    const polysCache = [];
    const polysAt = (k) => polysCache[k] || (polysCache[k] = drawnPolys(k));
    // The pockets a drawing's fronds stand round: each pocket pixel's eight neighbours counted that a frond reaches
    // into (a point of a 5 × 5 grid over the neighbour, GRID, inside one of its polygons), with the ink the fronds
    // show most round it, which the pocket is laid in.
    const pocketsHeld = (polys) => {
      const boxes = polys.map(([pts]) => [Math.min(...pts.map((p) => p[0])), Math.max(...pts.map((p) => p[0])), Math.min(...pts.map((p) => p[1])), Math.max(...pts.map((p) => p[1]))]);
      // The ink drawn last (in front) at each sample point of a neighbour, counted into `inks`; whether any was.
      const covered = (x, y, inks, near) => {
        const X0 = x - AT960.width - CROWN.x, Y1 = AT960.horizon - y - CROWN.y;
        let any = false;
        for (const fx of GRID) {
          for (const fy of GRID) {
            for (let j = near.length - 1; j >= 0; j--) {
              const i = near[j], [a, b, lo, hi] = boxes[i];
              if (X0 + fx < a || X0 + fx > b || Y1 - fy < lo || Y1 - fy > hi || !insidePoly(polys[i][0], X0 + fx, Y1 - fy)) continue;
              inks.set(polys[i][1], (inks.get(polys[i][1]) || 0) + 1);
              any = true;
              break;
            }
          }
        }
        return any;
      };
      const held = [];
      for (const [x0, y0, w, h] of POCKETS) {
        for (let y = y0; y < y0 + h; y++) {
          for (let x = x0; x < x0 + w; x++) {
            let n = 0;
            const inks = new Map();
            // The polygons whose box reaches the pixel's 3 × 3, back to front.
            const X0 = x - 1 - AT960.width - CROWN.x, Y1 = AT960.horizon - (y - 1) - CROWN.y;
            const near = boxes.map((bx, i) => i).filter((i) => !(boxes[i][1] < X0 || boxes[i][0] > X0 + 3 || boxes[i][3] < Y1 - 3 || boxes[i][2] > Y1));
            for (const [dx, dy] of [[-1, -1], [0, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [0, 1], [1, 1]]) if (covered(x + dx, y + dy, inks, near)) n++;
            if (n >= POCKET_HELD) held.push([x, y, [...inks].sort((p, q) => q[1] - p[1])[0][0]]);
          }
        }
      }
      return held;
    };
    // The pockets' shade, a book of its own just behind this one's fronds with as many drawings (so it shows the
    // drawing of the same number on every tick), since a book's drawing holds 64 shapes and the fronds use up to 60.
    const PK = {x0: Math.min(...POCKETS.map((q) => q[0])), x1: Math.max(...POCKETS.map((q) => q[0] + q[2])), y0: Math.min(...POCKETS.map((q) => q[1])), y1: Math.max(...POCKETS.map((q) => q[1] + q[3]))};
    const shade = [];
    // It plays its book's drawings twice over, so that the two loop in step but not in one length (check M5).
    crown.push(book("crownShade" + bk, "palm", PK.x0 - AT960.width, AT960.horizon - PK.y1, PK.x1 - AT960.width, AT960.horizon - PK.y0, 2 * N, (k, c0) => {
      if (!shade[k % N]) shade[k % N] = pocketsHeld(polysAt(k % N));
      for (const [x, y, ink] of shade[k % N]) pixelBox(c0, x, y, 1, 1, ink);
    }, {fps: 6}));
    crown.push(book("crown" + bk, "palm", CROWN.x - 70, CROWN.y - 78, CROWN.x + 70, CROWN.y + 62, N, (k, c0) => {
      const c = offset(c0, CROWN.x, CROWN.y);
      for (const [pts, ink] of polysAt(k)) c.poly(pts, ink);
      if (bk === 2) {
        // The crown's heart: the fibre round the trunk's head and the coconuts under it.
        c.ellipse(0, -5, 4, 3, Pa.boot);
        c.ellipse(1.5, -5.5, 2.5, 2.4, Pa.t4);
        for (const [x, y, rr, i] of [[7, -8, 3.4, Pa.nutDark], [-6, -9, 3.6, Pa.nut], [1, -11, 3.8, Pa.nut]]) c.ellipse(x, y, rr, rr * 1.1, i);
        c.ellipse(-7, -8, 1.6, 1.4, Pa.nutLit);
        c.ellipse(0, -10, 1.8, 1.5, Pa.nutLit);
      }
    }, {fps: 6}));
  }

  // ---- the lantern: a paper drum between two dark caps, on a cord from a bamboo arm lashed to the trunk ----
  const lantern = patch("lantern", "things", LAN.x0 - 4, LAN.y0 - 8, trunkX(LAN.arm) + 6, LAN.arm + 6);
  {
    const c = lantern.c;
    const AX = Math.round(trunkX(LAN.arm)), mid = (LAN.x0 + LAN.x1) / 2;
    // The arm: bamboo, from the trunk out past the cord, with a knot at each joint and the lashing on the trunk.
    c.box(LAN.x0 - 2, LAN.arm - 1, AX + 3, LAN.arm, Tg.key);
    c.box(LAN.x0 - 3, LAN.arm, AX + 2, LAN.arm + 2, Tg.bamboo);
    c.box(LAN.x0 - 3, LAN.arm + 1, AX + 2, LAN.arm + 2, Tg.bambooLit);
    for (const x of [LAN.x0 + 1, LAN.x0 + 9, LAN.x0 + 17]) c.box(x, LAN.arm, x + 1, LAN.arm + 2, Tg.bambooShade);
    c.box(AX - 4, LAN.arm - 2, AX + 4, LAN.arm + 4, Tg.ropeShade);
    c.box(AX - 4, LAN.arm, AX + 4, LAN.arm + 1, Tg.rope);
    c.box(AX - 4, LAN.arm + 2, AX + 4, LAN.arm + 3, Tg.rope);
    // The cord, the caps, the ribs across the paper, and the tassel.
    c.box(mid - 0.5, LAN.y1 + 2, mid + 0.5, LAN.arm, Tg.cap);
    c.box(LAN.x0 + 3, LAN.y1, LAN.x1 - 3, LAN.y1 + 2, Tg.cap);
    c.box(LAN.x0 + 3, LAN.y1 + 1, LAN.x1 - 6, LAN.y1 + 2, Tg.capLit);
    c.box(LAN.x0 + 3, LAN.y0 - 2, LAN.x1 - 3, LAN.y0, Tg.cap);
    for (const y of [LAN.y0 + 4, LAN.y0 + 9, LAN.y0 + 14]) c.box(LAN.x0, y, LAN.x1, y + 1, Tg.paperShade);
    c.box(mid - 0.5, LAN.y0 - 4, mid + 0.5, LAN.y0 - 2, Tg.cap);
    c.box(mid - 1.5, LAN.y0 - 6, mid + 1.5, LAN.y0 - 4, Tg.tassel);
  }
  // The unlit paper: straw, lit down its left, a colour no light of the alarm's has, so that it reads as no alarm by
  // day. From sunset until he sleeps the lit paper lies over it.
  const paper = patch("paper", "things", LAN.x0, LAN.y0, LAN.x1, LAN.y1);
  {
    const c = paper.c;
    c.box(LAN.x0, LAN.y0, LAN.x1, LAN.y1, Tg.paper);
    c.box(LAN.x0 + 2, LAN.y0, LAN.x0 + 5, LAN.y1, Tg.paperLit);
    c.box(LAN.x1 - 4, LAN.y0, LAN.x1, LAN.y1, Tg.paperShade);
  }
  // The lit paper, under the frame's caps and ribs, from sunset until he sleeps: a deep amber, lit down its left as
  // the unlit paper is, never as bright as the lantern he lights even with its own glow added over it, and without
  // a pale heart, so that it reads apart from done's white lantern.
  const lit = patch("palmLit", "things", LAN.x0, LAN.y0, LAN.x1, LAN.y1);
  lit.c.box(LAN.x0, LAN.y0, LAN.x1, LAN.y1, Tg.lamp);
  lit.c.box(LAN.x0 + 2, LAN.y0, LAN.x0 + 5, LAN.y1, Tg.lampLit);

  // The basket: a round basket of woven bamboo at the palm's foot, its foot on BASKET_Y and the bundle of folded
  // lanterns in its mouth. Drawn as a pixel a box, row by row from its foot up: a body whose sides curve out from a
  // narrow foot, woven on the diagonal in two inks (lit down its left, in shade down its right), under a rolled lip a
  // pixel wider than the bundle each side, its top row the bundle's foot's (408 on the screen) where it always was.
  const basket = patch("basket", "things", BX - 8, BASKET_Y - 1, BX + 9, BASKET_Y + 6);
  {
    const c = basket.c, x = BX, y = BASKET_Y;
    const px = (dx, k, w, ink) => c.box(x + dx, y + k, x + dx + w, y + k + 1, ink);
    // The body's rows' left and right ends (from BX, the right one exclusive), from the foot up; the lip is 14 wide.
    const ROWS = [[-4, 4], [-5, 5], [-6, 6], [-6, 6]];
    for (let k = 0; k < ROWS.length; k++) {
      const [a, b] = ROWS[k];
      px(a, k, b - a, Tg.bamboo);
      for (let dx = a + 1; dx < b - 1; dx++) if ((dx + 2 * k + 99) % 3 === 0) px(dx, k, 1, Tg.bambooShade);
      px(a, k, 1, Tg.bambooLit);
      px(b - 1, k, 1, Tg.bambooShade);
    }
    // The lip: its outer face lit but for its right end, and its top, which shows only beside the bundle.
    px(-7, 4, 14, Tg.bambooLit); px(6, 4, 1, Tg.bamboo);
    px(-7, 5, 14, Tg.bambooLit);
    // Its key plate off register, a row under the foot and a pixel to the right.
    px(-3, -1, 8, Tg.key);
  }
  // The basket's stock: a bundle of folded lanterns lying on it, the bundle he carries out of the hut (life.js) as a
  // plate of its own, where it lies in his arms as he stands at `stockDown` (routine.js, STOCK). The basket always
  // shows one, so laying the next one there changes nothing but him.
  drawBundle(t.plate("stock", "things", 12, 8), Tg);
  const stock = {id: "stock", plate: "stock", anchor: STOCK};
  return {trunk: trunk.item(), crown, lantern: lantern.item(), paper: paper.item(), lit: lit.item({when: EVENING}), basket: basket.item(), stock};
}

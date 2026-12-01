// The clouds, the mirrors in the still water, the islet, the tree, the bench, the clothesline and its washing.

// An ellipse cut level at the row `base`: what of it lies over the row.
function domed(c, x, y, rx, ry, base, i) {
  if (y - ry >= base) return c.ellipse(x, y, rx, ry, i);
  if (y + ry <= base) return;
  const pts = [];
  for (let k = 0; k < 30; k++) pts.push([x + rx * Math.cos(k / 30 * 2 * Math.PI), y + ry * Math.sin(k / 30 * 2 * Math.PI)]);
  const cut = clipPolygon(pts, 1, base, 1);
  if (cut.length >= 3) c.poly(cut, i);
}

// A cumulus: puffs [x, y, r, tier] from the furthest back to the nearest, each a shaded ball with its body up and to
// the left and a lit cap; tier 1 is a puff in the cloud's own shade, down in the haze. Its foot is level at `base`.
// I: {lit, body, shade, deep}.
function cumulus(c, puffs, base, I) {
  for (const [x, y, r, tier] of puffs) {
    const ry = r * 0.9;
    const tones = tier ? [I.deep, I.shade, I.body] : [I.shade, I.body, I.lit];
    domed(c, x + r * 0.05, y - ry * 0.08, r, ry, base, tones[0]);
    domed(c, x - r * 0.1, y + ry * 0.1, r * 0.9, ry * 0.88, base, tones[1]);
    domed(c, x - r * 0.27, y + ry * 0.31, r * 0.58, ry * 0.54, base, tones[2]);
  }
  // Its flat underside in the haze.
  for (const [x, y, r] of puffs) {
    if (y - r * 0.9 > base + 4) continue;
    domed(c, x + 2, base, r * 0.86, 3.5, base, I.deep);
  }
}
// Whether a point lies in a cumulus, and in which tier's puff (the nearest that holds it): -1 for none.
function inCumulus(puffs, x, y) {
  for (let k = puffs.length - 1; k >= 0; k--) {
    const [px, py, r, tier] = puffs[k];
    const dx = (x - px) / r, dy = (y - py) / (r * 0.9);
    if (dx * dx + dy * dy <= 1) return tier ? 1 : 0;
  }
  return -1;
}

// The great cumulus behind the islet: a tower over the tree, a shoulder over the house and a foot in the haze.
const TOWER_BASE = 0;
const TOWER = [
  [-80, 232, 30, 0], [-104, 214, 26, 0], [-56, 212, 28, 0], [-84, 196, 34, 0],
  [-116, 178, 30, 0], [-58, 176, 34, 0], [-30, 168, 26, 0], [-90, 160, 38, 0],
  [-160, 142, 28, 0], [-138, 150, 26, 0], [14, 124, 30, 0], [-176, 124, 30, 0], [-14, 136, 34, 0], [-140, 122, 36, 0], [-100, 126, 40, 0], [-56, 130, 40, 0],
  [-226, 82, 24, 0], [-206, 98, 24, 0], [-242, 64, 22, 0], [-196, 76, 32, 0], [8, 88, 36, 1], [-160, 88, 38, 0], [-30, 92, 40, 1], [-118, 86, 40, 1], [-74, 90, 42, 1],
  [-258, 40, 20, 1], [-228, 44, 28, 1], [-188, 46, 32, 1], [-146, 48, 34, 1], [-104, 46, 34, 1], [-62, 48, 36, 1], [-20, 46, 34, 1], [16, 46, 30, 1],
  [-262, 16, 16, 1], [-236, 20, 22, 1], [-200, 22, 26, 1], [-160, 24, 28, 1], [-120, 22, 28, 1], [-80, 24, 30, 1], [-40, 24, 30, 1], [0, 22, 28, 1],
];
// The clouds under the text: each one further off, smaller and paler; [haze, base, puffs].
const FAR_CLOUDS = [
  [0.46, 18, [[-360, 96, 22, 0], [-384, 84, 22, 0], [-338, 80, 24, 0], [-410, 62, 22, 0], [-374, 62, 28, 0], [-338, 58, 28, 0], [-306, 52, 22, 0],
    [-430, 40, 18, 1], [-400, 40, 24, 1], [-362, 38, 26, 1], [-324, 38, 24, 1], [-294, 36, 16, 1]]],
  [0.64, 16, [[-520, 52, 14, 0], [-538, 44, 14, 0], [-504, 42, 14, 0], [-556, 32, 12, 1], [-528, 30, 16, 1], [-498, 30, 14, 1], [-478, 28, 10, 1]]],
  [0.74, 12, [[-604, 26, 9, 0], [-590, 22, 10, 0], [-616, 20, 8, 1], [-578, 18, 7, 1]]],
  [0.6, 10, [[-452, 20, 8, 0], [-440, 18, 9, 0], [-464, 16, 7, 1], [-428, 15, 6, 1]]],
  [0.5, 8, [[-272, 17, 7, 0], [-284, 15, 8, 0], [-262, 14, 6, 1], [-296, 13, 5, 1]]],
];

// ---- the clouds ----
function drawClouds(ctx) {
  const {area, P} = ctx, items = [];
  FAR_CLOUDS.forEach(([haze, base, puffs], k) => {
    let x0 = 0, x1 = -9999, top = 0;
    for (const [x, y, r] of puffs) { x0 = Math.min(x0, x - r - 2); x1 = Math.max(x1, x + r + 4); top = Math.max(top, y + r + 2); }
    const a = area("far" + k, "far" + k, Math.floor(x0), base, Math.ceil(x1), Math.ceil(top));
    cumulus(a.c, puffs, base, P["far" + k]);
    items.push(a.item());
  });
  // The tower in two plates, the foot and the top, so that neither is near the cap of shapes.
  const low = area("towerLow", "tower", -284, TOWER_BASE, 0, 142);
  cumulus(low.c, TOWER.filter((p) => p[1] < 100), TOWER_BASE, P.tower);
  const high = area("towerHigh", "tower", -230, 60, 0, 270);
  cumulus(high.c, TOWER.filter((p) => p[1] >= 100), TOWER_BASE, P.tower);
  items.push(high.item(), low.item());
  return items;
}

// ---- the islet ----
function isleShape() {
  const {xl, xr, mid} = ISLE, xc = (xl + xr) / 2, half = (xr - xl) / 2;
  const E = (x) => Math.pow(Math.max(0, 1 - Math.pow((x - xc) / half, 2)), 0.36);
  return {
    top: (x) => mid + E(x) * (8.6 + 1.3 * Math.sin(x / 23 + 1) + 0.7 * Math.sin(x / 9)),
    bot: (x) => mid - E(x) * (6.4 + 0.9 * Math.sin(x / 31 + 2) + 0.5 * Math.sin(x / 11)),
  };
}
function drawIslet(ctx) {
  const {area, P} = ctx, I = P.isle, {xl, xr} = ISLE, S = isleShape();
  const a = area("islet", "isle", xl - 4, -34, xr + 4, 0), c = a.c, r = rng(12);
  // The grass in rows, the furthest palest: each tone is the islet under a row.
  const ROWS = [99, -10, -12.5, -15, -17.5, -20];
  ROWS.forEach((row, q) => {
    const up = [], down = [];
    for (let x = xl; x <= xr + 0.01; x += 7.5) {
      if (S.bot(x) >= Math.min(S.top(x), row) - 0.2 && x > xl && x < xr) continue;
      up.push([x, Math.min(S.top(x), row)]);
      down.push([x, S.bot(x)]);
    }
    if (up.length >= 2) c.poly([...up, ...down.reverse()], I["g" + q]);
  });
  // Lit and deep patches, flat on the grass.
  for (let q = 0; q < 16; q++) {
    const x = xl + 18 + (xr - xl - 36) * (q + r()) / 16, y = S.bot(x) + 3 + (S.top(x) - S.bot(x) - 6) * r();
    c.ellipse(x, y, 5 + 7 * r(), 0.8 + 0.8 * r(), q % 3 ? I.gLit : I.gDeep);
  }
  // The path of sand from the door to the boardwalk, and a worn patch at the bench.
  const dx = HX + 17, wx = (WALKWAY.x0 + WALKWAY.x1) / 2;
  c.poly([[dx - 7, G], [dx + 7, G], [wx + 7, WALKWAY.top - 1], [wx - 7, WALKWAY.top - 1]], I.path);
  c.ellipse((BENCH.x0 + BENCH.x1) / 2, BENCH.y - 1, 15, 1.6, I.path);
  // The shore: a rim of sand over a dark waterline, on whole pixels.
  const whole = (f) => (x) => f(Math.max(xl + 1, Math.min(xr - 1, x)));
  runs(c, xl + 2, xr - 2, whole((x) => S.bot(x) - 1), 1, I.wet);
  runs(c, xl + 6, xr - 6, whole(S.bot), 2, I.sand);
  for (let q = 0; q < 9; q++) {
    const x = Math.round(xl + 12 + (xr - xl - 24) * (q + r()) / 9);
    c.box(x, Math.round(S.bot(x)), x + 2 + Math.round(3 * r()), Math.round(S.bot(x)) + 1, I.sandShade);
  }
  // Stones at the shore, tufts along the crest, flowers in the grass.
  for (const [x, rx, ry] of [[-196, 5, 3], [-110, 6, 3.5], [-103, 3.5, 2.2], [-22, 5, 3]]) stone(c, x, S.bot(x) + 0.5, rx, ry, I, 0.35);
  for (let q = 0; q < 14; q++) {
    const x = xl + 14 + (xr - xl - 28) * (q + r()) / 14;
    if (x > HX - 46 && x < HX + 46) continue;
    tuft(c, x, S.top(x) - 1.2, 3 + 2.5 * r(), 80 + q, q % 2 ? I.g1 : I.g3);
  }
  for (let q = 0; q < 26; q++) {
    const x = Math.round(xl + 14 + (xr - xl - 28) * r()), y = Math.round(S.bot(x) + 3 + (S.top(x) - S.bot(x) - 5) * r());
    if (Math.abs(x - dx) < 12 || (x > BENCH.x0 - 4 && x < BENCH.x1 + 4)) continue;
    c.box(x, y, x + 1, y + 1, [I.fWhite, I.fYellow, I.fWhite, I.fPink][q % 4]);
  }
  return [a.item()];
}

// ---- the tree, the bench and the clothesline ----
function drawGarden(ctx) {
  const {area, P} = ctx, T = P.garden, items = [];
  {
    const a = area("tree", "garden", TREE.x - 62, TREE.foot - 2, TREE.x + 46, TREE.foot + 114), c = offset(a.c, TREE.x, TREE.foot), r = rng(31);
    // The trunk, leaning to the left as it rises, and two limbs into the crown.
    const xAt = (y) => -9 * Math.pow(y / 60, 1.4), hw = (y) => 4.6 - 2.2 * (y / 60);
    for (const [x0, y0, x1, y1, w] of [[-8, 50, -26, 68, 3], [-8, 52, 8, 74, 3], [-9, 56, -10, 80, 3]]) c.line(x0, y0, x1, y1, w, T.bark2);
    for (let pass = 0; pass < 2; pass++) {
      for (let k = 0; k < 8; k++) {
        const ya = 60 * k / 8, yb = 60 * (k + 1) / 8, xa = xAt(ya), xb = xAt(yb), wa = hw(ya), wb = hw(yb);
        const strip = (f0, f1) => [[xa - wa + 2 * wa * f0, ya], [xa - wa + 2 * wa * f1, ya], [xb - wb + 2 * wb * f1, yb], [xb - wb + 2 * wb * f0, yb]];
        if (pass === 0) c.poly(shift(strip(0, 1), 1.5, -1), T.key);
        else {
          c.poly(strip(0, 1), T.bark1);
          c.poly(strip(0, 0.32), T.bark0);
          c.poly(strip(0.6, 1), T.bark2);
        }
      }
    }
    for (let q = 0; q < 6; q++) {
      const y = 6 + 44 * r(), x = Math.round(xAt(y) + hw(y) * (-0.5 + r()));
      c.box(x, y, x + 1, y + 4 + 6 * r(), T.furrow);
    }
    c.ellipse(-5, 1, 5, 2, T.bark1);
    c.ellipse(5, 1, 6, 2.2, T.bark2);
    // The crown: clumps from the furthest back to the nearest, each with its deep underside, its shade and a lit cap.
    items.push(a.item());
    const b = area("crown", "garden", TREE.x - 62, TREE.foot + 40, TREE.x + 46, TREE.foot + 114), c2 = offset(b.c, TREE.x, TREE.foot);
    const CLUMPS = [[-8, 94, 20, 12], [-30, 82, 19, 11], [14, 84, 20, 12], [-12, 74, 25, 13], [-42, 64, 15, 9], [10, 66, 22, 12], [30, 70, 13, 8], [-18, 58, 20, 9], [18, 54, 16, 8]];
    // Each clump is a handful of round sprays of leaves, so that its outline is leaves and not a dome.
    const sprays = [];
    for (const [x, y, rx, ry] of CLUMPS) {
      const n = Math.max(5, Math.round(rx / 3.6));
      for (let q = 0; q < n; q++) {
        const a = 2 * Math.PI * (q + 0.6 * r()) / n, f = q === 0 ? 0 : 0.5 + 0.38 * r();
        sprays.push([x + rx * f * Math.cos(a), y + ry * f * Math.sin(a), 5.5 + 3.5 * r() + rx * 0.08]);
      }
    }
    for (const [x, y, q] of sprays) c2.ellipse(x + 1.5, y - 1.5, q, q * 0.86, T.key);
    for (const [x, y, q] of sprays) c2.ellipse(x + q * 0.06, y - q * 0.12, q, q * 0.86, T.deep);
    for (const [x, y, q] of sprays) c2.ellipse(x - q * 0.08, y + q * 0.1, q * 0.9, q * 0.76, T.shade);
    // The light: the sprays up and to the left are the lit ones; lower and to the right they stay in shade.
    const lightOf = (x, y) => (72 - y) * 0.022 + (x - 2) * 0.02;
    for (const [x, y, q] of sprays) if (lightOf(x, y) < 0.42) c2.ellipse(x - q * 0.12, y + q * 0.14, q * 0.84, q * 0.7, T.mid);
    for (const [x, y, q] of sprays) if (lightOf(x, y) < -0.05 || (lightOf(x, y) < 0.3 && r() < 0.35)) c2.ellipse(x - q * 0.26, y + q * 0.3, q * 0.5, q * 0.36, T.lit);
    for (let q = 0; q < 34 && b.p.count() < 255; q++) {
      const [x, y, s] = sprays[Math.floor(r() * sprays.length)];
      const fx = Math.round(x - s * 0.6 + 1.2 * s * r()), fy = Math.round(y - s * 0.5 + s * r());
      c2.box(fx, fy, fx + 2, fy + 1, lightOf(fx, fy) < 0.1 ? T.fleck : lightOf(fx, fy) < 0.5 ? T.deep : T.mid);
    }
    items.push(b.item());
  }
  {
    // The garden's ground under the clothesline: a bed of dug earth lying on the grass, so drawn as its top, wide
    // and shallow, its far edge in shade and its near edge lit, a few clods on it; the mushrooms stand on its middle
    // row (GARDEN.row, from gardenLeft to gardenRight). Nothing on it is taller than a clod.
    const I = P.isle, {x0, x1, far, near} = GARDEN, a = area("bed", "isle", x0 - 1, near - 1, x1 + 1, far + 1), c = a.c;
    c.poly([[x0 + 2, far], [x1 - 2, far], [x1, far - 1], [x1, near + 1], [x1 - 2, near], [x0 + 2, near], [x0, near + 1], [x0, far - 1]], I.soil);
    c.box(x0 + 2, far - 1, x1 - 2, far, I.soilDark);
    c.box(x0 + 2, near, x1 - 2, near + 1, I.soilLit);
    const r = rng(57);
    for (let q = 0; q < 9; q++) {
      const x = Math.round(x0 + 3 + (x1 - x0 - 7) * (q + r()) / 9), y = Math.round(near + 1 + (far - near - 3) * r());
      c.box(x, y, x + 2, y + 1, q % 2 ? I.soilLit : I.soilDark);
    }
    items.push(a.item());
  }
  {
    // The bench under the tree: its foot on the grass, the seat 3 over it, a back of two slats. And the
    // clothesline's post with the cord from the wall's hook.
    const a = area("bench", "garden", LINE.x0 - 2, BENCH.y - 2, BENCH.x1 + 4, LINE.y + 6), c = a.c, y = BENCH.y;
    const {x0, x1} = BENCH;
    c.box(x0 + 1, y - 1, x1 + 1, y, T.keyLow);
    for (const x of [x0 + 1, x1 - 3]) {
      c.box(x, y, x + 2, y + 13, T.wood);
      c.box(x, y, x + 2, y + 3, T.woodDark);
    }
    c.box(x0, y + 2, x1, y + 4, T.woodDark);
    c.box(x0, y + 3, x1, y + 4, T.woodLit);
    for (const s of [7, 11]) {
      c.box(x0, y + s, x1, y + s + 3, T.wood);
      c.box(x0, y + s + 2, x1, y + s + 3, T.woodLit);
    }
    // The post, a short arm across its top.
    const px = LINE.x1, py = G + 1;
    c.box(px + 1, py - 1, px + 3, LINE.y + 2, T.keyLow);
    c.box(px, py, px + 2, LINE.y + 4, T.post);
    c.box(px + 1, py, px + 2, LINE.y + 4, T.postShade);
    c.box(px - 3, LINE.y + 2, px + 5, LINE.y + 4, T.post);
    c.box(px - 3, LINE.y + 2, px + 5, LINE.y + 3, T.postShade);
    runs(c, LINE.x0, px, (x) => LINE.y + 0.4 - 1.6 * Math.sin(Math.PI * (x - LINE.x0) / (px - LINE.x0)), 1, T.cord);
    // The tea table at the bench's left end, a row nearer than the bench so it stands before its end: a top of two
    // boards on two legs, its upper row cozy.reach.teaTable over its foot, and a white teapot on it.
    {
      const {x0, x1, foot} = TEA_TABLE, top = foot + cozy.reach.teaTable;
      c.box(x0 + 2, foot - 1, x1, foot, T.keyLow);
      c.box(x0 + 1, foot, x0 + 2, top - 2, T.woodDark);
      c.box(x1 - 2, foot, x1 - 1, top - 2, T.woodDark);
      c.box(x0 + 2, top - 5, x1 - 2, top - 4, T.wood);
      c.box(x0, top - 2, x1, top, T.wood);
      c.box(x0, top - 1, x1, top, T.woodLit);
      c.box(x0, top - 2, x1, top - 1, T.woodDark);
      c.box(x0 + 2, top, x0 + 6, top + 3, T.sheet);
      c.box(x0 + 5, top, x0 + 6, top + 3, T.sheetShade);
      c.box(x0 + 3, top + 3, x0 + 5, top + 4, T.sheetShade);
      c.box(x0 + 6, top + 1, x0 + 7, top + 2, T.sheetShade);
      c.box(x0 + 1, top + 1, x0 + 2, top + 3, T.cord);
    }
    items.push(a.item());
  }
  return items;
}

// ---- the washing on the line: four things, each hanging from the cord and swinging at its foot ----
function washing(ctx) {
  const {t, P} = ctx, T = P.garden, W = 36, H = 15, FRAMES = 20;
  const cord = (x) => -Math.round(1.6 * Math.sin(Math.PI * (x + 1) / (LINE.x1 - LINE.x0)) - 0.4);
  // [x, width, height, how far its foot swings, how late, its inks, its kind]
  const THINGS = [
    [3, 10, 10, 1.6, 0, [T.sheet, T.sheetShade], "sheet"], [15, 6, 7, 2, 0.12, [T.blue, T.blueDark], "shirt"],
    [23, 3, 5, 2, 0.3, [T.red, T.redDark], "sock"], [27, 5, 8, 1.8, 0.2, [T.yellow, T.yellowDark], "towel"],
  ];
  const book = flip(t, "washing", "garden", W, H, 2, 0, FRAMES, (k, c) => {
    for (const [x, w, h, amp, late, inks, kind] of THINGS) {
      const s = Math.sin(2 * Math.PI * (k / FRAMES - late)), top = cord(x + w / 2);
      let a = 0, xa = 0;
      for (let j = 1; j <= h; j++) {
        const xo = j < h ? Math.round(amp * s * Math.pow(j / h, 1.5)) : null;
        if (xo !== xa) {
          c.box(x + xa, top - j, x + xa + w, top - a, inks[0]);
          c.box(x + xa + w - Math.max(1, Math.round(w * 0.3)), top - j, x + xa + w, top - a, inks[1]);
          if (kind === "shirt" && a < 3) { c.box(x + xa - 2, top - Math.min(j, 3), x + xa, top - a, inks[0]); c.box(x + xa + w, top - Math.min(j, 3), x + xa + w + 2, top - a, inks[1]); }
          if (kind === "towel" && a <= 5 && j > 5) c.box(x + xa, top - 6, x + xa + w, top - 5, T.sheet);
          a = j;
          xa = xo;
        }
      }
      // Its pegs.
      c.box(x + 1, top, x + 2, top + 1, T.cord);
      if (w > 4) c.box(x + w - 2, top, x + w - 1, top + 1, T.cord);
    }
  }, {fps: 5});
  return book.item("washing", LINE.x0, LINE.y);
}

// ---- the mirrors in the still water: dashes that thin out away from what they mirror ----
function drawMirrors(ctx) {
  const {t, P} = ctx, W = P.water, S = isleShape();
  const pg = pager(t, "mirror", "water", -270, 0, -296, -18), r = rng(404);
  const dash = (x0, x1, y, th, i) => { if (x1 - x0 >= 2) pg.box(Math.round(x0), y, Math.round(x1), y + th, i); };
  // A row of dashes from x0 to x1 wherever `inkAt` gives an ink, `cover` of the row drawn.
  const row = (x0, x1, y, th, cover, len, inkAt) => {
    let x = x0 + len * r();
    while (x < x1) {
      const L = len * (0.5 + r()), i = inkAt(x + L / 2);
      if (i) dash(x, Math.min(x1, x + L), y, th, i);
      x += L + L * (1 - cover) / Math.max(0.15, cover) * (0.5 + r());
    }
  };
  // The great cloud, mirrored about the horizon: between the islet and the deck, and from the track down.
  const cloudAt = (y, lit, shade) => (x) => { const k = inCumulus(TOWER, x, -y * 0.94); return k < 0 ? null : k ? shade : lit; };
  for (let y = -292; y <= -30; ) {
    const depth = Math.min(1, (-y - 30) / 250), low = y < -150;
    const blocked = y > PL.foot - 6 && y < PL.back + 1;
    if (!blocked) row(-262, 0, y, y < -200 ? 2 : 1, 0.5 - 0.12 * depth, 7 + 20 * depth, cloudAt(y, low ? W.mCloudLow : W.mCloud, low ? W.mCloudLowShade : W.mCloudShade));
    y += y < -200 ? 5 : y < -110 ? 4 : 3;
  }
  // A few ripples where nothing is mirrored.
  for (let y = -286; y <= -80; y += 13) {
    const depth = (-y - 80) / 210;
    // They keep right of a line that leans in toward the strip's foot, so the rippled water has no plumb side.
    row(-238 + 110 * depth + 14 * r(), 0, y, 1, 0.1, 6 + 12 * depth, (x) => (inCumulus(TOWER, x, -y * 0.94) < 0 ? (y < -150 ? W.rippleLow : W.ripple) : null));
  }
  // The islet: its dark foot, then the grass.
  for (let d = 1; d <= 6; d++) {
    const inkOf = d <= 2 ? W.mGrassDark : W.mGrass;
    for (let x = ISLE.xl + 4; x < ISLE.xr - 4; ) {
      const L = d <= 1 ? 30 : 5 + 14 * r(), y = Math.round(S.bot(x + L / 2)) - 1 - d;
      if (d <= 1 || r() < 1 - d * 0.13) dash(x, Math.min(ISLE.xr - 4, x + L), y, 1, inkOf);
      x += L + (d <= 1 ? 0 : 3 + d * 3 * r());
    }
  }
  // The house: its wall under the shore, and its roof beyond the track.
  for (let y = -29; y >= PL.back + 2; y -= 2) {
    row(HX - HOUSE.hw + 2, HX + HOUSE.hw - 2, y, 1, 0.74 - 0.022 * (-29 - y), 9, (x) => {
      const u = x - HX;
      if ((u > 6 && u < 28) || (Math.abs(u + 29) < 6) || (Math.abs(u + 8) < 6)) return r() < 0.4 ? W.mBlue : W.mWall;
      return u > 14 ? W.mWallShade : W.mWall;
    });
  }
  for (let y = RAIL.near - 4; y >= RAIL.near - 22; y -= 2) {
    const f = (RAIL.near - 4 - y) / 18;
    const half = HOUSE.hw + HOUSE.over - HOUSE.hip * f;
    row(HX - half, HX + half, y, 1, 0.6 - 0.25 * f, 10, (x) => (x > HX + 8 ? W.mRoofShade : W.mRoof));
  }
  // The tree: its trunk under the shore, its crown beyond the track.
  for (let y = -27; y >= PL.back + 2; y -= 2) dash(TREE.x - 5 + Math.round(2 * r()), TREE.x + 3 + Math.round(2 * r()), y, 1, W.mTrunk);
  for (let y = RAIL.near - 4; y >= RAIL.near - 44; y -= 2) {
    const f = (RAIL.near - 4 - y) / 40;
    const half = 50 * Math.sqrt(Math.max(0, 1 - Math.pow(2 * f - 0.9, 2))) + 4;
    row(TREE.x - 8 - half, TREE.x - 8 + half, y, 1, 0.55 - 0.2 * f, 9, (x) => (x > TREE.x ? W.mLeafDark : W.mLeaf));
  }
  // The deck: its face and its piles.
  for (let d = 0; d < 4; d++) {
    for (let x = PL.x0 + 2; x < PL.x1 - 2; ) {
      const L = d === 0 ? 40 : 6 + 12 * r();
      if (d === 0 || r() < 0.8 - 0.2 * d) dash(x, Math.min(PL.x1 - 2, x + L), PL.foot - 1 - d, 1, W.mDeck);
      x += L + (d === 0 ? 0 : 3 + 6 * r());
    }
  }
  for (let x = PL.x0 + 8; x < PL.x1 - 4; x += 21) {
    for (const d of [7, 9, 11]) dash(x, x + 3, PL.foot - d, 1, W.mPile);
  }
  return pg.items;
}

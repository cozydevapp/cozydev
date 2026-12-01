// The forest: the far ranks of spruces dissolving toward the text, the light falling between them, the forest floor with
// its flora, the neighbour's spruce at the strip's inner edge and the one at its right. Everything here is drawn from
// the window's right edge, x negative leftward and y up from the horizon.

const TOP = 760;
const MOUNDS = 6;
const LINE_Y = [4, -15, -42, -80, -128, -192];
// How far into its fade a far rank's night copy reaches: the share of the way from where the rank is whole to where it
// is gone, at which the copy's own screen has thinned to nothing (the rank's is still 0.6 there).
const NIGHT_REACH = 0.4;
// Where the deer stands, x from the right edge and y over the horizon: left of where the far ranks have night copies
// (NIGHT_REACH), which are drawn in `land` over `back`, with the third rank's nearest trunk 20 to its right.
const DEER = {x: -437, y: -6};
// The mushroom garden: its ends' x from the home's middle and its row from the home's foot (routine.js lays the places
// gardenLeft and gardenRight by these, and forestParts the bed under them).
const GARDEN = {left: -150, right: -100, rise: -6};
// The pale caps at the roots and along the path: plain by day, and at night they keep their light.
const PALE = [[-187, -79, 5], [-192, -81, 4], [-164, -64, 5], [-158, -66, 3], [-70, -46, 5], [-62, -48, 4], [-138, -100, 5], [-130, -103, 4]];

// Pixels of a plate made whole, [x, y, ink] in the plate's own pixels (y down): where the teeth of a bough meet in a
// spike thinner than a pixel, the tooth's tip is a pixel no shape fully covers and none of its neighbours is empty or
// whole, so it reads as a fade by alpha (check M2). Each is laid as a 1 × 1 box in the ink most of it shows, after
// everything else, so the tip ends in a whole pixel. Found with check's own measure on the baked scene; they follow the
// boughs' seeds, so a change to a tree's numbers finds them again.
function wholePixels(p, pins) {
  for (const [x, y, ink] of pins) p.box(x, y, 1, 1, ink);
}

// The moon and the trees [the owner, checkpoint B: the far trunks' halftone showed as dots over the moon's disc]. The moon
// is laid in front of `back` (main.js), so where the far ranks have thinned toward the text it stands clean in front of
// them. Toward where they are whole it must go behind them, and without a seam: each rank has a night copy in `land`,
// shown while the sun is down (`not-day`, as the moon is drawn), the same trunks on the same plate's grid with a screen
// of its own that is whole where the rank is whole and thins to nothing NIGHT_REACH into the rank's fade. A screen's
// dots grow with its level, so the copy's dots lie within the rank's own and the copy changes no pixel of the forest;
// over the moon its dots thicken from none to whole, so the moon sinks behind the trees as they thicken. The copy keeps
// over the mist at the rank's feet, so the mist's halftone in `back` is not covered (a moon low in the mist at the
// right stands in front of the trunks' feet there: rare, and at 960 × 600 only). The two near spruces stand in `land`
// after the copies, in front of the moon; the neighbour's, which dissolves too, lays its own dots over a moon behind
// its left side.
//
// A canvas whose polygons and boxes are cut to [x0, x1] × [y0, y1] (its own coordinates, y up). It draws no lines,
// and an ellipse only when it lies wholly outside (nothing) or wholly inside the cut.
function cutCanvas(c, x0, x1, y0, y1) {
  const cut = (pts) => {
    let p = pts;
    for (const [axis, v, keep] of [[0, x0, 1], [0, x1, -1], [1, y0, 1], [1, y1, -1]]) {
      if (!isFinite(v)) continue;
      if (p.length < 3) return p;
      p = clipPolygon(p, axis, v, keep);
    }
    return p;
  };
  return {
    X: c.X, Y: c.Y,
    poly: (pts, ink, sc) => { const p = cut(pts); if (p.length >= 3) c.poly(p, ink, sc); },
    box: (a, b, e, f, ink, sc) => c.box(Math.max(a, x0), Math.max(b, y0), Math.min(e, x1), Math.min(f, y1), ink, sc),
    ellipse: (cx, cy, rx, ry, ink, sc) => {
      if (cx + rx <= x0 || cx - rx >= x1 || cy + ry <= y0 || cy - ry >= y1) return;
      if (cx - rx >= x0 && cx + rx <= x1 && cy - ry >= y0 && cy + ry <= y1) return c.ellipse(cx, cy, rx, ry, ink, sc);
      throw new Error("cutCanvas: an ellipse across the cut");
    },
    line: () => {},
  };
}

// A far rank's night copy's plate: the rank's sheet (1024 wide from the right edge, its top at TOP) without its left
// 594 points and cut off under `bottom`, so the layer's box is no wider than the copy draws (to 430 from the right edge,
// past the farthest NIGHT_REACH, d0's at 418). A screen's dots lie on its plate's grid, and a 45° screen of pitch 3
// repeats only where a shift is a whole number of its cells along both of its axes; 594 points is 140.007 of them on
// each, so the copy's dots lie within 0.02 of a point of the rank's. Its canvas counts as the sheet's does.
const NIGHT_LEFT = 430;
function nightSheet(t, name, bottom) {
  const H = TOP - bottom + 2;
  const p = t.plate(name, "far", NIGHT_LEFT, H);
  return {c: canvas(p, NIGHT_LEFT, TOP, NIGHT_LEFT, H), item: {id: name, plate: name, anchor: {x: NIGHT_LEFT, y: TOP, fromRight: true}}};
}

// A giant spruce standing in a plate of its own: a trunk, and boughs in tiers. sc, when given, dissolves it.
function giant(t, id, o, inks, barkI, sc) {
  const W = 2 * Math.ceil(o.boughW * 1.36 + 8), H = TOP + 14;
  const s = stand(t, id, "tree", W, H, W / 2, H - 10);
  const c = sc ? screened(s.c, sc(s.c)) : s.c;
  giantTrunk(c, 0, TOP - 2, o, barkI);
  boughs(c, 0, o.boughsFrom, TOP - 6, o.boughW, o.boughW * 0.34, o.tiers || 14, o.seed + 3, inks, sc ? 1 : 2);
  return s;
}

function forestParts(t, ctx) {
  const {sky, HOME, FADE, EDGE} = ctx;
  const {F, Gr, midI, near, bark, T} = ctx.I;
  const smooth = sky.smoothstep;
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);
  const far = [], night = [];

  // ---- the far trunks, three depths: each dissolves toward the text, the farthest last ----
  // Each depth also has its night copy (the moon and the trees, above): its trunks from NIGHT_REACH into its fade to the
  // right edge and over the mist at its feet, on a plate whose screen lies on the rank's grid (nightSheet).
  const depthRow = (name, d, foot, o) => {
    const s = sheet(t, name, "far", TOP, TOP + 30);
    const sc = screened(s.c, fadeScreen(s.c, o.full, o.gone));
    const reach = o.full + NIGHT_REACH * (o.gone - o.full);
    const n = nightSheet(t, name + "Night", foot + o.mist);
    const nc = screened(cutCanvas(n.c, Math.floor(reach), Infinity, foot + o.mist, Infinity), fadeScreen(n.c, o.full, reach));
    const r = rng(o.seed);
    let x = o.gone - 10 + o.spacing * r();
    while (x < 20) {
      const h = o.h * (0.86 + 0.28 * r());
      if (!(o.skip && o.skip(x))) {
        const at = foot + Math.round(3 * r());
        const so = {seed: Math.floor(r() * 1e6), tw: o.tw * (0.8 + 0.4 * r()), crown: o.crown * (0.8 + 0.45 * r()), h, w: o.w * (0.8 + 0.4 * r()), step: o.step};
        farSpruce(sc, Math.round(x), at, so, F["c" + d], F["t" + d]);
        farSpruce(nc, Math.round(x), at, so, F["c" + d], F["t" + d]);
      }
      x += o.spacing * (0.55 + 0.9 * r());
    }
    night.push(Object.assign({}, n.item, {id: name + "Night", plate: name + "Night", when: ["not-day"]}));
    // The mist lying at this depth's feet: a halftone, heaviest at the ground, thinner strip by strip toward the text.
    const strips = 9, x0 = o.gone - 40;
    for (let k = 0; k < strips; k++) {
      const xa = x0 + (0 - x0) * k / strips, xb = x0 + (0 - x0) * (k + 1) / strips;
      const lv = o.mistLevel * smooth(o.gone - 40, o.full, (xa + xb) / 2);
      if (lv < 0.04) continue;
      s.c.box(xa, foot - 4, xb, foot + o.mist, F.mist, cozy.screen(3, 45, lv, {x0: 0, y0: TOP - (foot - 2), x1: 0, y1: TOP - (foot + o.mist), to: 0}));
    }
    far.push(s.item);
  };
  depthRow("d0", 0, 2, {seed: 11, spacing: 34, tw: 5, crown: 150, h: 500, w: 22, step: 30, mist: 110, mistLevel: 0.85, full: -270, gone: -640});
  depthRow("d1", 1, -7, {seed: 23, spacing: 70, tw: 9, crown: 185, h: 580, w: 34, step: 34, mist: 86, mistLevel: 0.7, full: -260, gone: -540});
  // The light falling in before the nearest rank: shafts slanting down from the upper right, a halftone that thins
  // as it falls. Shown by day.
  const rays = stand(t, "rays", "far", 340, 800, 180, 770);
  for (const [x, w, lv] of [[40, 22, 0.44], [-6, 34, 0.52], [-58, 18, 0.36]]) {
    // Each shaft runs on up past the top of a full screen, at the same slant.
    const dx = -92, up = 67;
    rays.c.poly([[x + up, 760], [x + w + up, 760], [x + w * 1.5 + dx, -20], [x - w * 0.3 + dx, -20]], F.ray, cozy.screen(3, 45, lv, {x0: 0, y0: 340, x1: 0, y1: 790, to: 0.06}));
  }
  far.push(rays.item("rays", -216, 0, {when: ["day"]}));
  // The deer among the far trunks, between the second rank and the third, in the mist's own tone, seen only at dawn
  // and at dusk. It grazes, and now and then lifts its head (neighbours.js, deerHead), so its plate has no neck or
  // head: the head is a book over it.
  {
    const deer = stand(t, "deer", "far", 44, 40, 22, 34);
    const c = deer.c, D = F.deer, Dk = F.deerDark;
    for (const [x, w] of [[-5.5, 1.4], [8.5, 1.4]]) c.box(x, 0, x + w, 13, Dk);
    c.ellipse(0, 15, 11, 5, D);
    for (const [x, w] of [[-8, 1.6], [6, 1.6]]) c.box(x, 0, x + w, 13, D);
    c.poly([[11, 17], [13.5, 16], [12, 13]], D);
    far.push(deer.item("deer", DEER.x, DEER.y, {when: ["not-day", "not-dark"]}));
  }
  depthRow("d2", 2, -18, {seed: 31, spacing: 96, tw: 15, crown: 215, h: 680, w: 50, step: 40, mist: 58, mistLevel: 0.5, full: -250, gone: -450, skip: (x) => x > -205 && x < -30});

  // ---- the ground: the forest floor, running off into the mist to the left ----
  const lines = [];
  const AMP = [3, 6, 9, 12, 14, 16], LEN = [140, 80, 100, 120, 150, 185];
  const ground = sheet(t, "ground", "ground", 10, 360);
  {
    const c = ground.c;
    for (let j = 0; j < MOUNDS; j++) lines.push({y: LINE_Y[j], amp: AMP[j], len: LEN[j], seed: 170 + j, ink: Gr["m" + j], crest: Gr["c" + j], rim: 1.8 + 0.5 * j, lens: 26 + 8 * j, lenses: 16, fade: EDGE, keep: (x) => inside(x, LINE_Y[j], 40)});
    mounds(c, -1024, 0, -350, lines);
    // Where the light lands: lit moss in flat patches, their edges a halftone.
    for (const [x, y, rx, ry] of [[-232, -26, 40, 5], [-236, -56, 46, 8], [-262, -88, 36, 6]]) {
      c.ellipse(x, y, rx, ry, Gr.sunSoft, cozy.screen(3, 45, 0.5));
      c.ellipse(x - rx * 0.1, y + ry * 0.1, rx * 0.62, ry * 0.6, Gr.sunSoft);
      c.ellipse(x - rx * 0.18, y + ry * 0.2, rx * 0.3, ry * 0.3, Gr.sun, cozy.screen(3, 45, 0.6));
    }
    // The path from his door down toward the window's lower edge.
    const way = (f) => [HOME.x - 30 - 90 * f - 24 * Math.sin(f * 4), HOME.foot - 6 - 290 * f * f - 20 * f];
    for (const [ink0, off, half] of [[Gr.pathShade, 1.5, 5.5], [Gr.path, 0, 4.5]]) {
      const left = [], right = [];
      for (let q = 0; q <= 26; q++) {
        const [x, y] = way(q / 26);
        left.push([x - half + off, y - off]);
        right.push([x + half + off, y - off]);
      }
      fadePoly(c, [...left, ...right.reverse()], ink0, EDGE);
    }
    // His mushroom garden: a bed of dug earth lying on the floor under the garden's line, from a little left of
    // gardenLeft to a little right of gardenRight's mushroom, so the garden reads as a tended patch apart from the
    // wild caps. It lies flat, so it is drawn as its top: level rows of earth six deep, two furrows lighter across
    // it, and a board along its near edge. The garden's mushrooms stand on its middle row (routine.js).
    {
      const L = HOME.x + GARDEN.left - 4, R = HOME.x + GARDEN.right + 4, row = HOME.foot + GARDEN.rise;
      c.box(L, row - 3, R, row + 3, Gr.woodShade);
      c.box(L, row + 1, R, row + 2, Gr.bark);
      c.box(L, row - 2, R, row - 1, Gr.bark);
      c.box(L - 1, row - 4, R + 1, row - 3, Gr.wood);
      c.box(L - 1, row - 5, R + 1, row - 4, Gr.key);
    }
  }
  const flora = sheet(t, "flora", "ground", 10, 340);
  {
    const c = flora.c, r = rng(8);
    const depth = (y) => { let j = 0; for (let q = 0; q < MOUNDS; q++) if (y < LINE_Y[q] - 4) j = q; return j; };
    const spot = () => {
      for (let tries = 0; tries < 40; tries++) {
        const x = -400 + 396 * r(), y = -10 - 290 * Math.pow(r(), 1.3);
        if (inside(x, y, 24)) return [x, y];
      }
      return [-60, -120];
    };
    for (let q = 0; q < 30; q++) {
      const [x, y] = spot(), j = depth(y), big = 0.35 + 0.65 * (-y / 300);
      hummock(c, x, y, (8 + 12 * r()) * big + 4, (4 + 5 * r()) * big + 2, {body: Gr["c" + j], lit: Gr.mossLit, deep: Gr["m" + Math.min(5, j + 1)]});
    }
    for (const [x, y, rx, ry] of [[-222, -46, 11, 7], [-50, -112, 16, 10], [-196, -134, 14, 9]]) stone(c, x, y, rx, ry, Gr, 0.55);
    fallenLog(c, -214, -112, -168, 7, {key: Gr.key, bark: Gr.bark, barkLit: Gr.wood, barkShade: Gr.woodShade, end: Gr.woodLit, moss: Gr.moss, mossLit: Gr.mossLit});
    stone(c, -40, -206, 32, 21, Gr, 0.55);
    for (let q = 0; q < 8; q++) {
      const [x, y] = spot();
      fern(c, x, y, 7 + 13 * (-y / 280) + 4 * r(), 900 + q, Gr.fernA, Gr.fernB);
    }
    for (const [x, y, sz] of [[-226, -174, 16], [-102, -176, 15], [-88, -216, 22], [-8, -210, 20]]) fern(c, x, y, sz, 40 - x, Gr.fernA, Gr.fernB);
    for (const [x, y, s] of PALE) shroom(c, x, y, s, Gr.paleCap, Gr.stalk, null);
    for (const [x, y, s] of [[-212, -48, 6], [-204, -50, 4], [-62, -118, 7], [-70, -120, 5], [-184, -140, 6], [-176, -142, 4]]) shroom(c, x, y, s, Gr.cap, Gr.stalk, Gr.stalk);
    // The tufts are laid on the ground's sheet, under the flora's hummocks, as in the sketch the owner chose.
    for (let q = 0; q < 40; q++) {
      const [x, y] = spot();
      tuft(ground.c, x, y, 2.5 + 2 * r() + 5 * (-y / 290), 500 + q, q % 3 ? Gr["c" + depth(y)] : Gr.mossLit);
    }
  }

  // ---- the neighbour's spruce, hazed and itself dissolving toward the text, and the one at the strip's right ----
  const G2X = -286;
  const g2 = giant(t, "g2", {half: 11, flare: 8, seed: 42, boughsFrom: 250, boughW: 62, tiers: 15, furrows: 0, mossTo: 0}, midI,
    {tones: Array.from({length: 8}, (_, q) => T["h" + q]), furrow: T.furrow, key: null},
    (c) => fadeScreen(c, FADE.full - 20 - G2X, FADE.gone + 40 - G2X));
  const right = giant(t, "right", {half: 24, flare: 16, seed: 45, boughsFrom: 280, boughW: 96, tiers: 15, furrows: 14, mossTo: 36,
    clear: [{x0: -20, x1: -2, y0: 134, y1: 164}]}, near, bark("b"));
  wholePixels(right.p, [[60, 340, 1]]);

  // The neighbour's spruce and the one at the right edge stand in front of the moon and of the far ranks' night copies,
  // so they are laid in `land` after those copies (main.js).
  return {items: [...far, ground.item, flora.item], night, near: [g2.item("g2", G2X, -26), right.item("right", -6, -58)]};
}

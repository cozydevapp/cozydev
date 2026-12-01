// Vision A, "Gläntan": the whole subject stands in the window's right strip, as Lighthouse's tower
// does, and what reaches in under the text dissolves through a halftone into the mist (the sky's own gradient).
// A red cabin with a sod roof on a point in a tarn; big spruces behind it, a pine leaning out over the water, the
// far shore's forest in ranks. x counts from the window's RIGHT edge, negative leftward; y is up from the horizon.

const SKY_STOPS = [
  {elevation: -90, top: "#04090f", middle: "#08141f", horizon: "#0f2430"},
  {elevation: -18, top: "#050d18", middle: "#0b1b2b", horizon: "#143040"},
  {elevation: -12, top: "#0a1a2c", middle: "#183247", horizon: "#2f4f5e"},
  {elevation: -6, top: "#123a56", middle: "#3a5f78", horizon: "#a8807a"},
  {elevation: -3, top: "#1d4a6c", middle: "#6a7f8f", horizon: "#e09a78"},
  {elevation: 0, top: "#2a6082", middle: "#9fa0a0", horizon: "#f7b47a"},
  {elevation: 3, top: "#3a7a9c", middle: "#c9b8a6", horizon: "#ffd08c"},
  {elevation: 8, top: "#4690b4", middle: "#a8cdd2", horizon: "#f9e2b8"},
  {elevation: 15, top: "#4a94c0", middle: "#86bcd0", horizon: "#dfe6cc"},
  {elevation: 30, top: "#4490c2", middle: "#74b2d0", horizon: "#d2e2cf"},
  {elevation: 90, top: "#3f8cc4", middle: "#68aacf", horizon: "#c9dccf"},
];
const sky = makeSky(SKY_STOPS, 1.35);

const HORIZON = 0.32;
// The strip that is the theme's own: the text ends 240 pt from the right edge in a window 960 wide. Solid to
// FADE.full, gone by FADE.gone.
const FADE = {full: -246, gone: -500};
// The land's edge toward the text: from the point's end at the waterline down to the window's lower edge.
const EDGE = landEdge([-262, -38], [-392, -362], 26, 84, 0.42);
const CAB = {x: -128, floor: -32};

function generate(input) {
  const t = cozy.theme({name: "glanta", title: "Gläntan", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {ink, key, mist, mix, scale, tone, nightInk} = sky;
  const smooth = sky.smoothstep;
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);

  // ---- inks ----
  const G = {lit: [0.40, 0.62, 0.28], mid: [0.13, 0.40, 0.29], shade: [0.08, 0.27, 0.31], deep: [0.06, 0.17, 0.27], bark: [0.47, 0.31, 0.27], barkShade: [0.27, 0.19, 0.27]};
  const set = (pre, haze, v) => [
    [pre + "lit", ink(G.lit, v, haze)], [pre + "mid", ink(G.mid, v, haze)], [pre + "shade", ink(G.shade, v, haze)],
    [pre + "deep", ink(G.deep, v, haze)], [pre + "bark", ink(G.bark, v, haze)], [pre + "barkShade", ink(G.barkShade, v, haze)],
    [pre + "key", key(v)],
  ];
  const S = inkSet(t, sky, "spruce", [
    ...set("n", 0.04, 0.35), ...set("m", 0.24, 0.5),
    ["pbark", ink([0.78, 0.44, 0.28], 0.35, 0.04)], ["pbarkLit", ink([0.93, 0.60, 0.36], 0.35, 0.04)], ["pbarkShade", ink([0.48, 0.27, 0.27], 0.35, 0.04)],
    ["plit", ink([0.36, 0.60, 0.34], 0.3, 0.05)], ["pmid", ink([0.14, 0.42, 0.34], 0.3, 0.05)], ["pshade", ink([0.08, 0.29, 0.34], 0.3, 0.05)], ["pdeep", ink([0.06, 0.19, 0.29], 0.3, 0.05)],
    ["foot", ink([0.24, 0.46, 0.27], 0.66, 0.1)], ["footLit", ink([0.50, 0.66, 0.30], 0.66, 0.1)],
  ]);
  const near = {lit: S.nlit, mid: S.nmid, shade: S.nshade, deep: S.ndeep, key: S.nkey, bark: S.nbark, barkShade: S.nbarkShade};
  const midI = {lit: S.mlit, mid: S.mmid, shade: S.mshade, deep: S.mdeep, key: S.mkey, bark: S.mbark, barkShade: S.mbarkShade};
  const pineI = {lit: S.plit, mid: S.pmid, shade: S.pshade, deep: S.pdeep, key: S.nkey, bark: S.pbark, barkLit: S.pbarkLit, barkShade: S.pbarkShade};

  // The far shore: three ranks, each with a palette of its own, a crown ink and twelve tones down into the mist.
  const TONES = 12;
  const RANK_HAZE = [0.74, 0.55, 0.36];
  const rankInks = [];
  for (let r = 0; r < 3; r++) {
    const crown = ink(mixc(G.mid, G.shade, 0.4), 0.6, RANK_HAZE[r]);
    const fog = mist(0.63, 0.35);
    const defs = [["t0", crown]];
    for (let k = 1; k <= TONES; k++) defs.push(["t" + k, (e) => mix(crown(e), fog(e), Math.pow(k / TONES, 0.8) * 0.94)]);
    const P = inkSet(t, sky, "far" + r, defs);
    rankInks.push(Array.from({length: TONES + 1}, (_, k) => P["t" + k]));
  }

  // The ground: six mounds from the point's top to the near moss, each with a lit crest.
  const MOUNDS = 6;
  const groundDefs = [];
  for (let j = 0; j < MOUNDS; j++) {
    const f = j / (MOUNDS - 1);
    const base = mixc([0.30, 0.52, 0.32], [0.06, 0.23, 0.21], Math.pow(f, 0.75));
    const haze = 0.3 * (1 - f) * (1 - f);
    groundDefs.push(["m" + j, ink(base, 0.68, haze)]);
    groundDefs.push(["c" + j, ink(mixc(base, [0.66, 0.76, 0.30], 0.42), 0.68, haze * 0.8)]);
  }
  groundDefs.push(
    ["path", ink([0.60, 0.52, 0.38], 0.7, 0.1)], ["pathShade", ink([0.36, 0.34, 0.30], 0.7, 0.08)],
    ["stone", ink([0.56, 0.57, 0.62], 0.7, 0.06)], ["stoneShade", ink([0.34, 0.35, 0.47], 0.7, 0.06)], ["stoneLit", ink([0.76, 0.76, 0.74], 0.7, 0.06)],
    ["moss", ink([0.30, 0.54, 0.26], 0.7, 0.04)], ["mossLit", ink([0.62, 0.74, 0.30], 0.7, 0.04)],
    ["fernA", ink([0.20, 0.48, 0.28], 0.75, 0.02)], ["fernB", ink([0.42, 0.64, 0.30], 0.75, 0.02)],
    ["reed", ink([0.16, 0.34, 0.26], 0.66, 0.1)], ["reedHead", ink([0.50, 0.34, 0.26], 0.66, 0.1)],
    ["wood", ink([0.70, 0.52, 0.36], 0.66, 0.06)], ["woodLit", ink([0.86, 0.70, 0.48], 0.66, 0.06)], ["woodShade", ink([0.42, 0.30, 0.28], 0.66, 0.06)],
    ["bark", ink([0.50, 0.36, 0.30], 0.7, 0.05)],
    ["key", key(0.7)],
  );
  const Gr = inkSet(t, sky, "ground", groundDefs);

  // The cabin: falu red toned from lit to shade, white trim.
  const RED = [0.80, 0.25, 0.20], WHITE = [0.96, 0.94, 0.88];
  const cabDefs = [];
  for (let q = 0; q < 8; q++) cabDefs.push(["w" + q, ink(scale(RED, 1 - 0.36 * q / 7), 0.6, 0.05)]);
  cabDefs.push(
    ["wallShadow", ink(scale(RED, 0.5), 0.6, 0.05)], ["batten", ink(scale(RED, 0.56), 0.6, 0.05)],
    ["white", ink(WHITE, 0.6, 0.05)], ["whiteShade", ink(mixc(scale(WHITE, 0.74), INK.indigo, 0.12), 0.6, 0.05)],
    ["leaf", ink([0.32, 0.55, 0.26], 0.6, 0.05)],
    ["timber", ink([0.30, 0.20, 0.21], 0.55, 0.05)],
    ["door", ink([0.10, 0.40, 0.44], 0.62, 0.05)], ["doorDark", ink([0.07, 0.27, 0.34], 0.62, 0.05)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["stone", ink([0.56, 0.57, 0.62], 0.62, 0.05)], ["stoneShade", ink([0.34, 0.35, 0.47], 0.62, 0.05)], ["stoneLit", ink([0.76, 0.76, 0.74], 0.62, 0.05)],
    ["wood", ink([0.74, 0.56, 0.38], 0.62, 0.05)], ["woodLit", ink([0.90, 0.74, 0.50], 0.62, 0.05)], ["woodShade", ink([0.44, 0.31, 0.28], 0.62, 0.05)],
    ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["curtain", ink([0.93, 0.87, 0.72], 0.6, 0.05)],
    ["bloom", ink([0.96, 0.40, 0.34], 0.6, 0.03)],
    ["key", key(0.6)],
  );
  const C = inkSet(t, sky, "cabin", cabDefs);
  const roofDefs = [];
  for (let q = 0; q < 6; q++) roofDefs.push(["s" + q, ink(mixc([0.46, 0.65, 0.28], [0.17, 0.38, 0.26], q / 5), 0.5, 0.05)]);
  roofDefs.push(
    ["grass", ink([0.68, 0.80, 0.32], 0.5, 0.05)], ["grassShade", ink([0.24, 0.46, 0.27], 0.5, 0.05)],
    ["timber", ink([0.30, 0.20, 0.21], 0.55, 0.05)], ["board", ink([0.44, 0.31, 0.28], 0.55, 0.05)],
    ["white", ink(WHITE, 0.55, 0.05)], ["whiteShade", ink(mixc(scale(WHITE, 0.74), INK.indigo, 0.12), 0.55, 0.05)],
    ["bloom", ink([0.97, 0.93, 0.80], 0.5, 0.03)], ["key", key(0.5)],
  );
  const Rf = inkSet(t, sky, "roof", roofDefs);

  // ---- the far shore: its ranks dissolve toward the text, the palest reaching furthest ----
  const crest0 = (x) => 56 + 13 * Math.sin((x + 380) / 210) + 6 * Math.sin(x / 67) + 3 * Math.sin(x / 23);
  const crest1 = (x) => 37 + 8 * Math.sin((x - 90) / 120) + 5 * Math.sin(x / 41 + 1) + 2 * Math.sin(x / 17);
  const crest2 = (x) => 19 + 5 * Math.sin(x / 53 + 2) + 2 * Math.sin(x / 19);
  const back = [];
  for (const [r, top, H, foot, crest, o, gone] of [
    [0, 96, 96, 18, crest0, {seed: 31, treeH: 8, spacing: 5.5, cut: 32, curve: 0.9}, -700],
    [1, 76, 80, 8, crest1, {seed: 41, treeH: 15, spacing: 9, cut: 20, curve: 0.9}, -620],
    [2, 76, 78, -1, crest2, {seed: 51, treeH: 26, spacing: 14, cut: 11, curve: 1}, -540],
  ]) {
    const s = sheet(t, "rank" + r, "far" + r, top, H);
    rank(s.c, -1024, 0, foot, crest, Object.assign({screen: fadeScreen(s.c, FADE.full - 20, gone)}, o), rankInks[r]);
    back.push(s.item);
  }

  // ---- the ground: a point of land at the right, the near shore running off into the mist to the left ----
  const point = (x) => -32 * smooth(-208, -242, x);
  const LINE_Y = [-7, -52, -80, -116, -162, -224], AMP = [2, 4, 7, 10, 13, 15], LEN = [70, 84, 104, 126, 156, 190];
  const lines = [];
  const ground = sheet(t, "ground", "ground", 4, 366);
  {
    const c = ground.c;
    for (let j = 0; j < MOUNDS; j++) {
      lines.push({y: LINE_Y[j], amp: AMP[j], len: LEN[j], seed: 70 + j, ink: Gr["m" + j], crest: Gr["c" + j], rim: 1.8 + 0.5 * j, lens: 26 + 8 * j, lenses: 16,
        shape: j === 0 ? point : null, fade: EDGE, keep: (x) => inside(x, LINE_Y[j], 40)});
    }
    mounds(c, -1024, 0, -362, lines);
    // The path from the porch's steps down toward the window's lower edge, one width all the way.
    const way = (f) => [CAB.x - 76 - 70 * f - 20 * Math.sin(f * 3.3), CAB.floor - 9 - 330 * f];
    for (const [ink0, off, half] of [[Gr.pathShade, 1.5, 5.5], [Gr.path, 0, 4.5]]) {
      const left = [], right = [];
      for (let q = 0; q <= 26; q++) {
        const [x, y] = way(q / 26);
        left.push([x - half + off, y - off]);
        right.push([x + half + off, y - off]);
      }
      fadePoly(c, [...left, ...right.reverse()], ink0, EDGE);
    }
    for (const f of [0.04, 0.1, 0.17]) {
      const [x, y] = way(f);
      c.ellipse(x + 1, y - 1, 4.5, 1.8, Gr.stoneShade);
      c.ellipse(x, y, 4.5, 1.8, Gr.stoneLit);
    }
    // The jetty out into the tarn: a top that runs plumb up the picture from the near shore, boards in level rows.
    const jx = -262, jw = 14, jy0 = -40, jy1 = -18;
    c.box(jx - 1, jy1 - 6, jx + 1, jy1 + 3, Gr.woodShade);
    c.box(jx + jw - 1, jy1 - 6, jx + jw + 1, jy1 + 3, Gr.woodShade);
    c.box(jx + 1, jy0 - 1, jx + jw + 1, jy1 - 1, Gr.key);
    for (let y = jy0; y < jy1; y += 2) c.box(jx, y, jx + jw, y + 2, ((y - jy0) / 2) % 2 === 0 ? Gr.woodLit : Gr.wood);
    c.box(jx + jw - 2, jy0, jx + jw, jy1, Gr.wood);
    c.box(jx - 1, jy1 + 2, jx + 1, jy1 + 3, Gr.woodLit);
    c.box(jx + jw - 1, jy1 + 2, jx + jw + 1, jy1 + 3, Gr.woodLit);
    // Reeds along the near shore, thinning out toward the text, and a stone in the shallows.
    const r = rng(5);
    for (let q = 0; q < 30; q++) {
      const x = -236 - 44 * r() * r(), h = 5 + 8 * r();
      if (x > jx - 4 && x < jx + jw + 4) continue;
      const y = lines[0].at(x) - 1;
      c.box(Math.round(x), y, Math.round(x) + 1, y + h, Gr.reed);
      if (q % 3 === 0) c.box(Math.round(x), y + h, Math.round(x) + 1, y + h + 3, Gr.reedHead);
    }
    stone(c, -238, -36, 7, 5, Gr, 0.5);
  }
  // Hummocks, stones, ferns and tufts on the point and before it, thinning out toward the text.
  const flora = sheet(t, "flora", "ground", 4, 340);
  {
    const c = flora.c, r = rng(5);
    const depth = (y) => { let j = 0; for (let q = 0; q < 6; q++) if (y < LINE_Y[q] - 4) j = q; return j; };
    const spot = () => {
      for (let tries = 0; tries < 40; tries++) {
        const x = -400 + 396 * r(), y = -56 - 250 * Math.pow(r(), 1.3);
        if (inside(x, y, 24)) return [x, y];
      }
      return [-60, -120];
    };
    for (let q = 0; q < 30; q++) {
      const [x, y] = spot(), j = depth(y), big = 0.35 + 0.65 * (-y / 300);
      hummock(c, x, y, (8 + 12 * r()) * big + 4, (4 + 5 * r()) * big + 2, {body: Gr["c" + j], lit: Gr.mossLit, deep: Gr["m" + Math.min(5, j + 1)]});
    }
    for (const [x, y, rx, ry] of [[-40, -74, 9, 6], [-216, -96, 12, 7], [-96, -142, 15, 9]]) stone(c, x, y, rx, ry, Gr, 0.42);
    stone(c, -64, -196, 34, 22, Gr, 0.5);
    stone(c, -22, -204, 16, 10, Gr, 0.4);
    for (let q = 0; q < 9; q++) {
      const [x, y] = spot();
      fern(c, x, y, 6 + 12 * (-y / 280) + 4 * r(), 900 + q, Gr.fernA, Gr.fernB);
    }
    for (const [x, y, sz] of [[-112, -206, 24], [-12, -214, 20], [-190, -180, 18]]) fern(c, x, y, sz, 40 - x, Gr.fernA, Gr.fernB);
    for (let q = 0; q < 46; q++) {
      const [x, y] = spot();
      tuft(c, x, y, 2.5 + 2 * r() + 5 * (-y / 290), 500 + q, q % 3 ? Gr["c" + depth(y)] : Gr.mossLit);
    }
  }

  // ---- the trees on the point ----
  const trees = [];
  const tree = (id, x, y, o, inks) => {
    const W = 2 * Math.ceil(o.w + 10), H = Math.ceil(o.h + 10);
    const s = stand(t, id, "spruce", W, H, W / 2, H - 5);
    s.c.ellipse(0, -1, o.w * 0.5, 3, S.foot);
    s.c.ellipse(-o.w * 0.12, 0, o.w * 0.3, 1.5, S.footLit);
    spruce(s.c, 0, 0, Object.assign({inks}, o));
    return s.item(id, x, y);
  };
  trees.push(tree("b1", -196, -11, {h: 188, w: 26, seed: 15}, midI));
  trees.push(tree("b2", -62, -9, {h: 232, w: 30, seed: 14}, midI));
  trees.push(tree("b3", -146, -12, {h: 302, w: 36, seed: 12}, near));
  trees.push(tree("b4", -98, -15, {h: 262, w: 33, seed: 13}, near));
  trees.push(tree("b5", -24, -14, {h: 280, w: 34, seed: 11}, near));
  // The pine at the point's end, leaning out over the tarn.
  {
    const W = 160, H = 226;
    const s = stand(t, "pine", "spruce", W, H, 104, H - 5);
    s.c.ellipse(0, -1, 9, 3, S.foot);
    pine(s.c, 0, 0, {h: 196, lean: -18, w: 28, clumps: 11, seed: 9, inks: pineI, crownFrom: 0.66});
    trees.push(s.item("pine", -214, -16));
  }

  // ---- the cabin ----
  // Its canvas: x from its middle, y up from the porch's floor. The wall is 92 wide: the door at its left, room for
  // him between the door and the window, and the window.
  const HW = 46, WALL = 32, EAVE = 30, RIDGE = 58, EH = 56, RH = 51, SLAB = 54;
  const DOOR = {x0: -40, x1: -16, top: 28};
  const WIN = {x0: 18, x1: 39, y0: 10, y1: 29};
  const CW = 152, OX = 76;
  const cab = stand(t, "cabin", "cabin", CW, 96, OX, 84);
  {
    const c = cab.c;
    c.box(HW, -7, HW + 1, WALL - 1, C.key);
    c.box(13, RIDGE - 4, 27, 75, C.key);
    // The chimney behind the ridge.
    c.box(12, RIDGE - 4, 19, 74, C.stone);
    c.box(19, RIDGE - 4, 26, 74, C.stoneShade);
    c.box(12, 63, 26, 64, C.stoneShade);
    c.box(12, 69, 19, 70, C.stoneShade);
    c.box(10, 74, 28, 77, C.timber);
    c.box(10, 76, 20, 77, C.stoneLit);
    // The stone footing and the porch's slab on it.
    c.box(-HW, -7, HW, -2, C.stone);
    c.box(8, -7, HW, -2, C.stoneShade);
    for (const x of [-38, -29, -20, -8, 1]) c.box(x, -7, x + 1, -2, C.stoneShade);
    for (const x of [15, 24, 34, 41]) c.box(x, -7, x + 1, -2, C.stone);
    c.box(-HW, -5, 8, -4, C.stoneShade);
    c.box(-HW, -3, 8, -2, C.stoneLit);
    c.box(-SLAB, -3, SLAB, 0, C.woodShade);
    c.box(-SLAB, -1, SLAB, 0, C.woodLit);
    // The steps at the porch's left end.
    c.box(-SLAB - 8, -5, -SLAB, -2, C.woodShade);
    c.box(-SLAB - 8, -3, -SLAB, -2, C.woodLit);
    c.box(-SLAB - 15, -8, -SLAB, -5, C.woodShade);
    c.box(-SLAB - 15, -6, -SLAB, -5, C.woodLit);
    // The wall, toned across in whole columns, round the window's hole.
    const toneAt = (x) => Math.round(7 * smooth(-26, HW, x));
    const part = (x0, y0, x1, y1) => toned(c, [[x0, y0], [x1, y0], [x1, y1], [x0, y1]], 0, x0, x1, toneAt, (q) => C["w" + q]);
    part(-HW, 0, WIN.x0, WALL);
    part(WIN.x1, 0, HW, WALL);
    part(WIN.x0, 0, WIN.x1, WIN.y0);
    part(WIN.x0, WIN.y1, WIN.x1, WALL);
    c.box(-HW, WALL - 5, WIN.x0 - 2, WALL, C.wallShadow);
    c.box(WIN.x1 + 2, WALL - 5, HW, WALL, C.wallShadow);
    for (let x = -HW + 6; x < HW - 3; x += 5) {
      if (x > DOOR.x0 - 3 && x < DOOR.x1 + 2) continue;
      if (x > WIN.x0 - 4 && x < WIN.x1 + 3) continue;
      c.box(x, 0, x + 1, WALL, C.batten);
    }
    c.box(-HW, 0, -HW + 3, WALL, C.white);
    c.box(HW - 3, 0, HW, WALL, C.whiteShade);
    // The door.
    c.box(DOOR.x0 - 2, 0, DOOR.x1 + 2, DOOR.top + 2, C.white);
    c.box(DOOR.x0, 0, DOOR.x1, DOOR.top, C.door);
    for (let x = DOOR.x0 + 6; x < DOOR.x1; x += 6) c.box(x, 0, x + 1, DOOR.top, C.doorDark);
    c.box(DOOR.x0 + 8, 16, DOOR.x1 - 8, 24, C.white);
    c.box(DOOR.x0 + 9, 17, DOOR.x1 - 9, 23, C.glass);
    c.box(DOOR.x0 + 11.5, 17, DOOR.x0 + 12.5, 23, C.white);
    c.box(DOOR.x1 - 4, 11, DOOR.x1 - 2, 14, C.brass);
    c.box(DOOR.x0, 0, DOOR.x1, 1, C.doorDark);
    // The window: a white frame round the hole, a cross of bars, curtains tied back, a flower box under it.
    c.box(WIN.x0 - 2, WIN.y0 - 2, WIN.x1 + 2, WIN.y0, C.white);
    c.box(WIN.x0 - 2, WIN.y1, WIN.x1 + 2, WIN.y1 + 2, C.white);
    c.box(WIN.x0 - 2, WIN.y0, WIN.x0, WIN.y1, C.white);
    c.box(WIN.x1, WIN.y0, WIN.x1 + 2, WIN.y1, C.whiteShade);
    c.poly([[WIN.x0, WIN.y1], [WIN.x0 + 6, WIN.y1], [WIN.x0 + 2, WIN.y1 - 8], [WIN.x0, WIN.y1 - 10]], C.curtain);
    c.poly([[WIN.x1, WIN.y1], [WIN.x1 - 6, WIN.y1], [WIN.x1 - 2, WIN.y1 - 8], [WIN.x1, WIN.y1 - 10]], C.curtain);
    c.box(WIN.x0 + 10, WIN.y0, WIN.x0 + 11, WIN.y1, C.white);
    c.box(WIN.x0, 19, WIN.x1, 20, C.white);
    c.box(WIN.x0 - 3, 4, WIN.x1 + 3, 8, C.woodShade);
    c.box(WIN.x0 - 3, 7, WIN.x1 + 3, 8, C.wood);
    for (let q = 0; q < 7; q++) {
      const x = WIN.x0 - 1 + q * 3.6;
      c.ellipse(x + 1, 9.4, 2, 1.6, C.leaf);
      c.ellipse(x + 1, 10.8, 1.2, 1.2, q % 3 === 1 ? C.curtain : C.bloom);
    }
    // A lantern on a bracket by the door, unlit: his own, not the alarm.
    c.box(DOOR.x1 + 4, 23, DOOR.x1 + 9, 24, C.timber);
    c.box(DOOR.x1 + 7, 20, DOOR.x1 + 8, 23, C.timber);
    c.box(DOOR.x1 + 5, 13, DOOR.x1 + 10, 20, C.timber);
    c.box(DOOR.x1 + 6, 14, DOOR.x1 + 9, 19, C.brass);
    // The woodpile under the eave at the wall's right end.
    c.box(HW + 2, -7, HW + 24, 13, C.woodShade);
    for (let row = 0; row < 5; row++) {
      for (let col = 0; col < 5; col++) {
        const x = HW + 4.5 + col * 4.4 + (row % 2) * 2, y = -5 + row * 4;
        if (x > HW + 22) continue;
        c.ellipse(x, y, 2.1, 2.1, C.woodLit);
        c.box(Math.round(x) - 0.5, Math.round(y) - 0.5, Math.round(x) + 0.5, Math.round(y) + 0.5, C.wood);
      }
    }
    c.box(HW + 1, -7, HW + 2, 15, C.timber);
    c.box(HW + 24, -7, HW + 25, 15, C.timber);
  }
  const roofPlate = stand(t, "roof", "roof", CW, 96, OX, 84);
  {
    const c = roofPlate.c;
    const roof = [[-EH, EAVE], [EH, EAVE], [RH, RIDGE], [-RH, RIDGE]];
    c.poly(shift(roof, 1, -2), Rf.key);
    toned(c, roof, 0, -EH, EH, (x) => Math.round(5 * smooth(-30, EH, x)), (q) => Rf["s" + q]);
    const r = rng(77);
    for (let q = 0; q < 48; q++) {
      const x = -RH + 2 * RH * r(), y = EAVE + 3 + (RIDGE - EAVE - 5) * r();
      const w = 2 + Math.round(2 * r());
      c.box(Math.round(x), Math.round(y), Math.round(x) + w, Math.round(y) + 1, x < 6 ? Rf.grass : Rf.grassShade);
    }
    for (const [x, y] of [[-30, 44], [-8, 50], [-40, 37], [8, 40], [-20, 36]]) c.box(x, y, x + 2, y + 2, Rf.bloom);
    for (let q = 0; q < 26; q++) {
      const x = -RH + 2 + (2 * RH - 4) * (q + r()) / 26;
      tuft(c, x, RIDGE - 1, 3 + 4 * r(), 300 + q, x < 10 ? Rf.grass : Rf.grassShade);
    }
    c.box(-EH, EAVE - 2, EH, EAVE + 1, Rf.timber);
    c.box(-EH, EAVE, EH, EAVE + 1, Rf.board);
    for (let q = 0; q < 20; q++) {
      const x = -EH + 3 + (2 * EH - 6) * (q + r()) / 20;
      c.box(Math.round(x), EAVE - 1 - Math.round(2 * r()), Math.round(x) + 1, EAVE + 1, x < 10 ? Rf.grass : Rf.grassShade);
    }
    c.poly([[-EH - 1, EAVE - 2], [-EH + 2, EAVE - 2], [-RH + 2, RIDGE + 1], [-RH - 1, RIDGE + 1]], Rf.white);
    c.poly([[EH + 1, EAVE - 2], [EH - 2, EAVE - 2], [RH - 2, RIDGE + 1], [RH + 1, RIDGE + 1]], Rf.whiteShade);
  }
  const glass = stand(t, "glass", "cabin", 21, 19, 0, 19);
  glass.c.box(0, 0, 21, 19, C.glass);
  glass.c.poly([[2, 3], [8, 3], [16, 17], [10, 17]], C.glassLit);
  // In front of him: the porch's posts and its railing, 6 tall, drawn over him.
  const RAIL = cozy.reach.teaRail;
  const porch = stand(t, "porch", "cabin", 120, 40, 60, 36);
  {
    const p = porch.c;
    for (const x of [-SLAB + 1, SLAB - 3]) {
      p.box(x + 1, -1, x + 3, EAVE - 2, C.key);
      p.box(x, 0, x + 2, EAVE - 2, x < 0 ? C.white : C.whiteShade);
    }
    p.box(-14, 0, -12, EAVE - 2, C.white);
    for (let x = -SLAB + 5; x < SLAB - 3; x += 4) p.box(x, 0, x + 1, RAIL - 1, x < 10 ? C.white : C.whiteShade);
    p.box(-SLAB + 1, RAIL - 1, SLAB - 1, RAIL, C.white);
    p.box(20, RAIL - 1, SLAB - 1, RAIL, C.whiteShade);
  }
  // The chopping block with its axe, before the steps, and red caps by it.
  const block = stand(t, "block", "cabin", 40, 30, 14, 24);
  {
    const b = block.c;
    b.box(-6 + 1, -3, 7 + 1, 8, C.key);
    b.box(-6, -2, 7, 8, C.woodShade);
    b.box(-6, -2, 0, 8, C.wood);
    b.ellipse(0.5, 8, 6.5, 2.2, C.woodLit);
    b.line(2, 9, 12, 20, 1.5, C.wood);
    b.poly([[-1, 7], [5, 8], [6, 12], [1, 12]], C.stoneLit);
    shroom(b, 14, -3, 6, C.bloom, C.curtain, C.curtain);
    shroom(b, 20, -4, 4, C.bloom, C.curtain, null);
  }

  // ---- places, paths, the routine ----
  const at = (x, y) => ({x: Math.round(-(CAB.x + x)), y: CAB.floor + y, fromRight: true});
  t.place("rail", at(-41, 0));
  t.place("lamp", at(-11, 0));
  t.place("glass", {x: -(CAB.x + WIN.x0 + 11), y: CAB.floor + 20, fromRight: true});
  t.place("chimney", {x: -(CAB.x + 19), y: CAB.floor + 79, fromRight: true});
  t.path("rail", "lamp", "walk");
  t.routine([{name: "idle", when: "always", place: "rail", pose: "cup", facingRight: false}]);
  t.alarm({place: "lamp", pose: "lantern", beamLayer: "beam"});

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "behind", kind: "eventsBehind", cadence: 1});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "sea", kind: "sea", cadence: 1, params: {lights: ["glass"]}});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [...back, ground.item, flora.item, ...trees]});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "glass", ray: false, lamp: {x: -11, y: -9, w: 21, h: 19}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    glass.item("glass", CAB.x + WIN.x0, CAB.floor + 10, {when: ["not-lit"]}),
    cab.item("cabin", CAB.x, CAB.floor),
    roofPlate.item("roof", CAB.x, CAB.floor),
    block.item("block", CAB.x - 92, CAB.floor - 10),
  ]});
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "chimney", size: 9, strength: 0.7}});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: [porch.item("porch", CAB.x, CAB.floor)]});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}

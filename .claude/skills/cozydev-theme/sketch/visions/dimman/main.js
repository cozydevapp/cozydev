// Vision C, "Dimman": above the mist. A lookout of timber stands on a crag at the right; below it the forest goes
// off in ridge after ridge with the mist lying in the valleys between, and the sky is the whole upper window.
// x counts from the window's RIGHT edge, negative leftward; y is up from the horizon row (the far ridge's foot).

const SKY_STOPS = [
  {elevation: -90, top: "#05060f", middle: "#0b0f20", horizon: "#151c34"},
  {elevation: -18, top: "#070a1a", middle: "#111730", horizon: "#1e2a4c"},
  {elevation: -12, top: "#0d1430", middle: "#222a52", horizon: "#46416e"},
  {elevation: -6, top: "#1a2458", middle: "#4c4582", horizon: "#b06a80"},
  {elevation: -3, top: "#263874", middle: "#7a5a8c", horizon: "#e88a70"},
  {elevation: 0, top: "#34508e", middle: "#a8789a", horizon: "#ffae6a"},
  {elevation: 3, top: "#4268a6", middle: "#d0a08e", horizon: "#ffcc78"},
  {elevation: 8, top: "#4a7cba", middle: "#b8c2c8", horizon: "#ffe6a8"},
  {elevation: 15, top: "#4c80c4", middle: "#8fb0d6", horizon: "#f2e6c4"},
  {elevation: 30, top: "#467cc8", middle: "#7aa2d4", horizon: "#e6e2cc"},
  {elevation: 90, top: "#4078c8", middle: "#6e9ad2", horizon: "#dedfce"},
];
const sky = makeSky(SKY_STOPS, 1.35);

const HORIZON = 0.42;
// The strip that is the theme's own (the text ends 240 pt from the right edge in a window 960 wide).
const FADE = {full: -262, gone: -470};
// The crag's own origin and how much narrower than drawn it stands; the tower's middle on it.
const CRAG = {x: -100, top: 10, squeeze: 0.86};
const TOWER = {x: -118, foot: 12};

function generate(input) {
  const t = cozy.theme({name: "dimman", title: "Dimman", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {ink, key, mist, mix, scale, tone, nightInk} = sky;
  const smooth = sky.smoothstep;

  // ---- inks ----
  const G = {lit: [0.40, 0.62, 0.30], mid: [0.12, 0.38, 0.30], shade: [0.08, 0.26, 0.31], deep: [0.06, 0.16, 0.26], bark: [0.47, 0.31, 0.27], barkShade: [0.27, 0.19, 0.27]};
  // Five ridges, each with a palette of its own: a crown ink and twelve tones down into the mist that lies in the
  // valley before it.
  const TONES = 12, RANKS = 5;
  const fog = mist(0.62, 0.5);
  const RANK_HAZE = [0.84, 0.70, 0.54, 0.38, 0.22];
  const rankInksOf = [];
  for (let r = 0; r < RANKS; r++) {
    const crown = (e) => mix(ink(mixc(G.mid, G.shade, 0.45), 0.62, 0)(e), fog(e), RANK_HAZE[r]);
    const defs = [["t0", crown]];
    for (let k = 1; k <= TONES; k++) defs.push(["t" + k, (e) => mix(crown(e), fog(e), Math.pow(k / TONES, 0.75) * 0.97)]);
    const P = inkSet(t, sky, "far" + r, defs);
    rankInksOf.push(Array.from({length: TONES + 1}, (_, k) => P["t" + k]));
  }
  const rankInks = (r) => rankInksOf[r];

  const set = (pre, haze, v) => [
    [pre + "lit", (e) => mix(ink(G.lit, v, 0)(e), fog(e), haze)], [pre + "mid", (e) => mix(ink(G.mid, v, 0)(e), fog(e), haze)],
    [pre + "shade", (e) => mix(ink(G.shade, v, 0)(e), fog(e), haze)], [pre + "deep", (e) => mix(ink(G.deep, v, 0)(e), fog(e), haze)],
    [pre + "bark", (e) => mix(ink(G.bark, v, 0)(e), fog(e), haze)], [pre + "barkShade", (e) => mix(ink(G.barkShade, v, 0)(e), fog(e), haze)],
    [pre + "key", key(v)],
  ];
  const S = inkSet(t, sky, "spruce", [
    ...set("n", 0.03, 0.5), ...set("m", 0.2, 0.6), ...set("f", 0.4, 0.62),
    ["pbark", ink([0.78, 0.44, 0.28], 0.4, 0.04)], ["pbarkLit", ink([0.93, 0.60, 0.36], 0.4, 0.04)], ["pbarkShade", ink([0.48, 0.27, 0.27], 0.4, 0.04)],
    ["floor", ink([0.07, 0.22, 0.21], 0.8, 0.02)], ["floorLit", ink([0.22, 0.44, 0.27], 0.8, 0.02)],
  ]);
  const inksOf = (pre) => ({lit: S[pre + "lit"], mid: S[pre + "mid"], shade: S[pre + "shade"], deep: S[pre + "deep"], key: pre === "n" ? S.nkey : null, bark: S[pre + "bark"], barkShade: S[pre + "barkShade"]});
  const pineI = {lit: S.nlit, mid: S.nmid, shade: S.nshade, deep: S.ndeep, key: S.nkey, bark: S.pbark, barkLit: S.pbarkLit, barkShade: S.pbarkShade};

  // The crag: eight tones of rock from its lit face to its shade, its cracks, and the turf on top.
  const ROCK = [[0.72, 0.68, 0.70], [0.30, 0.29, 0.44]];
  const cragDefs = [];
  for (let q = 0; q < 8; q++) cragDefs.push(["k" + q, ink(mixc(ROCK[0], ROCK[1], q / 7), 0.6, 0.06)]);
  cragDefs.push(
    ["crack", ink([0.24, 0.22, 0.36], 0.6, 0.05)], ["ledge", ink([0.84, 0.80, 0.78], 0.6, 0.06)],
    ["turf", ink([0.28, 0.52, 0.27], 0.55, 0.04)], ["turfLit", ink([0.62, 0.76, 0.30], 0.55, 0.04)], ["turfShade", ink([0.13, 0.33, 0.26], 0.55, 0.04)],
    ["heather", ink([0.70, 0.40, 0.62], 0.55, 0.04)],
    ["key", key(0.6)],
  );
  const K = inkSet(t, sky, "crag", cragDefs);

  // The lookout: timber toned from lit to shade, its shingles, the lantern's frame.
  const TIMBER = [[0.80, 0.56, 0.34], [0.30, 0.20, 0.24]];
  const towerDefs = [];
  for (let q = 0; q < 6; q++) towerDefs.push(["w" + q, ink(mixc(TIMBER[0], TIMBER[1], q / 5), 0.45, 0.04)]);
  towerDefs.push(
    ["dark", ink([0.22, 0.15, 0.20], 0.45, 0.04)], ["plank", ink([0.90, 0.72, 0.48], 0.45, 0.04)],
    ["roof", ink([0.72, 0.30, 0.24], 0.4, 0.04)], ["roofShade", ink([0.44, 0.19, 0.22], 0.4, 0.04)], ["roofLit", ink([0.90, 0.46, 0.32], 0.4, 0.04)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["pale", ink([0.94, 0.90, 0.78], 0.45, 0.04)],
    ["iron", ink([0.20, 0.21, 0.34], 0.42, 0.03)], ["ironLit", ink([0.44, 0.47, 0.60], 0.42, 0.03)],
    ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["flag", ink([0.94, 0.42, 0.30], 0.4, 0.03)],
    ["key", key(0.45)],
  );
  const W = inkSet(t, sky, "tower", towerDefs);

  // ---- the ridges ----
  const crests = [
    (x) => 30 + 20 * Math.sin(x / 260 + 1) + 8 * Math.sin(x / 90) + 3 * Math.sin(x / 31),
    (x) => -8 + 15 * Math.sin(x / 170 + 2) + 6 * Math.sin(x / 60 + 1) + 2 * Math.sin(x / 23),
    (x) => -50 + 17 * Math.sin(x / 140) + 7 * Math.sin(x / 47 + 1) + 2 * Math.sin(x / 19),
    (x) => -100 + 19 * Math.sin(x / 120 + 3) + 8 * Math.sin(x / 39) + 3 * Math.sin(x / 17),
    (x) => -160 + 17 * Math.sin(x / 100 + 1) + 9 * Math.sin(x / 33 + 2) + 3 * Math.sin(x / 15),
  ];
  const RANK = [
    {top: 76, cut: -3, foot: -40, treeH: 5, spacing: 4.6},
    {top: 34, cut: -33, foot: -84, treeH: 9, spacing: 6.5},
    {top: 4, cut: -78, foot: -138, treeH: 15, spacing: 9.5},
    {top: -28, cut: -132, foot: -198, treeH: 26, spacing: 14},
    {top: -66, cut: -192, foot: -268, treeH: 42, spacing: 21},
  ];
  // Each ridge dissolves toward the text through a halftone, the farthest and palest reaching furthest in.
  const GONE = [-760, -680, -610, -540, -480];
  const far = [];
  for (let r = 0; r < RANKS; r++) {
    const o = RANK[r];
    const s = sheet(t, "rank" + r, "far" + r, o.top, o.top - o.foot);
    rank(s.c, -1024, 0, o.foot, crests[r], {seed: 60 + 7 * r, treeH: o.treeH, spacing: o.spacing, cut: o.cut, curve: 1.6, screen: fadeScreen(s.c, FADE.full - 20, GONE[r])}, rankInks(r));
    far.push(s.item);
  }
  // Tall spruces standing up out of the mist here and there, hazed as their ridge is.
  const emergent = [];
  const tree = (id, x, y, o, inks) => {
    const TW = 2 * Math.ceil(o.w + 10), TH = Math.ceil(o.h + 10);
    const s = stand(t, id, "spruce", TW, TH, TW / 2, TH - 5);
    spruce(s.c, 0, 0, Object.assign({inks}, o));
    return s.item(id, x, y);
  };
  emergent.push(tree("e3", -306, -124, {h: 62, w: 12, seed: 83, detail: 1, bare: 0.02}, inksOf("f")));
  emergent.push(tree("e5", -292, -190, {h: 84, w: 15, seed: 85, detail: 1, bare: 0.02}, inksOf("m")));
  emergent.push(tree("e6", -314, -196, {h: 60, w: 12, seed: 86, detail: 1, bare: 0.02}, inksOf("m")));

  // The nearest forest: whole spruces along the window's lower edge, and the dark floor they stand on.
  const front = [];
  {
    const s = sheet(t, "floor", "spruce", -236, 200);
    const E = landEdge([-300, -262], [-360, -436], 26, 84, 0.42);
    fadePoly(s.c, [[-1024, -436], [0, -436], [0, -262], [-1024, -262]], S.floor, E);
    const r = rng(19);
    for (let q = 0; q < 9; q++) {
      const x = -280 + 280 * (q + r()) / 9;
      s.c.ellipse(x, -262 - 2 * r(), 30 + 30 * r(), 6 + 5 * r(), S.floor);
      if (q % 2) s.c.ellipse(x - 6, -258 - 2 * r(), 16 + 14 * r(), 2, S.floorLit);
    }
    front.push(s.item);
  }
  const nearTrees = [[-284, -326, 206, 29, 97], [-196, -344, 168, 25, 98], [-102, -330, 186, 27, 99], [-22, -348, 150, 23, 100]];
  for (const [x, y, h, w, seed] of nearTrees) front.push(tree("n" + seed, x, y, {h, w, seed}, inksOf("n")));

  // ---- the crag ----
  // Its canvas: x from its origin, y up from the horizon. A steep lit face to the left, a level top, and its
  // right side running out of the window.
  const CW = 360, CH = 470;
  const crag = stand(t, "crag", "crag", CW, CH, 196, 40);
  {
    // The crag was drawn 360 wide; it stands squeezed, so that with its lookout it keeps to the strip. Thin
    // strokes keep their width.
    const k = CRAG.squeeze, raw = crag.c;
    const c = {
      X: (x) => raw.X(x * k),
      poly: (pts, ink, sc) => raw.poly(pts.map(([x, y]) => [x * k, y]), ink, sc),
      box: (x0, y0, x1, y1, ink, sc) => (x1 - x0 <= 1.01 ? raw.box(Math.round(x0 * k), y0, Math.round(x0 * k) + 1, y1, ink, sc) : raw.box(x0 * k, y0, x1 * k, y1, ink, sc)),
      ellipse: (cx, cy, rx, ry, ink, sc) => raw.ellipse(cx * k, cy, rx * k, ry, ink, sc),
    };
    const face = [[-178, -430], [-172, -300], [-160, -236], [-166, -180], [-150, -128], [-154, -84], [-138, -52], [-126, -20], [-112, 0], [-96, 8], [-60, 11], [-10, 12], [40, 10], [84, 13], [126, 8], [164, 2], [164, -430]];
    c.poly(shift(face, 1.5, -1), K.key);
    // The rock in planes: its body, the lit face along its left edge in two tones, and its right going into shade
    // through a halftone.
    c.poly(face, K.k3);
    const r = rng(55);
    const edge = face.slice(0, 9);
    const inner = (reach, seed) => { const q = rng(seed); return edge.map(([x, y]) => [x + reach * (0.6 + 0.7 * q()), y - 4 * q()]).reverse(); };
    c.poly([...edge, ...inner(74, 3)], K.k2);
    c.poly([...edge, ...inner(40, 4)], K.k1);
    c.poly([...edge, ...inner(13, 5)], K.k0);
    const shade = clipPolygon(face, 0, -30, 1);
    c.poly(shade, K.k6, cozy.screen(3, 45, 0, {x0: c.X(-30), y0: 0, x1: c.X(120), y1: 0, to: 1}));
    // Ledges where the face steps: a pale lip, and under it a wedge of shadow that thins away to the right.
    for (const [x0, x1, y, d] of [[-170, -112, -182, 12], [-152, -84, -86, 10], [-168, -118, -250, 14], [-96, -6, -136, 11], [-58, 44, -56, 9], [8, 120, -212, 13], [-112, -30, -312, 12], [60, 160, -104, 10], [-40, 70, -356, 12]]) {
      c.poly([[x0, y], [x1, y], [x1 - 6, y - 2], [x0 + 6, y - d], [x0 + 1, y - d * 0.6]], K.crack);
      c.poly([[x0 - 2, y], [x1 + 2, y], [x1 - 3, y + 2.5], [x0 + 2, y + 2]], K.ledge);
    }
    // Cracks: plumb lines of uneven length down the face.
    for (let q = 0; q < 18; q++) {
      const x = Math.round(-150 + 300 * r()), y = -30 - 380 * r(), len = 10 + 40 * r();
      if (x < -130 && y > -240) continue;
      c.box(x, y - len, x + 1, y, K.crack);
    }
    // The turf on top, hanging a little over the lip, with heather in it.
    const lip = [[-126, -20], [-112, 0], [-96, 8], [-60, 11], [-10, 12], [40, 10], [84, 13], [126, 8], [164, 2]];
    c.poly([...shift(lip, 0, 4), ...shift(lip, 0, -3).reverse()], K.turfShade);
    c.poly([...shift(lip, 0, 4), ...shift(lip, 0, 0).reverse()], K.turf);
    for (let q = 0; q < 22; q++) {
      const f = q / 21, k0 = Math.min(lip.length - 2, Math.floor(f * (lip.length - 1))), g = f * (lip.length - 1) - k0;
      const x = lip[k0][0] + (lip[k0 + 1][0] - lip[k0][0]) * g, y = lip[k0][1] + (lip[k0 + 1][1] - lip[k0][1]) * g;
      tuft(c, x, y + 3, 4 + 3 * r(), 700 + q, x < 20 ? K.turfLit : K.turf);
      if (q % 4 === 1) c.ellipse(x + 3, y + 4.5, 3, 1.6, K.heather);
    }
    // Moss on the ledges.
    for (const [x, y, w] of [[-146, -181, 14], [-122, -85, 18], [-140, -249, 14], [-56, -135, 22], [-10, -55, 20], [60, -211, 18], [-72, -311, 16], [108, -103, 16]]) {
      c.ellipse(x, y + 3, w, 2.6, K.turf);
      c.ellipse(x - 3, y + 4, w * 0.5, 1.1, K.turfLit);
    }
  }
  // A small pine clinging to the face, and two spruces at the window's right edge behind the lookout.
  const cling = stand(t, "cling", "spruce", 120, 100, 78, 94);
  pine(cling.c, 0, 0, {h: 78, lean: -20, w: 22, clumps: 8, seed: 12, inks: pineI, crownFrom: 0.58, tw: 2.2});
  const edge1 = tree("edge1", -26, 8, {h: 238, w: 31, seed: 71}, inksOf("n"));
  const edge2 = tree("edge2", -60, 10, {h: 178, w: 25, seed: 72}, inksOf("m"));

  // ---- the lookout ----
  // Its canvas: x from its middle, y up from the crag's top where its legs stand.
  const DECK = 50, HUT = {x0: 6, x1: 56, top: DECK + 29}, EAVE = HUT.top - 1, APEX = EAVE + 26;
  const LAN = {x0: -58, x1: -42, y0: DECK + 27, y1: DECK + 43};
  const tower = stand(t, "tower", "tower", 170, 140, 84, 126);
  {
    const c = tower.c;
    const wtone = (x) => Math.max(0, Math.min(5, Math.round(5 * smooth(-40, 60, x))));
    // The legs: four posts, the back pair darker, splayed a little, with braces crossing between the front pair.
    c.poly([[-13, 0], [-10, 0], [-7, DECK - 3], [-10, DECK - 3]], W.dark);
    c.poly([[29, 0], [32, 0], [29, DECK - 3], [26, DECK - 3]], W.dark);
    for (const [xa, xb, i] of [[-36, -30, W.w1], [52, 46, W.w4]]) {
      c.poly([[xa + 1, -1], [xa + 5, -1], [xb + 5, DECK - 4], [xb + 1, DECK - 4]], W.key);
      c.poly([[xa, 0], [xa + 4, 0], [xb + 4, DECK - 3], [xb, DECK - 3]], i);
    }
    c.line(-33, 3, 47, 26, 2, W.w3);
    c.line(51, 3, -31, 26, 2, W.w2);
    c.box(-33, 26, 51, 29, W.w2);
    c.box(-33, 26, 51, 27, W.dark);
    c.line(-32, 30, 47, DECK - 5, 2, W.w3);
    c.line(49, 30, -30, DECK - 5, 2, W.w2);
    // The ladder up to the deck's left part.
    c.box(-52, 0, -51, DECK, W.w1);
    c.box(-44, 0, -43, DECK, W.w3);
    for (let y = 3; y < DECK - 2; y += 4) c.box(-51, y, -44, y + 1, W.w2);
    // The deck: joists, then the planks' edge, lit on top; a brace out to its left end.
    c.poly([[-34, DECK - 3], [-34, DECK - 16], [-66, DECK - 3]], W.dark);
    c.poly([[-34, DECK - 5], [-34, DECK - 12], [-60, DECK - 3], [-56, DECK - 3]], W.w3);
    c.box(-74 + 1, DECK - 4, 60 + 1, DECK - 1, W.key);
    c.box(-74, DECK - 3, 60, DECK, W.w4);
    c.box(-74, DECK - 1, 60, DECK, W.plank);
    for (let x = -68; x < 60; x += 9) c.box(x, DECK - 3, x + 1, DECK - 1, W.dark);
    // The hut: boards toned across, a door, a small window with a pale frame, and the eave's shadow.
    toned(c, [[HUT.x0, DECK], [HUT.x1, DECK], [HUT.x1, HUT.top], [HUT.x0, HUT.top]], 0, HUT.x0, HUT.x1, wtone, (q) => W["w" + q]);
    for (let x = HUT.x0 + 4; x < HUT.x1; x += 5) c.box(x, DECK, x + 1, HUT.top, W.w5);
    c.box(HUT.x0, HUT.top - 5, HUT.x1, HUT.top, W.dark);
    c.box(HUT.x0 + 3, DECK, HUT.x0 + 29, DECK + 27, W.dark);
    c.box(HUT.x0 + 5, DECK, HUT.x0 + 27, DECK + 25, W.roofShade);
    for (let x = HUT.x0 + 10; x < HUT.x0 + 27; x += 6) c.box(x, DECK, x + 1, DECK + 25, W.dark);
    c.box(HUT.x0 + 23, DECK + 10, HUT.x0 + 25, DECK + 13, W.brass);
    c.box(HUT.x0 + 33, DECK + 8, HUT.x0 + 47, DECK + 22, W.pale);
    c.box(HUT.x0 + 35, DECK + 10, HUT.x0 + 45, DECK + 20, W.glass);
    c.box(HUT.x0 + 39.5, DECK + 10, HUT.x0 + 40.5, DECK + 20, W.pale);
    c.poly([[HUT.x0 + 36, DECK + 12], [HUT.x0 + 39, DECK + 12], [HUT.x0 + 37, DECK + 18], [HUT.x0 + 36, DECK + 18]], W.glassLit);
    // The roof: a hipped cap of shingles, lit to the left, a pipe and a pennant on a pole.
    const roof = [[HUT.x0 - 8, EAVE], [HUT.x1 + 7, EAVE], [HUT.x1 - 12, APEX], [HUT.x0 + 12, APEX]];
    c.box(HUT.x1 - 14, APEX - 4, HUT.x1 - 10, APEX + 9, W.iron);
    c.box(HUT.x1 - 14, APEX - 4, HUT.x1 - 12.5, APEX + 9, W.ironLit);
    c.box(HUT.x1 - 16, APEX + 9, HUT.x1 - 8, APEX + 11, W.iron);
    c.poly(shift(roof, 1.5, -1.5), W.key);
    c.poly(roof, W.roof);
    c.poly(clipPolygon(roof, 0, HUT.x0 + 30, 1), W.roofShade);
    c.poly([[HUT.x0 - 8, EAVE], [HUT.x0 + 4, EAVE], [HUT.x0 + 18, APEX], [HUT.x0 + 12, APEX]], W.roofLit);
    for (let y = EAVE + 5; y < APEX - 2; y += 5) c.box(HUT.x0 - 8 + (y - EAVE) * 0.77 + 1, y, HUT.x1 + 7 - (y - EAVE) * 0.73 - 1, y + 1, W.roofShade);
    c.box(HUT.x0 - 9, EAVE - 1, HUT.x1 + 8, EAVE + 1, W.dark);
    c.box(HUT.x0 + 21, APEX, HUT.x0 + 22, APEX + 18, W.dark);
    c.poly([[HUT.x0 + 22, APEX + 18], [HUT.x0 + 22, APEX + 11], [HUT.x0 + 35, APEX + 14.5]], W.flag);
    // The signal mast at the deck's left end, its arm, and the lantern's frame hanging from it: a cap, a foot, the
    // corner bars and one bar down the glass's middle. The glass itself is the alarm's lamp.
    c.box(-71, DECK, -68, LAN.y1 + 12, W.w1);
    c.box(-71, LAN.y1 + 9, -48, LAN.y1 + 11, W.w2);
    c.poly([[-68, LAN.y1 - 2], [-68, LAN.y1 + 2], [-60, LAN.y1 + 9], [-63, LAN.y1 + 9]], W.w3);
    c.box(-50.5, LAN.y1 + 5, -49.5, LAN.y1 + 9, W.iron);
    c.poly([[LAN.x0 - 3, LAN.y1 + 1], [LAN.x1 + 3, LAN.y1 + 1], [LAN.x1 - 4, LAN.y1 + 6], [LAN.x0 + 4, LAN.y1 + 6]], W.iron);
    c.box(LAN.x0 - 2, LAN.y1, LAN.x1 + 2, LAN.y1 + 1, W.ironLit);
    c.box(LAN.x0 - 2, LAN.y0 - 2, LAN.x1 + 2, LAN.y0, W.iron);
    c.box(LAN.x0 + 4, LAN.y0 - 4, LAN.x1 - 4, LAN.y0 - 2, W.iron);
    c.box(LAN.x0 - 1, LAN.y0, LAN.x0, LAN.y1, W.iron);
    c.box(LAN.x1, LAN.y0, LAN.x1 + 1, LAN.y1, W.iron);
    c.box(-50.5, LAN.y0, -49.5, LAN.y1, W.iron);
  }
  const glass = stand(t, "glass", "tower", 16, 16, 0, 16);
  glass.c.box(0, 0, 16, 16, W.glass);
  glass.c.poly([[2, 3], [6, 3], [12, 14], [8, 14]], W.glassLit);
  glass.c.box(6, 2, 10, 7, W.brass);
  // The deck's railing, 6 tall, over him.
  const RAILH = cozy.reach.teaRail;
  const rail = stand(t, "rail", "tower", 90, 16, 6, 12);
  for (let x = 0; x <= 76; x += 4) rail.c.box(x, 0, x + 1, RAILH - 1, x < 40 ? W.w1 : W.w2);
  rail.c.box(0, RAILH - 1, 78, RAILH, W.plank);
  rail.c.box(0, 0, 2, RAILH, W.w1);

  // ---- places, the routine, the alarm ----
  const at = (x, y) => ({x: Math.round(-(TOWER.x + x)), y: TOWER.foot + y, fromRight: true});
  t.place("rail", at(-30, DECK));
  t.place("lamp", at(-66, DECK));
  t.place("glass", {x: -(TOWER.x - 50), y: TOWER.foot + LAN.y0 + 8, fromRight: true});
  t.place("pipe", {x: -(TOWER.x + HUT.x1 - 12), y: TOWER.foot + APEX + 13, fromRight: true});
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
  t.layer({name: "back", kind: "plates", cadence: 0, items: [
    far[0], far[1], far[2], emergent[0], far[3], emergent[1], emergent[2], far[4],
    edge2, edge1, crag.item("crag", CRAG.x, 0), cling.item("cling", CRAG.x - 150 * CRAG.squeeze, -128),
  ]});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "glass", ray: false, lamp: {x: -8, y: -8, w: 16, h: 16}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    glass.item("glass", TOWER.x + LAN.x0, TOWER.foot + LAN.y0, {when: ["not-lit"]}),
    tower.item("tower", TOWER.x, TOWER.foot),
  ]});
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "pipe", size: 9, strength: 0.7}});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: [rail.item("rail", TOWER.x - 74, TOWER.foot + DECK), ...front]});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}

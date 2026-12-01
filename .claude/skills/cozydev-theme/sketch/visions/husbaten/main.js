// Vision C, "Husbåten": a narrow houseboat moored at a towpath on a still canal, seen from the far bank at the
// water's height. The boat lies across the view in the window's right strip: bow to the left, where he idles on the
// fore deck with his cup, and the stern to the right under a willow, where the stern lantern hangs from its pole.
// The canal is the engine's water; the towpath's bank goes off to the left into the mist, to a humped bridge and
// ranks of poplars that dissolve under the text.
// x counts from the window's RIGHT edge, negative leftward; y is up from the horizon row (the eye's height).

const SKY_STOPS = [
  {elevation: -90, top: "#050a1c", middle: "#0a1638", horizon: "#132650"},
  {elevation: -18, top: "#060c22", middle: "#0d1b42", horizon: "#182e5c"},
  {elevation: -12, top: "#0d1536", middle: "#1e2858", horizon: "#3c3c6a"},
  {elevation: -6, top: "#232552", middle: "#57447a", horizon: "#b0788c"},
  {elevation: -3, top: "#3a3468", middle: "#8a6090", horizon: "#e2a070"},
  {elevation: 0, top: "#50477c", middle: "#b07f9c", horizon: "#f6c268"},
  {elevation: 3, top: "#5f6288", middle: "#c4a09c", horizon: "#f8d688"},
  {elevation: 8, top: "#6d8a8c", middle: "#b4c2a8", horizon: "#f0e2b4"},
  {elevation: 15, top: "#6f9a90", middle: "#a6c2ac", horizon: "#dfe6cc"},
  {elevation: 30, top: "#6a988c", middle: "#9cbca8", horizon: "#d6e2cc"},
  {elevation: 90, top: "#64948a", middle: "#94b6a4", horizon: "#cfdec8"},
];
const SAT = 1.1;
const sky = makeSky(SKY_STOPS, SAT);

const HORIZON = 0.24;
// The boat: its bow's tip from the right edge, the row of its deck (his feet) over the horizon. Its own
// coordinates count x from the bow's tip toward the stern and y up from the deck; the waterline is 10 under it.
const BOAT = {bow: -226, deck: 5, water: -10};
// The near bank's edge toward the text: from its end at the water down to the window's lower edge.
const EDGE = landEdge([-250, -30], [-372, -330], 26, 84, 0.42);

function generate(input) {
  const t = cozy.theme({name: "husbaten", title: "Husbåten", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {key, mist, mix, scale, tone, nightInk, pale} = sky;
  const smooth = sky.smoothstep;
  // The kit's ink, taken further at dusk: from a low sun down, every ink is a little darker and leans toward the
  // sky's mauve overhead, so that the greens and the boat's red do not keep their day colour under a dusk sky.
  const ink = (c, v, haze) => {
    const f = sky.ink(c, v, haze);
    return (e) => {
      const d = smooth(8, -2, e);
      return d <= 0 ? f(e) : mix(scale(f(e), 1 - 0.2 * d), scale(sky.at(e, 0.3), 0.8), 0.28 * d);
    };
  };
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);
  const fog = mist(0.74, 0.3);
  const hazed = (c, v, h) => (e) => mix(ink(c, v, 0)(e), fog(e), h);

  // A plate over a box of the scene, drawn in the scene's own coordinates.
  const patch = (name, palette, x0, y0, x1, y1) => {
    const W = Math.round(x1 - x0), H = Math.round(y1 - y0);
    const p = t.plate(name, palette, W, H);
    return {c: canvas(p, -x0, y1, W, H), item: (more) => Object.assign({id: name, plate: name, anchor: {x: Math.round(-x0), y: Math.round(y1), fromRight: true}}, more || {})};
  };
  // A canvas moved, so that a thing is drawn in coordinates of its own.
  const offset = (c, dx, dy) => ({
    poly: (pts, i, s) => c.poly(pts.map(([x, y]) => [x + dx, y + dy]), i, s),
    box: (x0, y0, x1, y1, i, s) => c.box(x0 + dx, y0 + dy, x1 + dx, y1 + dy, i, s),
    ellipse: (x, y, rx, ry, i, s) => c.ellipse(x + dx, y + dy, rx, ry, i, s),
    line: (x0, y0, x1, y1, w, i) => c.line(x0 + dx, y0 + dy, x1 + dx, y1 + dy, w, i),
    X: (x) => c.X(x + dx), Y: (y) => c.Y(y + dy),
  });

  // ---- inks ----
  // The far poplars: three ranks, each with a palette of its own.
  const POP = {lit: [0.46, 0.62, 0.34], shade: [0.14, 0.34, 0.32]};
  const RANK_HAZE = [0.82, 0.66, 0.48];
  const BODY = 6;
  const Far = [];
  for (let r = 0; r < 3; r++) {
    const lit = hazed(POP.lit, 0.72, RANK_HAZE[r]), shade = hazed(POP.shade, 0.72, RANK_HAZE[r]);
    const defs = [["lit", lit], ["shade", shade]];
    for (let k = 0; k < BODY; k++) defs.push(["b" + k, (e) => mix(shade(e), fog(e), 0.3 + 0.6 * k / (BODY - 1))]);
    Far.push(inkSet(t, sky, "far" + r, defs));
  }
  const D = inkSet(t, sky, "dist", [
    ["t0", hazed([0.80, 0.76, 0.68], 0.74, 0.5)], ["t1", hazed([0.64, 0.61, 0.58], 0.74, 0.5)], ["t2", hazed([0.46, 0.45, 0.50], 0.74, 0.5)],
    ["lit", hazed([0.90, 0.86, 0.76], 0.74, 0.5)], ["deep", hazed([0.26, 0.27, 0.38], 0.74, 0.42)], ["course", hazed([0.40, 0.40, 0.46], 0.74, 0.5)],
  ]);

  // The towpath's bank, in six steps of haze from the boat off to the bridge.
  const bankDefs = [];
  for (let q = 0; q < 6; q++) {
    const h = 0.08 + 0.44 * q / 5;
    bankDefs.push(
      ["f" + q, hazed([0.44, 0.41, 0.37], 0.75, h)], ["s" + q, hazed([0.24, 0.24, 0.30], 0.75, h)], ["c" + q, hazed([0.78, 0.75, 0.66], 0.75, h)],
      ["t" + q, hazed([0.72, 0.63, 0.46], 0.75, h)], ["g" + q, hazed([0.34, 0.54, 0.30], 0.75, h)]);
  }
  bankDefs.push(["key", key(0.75)]);
  const B = inkSet(t, sky, "bank", bankDefs);
  const Bx = inkSet(t, sky, "bankx", [
    ["grass", ink([0.34, 0.54, 0.30], 0.75, 0.08)], ["grassLit", ink([0.60, 0.74, 0.32], 0.75, 0.08)],
    ["wood", ink([0.62, 0.48, 0.36], 0.74, 0.05)], ["woodLit", ink([0.84, 0.70, 0.50], 0.74, 0.05)], ["woodShade", ink([0.36, 0.27, 0.27], 0.74, 0.05)],
    ["rope", ink([0.84, 0.76, 0.56], 0.74, 0.04)], ["iron", ink([0.20, 0.21, 0.32], 0.74, 0.04)], ["key", key(0.75)],
  ]);

  // The poplars behind the towpath, toned across from lit to shade.
  const popDefs = [];
  for (let q = 0; q < 8; q++) popDefs.push(["p" + q, ink(mixc([0.62, 0.75, 0.32], [0.15, 0.37, 0.30], Math.pow(q / 7, 0.9)), 0.5, 0.2)]);
  popDefs.push(["fleck", ink([0.78, 0.84, 0.38], 0.5, 0.2)], ["deep", ink([0.10, 0.27, 0.28], 0.5, 0.18)],
    ["bark", ink([0.50, 0.42, 0.36], 0.7, 0.16)], ["barkShade", ink([0.30, 0.26, 0.30], 0.7, 0.16)], ["key", key(0.55)]);
  const Po = inkSet(t, sky, "poplar", popDefs);

  // The willow: a front tier and a back tier of hanging leaves, and its bark.
  const Wi = inkSet(t, sky, "willow", [
    ["lit", ink([0.70, 0.78, 0.34], 0.45, 0.05)], ["mid", ink([0.40, 0.60, 0.30], 0.45, 0.05)], ["shade", ink([0.21, 0.44, 0.30], 0.45, 0.05)], ["deep", ink([0.10, 0.29, 0.28], 0.45, 0.05)],
    ["bLit", ink([0.36, 0.56, 0.30], 0.45, 0.12)], ["bMid", ink([0.19, 0.41, 0.30], 0.45, 0.12)], ["bShade", ink([0.10, 0.28, 0.28], 0.45, 0.12)], ["bDeep", ink([0.06, 0.19, 0.24], 0.45, 0.12)],
    ["bark0", ink([0.70, 0.60, 0.48], 0.66, 0.04)], ["bark1", ink([0.52, 0.43, 0.38], 0.66, 0.04)], ["bark2", ink([0.34, 0.28, 0.30], 0.66, 0.04)], ["furrow", ink([0.20, 0.17, 0.24], 0.66, 0.04)],
    ["limb", ink([0.30, 0.25, 0.28], 0.5, 0.06)],
    ["grass", ink([0.34, 0.54, 0.30], 0.75, 0.06)], ["grassLit", ink([0.60, 0.74, 0.32], 0.75, 0.06)],
    ["key", key(0.5)],
  ]);

  // The boat: a dark hull with a cream band and a red bow, a red cabin lined in mustard, a tin roof.
  const RED = [0.76, 0.23, 0.20], CREAM = [0.95, 0.90, 0.74];
  const boatDefs = [];
  for (let q = 0; q < 4; q++) boatDefs.push(["h" + q, ink(mixc([0.24, 0.28, 0.42], [0.11, 0.12, 0.22], q / 3), 0.76, 0.03)]);
  for (let q = 0; q < 8; q++) boatDefs.push(["w" + q, ink(scale(RED, 1 - 0.38 * q / 7), 0.72, 0.03)]);
  boatDefs.push(
    ["boot", ink([0.46, 0.20, 0.22], 0.77, 0.03)], ["red", ink([0.86, 0.30, 0.22], 0.76, 0.03)],
    ["cream", pale(CREAM, 0.74, 0.03, 1.5)], ["creamShade", pale(mixc(scale(CREAM, 0.74), INK.indigo, 0.14), 0.74, 0.03, 1.2)],
    ["wallShadow", ink(scale(RED, 0.48), 0.72, 0.03)], ["mustard", ink([0.95, 0.74, 0.28], 0.72, 0.03)],
    ["roof", ink([0.50, 0.58, 0.64], 0.7, 0.03)], ["roofLit", ink([0.72, 0.78, 0.80], 0.7, 0.03)], ["roofShade", ink([0.32, 0.37, 0.48], 0.7, 0.03)],
    ["door", ink([0.12, 0.42, 0.40], 0.72, 0.03)], ["doorDark", ink([0.08, 0.28, 0.32], 0.72, 0.03)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["iron", ink([0.18, 0.19, 0.30], 0.68, 0.02)], ["ironLit", ink([0.44, 0.47, 0.60], 0.68, 0.02)],
    ["plank", ink([0.86, 0.72, 0.50], 0.75, 0.03)], ["plankShade", ink([0.50, 0.38, 0.30], 0.75, 0.03)],
    ["key", key(0.74)],
  );
  const Bo = inkSet(t, sky, "boat", boatDefs);
  const Th = inkSet(t, sky, "things", [
    ["terra", ink([0.82, 0.46, 0.28], 0.68, 0.03)], ["terraShade", ink([0.54, 0.28, 0.24], 0.68, 0.03)], ["terraLit", ink([0.94, 0.62, 0.38], 0.68, 0.03)],
    ["leaf", ink([0.26, 0.54, 0.28], 0.68, 0.03)], ["leafLit", ink([0.56, 0.74, 0.30], 0.68, 0.03)], ["leafDark", ink([0.12, 0.36, 0.28], 0.68, 0.03)],
    ["bloomRed", ink([0.96, 0.32, 0.30], 0.68, 0.02)], ["bloomYellow", ink([0.99, 0.84, 0.30], 0.68, 0.02)], ["bloomPink", ink([0.96, 0.58, 0.72], 0.68, 0.02)],
    ["bloomWhite", pale([0.97, 0.95, 0.88], 0.68, 0.02, 1.5)],
    ["tin", ink([0.60, 0.65, 0.70], 0.66, 0.03)], ["tinLit", ink([0.82, 0.86, 0.86], 0.66, 0.03)], ["tinShade", ink([0.34, 0.38, 0.50], 0.66, 0.03)],
    ["capDark", ink([0.18, 0.19, 0.30], 0.66, 0.02)], ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["can", ink([0.14, 0.44, 0.36], 0.68, 0.03)], ["canDark", ink([0.08, 0.29, 0.30], 0.68, 0.03)], ["canBand", ink([0.95, 0.74, 0.28], 0.68, 0.03)],
    ["wood", ink([0.74, 0.56, 0.38], 0.7, 0.03)], ["woodLit", ink([0.90, 0.74, 0.50], 0.7, 0.03)], ["woodShade", ink([0.44, 0.31, 0.28], 0.7, 0.03)],
    ["rope", ink([0.86, 0.78, 0.58], 0.72, 0.03)], ["ropeShade", ink([0.56, 0.48, 0.38], 0.72, 0.03)],
    ["bike", pale([0.66, 0.86, 0.90], 0.73, 0.02, 1.4)], ["tyre", ink([0.13, 0.13, 0.20], 0.73, 0.02)], ["spoke", ink([0.74, 0.76, 0.78], 0.73, 0.03)],
    ["saddle", ink([0.42, 0.26, 0.20], 0.73, 0.02)],
    ["railPale", ink([0.74, 0.58, 0.40], 0.75, 0.03)], ["railShade", ink([0.50, 0.37, 0.30], 0.75, 0.03)],
    ["key", key(0.72)],
  ]);
  const Mi = inkSet(t, sky, "mirror", [
    ["hull", ink([0.12, 0.15, 0.25], 0.79, 0.22)], ["hullSoft", ink([0.16, 0.21, 0.32], 0.8, 0.4)],
    ["red", ink(scale(RED, 0.7), 0.8, 0.4)], ["cream", ink(scale(CREAM, 0.8), 0.79, 0.4)],
  ]);

  // The near bank: four mounds from the water's edge to the near grass, and what grows there.
  const MOUNDS = 5;
  const groundDefs = [];
  for (let j = 0; j < MOUNDS; j++) {
    const f = j / (MOUNDS - 1);
    const base = mixc([0.33, 0.53, 0.30], [0.07, 0.25, 0.21], Math.pow(f, 0.8));
    const haze = 0.22 * (1 - f) * (1 - f);
    groundDefs.push(["m" + j, ink(base, 0.9, haze)]);
    groundDefs.push(["c" + j, ink(mixc(base, [0.66, 0.76, 0.30], 0.42), 0.9, haze * 0.8)]);
  }
  groundDefs.push(
    ["mud", ink([0.26, 0.27, 0.24], 0.84, 0.1)],
    ["stone", ink([0.56, 0.57, 0.60], 0.9, 0.05)], ["stoneShade", ink([0.33, 0.34, 0.45], 0.9, 0.05)], ["stoneLit", ink([0.77, 0.77, 0.73], 0.9, 0.05)],
    ["moss", ink([0.30, 0.54, 0.26], 0.9, 0.04)], ["mossLit", ink([0.62, 0.74, 0.30], 0.9, 0.04)],
    ["fernA", ink([0.19, 0.47, 0.28], 0.92, 0.02)], ["fernB", ink([0.43, 0.65, 0.30], 0.92, 0.02)],
    ["reed", ink([0.17, 0.37, 0.26], 0.84, 0.06)], ["reedLit", ink([0.46, 0.64, 0.30], 0.84, 0.06)], ["reedHead", ink([0.40, 0.25, 0.20], 0.84, 0.05)],
    ["iris", ink([0.99, 0.84, 0.28], 0.88, 0.02)], ["irisDeep", ink([0.88, 0.58, 0.20], 0.88, 0.02)],
    ["pad", ink([0.17, 0.43, 0.30], 0.82, 0.08)], ["padLit", ink([0.42, 0.63, 0.33], 0.82, 0.08)],
    ["lily", pale([0.97, 0.94, 0.90], 0.82, 0.04, 1.5)], ["lilyHeart", ink([0.98, 0.80, 0.30], 0.82, 0.03)],
    ["key", key(0.9)],
  );
  const Gr = inkSet(t, sky, "ground", groundDefs);

  // ---- the far poplars, in three ranks: each dissolves toward the text, the palest reaching furthest ----
  // A poplar far off: one narrow spindle, lit, with its right side in shade.
  const spindle = (cx, foot, h, w, r, n, lift) => {
    const L = [], R = [];
    for (let k = 0; k < n; k++) {
      const f = k / n;
      const hw = w * (f < 0.25 ? 0.5 + 0.5 * f / 0.25 : Math.pow(1 - Math.pow((f - 0.25) / 0.75, 2), 0.6));
      const y = foot + h * (lift + (1 - lift) * f);
      L.push([cx - hw * (0.85 + 0.3 * r()), y]);
      R.push([cx + hw * (0.85 + 0.3 * r()), y]);
    }
    return [...L, [cx, foot + h], ...R.reverse()];
  };
  const back = [];
  for (const o of [
    {r: 0, top: 44, x1: 0, h0: 24, h1: 17, s0: 7, s1: 5, n: 3, foot: (x) => 6 + 2 * Math.sin(x / 120 + 1) + 0.022 * Math.max(0, -300 - x), cut: 12, rows: 14, base: 2, full: -300, gone: -620, seed: 31},
    {r: 1, top: 60, x1: -52, h0: 46, h1: 26, s0: 13, s1: 8, n: 5, foot: (x) => 5 + 1.5 * Math.sin(x / 70) + 0.016 * Math.max(0, -300 - x), cut: 9, rows: 12, base: 2, full: -290, gone: -540, seed: 41},
    {r: 2, top: 96, x1: -252, h0: 84, h1: 40, s0: 24, s1: 13, n: 7, foot: (x) => 4, cut: 7, rows: 10, base: 2, full: -300, gone: -450, seed: 53},
  ]) {
    const s = sheet(t, "rank" + o.r, "far" + o.r, o.top, o.top + 6);
    const c = s.c, I = Far[o.r], r = rng(o.seed);
    const sc = fadeScreen(c, o.full, o.gone);
    let x = o.x1;
    // No tree where the screen would leave only a few dots of it: a rank ends in trees, not in a stipple.
    while (x > o.full + 0.8 * (o.gone - o.full)) {
      const f = smooth(o.x1, o.gone, x);
      const h = (o.h0 + (o.h1 - o.h0) * f) * (0.7 + 0.6 * r()), w = Math.max(2.2, h * (0.105 + 0.03 * r()));
      const foot = o.foot(x) + 3 * r() - 1.5, lift = o.n > 3 ? 0.16 : 0.05;
      const sp = spindle(x, foot, h, w, r, o.n, lift);
      if (o.n > 3) c.box(x - 0.75, foot, x + 0.75, foot + h * lift + 2, I.shade, sc);
      c.poly(sp, I.lit, sc);
      const sh = clipPolygon(sp, 0, x + w * 0.1, 1);
      if (sh.length >= 3) c.poly(sh, I.shade, sc);
      x -= (o.s0 + (o.s1 - o.s0) * f) * (0.7 + 0.6 * r());
    }
    back.push(s.item);
  }

  // ---- the towpath's bank: a stone face at the water, the path, a grass verge; it narrows and pales to the left ----
  const bank = sheet(t, "bank", "bank", 12, 16);
  {
    const c = bank.c;
    const END = -290, NEAR = -200, FAR = 0.45;
    const hz = (x) => Math.max(0, Math.min(5, Math.round(5 * smooth(-176, END, x))));
    const band = (y0, y1, pre) => {
      const pts = [[END, y0 * FAR], [NEAR, y0], [0, y0], [0, y1], [NEAR, y1], [END, y1 * FAR]];
      toned(c, pts, 0, END, 0, hz, (q) => B[pre + q]);
    };
    band(-3, 3, "f");
    band(-3, -2, "s");
    band(3, 4, "c");
    band(4, 6, "t");
    band(6, 9, "g");
    const r = rng(7);
    for (let x = -196; x < -2; x += 6 + Math.round(7 * r())) c.box(x, -2, x + 1, 3, B["s" + hz(x)]);
  }
  // The mooring posts on the path, and the lines to them.
  const post = patch("post", "bankx", -246, 2, -214, 20);
  {
    const c = post.c;
    c.box(-237, 5, -233, 15, Bx.key);
    c.box(-238, 6, -234, 15, Bx.wood);
    c.box(-238, 6, -237, 15, Bx.woodLit);
    c.box(-235, 6, -234, 15, Bx.woodShade);
    c.box(-239, 14, -233, 16, Bx.woodShade);
    c.box(-239, 15, -234, 16, Bx.woodLit);
    c.box(-238, 11, -234, 12, Bx.rope);
    c.line(-234, 11.5, -229, 8.5, 1, Bx.rope);
    c.line(-229, 8.5, -224.5, 9.5, 1, Bx.rope);
    for (const [x, sz] of [[-242, 4], [-231, 5], [-226, 3]]) tuft(c, x, 8.5, sz, 40 - x, Bx.grassLit);
  }
  const post2 = patch("post2", "bankx", -38, 2, -10, 20);
  {
    const c = post2.c;
    c.box(-21, 5, -17, 14, Bx.key);
    c.box(-22, 6, -18, 14, Bx.wood);
    c.box(-22, 6, -21, 14, Bx.woodLit);
    c.box(-19, 6, -18, 14, Bx.woodShade);
    c.box(-23, 13, -17, 15, Bx.woodShade);
    c.box(-23, 14, -18, 15, Bx.woodLit);
    c.box(-22, 10, -18, 11, Bx.rope);
    c.line(-22, 10.5, -28, 7.5, 1, Bx.rope);
    c.line(-28, 7.5, -34.5, 6.5, 1, Bx.rope);
  }

  // ---- the humped bridge far off, where the canal bends away ----
  const bridge = patch("bridge", "dist", -388, -6, -248, 18);
  {
    const c = offset(bridge.c, -318, 0);
    const top = (x) => -1 + 16 * (0.5 + 0.5 * Math.cos(Math.PI * Math.max(-64, Math.min(64, x)) / 64));
    const RX = 21, RY = 11.5, FOOT = -2;
    const outline = [];
    for (let x = -64; x <= 64; x += 8) outline.push([x, top(x)]);
    outline.push([64, FOOT]);
    for (let k = 0; k <= 12; k++) outline.push([RX * Math.cos(Math.PI * k / 12), FOOT + RY * Math.sin(Math.PI * k / 12)]);
    outline.push([-64, FOOT]);
    toned(c, outline, 0, -64, 64, (x) => (x < -6 ? 0 : x < 30 ? 1 : 2), (q) => D["t" + q]);
    // The far wall inside the arch, in shade.
    const inner = [];
    for (let k = 6; k <= 12; k++) inner.push([RX * Math.cos(Math.PI * k / 12), FOOT + RY * Math.sin(Math.PI * k / 12)]);
    for (let k = 12; k >= 6; k--) inner.push([5 + RX * Math.cos(Math.PI * k / 12), FOOT + RY * 0.94 * Math.sin(Math.PI * k / 12)]);
    c.poly(inner, D.deep);
    // The parapet's lit top, and the course of stones under it.
    const up = [], under = [], c0 = [], c1 = [];
    for (let x = -52; x <= 52; x += 8) {
      up.push([x, top(x)]);
      under.push([x, top(x) - 1.5]);
      c0.push([x, top(x) - 4]);
      c1.push([x, top(x) - 5]);
    }
    c.poly([...c0, ...c1.reverse()], D.course);
    c.poly([...up, ...under.reverse()], D.lit);
    // The ring of stones round the arch.
    for (let k = 1; k < 12; k += 2) {
      const a = Math.PI * k / 12;
      c.line(RX * Math.cos(a), FOOT + RY * Math.sin(a), (RX + 2.5) * Math.cos(a), FOOT + (RY + 2.5) * Math.sin(a), 1, D.course);
    }
  }

  // ---- two poplars behind the towpath, their tops over the cabin ----
  const poplar = (name, cx, foot, h, w, seed) => {
    const s = patch(name, "poplar", Math.floor(cx - w - 6), foot - 3, Math.ceil(cx + w + 6), Math.ceil(foot + h + 4));
    const c = s.c, r = rng(seed);
    const n = 12, L = [], R = [];
    const hwAt = (f) => w * (f < 0.2 ? 0.45 + 0.55 * f / 0.2 : Math.pow(1 - Math.pow((f - 0.2) / 0.8, 1.7), 0.85));
    for (let k = 0; k < n; k++) {
      const f = k / n, y = foot + h * (0.08 + 0.92 * f);
      const up = h * 0.92 / n * 0.62, f1 = Math.min(1, f + 0.5 / n);
      L.push([cx - hwAt(f) * 0.78, y], [cx - hwAt(f1) * (0.98 + 0.14 * r()), y + up]);
      R.push([cx + hwAt(f) * 0.78, y], [cx + hwAt(f1) * (0.98 + 0.14 * r()), y + up]);
    }
    const outline = [...L, [cx, foot + h], ...R.reverse()];
    c.box(cx - 0.5, foot - 1, cx + 2.5, foot + h * 0.12, Po.key);
    c.box(cx - 1.5, foot, cx + 1.5, foot + h * 0.12, Po.bark);
    c.box(cx, foot, cx + 1.5, foot + h * 0.12, Po.barkShade);
    c.poly(shift(outline, 1, -1), Po.key);
    const toneAt = (x) => Math.max(0, Math.min(7, Math.round(7 * Math.pow(Math.max(0, (x - (cx - w * 0.8)) / (w * 1.7)), 0.85))));
    toned(c, outline, 0, cx - w - 2, cx + w + 2, toneAt, (q) => Po["p" + q]);
    // Its upright boughs: lit flecks to the left, clefts to the right.
    for (let q = 0; q < Math.round(h / 5); q++) {
      const f = 0.1 + 0.78 * r(), y = foot + h * (0.08 + 0.92 * f), half = hwAt(f) * 0.72;
      const x = Math.round(cx - half + 2 * half * r()), len = 4 + 7 * r();
      c.box(x, Math.round(y), x + 1, Math.round(y + len), x < cx - half * 0.15 ? Po.fleck : Po.deep);
    }
    return s.item();
  };
  const poplars = [poplar("pop1", -171, 8, 150, 13, 5), poplar("pop2", -144, 8, 206, 15, 9)];

  // ---- the willow at the right edge, leaning in over the stern ----
  // One clump of the willow: a rounded cap, and under it tresses that hang side by side, each a lock that tapers
  // to its tip, lit to the left and in shade to the right. o.len(x) is how far the tress at x hangs.
  const clump = (c, o, I, r) => {
    const arc = (rx, ry, k0, k1) => {
      const pts = [];
      for (let k = k0; k <= k1; k++) {
        const a = Math.PI * (1 - k / 12);
        pts.push([o.cx + rx * Math.cos(a), o.cy + ry * Math.sin(a)]);
      }
      return pts;
    };
    const n = Math.max(4, Math.round(2 * o.rx / 7));
    const y0 = o.cy + 2;
    for (let k = 0; k < n; k++) {
      const xl = o.cx - o.rx + 2 * o.rx * k / n - 1, xr = o.cx - o.rx + 2 * o.rx * (k + 1) / n + 1, xm = (xl + xr) / 2;
      const u = (xm - o.cx) / o.rx;
      const L = o.len(xm) * (0.8 + 0.4 * r()), bend = (r() - 0.5) * 5;
      // Its tip is a whole pixel wide, so that no pixel of it is left half covered.
      const tx = Math.round(xm + bend), ty = Math.round(y0 - L);
      const tress = [[xl, y0], [xr, y0], [xr - 1 + bend * 0.4, y0 - L * 0.55], [tx + 1, ty + 4], [tx + 1, ty], [tx, ty], [tx, ty + 4], [xl + 1 + bend * 0.4, y0 - L * 0.5]];
      const i = u < -0.3 ? (k % 2 ? I.lit : I.mid) : u < 0.35 ? (k % 2 ? I.mid : I.shade) : (k % 2 ? I.shade : I.deep);
      c.poly(shift(tress, 1, -1), I.key);
      c.poly(tress, i);
      // A strand down it, a pixel wide.
      const sx = Math.round(xm + (r() - 0.5) * 3), sl = Math.round(L * (0.25 + 0.3 * r())), sy = Math.round(y0 - 4 - L * 0.2 * r());
      if (sl > 4) c.box(sx, sy - sl, sx + 1, sy, i === I.lit ? I.mid : i === I.deep ? I.shade : u < 0 ? I.lit : I.deep);
    }
    const cap = [...arc(o.rx, o.ry, 0, 12), [o.cx + o.rx, o.cy - 4], [o.cx - o.rx, o.cy - 4]];
    c.poly([...shift(arc(o.rx, o.ry, 0, 12), 1, -1), [o.cx + o.rx + 1, o.cy - 3], [o.cx - o.rx + 1, o.cy - 3]], I.key);
    c.poly(cap, I.mid);
    const sh = clipPolygon(cap, 0, o.cx + o.rx * 0.25, 1);
    if (sh.length >= 3) c.poly(sh, I.shade);
    c.poly([...arc(o.rx, o.ry, 1, 7), ...arc(o.rx - 4, o.ry - 4, 2, 7).reverse()], I.lit);
    // Strands down the cap, so that it is leaves and not a dome: lit to the left, deep to the right.
    for (let q = 0; q < Math.round(o.rx * 0.9); q++) {
      const sx = Math.round(o.cx - o.rx * 0.92 + 1.84 * o.rx * r());
      const u = (sx - o.cx) / o.rx;
      const dome = o.cy + o.ry * Math.sqrt(Math.max(0, 1 - u * u));
      const y1 = Math.round(dome - 2 - (dome - o.cy) * 0.7 * r()), y0 = Math.round(Math.max(o.cy - 3, y1 - 5 - 9 * r()));
      if (y1 - y0 < 3) continue;
      c.box(sx, y0, sx + 1, y1, u < -0.2 ? (q % 4 ? I.lit : I.shade) : u < 0.25 ? (q % 2 ? I.lit : I.shade) : (q % 3 ? I.deep : I.mid));
    }
    // The cap's lower edge, broken into whole columns so that it does not rule a line across the tresses.
    for (let x = Math.round(o.cx - o.rx) + 1; x < o.cx + o.rx - 1; x += 2 + Math.floor(3 * r())) {
      const d = 2 + Math.round(5 * r());
      c.box(x, o.cy - 4 - d, x + 1 + Math.floor(2 * r()), o.cy - 3, x > o.cx + o.rx * 0.25 ? I.shade : I.mid);
    }
  };
  const backI = {key: Wi.key, lit: Wi.bLit, mid: Wi.bMid, shade: Wi.bShade, deep: Wi.bDeep};
  const frontI = {key: Wi.key, lit: Wi.lit, mid: Wi.mid, shade: Wi.shade, deep: Wi.deep};
  const willow = [];
  {
    // The trunk, leaning in from the bank at the window's edge, and its limbs.
    const s = patch("willowTrunk", "willow", -124, 2, 30, 200);
    const c = s.c, r = rng(21);
    const xAt = (y) => -3 - 37 * Math.pow(Math.max(0, y - 4) / 108, 1.3);
    const hw = (y) => 10 - 5 * Math.pow(Math.max(0, y - 4) / 108, 0.6);
    for (const [x0, y0, x1, y1, w] of [[-40, 112, -88, 148, 5], [-40, 112, -44, 176, 5], [-40, 112, 4, 146, 5], [-88, 148, -116, 152, 3], [-44, 176, -22, 192, 3], [-88, 148, -96, 172, 3]]) c.line(x0, y0, x1, y1, w, Wi.limb);
    const segs = 9, Y0 = 4, Y1 = 114;
    for (let pass = 0; pass < 2; pass++) {
      for (let k = 0; k < segs; k++) {
        const ya = Y0 + (Y1 - Y0) * k / segs, yb = Y0 + (Y1 - Y0) * (k + 1) / segs;
        const xa = xAt(ya), xb = xAt(yb), wa = hw(ya), wb = hw(yb);
        const strip = (f0, f1) => [[xa - wa + 2 * wa * f0, ya], [xa - wa + 2 * wa * f1, ya], [xb - wb + 2 * wb * f1, yb], [xb - wb + 2 * wb * f0, yb]];
        if (pass === 0) c.poly(shift(strip(0, 1), 1.5, -1), Wi.key);
        else {
          c.poly(strip(0, 1), Wi.bark1);
          c.poly(strip(0, 0.3), Wi.bark0);
          c.poly(strip(0.58, 1), Wi.bark2);
        }
      }
    }
    for (let q = 0; q < 16; q++) {
      const y = 10 + 96 * r(), x = Math.round(xAt(y) + hw(y) * (-0.6 + 1.4 * r())), len = 6 + 12 * r();
      c.box(x, y, x + 1, y + len, Wi.furrow);
    }
    // Its roots in the verge's grass.
    c.ellipse(-14, 6, 8, 3.5, Wi.bark1);
    c.ellipse(8, 6, 9, 4, Wi.bark2);
    c.ellipse(-17, 7, 4, 1.6, Wi.bark0);
    for (let q = 0; q < 9; q++) tuft(c, -30 + 6.5 * q + 3 * r(), 4.5, 4 + 3 * r(), 60 + q, q % 2 ? Wi.grassLit : Wi.grass);
    willow.push(s.item());
  }
  const TIERS = [
    ["willowBack", backI, 61, [
      {cx: -98, cy: 150, rx: 30, ry: 22, len: (x) => 48},
      {cx: -50, cy: 182, rx: 42, ry: 28, len: (x) => 78},
      {cx: 10, cy: 170, rx: 38, ry: 28, len: (x) => (x < -24 ? 84 : 118)}]],
    ["willowMid", frontI, 62, [
      {cx: -112, cy: 132, rx: 22, ry: 16, len: (x) => 34},
      {cx: -76, cy: 164, rx: 32, ry: 24, len: (x) => 66}]],
    ["willowFront", frontI, 63, [
      {cx: -28, cy: 196, rx: 40, ry: 30, len: (x) => 104},
      {cx: 12, cy: 150, rx: 30, ry: 22, len: (x) => 96 + 0.5 * (x + 18)}]],
  ];
  for (const [name, I, seed, list] of TIERS) {
    const r = rng(seed);
    list.forEach((o, k) => {
      const longest = Math.max(o.len(o.cx - o.rx), o.len(o.cx + o.rx)) * 1.2 + 8;
      const s = patch(name + k, "willow", Math.floor(o.cx - o.rx - 8), Math.floor(o.cy - longest), Math.ceil(o.cx + o.rx + 8), Math.ceil(o.cy + o.ry + 3));
      clump(s.c, o, I, r);
      willow.push(s.item());
    });
  }
  // The twigs that hang free under it and sway: each a chain of whole pixels from a fixed top, its tip moving most.
  const sway = [];
  const twigBook = (name, x0, yTop, W, H, frames, twigs) => {
    t.flipbook(name, "willow", W, H, frames, (k, f) => {
      const c = canvas(f, 0, 0, W, H);
      for (const tw of twigs) {
        const s = Math.sin(2 * Math.PI * (k / frames + tw.phase));
        const segs = Math.ceil(tw.len / 3);
        for (let q = 0; q < segs; q++) {
          const g = (q + 1) / segs;
          const x = tw.x + Math.round(tw.amp * s * g * g + tw.drift * g);
          const y0 = -Math.min(tw.len, (q + 1) * 3), y1 = -q * 3;
          c.box(x, y0, x + 1, y1, tw.dark ? Wi.shade : Wi.mid);
          if (q % 2 === 1) {
            const side = (q + tw.x) % 4 < 2 ? 1 : -1;
            c.box(x + (side > 0 ? 1 : -1), y0 + 1, x + (side > 0 ? 2 : 0), y0 + 2, Wi.lit);
          }
        }
      }
    }, {fps: 6});
    sway.push({id: name, sprite: name, anchor: {x: -x0, y: yTop, fromRight: true}});
  };
  twigBook("swayA", -20, 58, 30, 30, 14, [
    {x: 4, len: 22, amp: 2, drift: -1, phase: 0, dark: false}, {x: 9, len: 27, amp: 2, drift: 0, phase: 0.08, dark: true},
    {x: 15, len: 18, amp: 1.6, drift: 1, phase: 0.15, dark: false}, {x: 20, len: 24, amp: 2, drift: 0, phase: 0.22, dark: false},
    {x: 25, len: 15, amp: 1.4, drift: -1, phase: 0.3, dark: true}]);
  twigBook("swayB", -134, 100, 30, 26, 18, [
    {x: 4, len: 16, amp: 1.6, drift: 0, phase: 0.1, dark: false}, {x: 10, len: 23, amp: 2, drift: 1, phase: 0.2, dark: false},
    {x: 16, len: 19, amp: 2, drift: 0, phase: 0.3, dark: true}, {x: 22, len: 24, amp: 2, drift: -1, phase: 0.38, dark: false},
    {x: 26, len: 13, amp: 1.2, drift: 0, phase: 0.46, dark: true}]);
  twigBook("swayC", -98, 98, 32, 28, 22, [
    {x: 4, len: 20, amp: 2, drift: 0, phase: 0.5, dark: true}, {x: 10, len: 26, amp: 2, drift: -1, phase: 0.58, dark: false},
    {x: 17, len: 17, amp: 1.6, drift: 1, phase: 0.66, dark: false}, {x: 23, len: 24, amp: 2, drift: 0, phase: 0.74, dark: false},
    {x: 28, len: 14, amp: 1.4, drift: 0, phase: 0.8, dark: true}]);

  // ---- the boat ----
  // Along it, from the bow's tip: the stem, the fore deck with its rail (8..44), the cabin (44..150), the stern deck
  // (150..192) with the tiller and the lantern's pole. He walks its whole length on the gunwale, before the cabin.
  const CAB = {x0: 44, x1: 150, wall: 30, roof: 33};
  const PORTS = [55, 72, 89], PORT_Y = 14;
  const LAN = {x0: 160, x1: 176, y0: 31, y1: 47};
  const hullPts = [[1, 5], [4, 5], [7, 0], [187, 0], [190, -1], [192, -4], [190, -8], [185, -10], [18, -10], [9, -6], [3, 0]];
  const mirror = patch("mirror", "mirror", -230, -26, -30, -5);
  {
    // Its mirror in the still water: a dark band under the hull, then dashes that thin out, the cabin's red lowest.
    const c = offset(mirror.c, BOAT.bow, BOAT.deck + BOAT.water), r = rng(88);
    c.box(16, -2, 187, 0, Mi.hull);
    for (let row = 2; row < 20; row++) {
      const cover = 0.8 - 0.04 * row;
      let x = 14 + 8 * r() + row * 0.6;
      while (x < 186 - row * 0.5) {
        const len = 4 + 16 * r() * cover;
        const inCabin = x > CAB.x0 + 4 && x + len < CAB.x1 - 2;
        const i = row < 7 ? (row < 4 ? Mi.hull : Mi.hullSoft) : row < 9 ? (inCabin ? Mi.cream : Mi.hullSoft) : inCabin ? Mi.red : null;
        if (i) c.box(Math.round(x), -row - 1, Math.round(x + len), -row, i);
        x += len + 3 + 16 * r() * (1.3 - cover);
      }
    }
  }
  const hull = patch("hull", "boat", -230, -8, -30, 14);
  {
    const c = offset(hull.c, BOAT.bow, BOAT.deck);
    c.poly(shift(hullPts, 1, -1), Bo.key);
    toned(c, hullPts, 0, 0, 192, (x) => (x < 34 ? 0 : x < 96 ? 1 : x < 150 ? 2 : 3), (q) => Bo["h" + q]);
    const row = (y0, y1) => clipBand(hullPts, 1, y0, y1);
    c.poly(row(-10, -8), Bo.boot);
    c.poly(clipBand(row(-8, -4), 0, 2, 30), Bo.red);
    c.box(30, -8, 31, -4, Bo.cream);
    c.poly(row(-4, -2), Bo.cream);
    c.poly(clipBand(row(-4, -2), 0, 132, 192), Bo.creamShade);
    c.box(7, -1, 188, 0, Bo.plank);
    c.box(140, -1, 188, 0, Bo.plankShade);
    c.box(1, 4, 4, 5, Bo.cream);
    // Rope fenders down its side, and one at the stern.
    for (const x of [58, 138]) {
      c.box(x, -4, x + 1, -1, Bo.plankShade);
      c.ellipse(x + 0.5, -6.5, 2, 3, Bo.plank);
      c.box(x + 1, -9, x + 2, -4, Bo.plankShade);
    }
  }
  const cabin = patch("cabin", "boat", -230, 4, -30, 44);
  {
    const c = offset(cabin.c, BOAT.bow, BOAT.deck);
    // The fore deck's stud, and the wall's key along its shade side.
    c.box(9, 0, 11, 3, Bo.iron);
    c.box(8, 3, 12, 4, Bo.iron);
    c.box(CAB.x1, -1, CAB.x1 + 1, CAB.wall - 1, Bo.key);
    // The wall, toned across in whole columns; one tone behind the bicycle.
    const wtone = (x) => (x < 58 ? 0 : x < 74 ? 1 : x < 90 ? 2 : x < 97 ? 3 : x < 124 ? 4 : x < 138 ? 5 : 6);
    toned(c, [[CAB.x0, 0], [CAB.x1, 0], [CAB.x1, CAB.wall], [CAB.x0, CAB.wall]], 0, CAB.x0, CAB.x1, wtone, (q) => Bo["w" + q]);
    c.box(CAB.x0, CAB.wall - 4, CAB.x1, CAB.wall, Bo.wallShadow);
    c.box(CAB.x0, 0, CAB.x0 + 2, CAB.wall, Bo.cream);
    c.box(CAB.x1 - 2, 0, CAB.x1, CAB.wall, Bo.creamShade);
    // The panel's lining, and the three round windows in it, each in a brass ring.
    c.box(48, 3, 97, 4, Bo.mustard);
    c.box(48, 23, 97, 24, Bo.mustard);
    c.box(48, 3, 49, 24, Bo.mustard);
    c.box(96, 3, 97, 24, Bo.mustard);
    for (const x of PORTS) {
      c.ellipse(x + 1, PORT_Y - 1, 6.5, 6.5, Bo.wallShadow);
      c.ellipse(x, PORT_Y, 6.5, 6.5, Bo.brass);
      c.ellipse(x, PORT_Y, 4.8, 4.8, Bo.glass);
      c.poly([[x - 3, PORT_Y + 1], [x - 1, PORT_Y + 3.4], [x + 1, PORT_Y + 3.4], [x - 2.4, PORT_Y - 1]], Bo.glassLit);
    }
    // The door at the stern end.
    door(c, 125, 146, 0, 25, {frame: Bo.cream, leaf: Bo.door, leafDark: Bo.doorDark, glass: Bo.glass, brass: Bo.brass}, {frame: 2, plank: 7, pane: true, handle: "left"});
    // The roof: a slab of tin with a lit top, overhanging the ends.
    c.box(CAB.x0 - 1, CAB.wall - 1, CAB.x1 + 3, CAB.wall, Bo.key);
    c.box(CAB.x0 - 2, CAB.wall, CAB.x1 + 2, CAB.roof, Bo.roof);
    c.box(CAB.x0 - 2, CAB.wall, 70, CAB.roof, Bo.roofLit);
    c.box(118, CAB.wall, CAB.x1 + 2, CAB.roof, Bo.roofShade);
    c.box(CAB.x0 - 2, CAB.roof - 1, CAB.x1 + 2, CAB.roof, Bo.roofLit);
  }
  const things = patch("things", "things", -230, 4, -30, 66);
  {
    const c = offset(things.c, BOAT.bow, BOAT.deck);
    const R = CAB.roof;
    // A boat hook laid along the roof, and a coil of line.
    c.box(54, R, 130, R + 1, Th.wood);
    c.box(54, R, 58, R + 2, Th.capDark);
    c.ellipse(121, R + 1.5, 5, 1.8, Th.rope);
    c.ellipse(121, R + 2, 3, 0.9, Th.ropeShade);
    // The flower pots.
    const pot = (x, w, h) => {
      c.poly([[x - w / 2 + 1, R], [x + w / 2 - 1, R], [x + w / 2, R + h], [x - w / 2, R + h]], Th.terra);
      c.poly([[x + 1, R], [x + w / 2 - 1, R], [x + w / 2, R + h], [x + 1, R + h]], Th.terraShade);
      c.box(x - w / 2 - 1, R + h - 1, x + w / 2 + 1, R + h + 1, Th.terraLit);
      c.box(x + 1, R + h - 1, x + w / 2 + 1, R + h + 1, Th.terra);
    };
    pot(52, 6, 5);
    c.ellipse(52, R + 9.5, 5.5, 3.5, Th.leaf);
    c.ellipse(50.5, R + 10.5, 3, 2, Th.leafLit);
    for (const [x, y] of [[47, 10], [51, 12], [55, 9]]) c.box(x, R + y, x + 2, R + y + 2, Th.bloomRed);
    pot(64, 8, 6);
    tuft(c, 64, R + 6, 11, 7, Th.leaf);
    tuft(c, 63, R + 6, 8, 9, Th.leafLit);
    for (const [x, y] of [[60, 13], [64, 16], [67, 12]]) c.box(x, R + y, x + 2, R + y + 2, Th.bloomYellow);
    c.box(72, R, 90, R + 4, Th.wood);
    c.box(82, R, 90, R + 4, Th.woodShade);
    c.box(72, R + 3, 90, R + 4, Th.woodLit);
    for (const [x, b] of [[75, Th.bloomPink], [79, Th.bloomWhite], [83, Th.bloomPink], [87, Th.bloomWhite]]) {
      c.ellipse(x, R + 5.5, 2.6, 2.2, x < 82 ? Th.leaf : Th.leafDark);
      c.box(x - 1, R + 7, x + 1, R + 9, b);
    }
    pot(98, 6, 5);
    c.ellipse(98, R + 10, 5, 5, Th.leafDark);
    c.ellipse(97, R + 11, 3.4, 3.4, Th.leaf);
    c.ellipse(96, R + 12.4, 1.8, 1.4, Th.leafLit);
    // The painted water can.
    c.box(105, R, 113, R + 8, Th.can);
    c.box(110, R, 113, R + 8, Th.canDark);
    c.box(105, R + 3, 113, R + 5, Th.canBand);
    c.box(106, R + 8, 112, R + 9, Th.canBand);
    c.box(108, R + 9, 110, R + 10, Th.brass);
    c.poly([[105, R + 3], [105, R + 5.5], [101, R + 9.5], [100, R + 8.5]], Th.can);
    c.box(113, R + 2, 115, R + 3, Th.capDark);
    c.box(114, R + 2, 115, R + 7, Th.capDark);
    c.box(113, R + 6, 115, R + 7, Th.capDark);
    // The tin chimney over the stove, with its bands and its hat.
    c.box(132, R, 141, R + 2, Th.capDark);
    c.box(134, R + 2, 139, R + 17, Th.tin);
    c.box(134, R + 2, 136, R + 17, Th.tinLit);
    c.box(137, R + 2, 139, R + 17, Th.tinShade);
    c.box(134, R + 6, 139, R + 7, Th.brass);
    c.box(134, R + 13, 139, R + 14, Th.brass);
    c.box(135, R + 17, 138, R + 19, Th.capDark);
    c.poly([[131.5, R + 19], [141.5, R + 19], [136.5, R + 23]], Th.capDark);
    // The bicycle against the cabin's wall, its front wheel toward the bow.
    const WY = 4.6, FX = 102, RX2 = 117;
    for (const x of [FX, RX2]) {
      ring(c, x, WY, 4.1, 1.5, Th.tyre);
      c.box(x - 0.5, WY - 3, x + 0.5, WY + 3, Th.spoke);
      c.box(x - 3, WY - 0.5, x + 3, WY + 0.5, Th.spoke);
    }
    c.line(RX2, WY, 111, 4, 1, Th.bike);
    c.line(111, 4, 114, 11.5, 1, Th.bike);
    c.line(114, 11.5, RX2, WY, 1, Th.bike);
    c.line(114, 11.5, 104.5, 11.5, 1.4, Th.bike);
    c.line(111, 4, 104.5, 11.5, 1.4, Th.bike);
    c.line(105, 13, FX, WY, 1, Th.bike);
    c.box(103, 13, 107, 14, Th.tyre);
    c.box(112, 12, 117, 14, Th.saddle);
  }
  // The stern lantern: a pole with a crook at the stern's end, the lantern's frame hanging from it over where he
  // stands. The glass itself is the alarm's lamp, behind the frame.
  const pole = patch("pole", "boat", -76, 4, -30, 68);
  {
    const c = offset(pole.c, BOAT.bow, BOAT.deck);
    c.box(187, -1, 189, 58, Bo.key);
    c.box(186, 0, 188, 59, Bo.iron);
    c.box(186, 0, 187, 59, Bo.ironLit);
    c.box(185, 0, 189, 2, Bo.iron);
    c.box(167, 58, 188, 60, Bo.iron);
    c.box(167, 59, 186, 60, Bo.ironLit);
    c.poly([[186, 48], [186, 52], [180, 58], [177, 58]], Bo.iron);
    c.box(167.5, 53, 168.5, 58, Bo.iron);
    // The frame: a hat, a foot, the corner bars and one bar down the glass.
    c.poly([[LAN.x0 - 3, LAN.y1 + 1], [LAN.x1 + 3, LAN.y1 + 1], [LAN.x1 - 4, LAN.y1 + 6], [LAN.x0 + 4, LAN.y1 + 6]], Bo.iron);
    c.box(LAN.x0 - 2, LAN.y1, LAN.x1 + 2, LAN.y1 + 1, Bo.ironLit);
    c.box(LAN.x0 - 2, LAN.y0 - 2, LAN.x1 + 2, LAN.y0, Bo.iron);
    c.box(LAN.x0 + 4, LAN.y0 - 4, LAN.x1 - 4, LAN.y0 - 2, Bo.iron);
    c.box(LAN.x0 - 1, LAN.y0, LAN.x0, LAN.y1, Bo.iron);
    c.box(LAN.x1, LAN.y0, LAN.x1 + 1, LAN.y1, Bo.iron);
    c.box(168, LAN.y0, 169, LAN.y1, Bo.iron);
  }
  const glass = patch("glass", "boat", BOAT.bow + LAN.x0, BOAT.deck + LAN.y0, BOAT.bow + LAN.x1, BOAT.deck + LAN.y1);
  {
    const c = offset(glass.c, BOAT.bow + LAN.x0, BOAT.deck + LAN.y0);
    c.box(0, 0, 16, 16, Bo.glass);
    c.poly([[2, 3], [6, 3], [12, 14], [8, 14]], Bo.glassLit);
    c.box(6, 1, 11, 6, Bo.brass);
  }
  // In front of him: the fore deck's rail, 6 tall.
  const RAIL = cozy.reach.teaRail;
  const rail = patch("rail", "things", -222, 4, -178, 14);
  {
    const c = offset(rail.c, BOAT.bow, BOAT.deck);
    for (let x = 8; x <= 40; x += 4) c.box(x, 0, x + 1, RAIL - 1, x < 28 ? Th.railPale : Th.railShade);
    c.box(7, RAIL - 1, 43, RAIL, Th.railPale);
    c.box(42, 0, 43, RAIL - 1, Th.railShade);
  }

  // ---- the near bank, where one stands: grass down to the water, reeds at its edge ----
  const LINE_Y = [-31, -52, -80, -114, -172], AMP = [2, 4, 7, 9, 13], LEN = [80, 70, 88, 104, 130];
  const lines = [];
  const ground = sheet(t, "ground", "ground", -22, 304);
  {
    const c = ground.c;
    for (let j = 0; j < MOUNDS; j++) {
      lines.push({y: LINE_Y[j], amp: AMP[j], len: LEN[j], seed: 270 + j, ink: Gr["m" + j], crest: Gr["c" + j], rim: 1.8 + 0.5 * j, lens: 26 + 8 * j, lenses: 16,
        fade: EDGE, keep: (x) => inside(x, LINE_Y[j], 40), bottom: j < MOUNDS - 1 ? LINE_Y[j + 1] - AMP[j + 1] - 8 : -326});
    }
    mounds(c, -1024, 0, -326, lines);
  }
  const shore = sheet(t, "shore", "ground", -2, 60);
  {
    const c = shore.c, r = rng(5);
    const edge = (x) => lines[0].at(x);
    // Lily pads on the water, in two rafts.
    for (const [x0, y0] of [[-188, -19], [-84, -21]]) {
      for (const [dx, dy, rx, ry] of [[-10, 2, 5, 1.6], [2, -1, 6, 2], [12, 3, 4, 1.4], [-3, -5, 5, 1.8], [16, -3, 5, 1.6]]) {
        c.ellipse(x0 + dx, y0 + dy, rx, ry, Gr.pad);
        c.ellipse(x0 + dx - 1, y0 + dy + 0.4, rx * 0.6, ry * 0.5, Gr.padLit);
      }
      c.box(x0 + 1, y0 - 1, x0 + 4, y0 + 1, Gr.lily);
      c.box(x0 + 2, y0, x0 + 3, y0 + 1, Gr.lilyHeart);
    }
    // The reeds standing at the water's edge: stems, brown heads, blades.
    for (const [x0, n, tall] of [[-232, 3, 14], [-206, 4, 17], [-152, 5, 20], [-126, 3, 14], [-58, 4, 16], [-30, 5, 20], [-8, 4, 17]]) {
      for (let q = 0; q < n; q++) {
        const x = Math.round(x0 + (q - n / 2) * 4 + 2 * r()), y = Math.round(edge(x)) - 2, h = Math.round(tall * (0.65 + 0.4 * r()));
        const lean = q % 2 ? 1 : -1;
        c.poly([[x - 1, y], [x + 1, y], [x + lean * (4 + 3 * r()), y + h * 0.8]], Gr.reedLit);
        c.box(x, y, x + 1, y + h, Gr.reed);
        if (q % 3 !== 2) c.box(x - 1, y + h - 8, x + 2, y + h - 2, Gr.reedHead);
      }
    }
  }
  const flora = sheet(t, "flora", "ground", -30, 296);
  {
    const c = flora.c, r = rng(15);
    // Hummocks, stones, ferns, tufts and yellow irises down the bank, the largest lowest.
    const depth = (y) => { let j = 0; for (let q = 0; q < MOUNDS; q++) if (y < LINE_Y[q] - 4) j = q; return j; };
    const spot = () => {
      for (let tries = 0; tries < 40; tries++) {
        const x = -360 + 356 * r(), y = -44 - 190 * Math.pow(r(), 1.2);
        if (inside(x, y, 24)) return [x, y];
      }
      return [-60, -120];
    };
    for (let q = 0; q < 26; q++) {
      const [x, y] = spot(), j = depth(y), big = 0.4 + 0.6 * Math.min(1, -y / 150);
      hummock(c, x, y, (8 + 12 * r()) * big + 4, (4 + 5 * r()) * big + 2, {body: Gr["c" + j], lit: Gr.mossLit, deep: Gr["m" + Math.min(MOUNDS - 1, j + 1)]});
    }
    for (const [x, y, rx, ry] of [[-36, -66, 9, 6], [-186, -72, 8, 5], [-158, -112, 13, 8]]) stone(c, x, y, rx, ry, Gr, 0.42);
    stone(c, -66, -140, 27, 16, Gr, 0.5);
    stone(c, -28, -143, 12, 7, Gr, 0.4);
    stone(c, -120, -222, 36, 22, Gr, 0.5);
    for (let q = 0; q < 7; q++) {
      const [x, y] = spot();
      fern(c, x, y, 6 + 12 * Math.min(1, -y / 150) + 4 * r(), 900 + q, Gr.fernA, Gr.fernB);
    }
    for (const [x, y, sz] of [[-116, -134, 22], [-12, -120, 20], [-204, -130, 21], [-40, -206, 28], [-190, -214, 26]]) fern(c, x, y, sz, 40 - x, Gr.fernA, Gr.fernB);
  }
  const tufts = sheet(t, "tufts", "ground", -30, 296);
  {
    const c = tufts.c, r = rng(25);
    const depth = (y) => { let j = 0; for (let q = 0; q < MOUNDS; q++) if (y < LINE_Y[q] - 4) j = q; return j; };
    const spot = () => {
      for (let tries = 0; tries < 40; tries++) {
        const x = -360 + 356 * r(), y = -44 - 190 * Math.pow(r(), 1.2);
        if (inside(x, y, 24)) return [x, y];
      }
      return [-60, -120];
    };
    for (let q = 0; q < 40; q++) {
      const [x, y] = spot();
      tuft(c, x, y, 2.5 + 2 * r() + 5 * Math.min(1, -y / 150), 500 + q, q % 3 ? Gr["c" + depth(y)] : Gr.mossLit);
    }
    for (const [x, y, sz] of [[-96, -62, 12], [-214, -92, 15], [-150, -132, 19], [-44, -104, 17]]) {
      tuft(c, x - 3, y, sz, 31 - x, Gr.fernA);
      tuft(c, x + 3, y, sz * 0.9, 37 - x, Gr.reedLit);
      for (const [dx, dy] of [[-4, 0.8], [1, 1.05], [5, 0.7]]) {
        c.box(x + dx - 1, y + sz * dy, x + dx + 2, y + sz * dy + 3, Gr.iris);
        c.box(x + dx, y + sz * dy, x + dx + 1, y + sz * dy + 1, Gr.irisDeep);
      }
    }
  }

  // ---- places, the path, the routine ----
  const on = (x, y) => ({x: Math.round(-(BOAT.bow + x)), y: BOAT.deck + y, fromRight: true});
  t.place("fore", on(13, 0));
  t.place("stern", on(157, 0));
  t.place("glass", on(168, 39));
  t.place("chimney", on(136, CAB.roof + 25));
  PORTS.forEach((x, k) => t.place("port" + k, on(x, PORT_Y)));
  t.path("fore", "stern", "walk");
  t.routine([{name: "idle", when: "always", place: "fore", pose: "cup", facingRight: false}]);
  t.alarm({place: "stern", pose: "lantern", beamLayer: "beam"});

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS, saturation: SAT}});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "sea", kind: "sea", cadence: 1, params: {lights: ["glass"]}});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [...back, bank.item, bridge.item(), post.item(), post2.item(), ...poplars, ...willow]});
  t.layer({name: "sway", kind: "sprites", cadence: 4, items: sway});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "glass", ray: false, lamp: {x: -8, y: -8, w: 16, h: 16}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    glass.item({when: ["not-lit"]}), mirror.item(), hull.item(), cabin.item(), things.item(), pole.item(),
  ]});
  t.layer({name: "lights", kind: "lights", cadence: 2, params: {fade: 4, lights: PORTS.map((x, k) => (
    {at: "port" + k, color: "#ffab4a", radius: 6, strength: 0.42, when: ["dark", "not-asleep"]}))}});
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "chimney", size: 8, strength: 0.7}});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: [rail.item(), ground.item, shore.item, flora.item, tufts.item]});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}

// Vision B, "Deepwood": the old forest stands in the window's right strip, as Lighthouse's tower does,
// and dissolves through a halftone into the mist toward the text. He lives in a giant spruce: a door between its
// roots, a round window, a balcony on its lit side. Trunks stand in ranks behind it, each rank paler and reaching
// further in under the text before it is gone. x counts from the window's RIGHT edge, negative leftward; y is up
// from the horizon row.

const SKY_STOPS = [
  {elevation: -90, top: "#030c0c", middle: "#06171a", horizon: "#0c2a2a"},
  {elevation: -18, top: "#04100f", middle: "#091f20", horizon: "#113634"},
  {elevation: -12, top: "#081c1c", middle: "#143636", horizon: "#2a5750"},
  {elevation: -6, top: "#10343c", middle: "#32605c", horizon: "#9c8a6a"},
  {elevation: -3, top: "#1a4650", middle: "#5c8272", horizon: "#dfa56a"},
  {elevation: 0, top: "#245c62", middle: "#93a888", horizon: "#f6c070"},
  {elevation: 3, top: "#2f747a", middle: "#bcc79a", horizon: "#fedc8c"},
  {elevation: 8, top: "#3a8a8e", middle: "#a6d0b4", horizon: "#f6ecb8"},
  {elevation: 15, top: "#3d8f9c", middle: "#84c2b4", horizon: "#e2ecc0"},
  {elevation: 30, top: "#3a8ba0", middle: "#72b8b4", horizon: "#d6e8c0"},
  {elevation: 90, top: "#3687a2", middle: "#68b0b4", horizon: "#cfe4c0"},
];
const sky = makeSky(SKY_STOPS, 1.35);

const HORIZON = 0.30;
const FADE = {full: -246, gone: -480};
// The forest floor's edge toward the text: from the horizon down to the window's lower edge.
const EDGE = landEdge([-270, 6], [-410, -350], 26, 84, 0.42);
const HOME = {x: -122, foot: -36};

function generate(input) {
  const t = cozy.theme({name: "deepwood", title: "Deepwood", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {ink, key, mist, mix, scale, tone, nightInk} = sky;
  const smooth = sky.smoothstep;
  const inside = (x, y, margin) => edgeOut(EDGE, x, y) < -(margin || 0);

  // ---- inks ----
  const G = {lit: [0.38, 0.60, 0.30], mid: [0.11, 0.36, 0.29], shade: [0.07, 0.24, 0.29], deep: [0.05, 0.15, 0.25]};
  const BARK = [[0.66, 0.47, 0.36], [0.22, 0.16, 0.24]];
  const fog = mist(0.6, 0.4);
  const hazed = (c, h) => (e) => mix(ink(c, 0.55, 0)(e), fog(e), h);
  const farDefs = [];
  const HAZE = [0.80, 0.62, 0.40];
  for (let d = 0; d < 3; d++) {
    farDefs.push(["t" + d, hazed([0.34, 0.26, 0.30], HAZE[d])], ["c" + d, hazed(mixc(G.mid, G.shade, 0.5), HAZE[d] * 0.96)]);
  }
  farDefs.push(["mist", fog], ["ray", mist(0.6, 0.75)]);
  const F = inkSet(t, sky, "far", farDefs);

  const set = (pre, haze, v) => [
    [pre + "lit", ink(G.lit, v, haze)], [pre + "mid", ink(G.mid, v, haze)], [pre + "shade", ink(G.shade, v, haze)],
    [pre + "deep", ink(G.deep, v, haze)], [pre + "key", key(v)],
  ];
  const treeDefs = [...set("n", 0.03, 0.3), ...set("m", 0.22, 0.4)];
  for (let q = 0; q < 8; q++) treeDefs.push(["b" + q, ink(mixc(BARK[0], BARK[1], q / 7), 0.5, 0.03)]);
  for (let q = 0; q < 8; q++) treeDefs.push(["h" + q, ink(mixc(BARK[0], BARK[1], q / 7), 0.5, 0.24)]);
  treeDefs.push(["furrow", ink([0.17, 0.11, 0.2], 0.5, 0.03)], ["moss", ink([0.26, 0.52, 0.26], 0.6, 0.03)], ["mossLit", ink([0.62, 0.76, 0.30], 0.6, 0.03)]);
  const T = inkSet(t, sky, "tree", treeDefs);
  const near = {lit: T.nlit, mid: T.nmid, shade: T.nshade, deep: T.ndeep, key: T.nkey};
  const midI = {lit: T.mlit, mid: T.mmid, shade: T.mshade, deep: T.mdeep, key: null};
  const bark = (pre) => ({tones: Array.from({length: 8}, (_, q) => T[pre + q]), furrow: T.furrow, moss: T.moss, mossLit: T.mossLit, key: T.nkey});

  const MOUNDS = 6;
  const LINE_Y = [4, -15, -42, -80, -128, -192];
  const groundDefs = [];
  for (let j = 0; j < MOUNDS; j++) {
    const f = j / (MOUNDS - 1);
    const base = mixc([0.26, 0.46, 0.34], [0.04, 0.17, 0.19], Math.pow(f, 0.7));
    const haze = 0.5 * (1 - f) * (1 - f);
    groundDefs.push(["m" + j, (e) => mix(ink(base, 0.7, 0)(e), fog(e), haze)]);
    groundDefs.push(["c" + j, (e) => mix(ink(mixc(base, [0.60, 0.74, 0.30], 0.4), 0.7, 0)(e), fog(e), haze * 0.8)]);
  }
  groundDefs.push(
    ["sun", ink([0.72, 0.82, 0.32], 0.7, 0.08)], ["sunSoft", ink([0.46, 0.66, 0.30], 0.7, 0.1)],
    ["path", ink([0.50, 0.44, 0.34], 0.7, 0.08)], ["pathShade", ink([0.28, 0.27, 0.27], 0.7, 0.06)],
    ["stone", ink([0.50, 0.52, 0.58], 0.7, 0.05)], ["stoneShade", ink([0.28, 0.30, 0.42], 0.7, 0.05)], ["stoneLit", ink([0.72, 0.73, 0.72], 0.7, 0.05)],
    ["moss", ink([0.26, 0.52, 0.26], 0.7, 0.03)], ["mossLit", ink([0.62, 0.76, 0.30], 0.7, 0.03)],
    ["fernA", ink([0.16, 0.44, 0.27], 0.75, 0.02)], ["fernB", ink([0.40, 0.64, 0.30], 0.75, 0.02)],
    ["bark", ink([0.44, 0.31, 0.28], 0.7, 0.04)], ["wood", ink([0.66, 0.48, 0.34], 0.7, 0.04)], ["woodLit", ink([0.84, 0.68, 0.46], 0.7, 0.04)], ["woodShade", ink([0.30, 0.21, 0.25], 0.7, 0.04)],
    ["cap", ink([0.92, 0.36, 0.30], 0.7, 0.03)], ["stalk", ink([0.94, 0.90, 0.78], 0.7, 0.03)],
    ["key", key(0.7)],
  );
  const Gr = inkSet(t, sky, "ground", groundDefs);

  const homeDefs = [
    ["frame", ink([0.30, 0.20, 0.21], 0.55, 0.03)], ["door", ink([0.86, 0.52, 0.26], 0.55, 0.03)], ["doorDark", ink([0.58, 0.32, 0.22], 0.55, 0.03)],
    ["pale", ink([0.93, 0.84, 0.62], 0.55, 0.03)], ["paleShade", ink([0.66, 0.56, 0.44], 0.55, 0.03)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["stone", ink([0.52, 0.54, 0.60], 0.6, 0.04)], ["stoneShade", ink([0.30, 0.31, 0.44], 0.6, 0.04)], ["stoneLit", ink([0.74, 0.75, 0.74], 0.6, 0.04)],
    ["wood", ink([0.70, 0.52, 0.36], 0.6, 0.04)], ["woodLit", ink([0.88, 0.72, 0.50], 0.6, 0.04)], ["woodShade", ink([0.38, 0.26, 0.26], 0.6, 0.04)],
    ["brass", (e) => nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["pipe", ink([0.26, 0.28, 0.40], 0.5, 0.03)], ["pipeLit", ink([0.48, 0.52, 0.62], 0.5, 0.03)],
    ["fungus", ink([0.92, 0.78, 0.56], 0.55, 0.03)], ["fungusShade", ink([0.70, 0.46, 0.30], 0.55, 0.03)],
    ["moss", ink([0.26, 0.52, 0.26], 0.6, 0.03)], ["mossLit", ink([0.62, 0.76, 0.30], 0.6, 0.03)],
    ["cap", ink([0.92, 0.36, 0.30], 0.6, 0.03)], ["bark4", ink(mixc(BARK[0], BARK[1], 4 / 7), 0.5, 0.03)], ["bark5", ink(mixc(BARK[0], BARK[1], 5 / 7), 0.5, 0.03)],
    ["key", key(0.55)],
  ];
  const Hm = inkSet(t, sky, "home", homeDefs);

  // ---- the far trunks, three depths: each dissolves toward the text, the farthest last ----
  const TOP = 760;
  const back = [];
  const depthRow = (name, d, foot, o) => {
    const s = sheet(t, name, "far", TOP, TOP + 30);
    const sc = screened(s.c, fadeScreen(s.c, o.full, o.gone));
    const r = rng(o.seed);
    let x = o.gone - 10 + o.spacing * r();
    while (x < 20) {
      const h = o.h * (0.86 + 0.28 * r());
      if (!(o.skip && o.skip(x))) {
        farSpruce(sc, Math.round(x), foot + Math.round(3 * r()), {seed: Math.floor(r() * 1e6), tw: o.tw * (0.8 + 0.4 * r()), crown: o.crown * (0.8 + 0.45 * r()), h, w: o.w * (0.8 + 0.4 * r()), step: o.step}, F["c" + d], F["t" + d]);
      }
      x += o.spacing * (0.55 + 0.9 * r());
    }
    // The mist lying at this depth's feet: a halftone, heaviest at the ground, thinner strip by strip toward the text.
    const strips = 9, x0 = o.gone - 40;
    for (let k = 0; k < strips; k++) {
      const xa = x0 + (0 - x0) * k / strips, xb = x0 + (0 - x0) * (k + 1) / strips;
      const lv = o.mistLevel * smooth(o.gone - 40, o.full, (xa + xb) / 2);
      if (lv < 0.04) continue;
      s.c.box(xa, foot - 4, xb, foot + o.mist, F.mist, cozy.screen(3, 45, lv, {x0: 0, y0: TOP - (foot - 2), x1: 0, y1: TOP - (foot + o.mist), to: 0}));
    }
    back.push(s.item);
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
  back.push(rays.item("rays", -216, 0, {when: ["day"]}));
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
  }
  const flora = sheet(t, "flora", "ground", 10, 340);
  {
    const c = flora.c, r = rng(8);
    const depth = (y) => { let j = 0; for (let q = 0; q < 6; q++) if (y < LINE_Y[q] - 4) j = q; return j; };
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
    for (const [x, y, s] of [[-212, -48, 6], [-204, -50, 4], [-62, -118, 7], [-70, -120, 5], [-184, -140, 6], [-176, -142, 4]]) shroom(c, x, y, s, Gr.cap, Gr.stalk, Gr.stalk);
    for (let q = 0; q < 40; q++) {
      const [x, y] = spot();
      tuft(ground.c, x, y, 2.5 + 2 * r() + 5 * (-y / 290), 500 + q, q % 3 ? Gr["c" + depth(y)] : Gr.mossLit);
    }
  }

  // ---- the near trees ----
  const giant = (id, o, inks, barkI, sc) => {
    const W = 2 * Math.ceil(o.boughW * 1.36 + 8), H = TOP + 14;
    const s = stand(t, id, "tree", W, H, W / 2, H - 10);
    const c = sc ? screened(s.c, sc(s.c)) : s.c;
    giantTrunk(c, 0, TOP - 2, o, barkI);
    boughs(c, 0, o.boughsFrom, TOP - 6, o.boughW, o.boughW * 0.34, o.tiers || 14, o.seed + 3, inks, sc ? 1 : 2);
    return s;
  };
  // A spruce of the middle distance at the strip's inner edge, hazed, itself dissolving toward the text.
  const G2X = -286;
  back.push(giant("g2", {half: 11, flare: 8, seed: 42, boughsFrom: 250, boughW: 62, tiers: 15, furrows: 0, mossTo: 0}, midI,
    {tones: Array.from({length: 8}, (_, q) => T["h" + q]), furrow: T.furrow, key: null},
    (c) => fadeScreen(c, FADE.full - 20 - G2X, FADE.gone + 40 - G2X)).item("g2", G2X, -26));
  const WIN = {x: 13, y: 49, r: 9};
  const home = giant("home", {half: 36, flare: 26, seed: 43, boughsFrom: 300, boughW: 104, tiers: 15, furrows: 26, mossTo: 40,
    hole: {x0: WIN.x - WIN.r, x1: WIN.x + WIN.r, y0: WIN.y - WIN.r, y1: WIN.y + WIN.r},
    clear: [{x0: -34, x1: 12, y0: 0, y1: 46}, {x0: -34, x1: -4, y0: 78, y1: 116}, {x0: 2, x1: 26, y0: 34, y1: 62}]}, near, bark("b"));
  const rightGiant = giant("right", {half: 24, flare: 16, seed: 45, boughsFrom: 280, boughW: 96, tiers: 15, furrows: 14, mossTo: 36}, near, bark("b"));

  // ---- his home's own things, over the trunk: x from the trunk's middle, y up from its foot ----
  const things = stand(t, "things", "home", 200, 150, 104, 136);
  {
    const c = things.c;
    roundHole(c, WIN.x, WIN.y, WIN.r, Hm.bark5);
    ring(c, WIN.x, WIN.y, WIN.r + 1, 2.2, Hm.pale);
    c.box(WIN.x - 0.5, WIN.y - WIN.r, WIN.x + 0.5, WIN.y + WIN.r, Hm.pale);
    c.box(WIN.x - WIN.r, WIN.y - 0.5, WIN.x + WIN.r, WIN.y + 0.5, Hm.pale);
    c.box(WIN.x - 9, WIN.y - 13, WIN.x + 10, WIN.y - 11, Hm.wood);
    for (let q = 0; q < 5; q++) c.ellipse(WIN.x - 7 + q * 3.6, WIN.y - 10.4, 1.4, 1.3, q % 2 ? Hm.cap : Hm.mossLit);
    // The door between the roots.
    const DX0 = -22, DX1 = 4, DH = 31, spring = 19;
    c.box(DX0 - 5, -3, DX1 + 5, 0, Hm.stoneShade);
    c.box(DX0 - 5, -1, DX1 + 5, 0, Hm.stoneLit);
    const arch = (x0, x1, sp, grow) => {
      const pts = [[x0 - grow, 0], [x0 - grow, sp]];
      const mid = (x0 + x1) / 2, rad = (x1 - x0) / 2 + grow;
      for (let k = 1; k < 12; k++) {
        const a = Math.PI * (1 - k / 12);
        pts.push([mid + rad * Math.cos(a), sp + (DH - spring + grow) * Math.sin(a)]);
      }
      pts.push([x1 + grow, sp], [x1 + grow, 0]);
      return pts;
    };
    c.poly(arch(DX0, DX1, spring, 2.5), Hm.frame);
    c.poly(arch(DX0, DX1, spring, 0), Hm.door);
    for (let x = DX0 + 5; x < DX1; x += 5) c.box(x, 0, x + 1, spring + 6, Hm.doorDark);
    c.box(DX0, 0, DX1, 1, Hm.doorDark);
    c.ellipse((DX0 + DX1) / 2, spring + 2, 4, 4, Hm.frame);
    c.ellipse((DX0 + DX1) / 2, spring + 2, 2.8, 2.8, Hm.glass);
    c.ellipse(DX1 - 4, 11, 1.6, 1.6, Hm.brass);
    // A little roof of bark over the door, mossed.
    c.poly([[DX0 - 8, DH + 4], [DX1 + 8, DH + 4], [DX1 + 4, DH + 10], [DX0 - 4, DH + 10]], Hm.frame);
    c.poly([[DX0 - 8, DH + 5], [DX1 + 8, DH + 5], [DX1 + 4, DH + 10], [DX0 - 4, DH + 10]], Hm.woodShade);
    c.poly([[DX0 - 7, DH + 8], [DX1 - 2, DH + 8], [DX1 - 5, DH + 11.5], [DX0 - 4, DH + 11.5]], Hm.moss);
    c.ellipse(DX0 + 4, DH + 11, 7, 1.6, Hm.mossLit);
    // A lantern on a hook by the door, unlit: his own.
    c.box(DX1 + 7, 27, DX1 + 12, 28, Hm.frame);
    c.box(DX1 + 10, 24, DX1 + 11, 27, Hm.frame);
    c.box(DX1 + 8, 17, DX1 + 13, 24, Hm.frame);
    c.box(DX1 + 9, 18, DX1 + 12, 23, Hm.brass);
    // The stovepipe out of the trunk's shaded side, up to its cap.
    c.box(30, 84, 52, 88, Hm.pipe);
    c.box(48, 84, 52, 112, Hm.pipe);
    c.box(48, 84, 49.5, 112, Hm.pipeLit);
    c.box(30, 87, 48, 88, Hm.pipeLit);
    c.box(45, 112, 55, 114, Hm.pipe);
    c.poly([[45, 114], [55, 114], [50, 119]], Hm.pipe);
    // Bracket fungi up the lit side: his steps to the balcony.
    for (const [x, y, w] of [[-44, 12, 13], [-41, 26, 12], [-39, 40, 12], [-38, 54, 11], [-37, 68, 11]]) {
      c.poly([[x, y], [x + w, y], [x + w, y + 2], [x + 3, y + 3]], Hm.fungus);
      c.poly([[x + 1, y - 3], [x + w, y - 4.5], [x + w, y], [x, y]], Hm.fungusShade);
    }
    // The balcony on the lit side: a floor of planks on a brace. Its railing is drawn in front of him.
    const BX0 = -98, BX1 = -34, BY = 82;
    c.poly([[BX1 - 2, BY - 3], [BX1 - 2, BY - 22], [BX0 + 26, BY - 3]], Hm.woodShade);
    c.poly([[BX1 - 2, BY - 5], [BX1 - 2, BY - 17], [BX0 + 34, BY - 3], [BX0 + 30, BY - 3]], Hm.bark5);
    c.box(BX0 + 1, BY - 4, BX1 + 1, BY - 1, Hm.key);
    c.box(BX0, BY - 3, BX1, BY, Hm.woodShade);
    c.box(BX0, BY - 1, BX1, BY, Hm.woodLit);
    c.poly(arch(-30, -8, 16, 2).map(([x, y]) => [x, y + BY]), Hm.frame);
    c.poly(arch(-30, -8, 16, 0).map(([x, y]) => [x, y + BY]), Hm.doorDark);
  }
  const RAIL = cozy.reach.teaRail;
  const rail = stand(t, "rail", "home", 80, 16, 8, 12);
  for (let x = 0; x < 64; x += 4) rail.c.box(x, 0, x + 1, RAIL - 1, Hm.pale);
  rail.c.box(0, RAIL - 1, 64, RAIL, Hm.pale);
  rail.c.box(0, 0, 2, RAIL + 2, Hm.pale);
  const glass = stand(t, "glass", "home", 18, 18, 0, 18);
  glass.c.box(0, 0, 18, 18, Hm.glass);
  glass.c.poly([[2, 3], [7, 3], [14, 16], [9, 16]], Hm.glassLit);

  // ---- places, the routine, the alarm ----
  const at = (x, y) => ({x: Math.round(-(HOME.x + x)), y: HOME.foot + y, fromRight: true});
  t.place("balcony", at(-92, 82));
  t.place("lamp", at(26, 0));
  t.place("glass", {x: -(HOME.x + WIN.x), y: HOME.foot + WIN.y, fromRight: true});
  t.place("pipe", {x: -(HOME.x + 50), y: HOME.foot + 120, fromRight: true});
  t.path("balcony", "lamp", "hidden", 4);
  t.routine([{name: "idle", when: "always", place: "balcony", pose: "cup", facingRight: false}]);
  t.alarm({place: "lamp", pose: "lantern", beamLayer: "beam"});

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "behind", kind: "eventsBehind", cadence: 1});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [...back.slice(0, 4), ground.item, flora.item, back[4], rightGiant.item("right", -6, -58)]});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "glass", ray: false, lamp: {x: -9, y: -9, w: 18, h: 18}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    glass.item("glass", HOME.x + WIN.x - 9, HOME.foot + WIN.y - 9, {when: ["not-lit"]}),
    home.item("home", HOME.x, HOME.foot),
    things.item("things", HOME.x, HOME.foot),
  ]});
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "pipe", size: 9, strength: 0.7}});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: [rail.item("rail", HOME.x - 98, HOME.foot + 82)]});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}

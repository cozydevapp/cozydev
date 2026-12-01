// Vision E, "Ballongen": no ground at all. A patched hot-air balloon hangs over a sea of clouds, and under it a
// wicker gondola that is a small house: a door, a stovepipe, a balcony with a railing, sandbags, a rope ladder and
// an anchor. One stands in the air, level with the gondola, so the horizon runs through it and the cloud floor lies
// under the eye: rows under the horizon are depth, the far ranks small and hazed, the near ones large.
// x counts from the balloon's middle (CX from the window's RIGHT edge, negative leftward) for the balloon and its
// gondola, and from the right edge itself for the clouds; y is up from the horizon row everywhere.

const SKY_STOPS = [
  {elevation: -90, top: "#03040c", middle: "#070a1c", horizon: "#0d132e"},
  {elevation: -18, top: "#04061a", middle: "#0a1028", horizon: "#131b3e"},
  {elevation: -12, top: "#0a0f30", middle: "#231f52", horizon: "#262252"},
  {elevation: -6, top: "#161c54", middle: "#7a4478", horizon: "#382c68"},
  {elevation: -3, top: "#222c74", middle: "#c06486", horizon: "#54408a"},
  {elevation: 0, top: "#2a3c8e", middle: "#e08490", horizon: "#7460a4"},
  {elevation: 3, top: "#28469e", middle: "#eeb0a0", horizon: "#c09cb6"},
  {elevation: 8, top: "#2248a8", middle: "#a8c0e0", horizon: "#f0d8b8"},
  {elevation: 15, top: "#1c44aa", middle: "#7fb0e4", horizon: "#f4e6c4"},
  {elevation: 30, top: "#183fa8", middle: "#6aa2e0", horizon: "#f6ecd0"},
  {elevation: 90, top: "#163ca6", middle: "#5f9adc", horizon: "#f6eed6"},
];
const sky = makeSky(SKY_STOPS, 1.35);
// The things' inks take the low sun's colour from the sky at the eye's height (the rose), not from the window's
// foot, which here is the cloud floor's shade (the violet).
const I = makeSky(SKY_STOPS.map((s) => Object.assign({}, s, {horizon: sky.hex(sky.mix(sky.rgb(s.middle), sky.rgb(s.horizon), 0.35))})), 1.35);

const HORIZON = 0.38;
const CX = -124;                       // the balloon's middle, from the right edge
const D = 14;                          // the deck: the row his feet stand on
const R = 94, YC = D + 226, M0 = D + 90, MW = 22;   // the envelope's sphere, its middle's row, the mouth's row and half width
const HOOP = D + 68;                   // the load hoop's lower row
// The lantern hangs over the gondola's LEFT end and the balcony is its right end: the sun sets 48 pt from the right
// edge of a window 960 wide and 76 pt from it in a full screen, and a lit lantern there stood before the sun.
const LX = -38;                        // the lantern's middle
const GLASS = {x0: LX - 8, y0: D + 29, x1: LX + 8, y1: D + 45};
const CAB = {x0: -16, x1: 44, top: D + 30};
// The cloud floor's edge toward the text: it leans, so the far ranks reach furthest in and the near ones keep
// to the strip.
const EDGE = {top: [-312, 6], bottom: [-258, -228], fringe: 72};
const edgeX = (y) => EDGE.top[0] + (EDGE.bottom[0] - EDGE.top[0]) * (y - EDGE.top[1]) / (EDGE.bottom[1] - EDGE.top[1]);

// The envelope's half width at a row: a cone from the mouth, tangent to the sphere.
const ENV = (() => {
  const dy = YC - M0, dist = Math.hypot(MW, dy);
  const a = Math.asin(R / dist) - Math.atan2(MW, dy), len = Math.sqrt(dist * dist - R * R);
  const T = [MW + len * Math.sin(a), M0 + len * Math.cos(a)];
  const hw = (y) => (y <= M0 ? MW : y < T[1] ? MW + (T[0] - MW) * (y - M0) / (T[1] - M0) : Math.sqrt(Math.max(0, R * R - (y - YC) * (y - YC))));
  const ys = [M0, M0 + (T[1] - M0) * 0.35, M0 + (T[1] - M0) * 0.7, T[1]];
  const f0 = Math.asin((T[1] - YC) / R);
  for (let k = 1; k <= 13; k++) ys.push(YC + R * Math.sin(f0 + (Math.PI / 2 - f0) * k / 13));
  return {hw, T, ys, top: YC + R};
})();

function generate(input) {
  const t = cozy.theme({name: "ballongen", title: "Ballongen", author: "sketch", version: "0.0.1", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  const {at, mix, scale, luminance} = sky;
  const smooth = sky.smoothstep;
  const clampi = (v, lo, hi) => Math.max(lo, Math.min(hi, v));

  // A plate over x0..x1 and y0..y1 of a canvas whose (0, 0) stands `origin` from the right edge, on the horizon.
  const part = (name, palette, x0, y0, x1, y1, origin) => {
    const s = stand(t, name, palette, Math.round(x1 - x0), Math.round(y1 - y0), -x0, y1);
    return {c: s.c, p: s.p, item: (more) => s.item(name, origin, 0, more)};
  };

  // ---- inks ----
  // A thing of the balloon: the kit's ink, and at night a little further toward the indigo, so that the wide
  // envelope is a dark shape with its stripes, not a glow.
  const thing = (c, v, deep) => (e) => {
    const b = I.ink(c, v, 0.02)(e), n = sky.night(e);
    return n > 0 ? mix(b, scale(sky.tone(INK.indigo, e), 0.3), (deep === undefined ? 0.25 : deep) * n) : b;
  };
  const shadeOf = (c, f) => mixc(c, mixc(c.map((x) => x * 0.5), [0.2, 0.16, 0.42], 0.35), f);

  // The envelope: ten gores, madder red and cream in turn, each a tone from the lit left to the shade.
  const RED = [0.84, 0.27, 0.22], CREAM = [0.95, 0.87, 0.68];
  const GSH = [0.2, 0.07, 0, 0.03, 0.1, 0.22, 0.36, 0.5, 0.62, 0.72];
  const VE = 0.22;
  const envDefs = [];
  for (let k = 0; k < 10; k++) envDefs.push(["g" + k, thing(shadeOf(k % 2 ? CREAM : RED, GSH[k]), VE, 0.3)]);
  const PATCH = {teal: [0.18, 0.56, 0.56], mustard: [0.92, 0.70, 0.22], plum: [0.56, 0.30, 0.52], slate: [0.36, 0.46, 0.70], sack: [0.80, 0.72, 0.56]};
  for (const name of Object.keys(PATCH)) envDefs.push([name, thing(PATCH[name], VE, 0.3)], [name + "Shade", thing(shadeOf(PATCH[name], 0.5), VE, 0.3)]);
  envDefs.push(
    ["under", thing([0.30, 0.18, 0.40], VE, 0.3)], ["stitch", thing([0.26, 0.14, 0.26], VE, 0.3)],
    ["crown", thing([0.56, 0.18, 0.22], VE, 0.3)],
    ["key", sky.key(VE)],
  );
  const EV = inkSet(t, sky, "env", envDefs);
  // The cone under the load belt faces down, so its gores are the same cloths in their shade.
  const lowDefs = [];
  for (let k = 0; k < 10; k++) lowDefs.push(["h" + k, thing(shadeOf(k % 2 ? CREAM : RED, Math.min(0.86, GSH[k] * 0.7 + 0.34)), 0.4, 0.3)]);
  lowDefs.push(
    ["slate", thing(shadeOf(PATCH.slate, 0.3), 0.4, 0.3)], ["slateShade", thing(shadeOf(PATCH.slate, 0.62), 0.4, 0.3)], ["stitch", thing([0.26, 0.14, 0.26], 0.4, 0.3)],
    ["skirt", thing([0.50, 0.30, 0.28], 0.4, 0.3)], ["skirtLit", thing([0.70, 0.44, 0.34], 0.4, 0.3)], ["skirtShade", thing([0.30, 0.18, 0.26], 0.4, 0.3)],
    ["mouth", thing([0.16, 0.10, 0.20], 0.4, 0.3)], ["key", sky.key(0.4)],
    ["belt", thing([0.82, 0.64, 0.38], 0.36, 0.3)], ["beltLit", thing([0.95, 0.80, 0.50], 0.36, 0.3)], ["beltShade", thing([0.46, 0.32, 0.30], 0.36, 0.3)],
  );
  const LO = inkSet(t, sky, "envLow", lowDefs);

  // The rigging: rope, the wooden hoop, the burner's iron, the lantern's frame and its unlit glass.
  const VG = 0.56;
  const RG = inkSet(t, sky, "rig", [
    ["rope", thing([0.74, 0.60, 0.40], 0.45)], ["ropeShade", thing([0.44, 0.32, 0.28], 0.45)],
    ["wood", thing([0.72, 0.48, 0.30], 0.48)], ["woodLit", thing([0.92, 0.70, 0.44], 0.48)], ["woodShade", thing([0.36, 0.22, 0.24], 0.48)],
    ["iron", thing([0.20, 0.21, 0.34], 0.48)], ["ironLit", thing([0.46, 0.49, 0.62], 0.48)],
    ["brass", (e) => sky.nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["glass", (e) => scale(sky.tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(sky.tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["key", sky.key(0.48)],
  ]);

  // The gondola: wicker in six tones, its weave, the deck's planks, a teal door, a pale window, a plum roof.
  const WICKER = [[0.95, 0.78, 0.44], [0.50, 0.32, 0.24]];
  const gonDefs = [];
  for (let q = 0; q < 6; q++) gonDefs.push(["w" + q, thing(mixc(WICKER[0], WICKER[1], q / 5), VG)]);
  for (let q = 0; q < 5; q++) gonDefs.push(["r" + q, thing(mixc([0.66, 0.34, 0.46], [0.30, 0.17, 0.32], q / 4), VG)]);
  gonDefs.push(
    ["weave", thing([0.50, 0.32, 0.22], VG)], ["weaveDeep", thing([0.30, 0.18, 0.20], VG)],
    ["plank", thing([0.94, 0.76, 0.50], VG)], ["deck", thing([0.60, 0.40, 0.28], VG)], ["dark", thing([0.24, 0.15, 0.20], VG)],
    ["leaf", thing([0.16, 0.50, 0.52], VG)], ["leafDark", thing([0.10, 0.30, 0.38], VG)], ["frame", thing([0.94, 0.88, 0.72], VG)], ["frameShade", thing([0.62, 0.54, 0.52], VG)],
    ["glass", (e) => scale(sky.tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(sky.tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", (e) => sky.nightInk(mixc(INK.orange, INK.yellow, 0.55), e)],
    ["iron", thing([0.20, 0.21, 0.34], VG)], ["ironLit", thing([0.46, 0.49, 0.62], VG)],
    ["sack", thing([0.84, 0.76, 0.58], VG)], ["sackShade", thing([0.52, 0.42, 0.40], VG)],
    ["rope", thing([0.74, 0.60, 0.40], VG)], ["leafy", thing([0.28, 0.56, 0.30], VG)], ["bloom", thing([0.92, 0.36, 0.34], VG)],
    ["key", sky.key(VG)],
  );
  const GN = inkSet(t, sky, "gon", gonDefs);

  // The pennants.
  const FLAG = [[0.94, 0.72, 0.22], [0.18, 0.58, 0.58], [0.88, 0.32, 0.26]];
  const flagDefs = [];
  FLAG.forEach((c, j) => flagDefs.push(["f" + j, thing(c, 0.42)], ["s" + j, thing(shadeOf(c, 0.55), 0.42)]));
  const FL = inkSet(t, sky, "flag", flagDefs);

  // The clouds. Their lit tops are the brightest the sky has at that hour, whitened a little: white-gold by day,
  // rose at dusk, a breath over the night's blue. Their shade goes toward the high sky's colour. `q` is 0 at a lit
  // top and 1 in the deepest shade; `haze` folds in the sky at the cloud's own height.
  const brightest = (e) => [0, 0.55, 1].map((v) => at(e, v)).reduce((a, b) => (luminance(b) > luminance(a) ? b : a));
  const cloudLit = (e) => {
    const b = brightest(e), L = luminance(b);
    return mix(b, [L, L, L], 0.3).map((x) => Math.min(1, x * 1.1 + 0.02));
  };
  // While the sun is low only the crests are lit, and the shade is the window's foot (the violet under the rose).
  const lowSun = (e) => smooth(9, 0, e) * (1 - smooth(-5, -11, e));
  const cloudShade = (e) => mix(cloudLit(e), mix(at(e, 0.3), scale(at(e, 1), 0.9), 0.8 * lowSun(e)), 0.5 + 0.3 * lowSun(e));
  const cloud = (q, v, haze) => (e) => mix(mix(cloudLit(e), cloudShade(e), Math.pow(q, 1 - 0.55 * lowSun(e))), mix(at(e, v), cloudLit(e), 0.45), haze);

  // ---- the cloud floor ----
  // Ranks of heads from the horizon down. A rank is a height field: rounded heads with smaller ones on their
  // shoulders. Its tones are that outline moved down and to the right, one inside the other, so every head has a
  // lit top toward the left and goes into shade toward its foot, where the next rank's lit crest stands before it.
  const heads = (seed, x0, x1, y, gap, amp, worked) => {
    const r = rng(seed);
    const wave = gap * 7, ph = r() * 6.28, ph2 = r() * 6.28;
    const base = (x) => y + amp * (0.7 * Math.sin(x / wave + ph) + 0.3 * Math.sin(x / (wave * 0.37) + ph2));
    const bumps = [];
    let x = x0;
    while (x < x1) {
      const h = gap * (0.7 + 0.7 * r()), w = h * (2.2 + 1.2 * r());
      const b = base(x + w / 2);
      bumps.push([x + w / 2, w * 0.58, b, h]);
      if (r() < 0.75) bumps.push([x + w * (0.12 + 0.16 * r()), w * 0.27, b + h * (0.25 + 0.2 * r()), h * 0.5]);
      if (r() < 0.75) bumps.push([x + w * (0.72 + 0.16 * r()), w * 0.3, b + h * (0.15 + 0.25 * r()), h * 0.55]);
      // A large head is a cauliflower: small heads stand out of its top.
      if (w > 34) for (let j = 0; j < 2; j++) {
        const u = -0.6 + 1.2 * (j + r()) / 2, rx = w * (0.13 + 0.06 * r());
        bumps.push([x + w / 2 + u * w * 0.58, rx, b + h * Math.sqrt(1 - u * u) - rx * 0.7, rx * 0.86]);
      }
      // The nearest ranks are worked further: knobs along each head's crown.
      if (worked) for (let j = 0; j < 3; j++) {
        const u = -0.7 + 1.4 * (j + r()) / 3, rx = w * (0.08 + 0.04 * r());
        bumps.push([x + w / 2 + u * w * 0.58, rx, b + h * Math.sqrt(1 - u * u) - rx * 0.7, rx * 0.9]);
      }
      x += w * (0.66 + 0.28 * r());
    }
    return (x) => {
      let m = base(x) - 1;
      for (const [bx, rx, by, bh] of bumps) {
        const u = (x - bx) / rx;
        // Rounder than a parabola, but with no plumb end: a half ellipse's end is a cliff, and every tone under
        // it would break along one plumb line.
        if (u > -1 && u < 1) m = Math.max(m, by + bh * Math.pow(1 - u * u, 0.78));
      }
      return m;
    };
  };
  // The tones of a height field `top` from x0 to x1, down to `foot`: tone k is the field itself, `depth` × (k / N)^1.3
  // lower and 0.7 of that to the right, cut to the field. floorOf(x), when given, is each column's own foot.
  const contours = (c, top, x0, x1, step, foot, depth, tones, sc, floorOf) => {
    const N = tones.length;
    for (let k = 0; k < N; k++) {
      const d = k === 0 ? 0 : depth * Math.pow(k / N, 1.3), sx = Math.round(0.7 * d / step) * step;
      const pts = [];
      for (let x = x0; x <= x1; x += step) {
        const f = floorOf ? floorOf(x) : foot;
        pts.push([x, Math.max(f, Math.min(top(x), top(x - sx)) - d)]);
        if (x < x1 && x + step > x1) x = x1 - step;
      }
      const n = floorOf ? 30 : 40;
      for (let a = 0; a + 1 < pts.length; a += n) {
        const run = pts.slice(a, a + n + 1);
        const under = floorOf ? run.map(([x]) => [x, floorOf(x)]).reverse() : [[run[run.length - 1][0], foot], [run[0][0], foot]];
        if (run.some(([x, y], i) => y > under[floorOf ? run.length - 1 - i : 0][1] + 0.01)) c.poly([...run, ...under], tones[k], sc);
      }
    }
  };
  const ROWS = [-2, -7, -14, -23, -34, -47, -62, -80, -100, -123, -149, -178, -210, -245, -284, -328, -376];
  const back = [];
  const E = landEdge(EDGE.top, EDGE.bottom, 0, EDGE.fringe, 0);
  ROWS.forEach((y, i) => {
    const gap = i === 0 ? 5 : ROWS[i - 1] - y, next = i + 1 < ROWS.length ? y - ROWS[i + 1] : gap * 1.2;
    const top = heads(900 + 17 * i, -520, 60, y, gap, next * 0.22, i >= 11);
    const foot = Math.floor(y - next * 1.3 - 3), reach = Math.ceil(y + gap * 1.5) + 2;
    const N = clampi(Math.round((gap * 1.4 + y - foot) / 3.5), 3, 11);
    const v = Math.min(1, (372 - y) / 600), haze = 0.42 * Math.pow(1 - i / (ROWS.length - 1), 1.5) + 0.02;
    const defs = [];
    for (let q = 0; q < N; q++) defs.push(["t" + q, cloud(0.64 * Math.pow(q / (N - 1), 1.15), v, haze)]);
    const P = inkSet(t, sky, "cl" + i, defs);
    const s = part("bank" + i, "cl" + i, -440, foot, 0, reach, 0);
    // The floor ends at its leaning edge in a fringe of halftone.
    // The three farthest ranks, which are nearly level lines, end a little sooner each, so the floor's far corner
    // is rounded and no row of dots is long.
    const ex = E.p[0] + ([26, 15, 7][i] || 0);
    const sc = cozy.screen(3, 45, 1, {x0: s.c.X(ex), y0: s.c.Y(E.p[1]), x1: s.c.X(ex + E.d[0] * EDGE.fringe), y1: s.c.Y(E.p[1] + E.d[1] * EDGE.fringe), to: 0});
    contours(s.c, top, -440, 0, gap < 12 ? 1 : gap < 24 ? 2 : gap < 34 ? 3 : 4, foot, next * 1.3 + gap * 0.5, Array.from({length: N}, (_, q) => P["t" + q]), sc);
    back.push(s.item());
  });
  // Beyond the edge, under the text's right end: the floor's tops alone, single heads in loose ranks, each paler
  // and thinner than the one nearer the strip, its body thinning out downward. The furthest ends 640 from the edge.
  {
    const ISLES = [
      // x (its middle), y (its base row), width, rise: no nearer the floor than its fringe's end
      [-436, -5, 50, 7], [-512, -8, 60, 8], [-596, -4, 44, 6],
      [-424, -27, 68, 12], [-528, -31, 76, 12],
      [-400, -58, 80, 17], [-500, -62, 70, 14],
      [-380, -100, 76, 19],
    ];
    const P = inkSet(t, sky, "isles", [0, 1, 2, 3].map((q) => ["t" + q, cloud(0.06 + 0.17 * q, 0.7, 0.24)]).concat([0, 1, 2].map((q) => ["f" + q, cloud(0.06 + 0.17 * q, 0.68, 0.5)])));
    const s = part("isles", "isles", -650, -140, -330, 14, 0);
    ISLES.forEach(([x, y, w, h], k) => {
      const far = clampi((edgeX(y) - EDGE.fringe - (x + w / 2)) / (640 + edgeX(y) - EDGE.fringe - w), 0, 1);   // 0 by the fringe, 1 at the furthest
      const r = rng(4100 + 13 * k);
      // Heads side by side under a dome, the tallest near the middle, small ones at the ends.
      const bumps = [];
      for (let u = -0.86; u < 0.9;) {
        const rx = 0.13 + 0.12 * r();
        bumps.push([u + rx * 0.6, rx, Math.sqrt(Math.max(0.05, 1 - u * u)) * (0.62 + 0.38 * r())]);
        u += rx * (1.0 + 0.5 * r());
      }
      const top = (px) => {
        let m = y - 100;
        for (const [bx, rx, bh] of bumps) {
          const u = (px - x - bx * w / 2) / (rx * w / 2);
          if (u > -1 && u < 1) m = Math.max(m, y + h * bh * Math.sqrt(1 - u * u));
        }
        return m;
      };
      const drop = h * 0.5;
      const under = (px) => { const u = clampi((px - x) / (w * 0.5), -1, 1); return y - drop * (1 - u * u * u * u); };
      const sc = cozy.screen(3, 45, 1 - 0.45 * far, {x0: 0, y0: s.c.Y(y + 1), x1: 0, y1: s.c.Y(y - drop), to: 0});
      const x0 = Math.ceil(x - w * 0.5), x1 = Math.floor(x + w * 0.5);
      contours(s.c, (px) => Math.max(top(px), under(px)), x0, x1, 1, y - drop, h * 0.8, far > 0.5 ? [P.f0, P.f1, P.f2] : [P.t0, P.t1, P.t2, P.t3], sc, under);
    });
    back.push(s.item());
  }

  // A second balloon far off, small and pale.
  {
    const FAR = {x: -452, y: 86, k: 0.13};
    const hz = (c) => I.ink(c, 0.47, 0.6);
    const F = inkSet(t, sky, "farb", [["red", hz(RED)], ["cream", hz(CREAM)], ["shade", hz(shadeOf(RED, 0.6))], ["basket", hz([0.5, 0.34, 0.26])]]);
    const s = part("farb", "farb", -16, -10, 16, 34, FAR.x);
    const k = FAR.k, y0 = FAR.y;
    const o = (f) => ENV.ys.map((y) => [f * ENV.hw(y) * k, (y - M0) * k + 2]);
    const gore = (a, b, ink) => s.c.poly([...o(a), ...o(b).reverse()], ink);
    gore(-1, 1, F.red);
    gore(-0.72, -0.3, F.cream);
    gore(0.1, 0.52, F.cream);
    gore(0.52, 1, F.shade);
    s.c.box(-2, -6, 3, -2, F.basket);
    s.c.box(-2, -2, -1, 2, F.basket);
    s.c.box(2, -2, 3, 2, F.basket);
    back.unshift(Object.assign(s.item(), {anchor: {x: -FAR.x + 16, y: y0 + 34, fromRight: true}}));
  }

  // ---- the envelope ----
  const BY = 168;                        // the load belt's lower row at the envelope's sides
  const S = [];
  for (let k = 0; k <= 10; k++) S.push(Math.sin(-Math.PI / 2 + Math.PI * k / 10));
  const side = (f, ys) => ys.map((y) => [f * ENV.hw(y), y]);
  // A patch: another cloth sewn on askew, with its seam's shadow and a stitch at each corner.
  const patch = (c, P, pts, ink, shade) => {
    c.poly(shift(pts, 1, -1), P.stitch);
    c.poly(pts, ink);
    if (shade) c.poly(clipPolygon(pts, 0, (pts[0][0] + pts[1][0]) / 2, 1), shade);
    const mx = pts.reduce((a, p) => a + p[0], 0) / pts.length, my = pts.reduce((a, p) => a + p[1], 0) / pts.length;
    for (const [x, y] of pts) {
      const px = Math.round(x + (mx - x) * 0.22), py = Math.round(y + (my - y) * 0.22);
      c.box(px, py, px + 1, py + 1, P.stitch);
    }
  };
  // The sphere, from the belt's row up.
  const env = part("balloon", "env", -100, BY - 2, 100, ENV.top + 4, CX);
  {
    const c = env.c, ys = [BY, ...ENV.ys.filter((y) => y > BY + 1)];
    const outline = [...side(-1, ys), ...side(1, ys).reverse()];
    c.poly(shift(outline, 1.5, -1.5), EV.key);
    // The gores: meridians of the sphere, seen from the side.
    for (let k = 0; k < 10; k++) c.poly([...side(S[k], ys), ...side(S[k + 1], ys).reverse()], EV["g" + k]);
    // The crown, a darker cap where the gores meet.
    c.poly(clipPolygon(outline, 1, ENV.top - 9, 1), EV.crown);
    c.box(-2, ENV.top, 2, ENV.top + 3, EV.stitch);
    // The sphere's lower right turns from the light through a faint halftone, coming in on a slant from nothing.
    c.poly(outline, EV.under, cozy.screen(3, 45, 0, {x0: c.X(-6), y0: c.Y(YC + 16), x1: c.X(70), y1: c.Y(BY), to: 0.3}));
    patch(c, EV, [[-58, 290], [-36, 296], [-34, 276], [-56, 271]], EV.teal);
    patch(c, EV, [[10, 252], [34, 248], [32, 226], [8, 231]], EV.mustard, EV.mustardShade);
    patch(c, EV, [[-74, 226], [-54, 222], [-50, 202], [-70, 207]], EV.plum);
    patch(c, EV, [[42, 304], [60, 292], [54, 276], [36, 288]], EV.slateShade);
    patch(c, EV, [[-20, 316], [-2, 318], [0, 304], [-18, 302]], EV.sack, EV.sackShade);
    patch(c, EV, [[58, 236], [74, 230], [72, 214], [56, 220]], EV.tealShade);
  }
  // The cone from the mouth up to the load belt, which faces down and is in shade; the belt the ropes hang from, a
  // band round the envelope that bows as a ring seen from below does; the skirt round the mouth and the dark one
  // looks up into. It lies over the sphere's plate, so the belt's bow is where the two meet.
  const cone = part("cone", "envLow", -80, M0 - 8, 80, BY + 16, CX);
  {
    const c = cone.c, hw = ENV.hw;
    const bow = (x) => 7 * (1 - (x / 66) * (x / 66));
    const meet = (f) => { let y = BY; for (let n = 0; n < 4; n++) y = BY + 2 + bow(f * hw(y)); return [f * hw(y), y]; };
    const low = [M0];
    c.poly(shift([...side(-1, [M0, BY + 2]), ...side(1, [M0, BY + 2]).reverse()], 1.5, -1.5), LO.key);
    for (let k = 0; k < 10; k++) {
      const mid = meet((S[k] + S[k + 1]) / 2);
      c.poly([...side(S[k], low), meet(S[k]), mid, meet(S[k + 1]), ...side(S[k + 1], low)], LO["h" + k]);
    }
    patch(c, LO, [[-22, 164], [-4, 166], [-3, 150], [-20, 148]], LO.slate, LO.slateShade);
    const upper = [], lower = [];
    for (let k = 0; k <= 16; k++) {
      const x = -hw(BY) + 2 * hw(BY) * k / 16;
      upper.push([x * (hw(BY + 5) / hw(BY)), BY + 5 + bow(x)]);
      lower.push([x, BY + bow(x)]);
    }
    const belt = [...upper, ...lower.slice().reverse()];
    c.poly(shift(belt, 0, -1.5), LO.stitch);
    c.poly(belt, LO.belt);
    c.poly(clipPolygon(belt, 0, -26, -1), LO.beltLit);
    c.poly(clipPolygon(belt, 0, 22, 1), LO.beltShade);
    toned(c, [[-MW, M0], [MW, M0], [MW - 2, M0 - 6], [-MW + 2, M0 - 6]], 0, -MW, MW, (x) => (x < -9 ? 0 : x < 8 ? 1 : 2), (q) => [LO.skirtLit, LO.skirt, LO.skirtShade][q]);
    c.ellipse(0, M0 - 6, MW - 2, 3, LO.mouth);
  }

  // ---- the rigging ----
  const rig = part("rig", "rig", -84, D + 22, 84, 186, CX);
  {
    const c = rig.c;
    // Ropes from the belt down to the hoop, and from the mouth's rim.
    for (const sgn of [-1, 1]) {
      c.line(sgn * 66, 169, sgn * 46.5, HOOP + 3, 1.5, sgn < 0 ? RG.rope : RG.ropeShade);
      c.line(sgn * 37, 174, sgn * 30, HOOP + 3, 1.5, sgn < 0 ? RG.rope : RG.ropeShade);
      c.line(sgn * 19, M0 - 6, sgn * 15, HOOP + 3, 1.5, RG.ropeShade);
    }
    // From the hoop down to the cabin's roof: plumb at its corners, two more to its ridge.
    c.box(-20, CAB.top - 2, -19, HOOP, RG.rope);
    c.box(47, CAB.top - 2, 48, HOOP, RG.ropeShade);
    c.line(-8, HOOP, -2, CAB.top + 9, 1.5, RG.rope);
    c.line(27, HOOP, 30, CAB.top + 8, 1.5, RG.ropeShade);
    // The hoop: a wooden ring seen on edge.
    c.box(-49 + 1, HOOP - 1, 49 + 1, HOOP + 2, RG.key);
    c.box(-49, HOOP, 49, HOOP + 3, RG.wood);
    c.box(-49, HOOP + 2, 49, HOOP + 3, RG.woodLit);
    c.box(10, HOOP, 49, HOOP + 1, RG.woodShade);
    for (const x of [-49, -31, -16, 14, 29, 47]) c.box(x, HOOP, x + 2, HOOP + 3, RG.woodShade);
    // The burner in its middle: a can with its coil and nozzle, under the mouth.
    c.box(-6, HOOP + 3, 6, HOOP + 12, RG.iron);
    c.box(-6, HOOP + 3, -4, HOOP + 12, RG.ironLit);
    c.box(-8, HOOP + 6, 8, HOOP + 7, RG.brass);
    c.box(-8, HOOP + 9, 8, HOOP + 10, RG.brass);
    c.box(-3, HOOP + 12, 3, HOOP + 15, RG.iron);
    c.box(-4, HOOP - 3, 4, HOOP, RG.iron);
    // The lantern on its chain from the hoop's end: a cap, a foot, the corner bars and one bar down the glass. The
    // glass itself is the alarm's lamp.
    for (let y = GLASS.y1 + 9; y < HOOP; y += 3) c.box(LX - 1, y, LX + 1, Math.min(HOOP, y + 2), RG.iron);
    c.box(LX - 2, GLASS.y1 + 6, LX + 2, GLASS.y1 + 9, RG.iron);
    c.poly([[GLASS.x0 - 3, GLASS.y1 + 1], [GLASS.x1 + 3, GLASS.y1 + 1], [GLASS.x1 - 4, GLASS.y1 + 6], [GLASS.x0 + 4, GLASS.y1 + 6]], RG.iron);
    c.box(GLASS.x0 - 2, GLASS.y1, GLASS.x1 + 2, GLASS.y1 + 1, RG.ironLit);
    c.box(GLASS.x0 - 2, GLASS.y0 - 2, GLASS.x1 + 2, GLASS.y0, RG.iron);
    c.box(GLASS.x0 - 1, GLASS.y0, GLASS.x0, GLASS.y1, RG.iron);
    c.box(GLASS.x1, GLASS.y0, GLASS.x1 + 1, GLASS.y1, RG.iron);
    c.box(LX, GLASS.y0, LX + 1, GLASS.y1, RG.iron);
  }
  const lamp = windowLamp(t, "glass", "rig", GLASS, CX, 0, {glass: RG.glass, glassLit: RG.glassLit});

  // ---- the gondola ----
  const gon = part("gondola", "gon", -70, D - 26, 90, D + 60, CX);
  {
    const c = gon.c;
    const wtone = (x) => clampi(Math.round(5 * smooth(-50, 48, x)), 0, 5);
    const wink = (q) => GN["w" + q];
    // The hull: a basket under the deck, woven.
    const hull = [[-54, D - 3], [50, D - 3], [50, D - 15], [43, D - 22], [-47, D - 22], [-54, D - 15]];
    c.poly(shift(hull, 1.5, -1.5), GN.key);
    toned(c, hull, 0, -54, 50, wtone, wink);
    // The weave: short strands over and under the stakes, each row set off from the one above; the rolled rim.
    for (let row = 0; row < 6; row++) {
      const y = D - 8 - 3 * row;
      for (let x = -52 + (row % 2) * 6; x < 49; x += 12) {
        const xa = Math.max(x, row > 3 ? -48 + (row - 4) * 3 : -53), xb = Math.min(x + 6, row > 3 ? 44 - (row - 4) * 3 : 49);
        if (xb > xa) c.box(xa, y, xb, y + 2, x > 12 ? GN.weaveDeep : GN.weave);
      }
    }
    for (let x = -47; x < 46; x += 6) c.box(x, D - 22, x + 1, D - 6, x > 12 ? GN.weaveDeep : GN.weave);
    c.box(-55, D - 6, 51, D - 3, GN.w1);
    c.box(14, D - 6, 51, D - 3, GN.w4);
    for (let x = -53; x < 50; x += 4) c.box(x, D - 6, x + 1, D - 3, x > 12 ? GN.weaveDeep : GN.weave);
    // The balcony's bracket at the right end, and the left end's.
    c.poly([[50, D - 3], [50, D - 16], [80, D - 3]], GN.dark);
    c.poly([[50, D - 5], [50, D - 12], [73, D - 3], [68, D - 3]], GN.w4);
    c.poly([[-54, D - 3], [-54, D - 11], [-63, D - 3]], GN.dark);
    // The deck: its planks' edge, lit on top.
    c.box(-65 + 1, D - 4, 83 + 1, D - 1, GN.key);
    c.box(-65, D - 3, 83, D, GN.deck);
    c.box(-65, D - 1, 83, D, GN.plank);
    for (let x = -60; x < 82; x += 9) c.box(x, D - 3, x + 1, D - 1, GN.dark);
    // The cabin: woven walls toned across, the eave's shadow, a round-topped door, a window with a box of flowers.
    wall(c, CAB.x0, D, CAB.x1, CAB.top, [], wtone, wink);
    for (const [x0, x1, y] of [[-15, 11, D + 3], [-13, 11, D + 7], [-15, -11, D + 13], [7, 11, D + 13], [-15, -11, D + 19], [7, 11, D + 19], [-15, 11, D + 26]]) {
      for (let x = x0; x < x1; x += 7) c.box(x, y, Math.min(x1, x + 4), y + 1, x > 2 ? GN.weaveDeep : GN.weave);
    }
    c.box(CAB.x0, CAB.top - 3, CAB.x1, CAB.top, GN.dark);
    c.box(CAB.x1 - 1, D, CAB.x1, CAB.top, GN.dark);
    door(c, 14, 38, D, D + 21, {frame: GN.frame, leaf: GN.leaf, leafDark: GN.leafDark, glass: GN.glass, brass: GN.brass}, {arch: 6, pane: true, handle: "left"});
    const WIN = {x0: -8, y0: D + 12, x1: 4, y1: D + 24};
    c.box(WIN.x0, WIN.y0, WIN.x1, WIN.y1, GN.glass);
    c.poly([[WIN.x0 + 1, WIN.y0 + 2], [WIN.x0 + 4, WIN.y0 + 2], [WIN.x0 + 9, WIN.y1 - 2], [WIN.x0 + 6, WIN.y1 - 2]], GN.glassLit);
    windowFrame(c, WIN.x0, WIN.y0, WIN.x1, WIN.y1, {frame: GN.frame, frameShade: GN.frameShade}, {bars: [1, 1]});
    c.box(WIN.x0 - 3, WIN.y0 - 6, WIN.x1 + 3, WIN.y0 - 2, GN.deck);
    c.box(WIN.x0 - 3, WIN.y0 - 3, WIN.x1 + 3, WIN.y0 - 2, GN.plank);
    for (const [dx, b] of [[-1, 1], [3, 0], [7, 1], [11, 0]]) {
      c.box(WIN.x0 + dx, WIN.y0 - 2, WIN.x0 + dx + 3, WIN.y0, GN.leafy);
      if (b) c.box(WIN.x0 + dx + 1, WIN.y0, WIN.x0 + dx + 2, WIN.y0 + 1, GN.bloom);
    }
    // The roof: a wagon's arched top, toned across, with its ribs and an eave.
    const RM = 14, arc = [];
    for (let k = 0; k <= 18; k++) {
      const a = Math.PI * k / 18;
      arc.push([RM - 36 * Math.cos(a), CAB.top + 13 * Math.pow(Math.sin(a), 0.8)]);
    }
    c.poly(shift(arc, 1.5, -1.5), GN.key);
    toned(c, arc, 0, RM - 36, RM + 36, (x) => clampi(Math.round(4 * smooth(-16, 48, x)), 0, 4), (q) => GN["r" + q]);
    for (const x of [-4, 14, 32]) c.box(x, CAB.top + 1, x + 1, CAB.top + 13 * Math.pow(Math.sin(Math.acos((RM - x) / 36)), 0.8) - 1, GN.r4);
    c.box(RM - 37, CAB.top - 1, RM + 37, CAB.top + 1, GN.dark);
    c.box(RM - 37, CAB.top, RM + 37, CAB.top + 1, GN.plank);
    // The stovepipe through the roof's right side.
    c.box(33, CAB.top + 8, 37, D + 55, GN.iron);
    c.box(33, CAB.top + 8, 34.5, D + 55, GN.ironLit);
    c.box(32, CAB.top + 7, 38, CAB.top + 9, GN.iron);
    c.box(31, D + 55, 39, D + 57, GN.iron);
  }
  // What hangs under it: the rope ladder from the balcony's end, sandbags, and the anchor on its line.
  const under = part("under", "gon", -56, D - 80, 84, D - 2, CX);
  {
    const c = under.c;
    for (const x of [70, 78]) c.box(x, D - 50, x + 1, D - 3, GN.rope);
    for (let y = D - 8; y > D - 50; y -= 5) {
      c.box(69, y, 80, y + 2, GN.deck);
      c.box(69, y + 1, 80, y + 2, GN.plank);
    }
    // Sandbags on cords from the hull's rim, hanging under it: a tied neck and a sack that bulges at its foot.
    for (const [x, len] of [[-46, 28], [15, 36], [40, 30]]) {
      const y = D - len;
      c.box(x, y, x + 1, D - 5, GN.rope);
      const sack = [[x - 1, y], [x + 2, y], [x + 4.5, y - 4], [x + 5, y - 9], [x + 2.5, y - 12], [x - 1.5, y - 12], [x - 4, y - 9], [x - 3.5, y - 4]];
      c.poly(shift(sack, 1.5, -1), GN.key);
      c.poly(sack, GN.sack);
      c.poly(clipPolygon(sack, 0, x + 1.5, 1), GN.sackShade);
      c.box(x - 2, y - 1, x + 3, y + 1, GN.rope);
      c.poly([[x - 2, y + 1], [x + 0.5, y + 1], [x - 0.5, y + 3.5]], GN.sack);
    }
    const AX = -20, AY = D - 76;                        // the anchor's crown
    c.box(AX, AY + 28, AX + 1, D - 22, GN.rope);
    c.box(AX - 2, AY + 24, AX + 3, AY + 28, GN.iron);
    c.box(AX - 0.5, AY + 25, AX + 1.5, AY + 27, GN.rope);
    c.box(AX - 0.5, AY + 3, AX + 1.5, AY + 24, GN.iron);
    c.box(AX - 0.5, AY + 3, AX + 0.5, AY + 24, GN.ironLit);
    c.box(AX - 6, AY + 19, AX + 7, AY + 21, GN.iron);
    c.box(AX - 6, AY + 20, AX + 7, AY + 21, GN.ironLit);
    const outer = [], inner = [];
    for (let k = 0; k <= 12; k++) {
      const a = Math.PI * (1.08 + 0.84 * k / 12);
      outer.push([AX + 0.5 + 11 * Math.cos(a), AY + 9 + 9.5 * Math.sin(a)]);
      inner.push([AX + 0.5 + 8 * Math.cos(a), AY + 9.5 + 6 * Math.sin(a)]);
    }
    c.poly([...outer, ...inner.reverse()], GN.iron);
    c.poly([[AX - 13, AY + 5], [AX - 7, AY + 8], [AX - 11.5, AY + 12.5]], GN.iron);
    c.poly([[AX + 14, AY + 5], [AX + 8, AY + 8], [AX + 12.5, AY + 12.5]], GN.iron);
  }
  // The deck's railing, 6 tall, over him.
  const RAILH = cozy.reach.teaRail;
  const rail = part("rail", "gon", -66, D, 84, D + RAILH + 2, CX);
  {
    const c = rail.c;
    for (let x = -64; x <= 80; x += 4) c.box(x, D, x + 1, D + RAILH - 1, x < 0 ? GN.w1 : GN.w3);
    c.box(-65, D + RAILH - 1, 83, D + RAILH, GN.plank);
    c.box(-65, D, -63, D + RAILH, GN.w1);
    c.box(81, D, 83, D + RAILH, GN.w3);
  }

  // The pennants on the two outer ropes, three a rope, each a few drawings of its fluttering.
  const pennants = (name, sgn, frames) => {
    const W = 28, H = 46, xa = sgn < 0 ? -62 : 44, ya = 92;
    t.flipbook(name, "flag", W, H, frames, (k, f) => {
      const c = canvas(f, -xa, ya + H, W, H);
      for (let j = 0; j < 3; j++) {
        const y = 101 + 13 * j, x0 = Math.round(sgn * (46.5 + 19.5 * (y - HOOP - 3) / (169 - HOOP - 3))) + 1;
        const ph = 2 * Math.PI * (k / frames + j * 0.37 + (sgn > 0 ? 0.2 : 0));
        const w1 = Math.round(1.2 * Math.sin(ph - 0.9)), w2 = Math.round(2.2 * Math.sin(ph - 1.9));
        const q = (j + (sgn > 0 ? 1 : 0)) % 3;
        c.poly([[x0, y + 4], [x0 + 5, y + 3 + w1], [x0 + 12, y + 0.5 + w2], [x0 + 5, y - 2 + w1], [x0, y - 3]], FL["f" + q]);
        c.poly([[x0 + 5, y + 3 + w1], [x0 + 12, y + 0.5 + w2], [x0 + 5, y - 2 + w1]], FL["s" + q]);
      }
    }, {fps: 8});
    return {id: name, sprite: name, anchor: {x: -(CX + xa), y: ya + H, fromRight: true}};
  };
  const flags = [pennants("flagsL", -1, 12), pennants("flagsR", 1, 14)];

  // ---- places, the routine, the alarm ----
  const at0 = (x, y) => ({x: Math.round(-(CX + x)), y, fromRight: true});
  t.place("rail", at0(53, D));
  t.place("lamp", at0(LX - 12, D));
  t.place("pipe", at0(35, D + 59));
  t.place("pane", at0(-2, D + 18));
  t.path("rail", "lamp", "walk");
  t.routine([{name: "idle", when: "always", place: "rail", pose: "cup", facingRight: true}]);
  t.alarm({place: "lamp", pose: "lantern", beamLayer: "beam"});

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "behind", kind: "eventsBehind", cadence: 1});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "back", kind: "plates", cadence: 0, items: back});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: lamp.beam});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [lamp.glassItem, env.item(), cone.item(), rig.item(), gon.item(), under.item()]});
  t.layer({name: "lights", kind: "lights", cadence: 6, params: {fade: 4, lights: [{at: "pane", color: "#ff9938", radius: 11, strength: 0.4, when: ["dark"]}]}});
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "pipe", size: 7, strength: 0.7}});
  t.layer({name: "flags", kind: "sprites", cadence: 3, items: flags});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: [rail.item()]});
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false}});
  return t.doc();
}

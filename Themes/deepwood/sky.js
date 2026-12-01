// Deepwood's sky and its inks. The sky is Mossa: a teal that goes green-gold at the horizon in the morning and the
// evening. The palettes' inks are named here for every part of the theme; skyParts makes them, and the parts read them
// from ctx.I.

const SKY_STOPS = [
  {elevation: -90, top: "#030c0c", middle: "#06171a", horizon: "#0c2a2a"}, {elevation: -18, top: "#04100f", middle: "#091f20", horizon: "#113634"},
  {elevation: -12, top: "#081c1c", middle: "#143636", horizon: "#2a5750"}, {elevation: -6, top: "#10343c", middle: "#32605c", horizon: "#9c8a6a"},
  {elevation: -3, top: "#1a4650", middle: "#5c8272", horizon: "#dfa56a"}, {elevation: 0, top: "#245c62", middle: "#93a888", horizon: "#f6c070"},
  {elevation: 3, top: "#2f747a", middle: "#bcc79a", horizon: "#fedc8c"}, {elevation: 8, top: "#3a8a8e", middle: "#a6d0b4", horizon: "#f6ecb8"},
  {elevation: 15, top: "#3d8f9c", middle: "#84c2b4", horizon: "#e2ecc0"}, {elevation: 30, top: "#3a8ba0", middle: "#72b8b4", horizon: "#d6e8c0"},
  {elevation: 90, top: "#3687a2", middle: "#68b0b4", horizon: "#cfe4c0"}
];
const sky = makeSky(SKY_STOPS, 1.35);

function skyParts(t, ctx) {
  const {ink, key, mist, mix, scale, tone, nightInk} = ctx.sky;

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
  // The deer among the far trunks (forest.js, DEER): a warm brown hazed nearly as far as the second rank, and a darker
  // one for its far legs.
  farDefs.push(["mist", fog], ["ray", mist(0.6, 0.75)], ["deer", hazed([0.36, 0.27, 0.26], 0.56)], ["deerDark", hazed([0.30, 0.21, 0.21], 0.50)]);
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

  // One ground ink and one crest ink per mound line of forest.js (MOUNDS, LINE_Y there).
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
    ["paleCap", (e) => sky.mix(ink([0.82, 0.90, 0.78], 0.6, 0.03)(e), [0.50, 0.92, 0.80], sky.night(e))],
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
    // The wood basket's withies by the root door (wood.js).
    ["wicker", ink([0.72, 0.58, 0.34], 0.6, 0.04)], ["wickerLit", ink([0.90, 0.80, 0.54], 0.6, 0.04)], ["wickerShade", ink([0.46, 0.34, 0.24], 0.6, 0.04)],
    // The stove's smoke while the conversation compacts (wood.js). It keeps a little light at night, as the engine's
    // does, a grey-blue over the night sky.
    ["smoke", (e) => sky.mix(ink([0.80, 0.80, 0.78], 0.56, 0.2)(e), [0.42, 0.43, 0.54], sky.night(e))],
    ["smokeShade", (e) => sky.mix(ink([0.56, 0.57, 0.60], 0.56, 0.2)(e), [0.27, 0.28, 0.37], sky.night(e))],
  ];
  const Hm = inkSet(t, sky, "home", homeDefs);
  // The evening's and the night's own inks. The weak light at home is a warm amber that the night does not dim, well
  // under the alarm's orange; the pale caps and the flies keep their light too.
  const N = inkSet(t, sky, "night", [
    ["warm", (e) => [0.80, 0.55, 0.24]], ["warmCore", (e) => [0.96, 0.78, 0.44]],
    ["frame", ink([0.30, 0.20, 0.21], 0.55, 0.03)], ["pale", ink([0.93, 0.84, 0.62], 0.55, 0.03)],
    ["cloth", ink([0.24, 0.50, 0.70], 0.55, 0.03)], ["clothLit", ink([0.93, 0.88, 0.74], 0.55, 0.03)],
    ["paleCap", (e) => sky.mix(ink([0.82, 0.90, 0.78], 0.6, 0.03)(e), [0.50, 0.92, 0.80], sky.night(e))],
    ["fly", (e) => [0.92, 1.0, 0.56]], ["flyDim", (e) => [0.46, 0.60, 0.28]], ["paleDim", (e) => [0.20, 0.52, 0.47]],
    ["eye", (e) => sky.mix(ink([0.95, 0.80, 0.30], 0.5, 0.03)(e), [0.98, 0.86, 0.36], sky.night(e))],
    ["owl", ink([0.62, 0.50, 0.40], 0.5, 0.03)], ["owlDark", ink([0.30, 0.22, 0.24], 0.5, 0.03)],
    ["hole", ink([0.15, 0.10, 0.13], 0.5, 0.03)], ["lip", ink([0.62, 0.45, 0.37], 0.5, 0.03)],
    ["sq", ink([0.84, 0.42, 0.14], 0.4, 0.03)], ["sqDark", ink([0.34, 0.15, 0.10], 0.4, 0.03)],
    ["sqLit", ink([0.96, 0.84, 0.64], 0.4, 0.03)], ["sqTail", ink([0.62, 0.28, 0.12], 0.4, 0.03)],
    // The stove's glow in the two small panes while the conversation compacts (night.js), warmer than the evening's
    // amber, by day and by night alike.
    ["ember", (e) => [0.70, 0.30, 0.12]], ["emberCore", (e) => [1.0, 0.64, 0.26]],
  ]);

  ctx.I = {F, T, Gr, Hm, N, near, midI, bark};
}

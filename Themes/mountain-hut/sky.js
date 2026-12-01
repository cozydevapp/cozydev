// Mountain Hut's sky and its inks. The palettes' inks are named here for every part of the theme; skyParts makes them,
// and the parts read them from ctx.I.

const SKY_STOPS = [
  {elevation: -90, top: "#03060f", middle: "#071226", horizon: "#0e2638"},
  {elevation: -18, top: "#040818", middle: "#0a1834", horizon: "#143450"},
  {elevation: -12, top: "#0a1238", middle: "#1c2a5c", horizon: "#3a4c7c"},
  {elevation: -6, top: "#14285e", middle: "#4c4488", horizon: "#b06c90"},
  {elevation: -3, top: "#1c3878", middle: "#8c5e98", horizon: "#f6a890"},
  {elevation: 0, top: "#24468c", middle: "#c07aa0", horizon: "#ffd0a0"},
  {elevation: 3, top: "#2c5aa4", middle: "#d8a4aa", horizon: "#ffe2b4"},
  {elevation: 8, top: "#346cb0", middle: "#aecce0", horizon: "#f4f0da"},
  {elevation: 15, top: "#3068b2", middle: "#90bede", horizon: "#e2f0ea"},
  {elevation: 30, top: "#2c64b2", middle: "#82b6dc", horizon: "#dcefec"},
  {elevation: 90, top: "#2a60b0", middle: "#7ab0da", horizon: "#d8eeec"},
];
const sky = makeSky(SKY_STOPS, 1.35);

// The rows where the snow's depths meet (the crests of the third, fifth and seventh drift), and the depth a row lies
// in: the snow's inks, the ski track's and the prints' come in four depths.
const DEPTH_ROWS = [-52, -128, -232];
const depthOf = (y) => (y > DEPTH_ROWS[0] ? 0 : y > DEPTH_ROWS[1] ? 1 : y > DEPTH_ROWS[2] ? 2 : 3);

function skyParts(t, ctx) {
  const {ink, key, mix, scale, tone, pale} = ctx.sky;
  const HORIZON_ROW = 1 - ctx.HORIZON;

  // Snow is the lightest thing a theme can draw, and at night it would glow with `ink` alone. So every ink here is
  // the kit's `pale`: `ink` by day, and from sunset down it turns into the night sky that stands beside it at `v`,
  // times a lift. The snow is lifted over the sky (1.6 at night: moonlit, and R2 warns for it by name), the far
  // peaks a little less through their haze, and what stands on the snow (rock, timber, his things) is held under
  // the sky, so the hut is a dark shape with a pale roof on a pale field: three darknesses, not one.
  // The snow's lift grows with the night, from 1.2 in the hour after sunset: the sky is still light then, and 1.6
  // times it is a field that glows violet.
  const snowy = (c, v, haze) => {
    const dusk = pale(c, v, haze, 1.2), night = pale(c, v, haze, 1.6);
    return (e) => mix(dusk(e), night(e), sky.night(e));
  };
  const dim = (c, v, haze, lift) => pale(c, v, haze, lift === undefined ? 0.9 : lift);
  // The reds (door, sledge, crosses) are the low sun's own hue and stay as they are under it. The skis at the gable
  // are in his own colours, which follow his palette, not the sky (things.js).

  // The far peaks: three ranks, each with a palette of its own. Twelve steps from the tops down into the mist, for
  // the sunlit snow and for the shade.
  const TONES = 12;
  const SNOW = [0.95, 0.96, 1.0], SHADE = [0.50, 0.60, 0.86];
  const RANK_HAZE = [0.64, 0.54, 0.44], SHADE_HAZE = [0.86, 0.78, 0.68];
  // Each rank's top, foot and curve, as massif tones it. The feet stand near the horizon row, the one row whose sky
  // is the same in every window: lower down, a foot that is the sky's colour at 600 points' height is not at 982.
  const RANK_SPAN = [[172, -6, 1.15], [104, -16, 1.2], [62, -26, 1.3]];
  const rankInks = [];
  for (let r = 0; r < 3; r++) {
    const [top, foot, curve] = RANK_SPAN[r];
    const defs = [];
    for (let k = 0; k <= TONES; k++) {
      const f = Math.pow(k / TONES, 0.85);
      // The row this tone lies on, and the sky that stands behind that row: what the peak fades into there.
      const y = top - (top - foot) * Math.pow(k / TONES, 1 / curve);
      const fog = (e) => sky.at(e, HORIZON_ROW - y / 760);
      // The row's own height in a window 600 tall: the night sky the peak is lifted from there.
      const lit = snowy(SNOW, HORIZON_ROW - y / 600, RANK_HAZE[r]), shade = snowy(SHADE, HORIZON_ROW - y / 600, SHADE_HAZE[r]);
      defs.push(["l" + k, (e) => mix(lit(e), fog(e), f)]);
      defs.push(["s" + k, (e) => mix(shade(e), fog(e), f)]);
    }
    const P = inkSet(t, sky, "far" + r, defs);
    rankInks.push({lit: Array.from({length: TONES + 1}, (_, k) => P["l" + k]), shade: Array.from({length: TONES + 1}, (_, k) => P["s" + k])});
  }

  // The snowfield: five tones from the sunlit crest to the blue hollow, in four depths from the shelf to the near
  // snow, the far ones a little hazed.
  const SNOW_TONES = [[1.1, 1.1, 1.12], [0.96, 0.98, 1.05], [0.80, 0.87, 1.0], [0.62, 0.72, 0.93], [0.50, 0.61, 0.88]];
  const DEPTH_HAZE = [0.2, 0.12, 0.06, 0.02], DEPTH_V = [0.64, 0.69, 0.77, 0.86];
  const snowDefs = [];
  for (let g = 0; g < 4; g++) for (let k = 0; k < 5; k++) snowDefs.push(["g" + g + "t" + k, snowy(SNOW_TONES[k], DEPTH_V[g], DEPTH_HAZE[g])]);
  // The ski track and the prints, an ink for each depth: by day one colour all the way down (as it was drawn), and
  // from sunset the night sky at the depth's own height, so that a groove is a little darker than the moonlit snow
  // it lies in at the shelf as well as near the eye.
  const groove = (c, v) => {
    const day = snowy(c, 0.8, 0.04), night = snowy(c, v, 0.04);
    return (e) => (e > 1 ? day(e) : night(e));
  };
  for (let g = 0; g < 4; g++) snowDefs.push(["track" + g, groove([0.58, 0.69, 0.92], DEPTH_V[g])], ["print" + g, groove([0.60, 0.70, 0.92], DEPTH_V[g])]);
  const Sn = inkSet(t, sky, "snow", snowDefs);

  // The rock and what stands in the snow.
  const ROCK = [[0.74, 0.70, 0.70], [0.27, 0.27, 0.42]];
  const rockDefs = [];
  for (let q = 0; q < 8; q++) rockDefs.push(["k" + q, dim(mixc(ROCK[0], ROCK[1], q / 7), 0.62, 0.04)]);
  rockDefs.push(
    ["crack", dim([0.20, 0.19, 0.33], 0.62, 0.03)], ["ledge", dim([0.84, 0.80, 0.78], 0.62, 0.04)],
    ["lichen", dim([0.78, 0.72, 0.30], 0.62, 0.03)], ["lichenRed", dim([0.76, 0.42, 0.26], 0.62, 0.03)],
    ["snow", snowy([0.96, 0.98, 1.05], 0.62, 0.03)], ["snowLit", snowy([1.08, 1.08, 1.1], 0.62, 0.03)], ["snowShade", snowy([0.62, 0.72, 0.93], 0.62, 0.03)],
    ["snowDeep", snowy([0.50, 0.61, 0.88], 0.62, 0.03)],
    ["grass", dim([0.80, 0.66, 0.34], 0.62, 0.03)], ["grassDark", dim([0.52, 0.40, 0.28], 0.62, 0.03)],
    ["twig", dim([0.34, 0.24, 0.26], 0.62, 0.03)],
    ["pole", dim([0.62, 0.46, 0.32], 0.62, 0.03)], ["poleShade", dim([0.36, 0.26, 0.26], 0.62, 0.03)],
    ["red", dim([0.80, 0.20, 0.18], 0.62, 0.03)], ["redLit", dim([0.94, 0.34, 0.24], 0.62, 0.03)],
    ["sled", dim([0.82, 0.24, 0.18], 0.62, 0.03)], ["sledShade", dim([0.50, 0.16, 0.18], 0.62, 0.03)],
    ["rope", dim([0.40, 0.32, 0.30], 0.62, 0.03)],
    // The bare patch's ground: dry heath and the earth between it.
    ["earth", dim([0.40, 0.32, 0.30], 0.62, 0.03)], ["heath", dim([0.58, 0.38, 0.32], 0.62, 0.03)],
    ["key", key(0.58)],
  );
  const K = inkSet(t, sky, "rock", rockDefs);
  // The tor behind the hut: the same rock, a step further off.
  const torDefs = [];
  for (let q = 0; q < 8; q++) torDefs.push(["k" + q, dim(mixc(ROCK[0], ROCK[1], q / 7), 0.3, 0.16)]);
  torDefs.push(
    ["crack", dim([0.22, 0.21, 0.36], 0.3, 0.14)], ["ledge", dim([0.84, 0.80, 0.78], 0.3, 0.16)],
    ["snow", snowy([0.90, 0.93, 1.0], 0.3, 0.12)], ["snowLit", snowy([1.08, 1.08, 1.1], 0.3, 0.12)], ["snowShade", snowy([0.62, 0.72, 0.93], 0.3, 0.12)],
    ["lichen", dim([0.76, 0.70, 0.32], 0.3, 0.14)],
    ["key", key(0.3)],
    // The raven on the crag's ledge: black by day, and the kit's plain `ink`, so that the night takes it.
    ["raven", ink([0.07, 0.07, 0.12], 0.47, 0.02)], ["ravenLit", ink([0.27, 0.28, 0.40], 0.47, 0.02)],
  );
  const T = inkSet(t, sky, "tor", torDefs);

  // The hut: tarred timber toned from lit to shade, a red door, white frames, the stone it stands on.
  const TAR = [[0.60, 0.38, 0.26], [0.25, 0.15, 0.20]];
  const WHITE = [0.95, 0.94, 0.90];
  const hutDefs = [];
  for (let q = 0; q < 8; q++) hutDefs.push(["w" + q, dim(mixc(TAR[0], TAR[1], q / 7), 0.58, 0.03)]);
  hutDefs.push(
    ["seam", dim([0.19, 0.11, 0.18], 0.58, 0.03)],
    ["white", snowy(WHITE, 0.58, 0.03)], ["whiteShade", snowy([0.66, 0.70, 0.82], 0.58, 0.03)],
    ["door", dim([0.76, 0.22, 0.18], 0.58, 0.03)], ["doorDark", dim([0.50, 0.14, 0.17], 0.58, 0.03)],
    ["glass", (e) => scale(tone(INK.indigo, e), 0.5 * sky.dark(e))], ["glassLit", (e) => scale(tone(mixc(INK.indigo, INK.blue, 0.4), e), 0.72 * sky.dark(e))],
    ["brass", dim([0.96, 0.70, 0.20], 0.58, 0.03)],
    ["stone", dim([0.60, 0.59, 0.61], 0.58, 0.03)], ["stoneB", dim([0.52, 0.51, 0.57], 0.58, 0.03)], ["stoneC", dim([0.43, 0.43, 0.52], 0.58, 0.03)],
    ["stoneShade", dim([0.34, 0.34, 0.46], 0.58, 0.03)], ["stoneLit", dim([0.78, 0.76, 0.74], 0.58, 0.03)], ["joint", dim([0.26, 0.26, 0.38], 0.58, 0.03)],
    ["wood", dim([0.74, 0.56, 0.38], 0.58, 0.03)], ["woodLit", dim([0.90, 0.74, 0.50], 0.58, 0.03)], ["woodShade", dim([0.42, 0.29, 0.27], 0.58, 0.03)],
    ["snow", snowy([0.96, 0.98, 1.05], 0.58, 0.03)], ["snowLit", snowy([1.08, 1.08, 1.1], 0.58, 0.03)], ["snowShade", snowy([0.62, 0.72, 0.93], 0.58, 0.03)],
    ["key", key(0.56)],
  );
  const H = inkSet(t, sky, "hut", hutDefs);
  // The roof: the snow lying on it, toned from its lit end to its shade, the boards under it, the chimney.
  const roofDefs = [];
  for (let q = 0; q < 6; q++) roofDefs.push(["s" + q, snowy(mixc([1.08, 1.08, 1.1], [0.60, 0.70, 0.93], q / 5), 0.5, 0.03)]);
  roofDefs.push(
    ["lip", snowy([0.48, 0.58, 0.86], 0.5, 0.03)], ["timber", dim([0.22, 0.14, 0.19], 0.5, 0.03)], ["board", dim([0.44, 0.29, 0.26], 0.5, 0.03)],
    ["stone", dim([0.60, 0.58, 0.60], 0.5, 0.03)], ["stoneShade", dim([0.35, 0.34, 0.46], 0.5, 0.03)], ["stoneLit", dim([0.80, 0.77, 0.74], 0.5, 0.03)],
    ["ice", snowy([0.78, 0.88, 0.98], 0.5, 0.03)],
    ["key", key(0.5)],
  );
  const R = inkSet(t, sky, "roof", roofDefs);

  // The snow's own ink makers, for what lies on the snow and comes and goes with him (slope.js, snowParts).
  ctx.I = {rankInks, Sn, K, T, H, R, snowy, groove, DEPTH_V};
}

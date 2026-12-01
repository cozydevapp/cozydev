// Lighthouse's sky, and the inks everything else is printed in.
// (Lighthouse is cozydev's port of solar-clawd's theme fyr: where these sources say fyr, as beside a .ts file, they
// mean solar-clawd's.)
//
// The sky is the engine's, drawn from solar-clawd's stops (hooks/sky.ts:105-117, the engine's defaults too),
// so the doc carries them and the inks below are worked out against the same sky. Lighthouse prints its lighthouse
// in a few flat inks that take some of the sky's colour as they stand far off, and the night's dark
// (sea.ts:172-200). A palette holds a colour at a set of sun elevations and the engine blends between them,
// so here each ink is computed at those elevations the way solar-clawd's shader computes it every pixel:
// the colour dimmed by the sky's k and pushed from its grey (tone, common.ts:202), darkened by 1 − 0.6 × the
// night (common.ts:195, :332), with the sky behind it folded in by fyr's haze. The evening's pink and the
// sun's glow are left out of the sky behind; they move with the hour, not the elevation.

// solar-clawd's sky by the sun's elevation: top, middle and horizon.
const SKY_STOPS = [
  {elevation: -90, top: "#05070f", middle: "#0a0f22", horizon: "#111a36"},
  {elevation: -18, top: "#070b1c", middle: "#0f1733", horizon: "#1a2550"},
  {elevation: -12, top: "#0c1430", middle: "#1d2552", horizon: "#3a3772"},
  {elevation: -6, top: "#16205a", middle: "#433f86", horizon: "#9b5b8e"},
  {elevation: -3, top: "#223276", middle: "#6d4f95", horizon: "#d9708a"},
  {elevation: 0, top: "#2f4a92", middle: "#9a6aa6", horizon: "#f59a78"},
  {elevation: 3, top: "#3b66b0", middle: "#c48fb0", horizon: "#ffbf86"},
  {elevation: 8, top: "#3f7cc8", middle: "#8fb5e0", horizon: "#f7d6b4"},
  {elevation: 15, top: "#4973ce", middle: "#6184d4", horizon: "#b4b5db"},
  {elevation: 30, top: "#436fcf", middle: "#537dd4", horizon: "#acb3e1"},
  {elevation: 90, top: "#3e6ace", middle: "#4c77d3", horizon: "#a7afe1"},
];

// The elevations every Lighthouse palette has a stop at: closer together through the twilight, where the night's dark
// comes in (between −5° and −13°) and the sky changes fastest, and the deepest night, where the sky is darkest.
const INK_ELEVATIONS = [-90, -18, -13, -9, -6, -5, -3, 0, 3, 8, 15, 30];

// solar-clawd's process inks and its paper (common.ts), as 0...1.
const INK = {
  indigo: [0.1804, 0.1922, 0.5725],
  blue: [0.0, 0.4706, 0.749],
  orange: [1.0, 0.4235, 0.1843],
  yellow: [1.0, 0.9098, 0.0],
  cream: [0.9608, 0.9373, 0.8784],
};

// The brightest the sky may get, and how far the toned sky is pushed from its grey (common.ts:65-67).
const SKY_LUMINANCE = 0.8;
const SATURATION = 1.35;

const sky = (function () {
  function rgb(hex) {
    const n = parseInt(hex.slice(1), 16);
    return [(n >> 16) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255];
  }
  function hex(c) {
    const byte = (v) => {
      const b = Math.max(0, Math.min(255, Math.round(v * 255)));
      return (b < 16 ? "0" : "") + b.toString(16);
    };
    return "#" + byte(c[0]) + byte(c[1]) + byte(c[2]);
  }
  const mix = (a, b, f) => a.map((v, i) => v + (b[i] - v) * f);
  const scale = (c, k) => c.map((v) => v * k);
  const luminance = (c) => 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
  const clamp01 = (v) => Math.max(0, Math.min(1, v));
  function vivid(c, k) {
    const g = luminance(c);
    return c.map((v) => clamp01(g + (v - g) * k));
  }
  function smoothstep(a, b, x) {
    const t = clamp01((x - a) / (b - a));
    return t * t * (3 - 2 * t);
  }

  // The stops at an elevation, linear between them (sky.ts:7-18).
  function stopsAt(e) {
    const s = SKY_STOPS;
    if (e <= s[0].elevation) return [rgb(s[0].top), rgb(s[0].middle), rgb(s[0].horizon)];
    for (let j = 1; j < s.length; j++) {
      if (e < s[j].elevation) {
        const f = (e - s[j - 1].elevation) / (s[j].elevation - s[j - 1].elevation);
        return ["top", "middle", "horizon"].map((key) => mix(rgb(s[j - 1][key]), rgb(s[j][key]), f));
      }
    }
    const last = s[s.length - 1];
    return [rgb(last.top), rgb(last.middle), rgb(last.horizon)];
  }

  // How much the sky is dimmed at an elevation, so its brightest stays under SKY_LUMINANCE (sky.ts:44-46).
  function k(e) {
    const [top, middle, horizon] = stopsAt(e);
    return Math.min(1, SKY_LUMINANCE / Math.max(luminance(top), luminance(middle), luminance(horizon), 0.001));
  }

  // The night's share, 0 by day to 1 from −13° (common.ts:195).
  const night = (e) => smoothstep(-5, -13, e);

  // A colour as solar-clawd prints it under the sky at e: dimmed by k and pushed from its grey.
  const tone = (c, e) => vivid(scale(c, k(e)), SATURATION);
  // Half dimmed, as the sun is, so small things stay visible (common.ts:210).
  const lift = (c, e) => mix(tone(c, e), c, 0.5);
  // One of the keeper's inks: lifted, and under the indigo plate at night (common.ts:347).
  const nightInk = (c, e) => mix(lift(c, e), scale(tone(INK.indigo, e), 0.55), 0.45 * night(e));
  // The night's dark over the lighthouse (sea.ts:173).
  const dark = (e) => 1 - 0.6 * night(e);

  // The sky at e, `v` of the way down the window from its top (0) to its bottom (1): top to middle over the
  // top 0.55, middle to horizon below, toned (Engine.h skyGradient, skyTone).
  function at(e, v) {
    const [top, middle, horizon] = stopsAt(e);
    const base = v < 0.55 ? mix(top, middle, v / 0.55) : mix(middle, horizon, (v - 0.55) / 0.45);
    return vivid(scale(base, k(e)), SATURATION);
  }

  // A palette's stops from a function of the elevation that gives its colours as 0...1 triples.
  function stops(colors) {
    return INK_ELEVATIONS.map((e) => [e, colors(e).map(hex)]);
  }

  return {rgb, hex, mix, scale, luminance, tone, lift, nightInk, dark, night, k, at, stops};
})();

// The engine's sky, sun, moon, stars, aurora and clouds, back to front, with solar-clawd's values. The moon lies
// over the clouds, as solar-clawd draws it [the owner, Checkpoint A]: a cloud passing it leaves its disc whole. The
// clouds move by fractions of a point and are drawn every tick, so they glide as solar-clawd's do [the owner,
// Checkpoint B; ruling R38].
function skyLayers(t) {
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  // The stars twinkle every tick, as solar-clawd's do in every frame [the owner, Checkpoint C: "väldigt hackigt"].
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "behind", kind: "eventsBehind", cadence: 1});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
}

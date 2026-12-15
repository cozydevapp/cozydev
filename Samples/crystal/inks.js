// The crystal's light: the stops, every ink in each light, the glow and every surface.
//
// Four lights: a blue night, a dawn and a dusk that are stops of their own sides, and a green day. The ground under the
// text is dark at every hour, so the text keeps its rim; the day is in the inks and in the sunbeams, not in a brighter
// ground. Each thing is drawn between inks far apart, so its tone is a weave of dots and not a wash.
const STOPS = [
  { elevation: -12, side: "both" },        // night
  { elevation: -2, side: "rising" },       // dawn
  { elevation: -2, side: "setting" },      // dusk
  { elevation: 10, side: "both" },         // day
];

// [night, dawn, dusk, day]
const INK = {
  under: ["#030406", "#06050a", "#07050a", "#050806"],
  // The air between the stems and its mist: two inks far apart.
  airDark: ["#04070c", "#0b0912", "#0c0710", "#142418"],
  airPale: ["#22364c", "#8c94c4", "#9a7280", "#e4e2a4"],
  // The gap's sky.
  skyDark: ["#0a1222", "#2a2244", "#2c1a34", "#5e92c4"],
  skyPale: ["#3a5078", "#f0aab0", "#f49a70", "#d4ecf4"],
  // The crowns, high up: needles against the air.
  canopyDark: ["#020407", "#050509", "#060408", "#05100a"],
  canopyPale: ["#284460", "#6a6e9a", "#7a5040", "#86ba56"],
  // The far stems in the mist, paler with distance.
  farDark: ["#060a10", "#110e18", "#120b13", "#0f1c14"],
  farPale: ["#2c4258", "#7c84b0", "#8a6470", "#a8c890"],
  // The bark, cold, and as the core's light takes it.
  barkDark: ["#020305", "#060508", "#070409", "#080b07"],
  barkMid: ["#243248", "#34283a", "#3a2432", "#4a4a34"],
  barkPale: ["#7e9cc2", "#b8c8f0", "#9a88b4", "#d4c08a"],
  // The dusk's low rim on the stems' other flank; in the other lights it is the bark's shade.
  barkRim: ["#05070b", "#08070b", "#f0904c", "#0a0d09"],
  // The stone, the moss on it and the floor.
  stoneDark: ["#040507", "#08070a", "#09060a", "#0b0d0b"],
  stoneMid: ["#2a3240", "#4a3e4e", "#4e3a44", "#5a5e54"],
  stonePale: ["#8696ae", "#c2a4b0", "#d29c90", "#c4c8b0"],
  mossDark: ["#030705", "#070908", "#090706", "#08140a"],
  mossMid: ["#1a382c", "#3a4232", "#463e2a", "#3c6e28"],
  mossPale: ["#5a8c6c", "#9aa276", "#b29c62", "#c8e070"],
  // Everything warm the core's light makes of what it reaches.
  litDark: ["#2a1206", "#2a1206", "#2a1206", "#2a1406"],
  litLow: ["#5a3420", "#5a3420", "#5a3420", "#6a4428"],
  // The stone as the core's light takes it: never darker than the stone it lies on, so no warm stain by day.
  stoneLitLow: ["#3c2c26", "#5a4444", "#5e4438", "#8c806a"],
  stoneLitMid: ["#80502e", "#8a5a40", "#8c563a", "#a8805c"],
  stoneLitPale: ["#c89a70", "#c8a084", "#cc9a78", "#d4b890"],
  litMid: ["#a0501a", "#a0501a", "#a0501a", "#a8561c"],
  litPale: ["#ffc274", "#ffc274", "#ffc274", "#ffc87c"],
  mossLitMid: ["#8a6a1c", "#8a6a1c", "#8a6a1c", "#8a701e"],
  mossLitPale: ["#c8b45c", "#c8b45c", "#c8b45c", "#d4c068"],
  // The crystal's facets and its heart (the druse's, Task 3).
  facetDark: ["#0a0816", "#120c1c", "#140a1a", "#1a1a28"],
  facetMid: ["#3a3462", "#5a4672", "#62406a", "#6a6a96"],
  facetPale: ["#9a92cc", "#d2a8d0", "#dca4c0", "#c8c8ec"],
  facetBright: ["#e8e4ff", "#fff0f6", "#ffe8e8", "#f4f4ff"],
  // The core: an ember at the crystal's root.
  coreDark: ["#2a0c04", "#2a0c04", "#2a0c04", "#2a0e04"],
  coreDeep: ["#a03a0c", "#a03a0c", "#a03a0c", "#a8400e"],
  coreHot: ["#ffb050", "#ffb050", "#ffb050", "#ffb458"],
  heart: ["#fff2d0", "#fff2d0", "#fff2d0", "#fff4d8"],
  // The question's flame and the urgency's red.
  flameDark: ["#c8400e", "#c8400e", "#c8400e", "#cc4410"],
  flame: ["#ff9430", "#ff9430", "#ff9430", "#ff9838"],
  flameHot: ["#fff0c0", "#fff0c0", "#fff0c0", "#fff4cc"],
  redDark: ["#a01006", "#a01006", "#a01006", "#a41208"],
  red: ["#ff3418", "#ff3418", "#ff3418", "#ff3a20"],
  redHot: ["#fff0c0", "#fff0c0", "#fff0c0", "#fff4cc"],
  // The frost (Task 6).
  frostDark: ["#1c2a3a", "#3a3448", "#3c2c3a", "#3a4a50"],
  frostPale: ["#cfe2f4", "#f4e4f0", "#f4dce4", "#eef6fa"],
};

// The man's inks as his engine gives them (ManPalette): night at -12, the twilight of dawn or dusk at -2, day at 10.
// The cap, the face and the body each a ramp shadow, base, highlight, as his sheet's three tones; the cap's stars, the
// brightest of them, and the eyes (and his mug, which his sheet draws in the eyes' ink).
const MAN_INK = {
  line: ["#0f1430", "#192047", "#192047", "#1d2550"],
  cap: [["#18214e", "#23306e", "#34438c"], ["#bfa2cd", "#e9a8c8", "#dab6d7"], ["#9c98de", "#b79ae0", "#b7ade8"],
    ["#5d93d8", "#86b8f2", "#b8d8fb"]],
  face: [["#090b1c", "#0f1230", "#1d2350"], ["#0d0f25", "#141836", "#232a57"], ["#0d0f25", "#141836", "#232a57"],
    ["#0e1128", "#161a38", "#262d5a"]],
  body: [["#28366c", "#34478c", "#4d62aa"], ["#354d91", "#4764b1", "#6a85cf"], ["#354d91", "#4764b1", "#6a85cf"],
    ["#3a56a0", "#4f6fc0", "#7593de"]],
  spot: ["#ffe866", "#fff0f6", "#ffd6ec", "#ffffff"],
  bright: ["#fff6b0", "#fff0f6", "#ffd6ec", "#ffffff"],
  eye: ["#ffe866", "#ffffff", "#ffffff", "#ffffff"],
};

function makeInks(g) {
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));
  const ink = {};
  ink.under = g.ink(INK.under);                        // ink 0: what lies under everything, and under the text
  for (const key of Object.keys(INK)) if (key !== "under") ink[key] = g.ink(INK[key]);
  ink.man = { line: g.ink(MAN_INK.line), spot: g.ink(MAN_INK.spot), bright: g.ink(MAN_INK.bright),
    eye: g.ink(MAN_INK.eye) };
  for (const part of ["cap", "face", "body"]) {
    ink.man[part] = [0, 1, 2].map((k) => g.ink(MAN_INK[part].map((stop) => stop[k])));
  }
  return ink;
}

// The core's light: a wide reach that climbs the stems and lies on the stone, and a near one for its halo.
function makeGlow(g) {
  g.glow({ wide: { reach: 64, gain: 10 }, near: { reach: 12, gain: 6 }, haze: 0.04 });
}

function makeSurfaces(g, ink) {
  const S = {};
  const warm = [ink.litDark, ink.litMid, ink.litPale];
  // The air and its mist, in a coarse Bayer weave between two inks far apart, a little warmed near the core.
  S.air = g.surface({ ramp: [ink.airDark, ink.airPale], grain: 0.5, threshold: "bayer", takes: 0.25,
    lit: [ink.litDark, ink.litMid] });
  S.sky = g.surface({ ramp: [ink.skyDark, ink.skyPale], grain: 0.5, threshold: "blue" });
  S.canopy = g.surface({ ramp: [ink.canopyDark, ink.canopyPale], grain: 0.5, threshold: "bayer" });
  S.far = g.surface({ ramp: [ink.farDark, ink.farPale], grain: 0.5, threshold: "bayer", takes: 0.4,
    lit: [ink.litDark, ink.litMid] });
  // The bark and the stone mostly in dots, warm where the core lights them; the stone's warm light no paler than an
  // amber grey, so its lit top is lit rock and not a lamp.
  S.bark = g.surface({ ramp: [ink.barkDark, ink.barkMid, ink.barkPale], dither: 0.7, grain: 0.5, threshold: "blue",
    takes: 1.3, lit: warm });
  S.rim = g.surface({ ramp: [ink.barkDark, ink.barkRim], grain: 0.5, threshold: "blue", takes: 1.8,
    lit: [ink.litDark, ink.litMid] });
  S.stone = g.surface({ ramp: [ink.stoneDark, ink.stoneMid, ink.stonePale], dither: 0.85, grain: 0.5, threshold: "blue",
    takes: 0.28, lit: [ink.stoneLitLow, ink.stoneLitMid, ink.stoneLitPale] });
  // The moss in dots, gold-green where the core lights it.
  S.moss = g.surface({ ramp: [ink.mossDark, ink.mossMid, ink.mossPale], grain: 0.5, threshold: "blue", takes: 0.6,
    lit: [ink.litLow, ink.mossLitMid, ink.mossLitPale] });
  S.facet = g.surface({ ramp: [ink.facetDark, ink.facetMid, ink.facetPale, ink.facetBright], dither: 0, takes: 1.5,
    gloss: { strength: 1, tightness: 16 } });
  S.heart = g.surface({ ramp: [ink.coreHot, ink.heart], dither: 0 });
  // The core, smooth and feeding the wide reach; its halo in dots feeding the near one.
  S.core = g.surface({ ramp: [ink.coreDark, ink.coreDeep, ink.coreHot, ink.heart], dither: 0,
    emits: { strength: 2, reach: "wide" } });
  S.coreNear = g.surface({ ramp: [ink.coreDark, ink.coreDeep, ink.coreHot], grain: 0.5, threshold: "blue",
    emits: { strength: 1.5, reach: "near" } });
  // The question's flame, and the urgency's, in dots of three inks like everything else.
  S.flame = g.surface({ ramp: [ink.flameDark, ink.flame, ink.flameHot], grain: 0.5, threshold: "blue",
    emits: { strength: 2, reach: "wide" } });
  S.flameNear = g.surface({ ramp: [ink.flameDark, ink.flame], grain: 0.5, threshold: "blue",
    emits: { strength: 4, reach: "near" } });
  S.urgent = g.surface({ ramp: [ink.red, ink.flame, ink.redHot], grain: 0.5, threshold: "blue",
    emits: { strength: 4, reach: "wide" } });
  S.spark = g.surface({ ramp: [ink.redDark, ink.red, ink.redHot], grain: 0.5, threshold: "blue",
    emits: { strength: 4, reach: "near" } });
  // The fire's light where it climbs the stems, in amber dots over the bark.
  S.climb = g.surface({ ramp: [ink.litDark, ink.litMid, ink.litPale], grain: 0.5, threshold: "blue" });
  S.frost = g.surface({ ramp: [ink.frostDark, ink.frostPale], grain: 0.5, threshold: "blue" });
  S.man = manSurfaces(g, ink);
  return S;
}

// The man in the scene's light, two ways (C9), chosen by the value `manLight`. `ramp`: smooth surfaces whose ramps run
// shadow, base, highlight and a warm highlight, so the core's light through `takes` lifts each of his inks up its ramp
// toward the warm one. `lit`: his three inks a part stepped in dots, and where the tone is mostly the core's light his
// inks give way to warm ones of the same weight. His stars, eyes and mug take no light: they are his own brightest.
// `tones` gives the tone that lays each of a part's own inks flat: shadow, base, highlight.
const MAN_LIGHT = cozy.value("manLight", "ramp");
function manSurfaces(g, ink) {
  const m = ink.man;
  const spot = g.surface({ ramp: [m.spot, m.bright, m.eye], dither: 0 });
  if (MAN_LIGHT === "ramp") {
    const part = (inks) => g.surface({ ramp: [...inks, ink.litPale], dither: 0, takes: 1.2 });
    return { line: g.surface({ ramp: [m.line, ink.litDark], dither: 0, takes: 0.6 }),
      cap: part(m.cap), face: part(m.face), body: part(m.body), spot, tones: [0, 1 / 3, 2 / 3] };
  }
  if (MAN_LIGHT !== "lit") throw new Error("manLight is ramp or lit, not " + MAN_LIGHT);
  const warm = [ink.litDark, ink.litMid, ink.litPale];
  const part = (inks, lit) => g.surface({ ramp: inks, grain: 0.5, threshold: "blue", takes: 1.2, lit });
  return { line: part([m.line, m.line], [ink.litDark, ink.litDark]),
    cap: part(m.cap, warm), face: part(m.face, [ink.coreDark, ink.litDark, ink.litLow]), body: part(m.body, warm), spot,
    tones: [0, 0.5, 1] };
}

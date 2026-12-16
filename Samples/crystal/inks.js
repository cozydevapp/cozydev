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
  // The gap's sky, and the moon's and the stars' white, which their lifts raise the sky's tone toward (sky.js).
  // By day the gap's sky is held to about half the brightness of an open one, so it lies quiet beside the text's lines,
  // and its two blues stand as far apart as the night's, so it is a faint weave of dots as the night's is and not a slab.
  skyDark: ["#0a1222", "#2a2244", "#2c1a34", "#264060"],
  skyPale: ["#3a5078", "#f0aab0", "#f49a70", "#7e9ab0"],
  skyBright: ["#f2f0e4", "#fff6ea", "#fff0e0", "#f6fbff"],
  // The crowns, high up: needles against the air.
  canopyDark: ["#020407", "#050509", "#060408", "#05100a"],
  canopyPale: ["#284460", "#6a6e9a", "#7a5040", "#86ba56"],
  // The far stems in the mist, paler with distance.
  farDark: ["#060a10", "#110e18", "#120b13", "#0f1c14"],
  farPale: ["#2c4258", "#7c84b0", "#8a6470", "#a8c890"],
  // The bark, cold, and as the core's light takes it. By night the mids of the bark, the stone and the moss are low,
  // so a new moon leaves the wood to the lantern; the moonlight's lift (sky.js) carries their lit faces up to the pales.
  barkDark: ["#020305", "#060508", "#070409", "#080b07"],
  barkMid: ["#18202e", "#34283a", "#3a2432", "#4a4a34"],
  barkPale: ["#7e9cc2", "#b8c8f0", "#9a88b4", "#d4c08a"],
  // The dusk's low rim on the stems' other flank; in the other lights it is the bark's shade.
  barkRim: ["#05070b", "#08070b", "#f0904c", "#0a0d09"],
  // The stone, the moss on it and the floor.
  stoneDark: ["#040507", "#08070a", "#09060a", "#0b0d0b"],
  stoneMid: ["#1c222c", "#4a3e4e", "#4e3a44", "#5a5e54"],
  stonePale: ["#8696ae", "#c2a4b0", "#d29c90", "#c4c8b0"],
  mossDark: ["#030705", "#070908", "#090706", "#08140a"],
  mossMid: ["#12261e", "#3a4232", "#463e2a", "#3c6e28"],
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
  // The lantern's glass and flame at rest.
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
  // The frost: its needles a pale cold white, warmed where they face the lantern, and the glint of one at its peak.
  frostWarm: ["#f0d2a8", "#f6dcc4", "#f8d4b4", "#fff0d8"],
  frostPale: ["#cfe2f4", "#f4e4f0", "#f4dce4", "#f2f8ff"],
  frostBright: ["#ffffff", "#ffffff", "#ffffff", "#ffffff"],
  // The new day's dots as the morning catches them: a pale cream gold, and by day a cool lavender that stands against
  // the sunbeams' yellow-green.
  dawnPale: ["#f4e2bc", "#ffe8cc", "#ffe2c4", "#8a80e0"],
};

// The man's inks, his engine's (ManPalette) made lighter so he reads on the dark floor at the window's size: night, the
// twilight of dawn, of dusk, and day. The hat stays his blue, lighter than his engine's navy; his face is skin, the
// brightest of him, so his dark eyes read in it; his coat a light oatmeal wool, warm against the wood's cold blues; each
// a ramp shadow, base, highlight. His line is dark, so his parts stay apart; his mug a pale cup, shade, body and rim.
// By day he is taken a little toward the wood's own day light, the bark's olive (`MAN_DAY`).
const MAN_INK = {
  line: ["#121424", "#1a1830", "#1c1628", "#1e2030"],
  cap: [["#2c3c7c", "#4862b4", "#7894e0"], ["#4a4a8c", "#6c6cbc", "#9c9ce4"], ["#4a3e7c", "#6e60ac", "#a28cda"],
    ["#3c5ca4", "#5c84d0", "#8cb2ee"]],
  face: [["#8a5a50", "#c48c74", "#e8b698"], ["#a06a64", "#d49c8a", "#f2c6ae"], ["#a0624e", "#d8946e", "#f4bc94"],
    ["#a87464", "#dca88e", "#f6d0b6"]],
  body: [["#5c4c3c", "#8e785c", "#b8a07c"], ["#6c5658", "#9c8282", "#caaea6"], ["#6c4c3c", "#a27a5a", "#d2a67e"],
    ["#6c5c42", "#a28c62", "#ceb68a"]],
  spot: ["#6e645c", "#8a7680", "#84685c", "#7e7464"],
  bright: ["#bcb2a2", "#d2bcc0", "#d6b4a0", "#cac0a8"],
  eye: ["#f2ead8", "#fff0f0", "#ffe8d6", "#f8f2e0"],
};
// By day his hat, coat and line go this share toward the bark's mid olive, and his mug this share toward its pale
// gold: still him, but in the light the stems stand in.
const MAN_DAY = { toward: "#4a4a34", share: 0.15, spots: "#d4c08a", spotShare: 0.15 };

// Two inks mixed in sRGB, a share of the way from a to b.
function mixHex(a, b, t) {
  const c = (h, k) => parseInt(h.slice(1 + 2 * k, 3 + 2 * k), 16);
  let out = "#";
  for (let k = 0; k < 3; k++) out += Math.round(mix(c(a, k), c(b, k), t)).toString(16).padStart(2, "0");
  return out;
}
// An ink of his as the fire's light takes it, step k of his four-ink ramp (0 his line, 1 shadow, 2 base, 3 highlight):
// a share of the way to the fire's own amber of that step, so his lit side is his colour warmed and never a lamp.
const MAN_WARM = [["#2a1206", 0.5], ["#5a3420", 0.6], ["#a0501a", 0.65], ["#ffc274", 0.7]];
function manLit(lights, k) {
  return lights.map((h) => mixHex(h, MAN_WARM[k][0], MAN_WARM[k][1]));
}
// His inks in the four lights, the day's taken toward the wood's (MAN_DAY).
function manInk(lights, spot) {
  const day = 3;                                        // [night, dawn, dusk, day]
  return lights.map((h, k) => k !== day ? h
    : mixHex(h, spot ? MAN_DAY.spots : MAN_DAY.toward, spot ? MAN_DAY.spotShare : MAN_DAY.share));
}

function makeInks(g) {
  g.stops(STOPS.map((s) => ({ elevation: s.elevation, side: s.side, light: "#ffffff" })));
  const ink = {};
  ink.under = g.ink(INK.under);                        // ink 0: what lies under everything, and under the text
  for (const key of Object.keys(INK)) if (key !== "under") ink[key] = g.ink(INK[key]);
  // His inks, and each as the fire's light takes it (`manLit`): warmed toward the fire's amber.
  const line = manInk(MAN_INK.line);
  ink.man = { line: g.ink(line), spot: g.ink(manInk(MAN_INK.spot, true)), bright: g.ink(manInk(MAN_INK.bright, true)),
    eye: g.ink(manInk(MAN_INK.eye, true)), lit: {} };
  ink.man.lit.line = g.ink(manLit(line, 0));
  for (const part of ["cap", "face", "body"]) {
    const inks = [0, 1, 2].map((k) => manInk(MAN_INK[part].map((stop) => stop[k])));
    ink.man[part] = inks.map((lights) => g.ink(lights));
    ink.man.lit[part] = inks.map((lights, k) => g.ink(manLit(lights, k + 1)));
  }
  ink.spirit = makeSpiritInks(g);                       // the spirits' inks (spirits.js), the proposal's own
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
  // The gap's sky in a blue scatter; the moon, the stars and the meteors are lifts over it, so its third ink is their
  // white and they need no surface of their own.
  S.sky = g.surface({ ramp: [ink.skyDark, ink.skyPale, ink.skyBright], grain: 0.5, threshold: "blue" });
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
  // The druse's facets, in the scene's ordered weave as the air and the crowns are, so each face's ramp from shadow to
  // light (druse.js, `faceRamp`) is a weave of dots between its inks and not a flat fill; glinting; they take the fire's
  // light from the side through `takes`, enough that the side toward the fire reads lit under the question, and the
  // urgency pales it without washing it white. No `lit`: the fire's warm dots would lie beside the cold.
  S.facet = g.surface({ ramp: [ink.facetDark, ink.facetMid, ink.facetPale, ink.facetBright], grain: 0.5, threshold: "bayer",
    takes: 1.8, gloss: { strength: 0.3, tightness: 16 } });
  // The druse's heart, the milky foot of its thick shafts, warm from the core under it: woven like the facets, a dark
  // amber in shade up to the core's hot gold where it faces the light.
  S.heart = g.surface({ ramp: [ink.litDark, ink.litMid, ink.coreHot], grain: 0.5, threshold: "bayer", takes: 0.6 });
  // The core, smooth and feeding the wide reach.
  S.core = g.surface({ ramp: [ink.coreDark, ink.coreDeep, ink.coreHot, ink.heart], dither: 0,
    emits: { strength: 2, reach: "wide" } });
  // The question's flame, and the urgency's, in dots of three inks like everything else.
  S.flame = g.surface({ ramp: [ink.flameDark, ink.flame, ink.flameHot], grain: 0.5, threshold: "blue",
    emits: { strength: 2, reach: "wide" } });
  S.flameNear = g.surface({ ramp: [ink.flameDark, ink.flame], grain: 0.5, threshold: "blue",
    emits: { strength: 4, reach: "near" } });
  S.urgent = g.surface({ ramp: [ink.red, ink.flame, ink.redHot], grain: 0.5, threshold: "blue",
    emits: { strength: 4, reach: "wide" } });
  S.spark = g.surface({ ramp: [ink.redDark, ink.red, ink.redHot], grain: 0.5, threshold: "blue",
    emits: { strength: 4, reach: "near" } });
  // The lantern's light where it climbs the stems and lies on the floor, in amber dots. The lantern hangs too high for
  // its glow to reach the floor, so the light it sheds there gives light again, as lit ground does: it is what lights
  // him where he stands under it.
  S.climb = g.surface({ ramp: [ink.litDark, ink.litMid, ink.litPale], grain: 0.5, threshold: "blue",
    emits: { strength: 1.5, reach: "wide" } });
  // The same light under the question: a surface of its own, since the wait's floor sinks the light of `S.climb`
  // (wood.js, the core's `emit` follow, which holds for a surface wherever it is drawn), and never the question's.
  S.flare = g.surface({ ramp: [ink.litDark, ink.litMid, ink.litPale], grain: 0.5, threshold: "blue",
    emits: { strength: 1.6, reach: "wide" } });
  // The lantern's pool on the floor under the urgency: the question's warm light turned toward red, its dots no paler
  // than a deep red, so the red lies on the ground round the lantern and never on the stems.
  S.alarm = g.surface({ ramp: [ink.litDark, ink.redDark, ink.red], grain: 0.5, threshold: "blue",
    emits: { strength: 4, reach: "wide" } });
  // The frost: tone 0.5 its cold white, toward 0 warmed by the lantern, 1 a glint (wait.js).
  S.frost = g.surface({ ramp: [ink.frostWarm, ink.frostPale, ink.frostBright], grain: 0.5, threshold: "blue" });
  // The new day's dots, smooth: the facets' lavender up to the morning's pale gold.
  S.dawn = g.surface({ ramp: [ink.facetMid, ink.facetPale, ink.dawnPale], dither: 0 });
  S.man = manSurfaces(g, ink);
  S.spirit = spiritSurfaces(g, ink, S.moss);
  return S;
}

// The man's surfaces, of the scene's kind: each part (cap, face, body) a ramp of four inks, his line under his three,
// stepped in fine blue dots as the bark and the stone are, so his side turned from the light sinks through dots of his
// shadow into his line, and where he faces it a tone lands on one ink and lies smooth (visit.js shades him). Each part
// has two: his side toward the fire takes its glow strongly and, where the tone is mostly the glow's, is drawn from his
// inks warmed (`lit`), as the stone's top is, more under the question; his other side takes a little of it, cold, as
// light coming round him. His mug is smooth and takes no light: its shade, its body and its rim read the same in every
// light.
const MAN_TAKES = { fire: 1.8, shade: 0.25 };
function manSurfaces(g, ink) {
  const m = ink.man;
  const surface = (ramp, lit) => g.surface(Object.assign({ ramp, dither: 1, grain: 0.5, threshold: "blue" },
    lit ? { takes: MAN_TAKES.fire, lit } : { takes: MAN_TAKES.shade }));
  const S = { line: surface([m.line, m.line]), lineFire: surface([m.line, m.line], [m.lit.line, m.lit.line]),
    spot: g.surface({ ramp: [m.spot, m.bright, m.eye], dither: 0 }) };
  for (const part of ["cap", "face", "body"]) {
    S[part] = surface([m.line].concat(m[part]));
    S[part + "Fire"] = surface([m.line].concat(m[part]), [m.lit.line].concat(m.lit[part]));
  }
  return S;
}

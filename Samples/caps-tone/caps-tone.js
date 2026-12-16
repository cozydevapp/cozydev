// The scene at the tone's caps: made for measuring what drawing in tone costs, not for looking at.
// Four tone loops in step 1 together lay GlyphCaps.toneCellsAFrame tone cells a frame (32 000 in density 1, d² times
// that in density d), each changing every tick, so the tone grid's pass lays every one of them anew each frame: one
// loop's cells sink into what lies under them, one lifts the tone under it, and one feeds the glow's near reach. Under
// them a still in step 2 covers the whole tone grid, so every pixel of the toned image reads a cell, a share of the
// glow's light lifting it through `takes` and `lit`. Over them one cloud in tone of GlyphCaps.charCloudPoints points
// (262 144) turns slowly about its axis, so every frame gathers every point it draws anew; its points follow `worked`
// (none at 0 hours, all at 6), and the last of those it draws are its front, raised and feeding the near reach. When
// the agent asks, a still of glowing tone cells is laid over the strip's middle and feeds the wide reach; when the
// question is urgent, another under it.
//
// Units: the canvas is 86 columns by 166 rows of 4 × 4 pt in density 1 (344 × 664 pt) with a tone of 4, so a tone
// cell is 1 pt and the tone grid is 344 × 664 of them, anchored at the top; the strip is its right 240 pt, and the
// 104 pt left of it and the 64 pt under the core are the margin a full screen shows (1512 × 982 at scale 1.5 is 655 pt
// tall and 341 pt right of the text). World units are metres: the eye 10 m before the cloud's axis, which stands at
// the origin.

const CW = 4, CH = 4, TONE = 4, COLS = 86, ROWS = 166;
// GlyphCaps.toneCellsAFrame and GlyphCaps.charCloudPoints, which cozy.caps names.
const TONE_CELLS = cozy.caps.toneCellsAFrame, POINTS = cozy.caps.charCloudPoints;
const TAU = Math.PI * 2;

// A small seeded random, so the bake is the same every time.
function mulberry(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// The camera: its field of view over the canvas's height, so a column 5.9 m either side of the eye's level fills it.
const FOV = 60, EYE = [0, 0, -10], LOOK = [0, 0, 0];
const RADIUS = 2.9, HALF = 5.9;

function generate() {
  const g = cozy.glyphs({
    name: "caps-tone", title: "Caps tone", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "top", cell: [CW, CH], densities: [1, 1.5], tone: TONE },
  });
  g.rim([[-10, 0], [0, 0.6], [15, 0.9]]);
  g.stops([
    { elevation: -12, side: "both", light: "#5a6a9a" }, { elevation: -4, side: "both", light: "#c08a70" },
    { elevation: 12, side: "both", light: "#ffffff" },
  ]);

  // Every ink made before anything is drawn, in one order, so each density's file holds the same.
  g.ink(["#06080e", "#120e14", "#1a2430"]);  // ink 0, what lies under everything
  const dark = g.ink(["#0c1220", "#1c1620", "#283440"]), mid = g.ink(["#28344a", "#403440", "#56687a"]);
  const light = g.ink(["#6a7c96", "#a08a84", "#a8b8c8"]);
  const litDark = g.ink(["#3a2410", "#4a2a14", "#5a3a20"]), litLight = g.ink(["#e8a860", "#f0b070", "#f8c890"]);
  const emberDark = g.ink(["#4a1806", "#5a2008", "#6a2a10"]), ember = g.ink(["#ffb45a", "#ffc070", "#ffd090"]);
  const stoneDark = g.ink(["#141820", "#201c1c", "#283038"]), stone = g.ink(["#8a96aa", "#b0a090", "#c8d0d8"]);

  g.glow({ wide: { reach: 64, gain: 6 }, near: { reach: 16, gain: 3 }, haze: 0.1 });

  // The surfaces: a ground that takes the glow and has a lit ramp, in blue noise; a field in Bayer that takes it too;
  // an ember that emits into the near reach; a light that emits into the wide (the question's); and the cloud's stone,
  // with a gloss.
  const ground = g.surface({ ramp: [dark, mid, light], grain: 0.5, threshold: "blue", takes: 2, lit: [litDark, litDark, litLight] });
  const field = g.surface({ ramp: [dark, light], grain: 0.5, threshold: "bayer", takes: 1, lit: [litDark, litLight] });
  const glowing = g.surface({ ramp: [emberDark, ember], grain: 0.5, threshold: "blue", emits: { strength: 1, reach: "near" } });
  const lamp = g.surface({ ramp: [emberDark, ember], emits: { strength: 1, reach: "wide" } });
  const shell = g.surface({ ramp: [stoneDark, stone], grain: 0.5, threshold: "bayer", takes: 1,
    gloss: { strength: 0.5, tightness: 16 } });

  const grid = g.toneGrid, d = g.density;

  // 1: the ground, a still in step 2 over the whole tone grid, a slow swell of tone.
  g.toneStill("ground", { step: 2 }, (f) => {
    for (let j = 0; j < f.rows; j++) for (let i = 0; i < f.columns; i++) {
      f.tone(i, j, { surface: ground, tone: 0.3 + 0.15 * Math.sin(i / 9) * Math.cos(j / 13) });
    }
  });

  // 2 to 5: the loops, each a block of a quarter of the cap's tone cells a frame, a band of tone sweeping across it once
  // a second and changing every tick. Their sides are density 1's times the density, so the four together lay the
  // cap in every density: 80 × 100 tone cells in density 1, 120 × 150 in 1.5.
  const width = Math.round(80 * d), height = Math.round(100 * d);
  if (4 * width * height !== Math.floor(TONE_CELLS * d * d)) throw new Error("the loops miss the cap in density " + d);
  const right = grid.columns - Math.round(10 * d), gap = Math.round(10 * d);
  const lefts = [right - 2 * width - gap, right - width];
  const tops = [Math.round(140 * d), Math.round(140 * d) + height + gap];
  const loop = (name, k0, lift, cell) => {
    const left = lefts[k0 % 2], top = tops[Math.floor(k0 / 2)];
    return g.toneLoop(name, { seconds: 1, every: 1, lift }, (f, k) => {
      const phase = k / 24 * TAU + k0;
      for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
        const level = 0.5 + 0.4 * Math.sin(x / (13 * d) + y / (29 * d) + phase);
        f.tone(left + x, top + y, cell(level, x));
      }
    });
  };
  loop("sweep", 0, false, (level) => ({ surface: field, tone: level }));
  loop("sink", 1, false, (level, x) => ({ surface: field, tone: level, coverage: x % 2 ? 0.6 : 0.3 }));
  loop("lift", 2, true, (level) => ({ tone: level * 0.5 }));
  loop("embers", 3, false, (level) => ({ surface: glowing, tone: level }));

  // 6: the cloud in tone, a column of points on its shell and through it, turning once in 120 s about its axis under a
  // light from the upper left that does not turn. Its points follow `worked`, and its front, the last 4 096 of those it
  // draws, is raised and feeds the near reach.
  const camera = g.camera({ eye: EYE, look: LOOK, fov: FOV, centre: [COLS * CW - 120, ROWS * CH / 2],
    motion: { turn: { period: 120 } } });
  g.cloud("column", {
    camera, unit: 1 / 2048, sizeAt: 10, fog: [8, 14], light: [-0.55, 0.6, -0.58], ambient: 0.2, back: 0.5, tone: shell,
    front: { points: 4096, lift: 0.5, emit: { strength: 1, reach: "near" } },
  }, (c) => {
    const r = mulberry(7);
    for (let n = 0; n < POINTS; n++) {
      const a = r() * TAU, y = (2 * r() - 1) * HALF;
      // Three in four on the shell, the rest inside it.
      const rad = RADIUS * (r() < 0.75 ? 1 - 0.04 * r() : Math.sqrt(r()));
      c.point(Math.cos(a) * rad, y, Math.sin(a) * rad, { light: 0.6 + 0.4 * r(), normal: [Math.cos(a), 0.1, Math.sin(a)] });
    }
  }).follows({ what: "points", of: "worked", line: [[0, 0], [6, 1]] });

  // 7 and 8: the question lays glowing tone cells in a sparse grid over the strip's middle, feeding the wide reach; the
  // urgency more under it. Counted in points, so each density lays them in its own tone cells.
  const asked = (from) => (f) => {
    const first = Math.round(from / f.cell.height), rows = Math.round(240 / f.cell.height);
    const strip = f.columns - Math.round(240 / f.cell.width);
    for (let j = first; j < first + rows; j += 4) for (let i = strip + 8; i < f.columns - 8; i += 4) {
      f.tone(i, j, { surface: lamp, tone: 0.6 });
    }
  };
  g.toneStill("asking", {}, asked(180)).when("asking");
  g.toneStill("urgent", {}, asked(420)).when("urgent");

  return g.doc();
}

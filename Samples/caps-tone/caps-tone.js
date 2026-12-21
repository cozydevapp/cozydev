// The scene at the tone's caps: made for measuring what drawing in tone costs, not for looking at.
// Four tone loops in step 1 together lay GlyphCaps.toneCellsAFrame tone cells a frame (32 000 in density 1, d² times
// that in density d), each changing every tick, so the tone grid's pass lays every one of them anew each frame: one
// loop's cells sweep through the 59 surfaces of the column's bands, so tone cells name surfaces past the 32nd, one
// sinks into what lies under it, one lifts the tone under it, and one feeds the glow's near reach. Under them a still
// in step 2 covers the whole tone grid, so every pixel of the toned image reads a cell, a share of the glow's light
// lifting it through `takes` and `lit`. Over them one cloud in tone of GlyphCaps.charCloudPoints points (524 288, every
// point a theme's gathered clouds may hold) turns slowly about its axis, so every frame gathers every point it draws
// anew; its points follow `worked` (none at 0 hours, all at 6), and the last of those it draws are its front, raised
// and feeding the near reach. The theme holds GlyphCaps.surfaces surfaces (64): the ground, the field, the embers,
// the question's light, the column's inside and 59 bands of its shell. When the agent asks, a still of glowing tone
// cells is laid over the strip's middle and feeds the wide reach; when the question is urgent, another under it.
//
// Why all 524 288 points fit: the file holds 6 MiB, and 524 288 points are 6 MiB before they are packed, so points
// scattered at random (as this scene's were at the old cap of 262 144) would pass it with the loops beside them. Here
// they lie on a lattice, laid column by column up the shell, so that each point differs from the one before it only
// in its height and its light, and the packed file holds all of them with room to spare.
//
// Units: the canvas is 86 columns by 166 rows of 4 × 4 pt in density 1 (344 × 664 pt) with a tone of 4, so a tone
// cell is 1 pt and the tone grid is 344 × 664 of them, anchored at the top; the strip is its right 240 pt, and the
// 104 pt left of it and the 64 pt under the core are the margin a full screen shows (1512 × 982 at scale 1.5 is 655 pt
// tall and 341 pt right of the text). World units are metres: the eye 10 m before the cloud's axis, which stands at
// the origin.

const CW = 4, CH = 4, TONE = 4, COLS = 86, ROWS = 166;
// GlyphCaps.toneCellsAFrame and GlyphCaps.charCloudPoints, which cozy.caps names.
const TONE_CELLS = cozy.caps.toneCellsAFrame, POINTS = cozy.caps.charCloudPoints;
// The shell's lattice, columns round the axis by rows up it, and the inside's, rings of columns: together POINTS.
const SHELL_COLUMNS = 512, SHELL_ROWS = 768, INSIDE_RINGS = 4, INSIDE_COLUMNS = 256, INSIDE_ROWS = 128;
// The shell's bands, each a surface of its own, which with the theme's five others make GlyphCaps.surfaces.
const BANDS = 59;
const TAU = Math.PI * 2;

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
  // The bands' inks, a dark and a light each, their hue turning from the stone's blue to a warm grey up the column.
  const hex = (r, gr, b) => "#" + [r, gr, b].map((v) => Math.round(v).toString(16).padStart(2, "0")).join("");
  const bandInks = Array.from({length: BANDS}, (_, k) => {
    const u = k / (BANDS - 1);
    return [
      g.ink(hex(20 + 12 * u, 24, 32 - 10 * u)),
      g.ink(hex(130 + 60 * u, 150 - 10 * u, 170 - 50 * u)),
    ];
  });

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
  const bands = bandInks.map(([low, high]) => g.surface({ ramp: [low, high], grain: 0.5, threshold: "bayer", takes: 1,
    gloss: { strength: 0.5, tightness: 16 } }));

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
  loop("sweep", 0, false, (level, x) => ({ surface: bands[Math.floor(x / (4 * d)) % BANDS], tone: level }));
  loop("sink", 1, false, (level, x) => ({ surface: field, tone: level, coverage: x % 2 ? 0.6 : 0.3 }));
  loop("lift", 2, true, (level) => ({ tone: level * 0.5 }));
  loop("embers", 3, false, (level) => ({ surface: glowing, tone: level }));

  // 6: the cloud in tone, a column of points on its shell and through it, turning once in 120 s about its axis under a
  // light from the upper left that does not turn. Its points follow `worked`, and its front, the last 4 096 of those it
  // draws, is raised and feeds the near reach. The shell is laid column by column, each from its foot up, in the
  // surface of its band; the inside in rings of columns, in the shell's own surface. A point's light runs through
  // sixteen steps along a column.
  const camera = g.camera({ eye: EYE, look: LOOK, fov: FOV, centre: [COLS * CW - 120, ROWS * CH / 2],
    motion: { turn: { period: 120 } } });
  g.cloud("column", {
    camera, unit: 1 / 2048, sizeAt: 10, fog: [8, 14], light: [-0.55, 0.6, -0.58], ambient: 0.2, back: 0.5, tone: shell,
    front: { points: 4096, lift: 0.5, emit: { strength: 1, reach: "near" } },
  }, (c) => {
    let n = 0;
    const column = (a, rad, rows, surface) => {
      const normal = [Math.cos(a), 0.1, Math.sin(a)];
      for (let h = 0; h < rows; h++) {
        const y = -HALF + (2 * HALF) * (h + 0.5) / rows;
        const band = surface === undefined ? bands[Math.floor(h * BANDS / rows)] : surface;
        c.point(Math.cos(a) * rad, y, Math.sin(a) * rad, { light: 0.6 + 0.4 * (h % 16) / 15, normal, tone: band });
        n++;
      }
    };
    for (let k = 0; k < SHELL_COLUMNS; k++) column(k / SHELL_COLUMNS * TAU, RADIUS, SHELL_ROWS);
    for (let ring = 1; ring <= INSIDE_RINGS; ring++) {
      for (let k = 0; k < INSIDE_COLUMNS; k++) {
        column((k + ring / INSIDE_RINGS) / INSIDE_COLUMNS * TAU, RADIUS * ring / (INSIDE_RINGS + 1), INSIDE_ROWS, shell);
      }
    }
    if (n !== POINTS) throw new Error("the lattice holds " + n + " points, not the cap's " + POINTS);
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

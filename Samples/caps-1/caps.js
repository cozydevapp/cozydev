// The scene at step 1's caps: made for measuring what the step costs, not for looking at. It fills the stack's 24
// entries; draws 8 000 free marks of nearly 8 pt a frame (504 000 pt²), half in a still and half in a loop; has two free
// fields of 4 096 grains of 2.75 pt (61 952 pt²), so 565 952 of the 576 000 pt² the free marks and grains may cover,
// one field feeding the glow's near reach; a still of lights feeding the wide reach at 64 pt and the near at 16 pt,
// both at their caps; and a waves field under drops at the highest rate the reader takes for their life, speed and
// wavelength. It has no loop of cells, since the free marks take every one of the 8 000 a frame. When the agent asks,
// a still of lights is laid and feeds the wide reach; when the question is urgent, another.
//
// Units: the canvas is 128 columns by 200 rows of 3 pt; free marks are placed in points from its top-left. Everything
// is drawn in the strip right of the text (its 80 right columns, 240 pt); the 48 left of it hold only the sky.

const CELL = 3, COLUMNS = 128, ROWS = 200, OFF = 48;  // OFF: the canvas's columns left of the strip
const FILL = 1;                                         // the share of the caps the counts stand at
// A free mark's size is kept as a step of 255 on the root of its share of 32 pt, so 8 pt is kept as 8.06 and 8 000 of
// them with the grains would be over the area's cap; 7.94 is kept as 7.937, step 127, 63 pt² a mark.
const SIZE = 7.94;
const MARKS = Math.round(8000 * FILL), GRAINS = Math.round(4096 * FILL), BANDS = Math.round(14 * FILL);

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

function generate() {
  const g = cozy.glyphs({
    name: "caps-1", title: "Caps 1", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLUMNS, rows: ROWS, anchor: "top" },
  });
  g.rim([[-10, 0], [0, 0.6], [15, 0.9]]);
  g.stops([
    { elevation: -12, side: "both", light: "#5a6a9a" }, { elevation: -4, side: "both", light: "#c08a70" },
    { elevation: 12, side: "both", light: "#ffffff" },
  ]);
  g.ink(["#0a0d16", "#2a2230", "#7fa6c8"]);  // ink 0, what lies under everything
  const sky = g.ink(["#141a2c", "#4a3a4a", "#9cc0dc"]);
  const ground = g.ink(["#1c2420", "#3a3a2c", "#5a7a48"]);
  const deep = g.ink(["#0c1a26", "#24303a", "#2a5a78"]), middle = g.ink(["#14283a", "#34404a", "#3c7090"]);
  const shallow = g.ink(["#1e3a4e", "#4a525a", "#5a90b0"]), glint = g.ink(["#8aa6c8", "#e0c0a0", "#f0f8ff"]);
  // The grains' ink is dark: 8 192 of them coming and going, lighter, flash in the lit frames of a question (F1).
  const mark = g.ink(["#6a7a8a", "#b0a090", "#c8d8a0"]), grain = g.ink(["#202428", "#383028", "#404038"]);
  const fire = g.ink("#ffb45a"), ember = g.ink("#ff7a24");

  // The glow at its caps: the wide reach at 64 pt, the near at 16.
  g.glow({ wide: { reach: 64, gain: 6 }, near: { reach: 16, gain: 3 }, haze: 0.1 });

  // 1: the sky, a tone from the top.
  g.tone({ name: "sky", from: "top", length: 60, ramp: [{ at: 0, ink: sky, mark: "dot", size: 0.2 }] });

  // 2: the water under drops. Its waves' numbers are halves of halves, so the file's text gives them back exactly. Life 2 s, speed 3 cells a second and wavelength 4 cells make a ring 10 cells across at
  // most, so the reader takes rate 200, its cap, at exactly the 4 rings one place may hold: 2 × 200 × 10² / 10 000.
  g.waves({
    name: "water", drops: { rate: 200, life: 2, speed: 3, wavelength: 4, strength: 3 },
    waves: [
      { kx: 0.25, ky: 0.0625, speed: 0.625, slope: 0.5, phase: 0 }, { kx: -0.125, ky: 0.125, speed: 0.375, slope: 0.375, phase: 1.25 },
      { kx: 0.0625, ky: -0.1875, speed: 0.5, slope: 0.25, phase: 2 },
    ],
    caustic: [0.3, 0.45, 0.9, 1.3], live: 0.6, inks: { shallow, middle, deep, glint }, spark: 0.4, dashBelow: 0.5,
  });

  // 3: the ground, a band of cells along the bottom of the strip.
  g.still("ground", (f) => {
    for (let j = ROWS - 30; j < ROWS; j++) for (let i = OFF; i < COLUMNS; i++) f.put(i, j, { mark: "dot", size: 0.8, ink: ground });
  });

  // 4: the lights that feed the glow: a grid over the strip, every other one the wide reach, the rest the near.
  g.still("lights", (f) => {
    let n = 0;
    for (let j = 10; j < ROWS; j += 12) for (let i = OFF + 4; i < COLUMNS; i += 12) {
      f.light(i, j, { ink: n++ % 2 ? fire : ember, strength: 0.6, lay: false, glow: n % 2 ? "wide" : "near" });
    }
  });

  // 5 and 6: the free marks, lenses and dots of nearly 8 pt, half in a still and half in a loop whose every frame holds as many.
  const scatter = (f, seed, count, u) => {
    const r = mulberry(seed);
    for (let n = 0; n < count; n++) {
      const x = (OFF + 2) * CELL + r() * (COLUMNS - OFF - 4) * CELL, y = 6 + r() * (ROWS * CELL - 12);
      const phase = r();
      f.mark(x + 2 * Math.sin(2 * Math.PI * (u + phase)), y, {
        mark: n % 2 ? "lens" : "dot", size: SIZE, ink: mark, angle: phase * Math.PI, alpha: 0.4, add: n % 3 === 0,
        weight: n % 2 ? 2 : 3,
      });
    }
  };
  g.freeStill("marks-still", (f) => scatter(f, 11, MARKS / 2, 0));
  g.freeLoop("marks-loop", { seconds: 2, every: 4 }, (f, k, t) => scatter(f, 23, MARKS / 2, t));

  // 7 and 8: the free grains, two fields of 2.75 pt dots over the strip, the first feeding the near reach.
  const area = { column: OFF, row: 0, columns: COLUMNS - OFF, rows: ROWS };
  g.particles({ name: "grains-lit", count: GRAINS, area, velocity: [0.3, 6], spread: 1, life: 4, fade: [0.2, 0.3],
    mark: "dot", ink: grain, free: { size: 2.75, sizeSpread: 0.3, add: true, glow: { strength: 1, reach: "near" } } });
  g.particles({ name: "grains", count: GRAINS, area, velocity: [-0.4, 4], spread: 1, life: 5, fade: [0.2, 0.3],
    mark: "dot", ink: grain, free: { size: 2.75, sizeSpread: 0.3, add: true } });

  // 9 and 10: the question lays a warm light over the strip's middle and feeds the wide reach; the urgency adds more.
  const asked = (f, from, strength) => {
    for (let j = from; j < from + 40; j += 2) for (let i = OFF + 10; i < COLUMNS - 10; i += 2) {
      f.light(i, j, { ink: fire, strength, glow: "wide" });
    }
  };
  g.still("asking", (f) => asked(f, 70, 0.3)).when("asking");
  g.still("urgent", (f) => asked(f, 110, 0.5)).when("urgent");

  // 11 to 24: fourteen thin bands of cells, to fill the stack.
  for (let b = 0; b < BANDS; b++) {
    g.still("band-" + b, (f) => {
      const j = 64 + b * 4;
      for (let i = OFF; i < COLUMNS; i += 3) f.put(i, j, { mark: "dot", size: 0.3, ink: ground });
    });
  }

  return g.doc();
}

// The scene at the gather's cap: made for measuring what gathering a cloud into characters costs, not for looking at.
// One cloud of 262 144 points in characters, every point a theme's clouds in characters may hold, fills a canvas of
// 4 × 6 pt cells as tall as the strip and wide enough for the strip of a full screen, about 33 points a cell in
// density 1, and turns slowly about its axis, so every frame gathers every point anew. Its points are drawn in three
// materials, each with a ground, so the gather writes the body under every cell a point wins. A free field of grains
// that feeds the near reach stands before the cloud in the stack, so the light it lays is hidden where the written
// lies. When the agent asks, a still of lights in whole cells is laid over the strip's middle and feeds the wide reach;
// when the question is urgent, another under it.
//
// Units: the canvas is 86 columns by 110 rows of 4 × 6 pt in density 1 (344 × 660 pt), anchored at the top; the
// strip is its right 240 pt, and the 104 pt left of it and the 60 pt under the core are the margin a full screen
// shows (1512 × 982 at scale 1.5 is 655 pt tall and 341 pt right of the text). World units are metres: the
// eye 10 m before the cloud's axis, which stands at the origin.

const CW = 4, CH = 6, COLS = 86, ROWS = 110;
const POINTS = 262144;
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
const CENTRE = [COLS * CW / 2, ROWS * CH / 2];
const RADIUS = 2.9, HALF = 5.9;

function generate() {
  const g = cozy.glyphs({
    name: "caps-chars", title: "Caps chars", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: { columns: COLS, rows: ROWS, anchor: "top", cell: [CW, CH], densities: [1, 1.5] },
    chars: " .:-=+*#%@_,'`~",
  });
  g.rim([[-10, 0], [0, 0.6], [15, 0.9]]);
  g.stops([
    { elevation: -12, side: "both", light: "#5a6a9a" }, { elevation: -4, side: "both", light: "#c08a70" },
    { elevation: 12, side: "both", light: "#ffffff" },
  ]);

  // Every ink made before anything is drawn, in one order, so each density's file holds the same.
  g.ink(["#06080e", "#120e14", "#1a2430"]);  // ink 0, what lies under everything
  const stone = g.ink(["#8a96aa", "#b0a090", "#c8d0d8"]), moss = g.ink(["#6a9a70", "#9aa070", "#88c080"]);
  const rust = g.ink(["#b07050", "#c88860", "#d09070"]);
  const stoneGround = g.ink(["#141820", "#201c1c", "#283038"]), mossGround = g.ink(["#0e1a12", "#1a1c12", "#1c2c1c"]);
  const rustGround = g.ink(["#1e120c", "#281810", "#302018"]);
  const grain = g.ink(["#202428", "#383028", "#404038"]);
  const fire = g.ink("#ffb45a");

  g.glow({ wide: { reach: 64, gain: 6 }, near: { reach: 16, gain: 3 }, haze: 0.1 });

  // The three materials, each its own ramp and ground.
  const materials = [
    g.material({ among: " .:-=+*#%@", gain: 1.1, dim: 0.3, ground: stoneGround }),
    g.material({ among: " .,:=*#", gain: 1, dim: 0.4, ground: mossGround }),
    g.material({ among: " `'~-+%@", gain: 1.2, dim: 0.25, ground: rustGround }),
  ];
  const inks = [stone, moss, rust];

  // 1: the free field of light before the cloud in the stack, grains rising over the strip and feeding the near reach.
  g.particles({
    name: "grains", count: 2048, area: { column: 0, row: 0, columns: COLS, rows: ROWS }, velocity: [0.3, -6],
    spread: 1, life: 4, fade: [0.2, 0.3], mark: "dot", ink: grain,
    free: { size: 2.75, sizeSpread: 0.3, add: true, glow: { strength: 1, reach: "near" } },
  });

  // 2: the cloud, a column of points on its shell and through it, turning once in 120 s about its axis under a light
  // from the upper left that does not turn. The material is picked by height in bands, so the three are all seen.
  const camera = g.camera({ eye: EYE, look: LOOK, fov: FOV, centre: CENTRE, motion: { turn: { period: 120 } } });
  const look = { camera, unit: 1 / 2048, sizeAt: 10, fog: [8, 14], light: [-0.55, 0.6, -0.58], ambient: 0.2, back: 0.5,
    chars: materials[0] };
  g.cloud("column", look, (c) => {
    const r = mulberry(7);
    for (let n = 0; n < POINTS; n++) {
      const a = r() * TAU, y = (2 * r() - 1) * HALF;
      // Three in four on the shell, the rest inside it.
      const rad = RADIUS * (r() < 0.75 ? 1 - 0.04 * r() : Math.sqrt(r()));
      const band = Math.floor((y + HALF) / (2 * HALF) * 9) % 3;
      c.point(Math.cos(a) * rad, y, Math.sin(a) * rad, {
        ink: inks[band], light: 0.6 + 0.4 * r(), size: 1, normal: [Math.cos(a), 0.1, Math.sin(a)],
        chars: materials[band],
      });
    }
  });

  // 3 and 4: the question lays a warm light in whole cells over the strip's middle and feeds the wide reach; the
  // urgency adds more under it. Counted in points, so each density lays it in its own cells.
  const strip = g.columns - Math.round(240 / g.cell.width);
  const asked = (f, from, strength) => {
    const rows = Math.round(240 / g.cell.height), first = Math.round(from / g.cell.height);
    for (let j = first; j < first + rows; j += 2) for (let i = strip + 2; i < g.columns - 2; i += 2) {
      f.light(i, j, { ink: fire, strength, glow: "wide" });
    }
  };
  g.still("asking", (f) => asked(f, 180, 0.3)).when("asking");
  g.still("urgent", (f) => asked(f, 420, 0.5)).when("urgent");

  return g.doc();
}

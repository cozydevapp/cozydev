// A bench of the screen form, not a theme: one source of both forms, the strip's canvas of 128 × 400 cells anchored at
// the top and the screen's of 576 × 376 cells resting on [0.5, 0.45], each in densities 1 and 1.5. Every motif is
// drawn by one function both forms call, in the theme's points from the canvas's top-left, so a form differs only in
// its canvas, where the motifs lie, how much rain falls and how wide the question's disc is.
//
// In each form: water under a few slow waves; a still of a dozen discs; one small disc that goes once round the
// canvas's edge in 40 s, so in the screen form it passes through every tile in both densities; rain while it rains,
// as dense in points in both forms (240 drops over the strip's canvas, 1 015 over the screen's); and the question, a
// warm disc at the focus (in the strip, in the core right of the text), with rings that spread round it once a second
// when it is urgent.

const CELL = 3;  // the cell's side in points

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

// Every cell of the frame's density whose centre lies within `r` pt of (x, y), with its distance from it.
function disc(f, x, y, r, each) {
  for (let row = f.row(y - r); row <= f.row(y + r); row++) {
    for (let column = f.column(x - r); column <= f.column(x + r); column++) {
      const d = Math.hypot(f.x(column) - x, f.y(row) - y);
      if (d < r) each(column, row, d);
    }
  }
}

// A ring of radius `r` pt about (x, y), a cell wide.
function ring(f, x, y, r, ink, size) {
  const half = f.cell.width / 2;
  for (let row = f.row(y - r - half); row <= f.row(y + r + half); row++) {
    for (let column = f.column(x - r - half); column <= f.column(x + r + half); column++) {
      if (Math.abs(Math.hypot(f.x(column) - x, f.y(row) - y) - r) < half) {
        f.put(column, row, {mark: "dot", size, ink});
      }
    }
  }
}

// The point a share `u` of the way round the canvas's edge, `margin` of each side in from it, clockwise from the top
// left, at an even pace.
function roundTheEdge(width, height, margin, u) {
  const left = margin * width, top = margin * height, right = width - left, bottom = height - top;
  const across = right - left, down = bottom - top, way = (u - Math.floor(u)) * 2 * (across + down);
  if (way < across) return [left + way, top];
  if (way < across + down) return [right, top + way - across];
  if (way < 2 * across + down) return [right - (way - across - down), bottom];
  return [left, bottom - (way - 2 * across - down)];
}

function generate() {
  const g = cozy.glyphs({
    name: "forms", title: "Forms", author: "cozydev", version: "0.1.0", license: "MIT",
    canvas: {columns: 128, rows: 400, anchor: "top", densities: [1, 1.5]},
    screen: {columns: 576, rows: 376, focus: [0.5, 0.45], densities: [1, 1.5]},
  });
  // The canvas in points, the same in both densities, and its columns and rows in density 1's cells.
  const width = g.columns * g.cell.width, height = g.rows * g.cell.height;
  const columns = Math.round(width / CELL), rows = Math.round(height / CELL);
  // Where the question lies: the focus, or in the strip the middle of the core, the right 240 pt of its top 600.
  const ask = g.form === "screen" ? [g.focus[0] * width, g.focus[1] * height] : [width - 120, 300];

  g.rim([[-10, 0], [0, 0.6], [15, 0.9]]);
  g.stops([
    {elevation: -12, side: "both", light: "#5a6a9a"}, {elevation: -4, side: "both", light: "#c08a70"},
    {elevation: 12, side: "both", light: "#ffffff"},
  ]);
  g.ink(["#0a0d16", "#2a2230", "#7fa6c8"]);  // ink 0, what lies under everything
  const deep = g.ink(["#0c1a26", "#24303a", "#2a5a78"]), middle = g.ink(["#14283a", "#34404a", "#3c7090"]);
  const shallow = g.ink(["#1e3a4e", "#4a525a", "#5a90b0"]), glint = g.ink(["#8aa6c8", "#e0c0a0", "#f0f8ff"]);
  const stone = g.ink(["#3a3a48", "#5a4a50", "#8a8a80"]), moving = g.ink(["#c8d0e0", "#f0d0a0", "#ffffff"]);
  const rain = g.ink(["#6a7a9a", "#8a8a9a", "#a0b0c8"]);
  const lamp = g.ink("#ffb45a"), hot = g.ink("#ff5a3c");

  // The water, the whole scene under a few slow waves.
  g.waves({
    name: "water",
    waves: [
      {kx: 0.25, ky: 0.0625, speed: 0.625, slope: 0.5, phase: 0}, {kx: -0.125, ky: 0.125, speed: 0.375, slope: 0.375, phase: 1.25},
      {kx: 0.0625, ky: -0.1875, speed: 0.5, slope: 0.25, phase: 2},
    ],
    caustic: [0.3, 0.45, 0.9, 1.3], live: 0.6, inks: {shallow, middle, deep, glint}, spark: 0.4, dashBelow: 0.5,
  });

  // A dozen discs, each at its share of the canvas and of a size in points that does not follow the canvas.
  const random = mulberry(7);
  const discs = Array.from({length: 12}, () => ({x: 0.08 + 0.84 * random(), y: 0.08 + 0.84 * random(), r: 6 + 14 * random()}));
  g.still("discs", (f) => {
    for (const d of discs) {
      disc(f, d.x * width, d.y * height, d.r, (c, r, at) => f.put(c, r, {mark: "dot", size: 0.4 + 0.5 * (1 - at / d.r), ink: stone}));
    }
  });

  // One small disc once round the canvas's edge in 40 s.
  g.loop("round", {seconds: 40, every: 1}, (f, k, t) => {
    const [x, y] = roundTheEdge(width, height, 0.03, t / 40);
    disc(f, x, y, 6, (c, r) => f.put(c, r, {mark: "dot", size: 0.9, ink: moving}));
  });

  // Rain while it rains, as dense in points in both forms.
  g.particles({
    name: "rain", count: Math.round(240 * (width * height) / (384 * 1200)), area: {column: 0, row: 0, columns, rows},
    velocity: [-0.5, 14], spread: 1, life: 2, mark: "dash", ink: rain,
  }).when("rain");

  // The question: a warm disc where the eye rests. The urgency: rings that spread from it once a second. The screen's
  // disc is a little wider than the strip's, so the corner window, which draws the screen form at 2/3, still shows it
  // in the 40 blocks of 3 pt the check asks of every crop.
  const lit = g.form === "screen" ? 18 : 15;
  g.still("asking", (f) => {
    disc(f, ask[0], ask[1], lit, (c, r, at) => f.put(c, r, {mark: "dot", size: 1 - 0.4 * at / lit, ink: lamp}));
  }).when("asking");
  g.loop("urgent", {seconds: 1, every: 2}, (f, k, t) => {
    for (const lead of [0, 0.5]) {
      const u = (t + lead) % 1;
      ring(f, ask[0], ask[1], 18 + 30 * u, hot, 0.9 - 0.6 * u);
    }
  }).when("urgent");

  return g.doc();
}

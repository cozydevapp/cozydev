// A small glyph theme of two densities, 1 and 1.5, its shapes counted in the theme's points so every density draws the
// same shapes: a 20 × 40 canvas (60 × 120 pt; 30 × 60 cells in 1.5), a still disc, a loop of a box that swims across,
// a particles field, a free loop of motes, a cloud, and a still each for the question and the urgency.
//
// Its value `question` 0 draws the question as a block of 20 × 3 cells whatever the density, so it does not grow with
// the density as the rest does (the check's tests); 1, the default, draws it in points.
//
// Its other values make it misbehave for the bake's tests: `only` set to a density makes the source throw when it is built at
// any other, and `disagree` makes its runs past density 1 differ from density 1's: "frames" draws the loop a frame
// more, "name" names the loop otherwise, "field" gives the particles another count, "mark" lays one free mark more.
function generate() {
  const g = cozy.glyphs({
    name: "dense", title: "Dense", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: {columns: 20, rows: 40, anchor: "top", densities: [1, 1.5]},
  });
  const only = cozy.value("only", 0);
  if (only !== 0 && g.density !== only) throw new Error("built at density " + g.density + ", only " + only);
  const disagree = g.density === 1 ? "" : cozy.value("disagree", "");
  cozy.value("disagree", "");  // read in every run, so the bake knows the value in each

  g.rim([[-6, 0], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
  g.ink("#000000");  // ink 0, the black under everything
  const stone = g.ink(["#3a3a40", "#6a6a70"]);
  const fish = g.lit("#e0803a", 0.8);
  const white = g.ink("#ffffff");
  const leaf = g.ink("#8fbf8a");

  // Every cell of the density whose centre lies in the box [left, right) × [top, bottom), in points.
  function box(f, left, top, right, bottom, each) {
    for (let r = f.row(top); r <= f.row(bottom); r++) for (let c = f.column(left); c <= f.column(right); c++) {
      const x = f.x(c), y = f.y(r);
      if (x >= left && x < right && y >= top && y < bottom) each(c, r);
    }
  }

  // A disc of radius 12 pt about (30, 90).
  g.still("stone", (f) => {
    box(f, 18, 78, 42, 102, (c, r) => {
      if (Math.hypot(f.x(c) - 30, f.y(r) - 90) < 12) f.put(c, r, {mark: "dot", size: 0.6, ink: stone});
    });
  });

  // A box 9 × 6 pt that swims 3 pt a frame across the canvas, 12 frames.
  const seconds = disagree === "frames" ? 26 / 24 : 1;
  g.loop(disagree === "name" ? "fish2" : "fish", {seconds, every: 2}, (f, k) => {
    box(f, 3 + 3 * k, 45, 12 + 3 * k, 51, (c, r) => {
      f.shade(c, r, 0.5);
      f.put(c, r, {mark: "dot", size: 0.5, ink: fish, ground: 0.25});
    });
  });

  g.particles({
    name: "rain", count: disagree === "field" ? 41 : 40, area: {column: 0, row: 0, columns: 20, rows: 20},
    velocity: [0, 12], spread: 1, life: 2, mark: "bar", ink: white,
  });

  // Three motes that drift down a point a frame.
  g.freeLoop("motes", {seconds: 0.5, every: 1}, (f, k) => {
    const many = disagree === "mark" && k === 0 ? 4 : 3;
    for (let n = 0; n < many; n++) f.mark(10 + 15 * n, 20 + k, {mark: "dot", size: 2, ink: white});
  });

  const camera = g.camera({eye: [0, 2, -12], look: [0, 2, 0], fov: 40});
  g.cloud("grove", {camera, sizeAt: 12}, (c) => {
    for (let k = 0; k < 6; k++) c.point(k - 3, 1 + (k % 3) * 0.5, (k % 4) - 1.5, {ink: leaf, size: 1});
  });

  // The question: a band 15 to 24 pt down; the urgency: one 30 to 39 pt down.
  const question = cozy.value("question", 1);
  g.still("ask", (f) => {
    const ask = (c, r) => f.put(c, r, {mark: "dot", size: 1, ink: white});
    if (question === 0) {
      for (let r = f.row(15); r < f.row(15) + 3; r++) for (let c = 0; c < 20; c++) ask(c, r);
    } else {
      box(f, 0, 15, 60, 24, ask);
    }
  }).when("asking");
  g.still("hot", (f) => { box(f, 0, 30, 60, 39, (c, r) => f.put(c, r, {mark: "dot", size: 1, ink: white})); }).when("urgent");

  return g.doc();
}

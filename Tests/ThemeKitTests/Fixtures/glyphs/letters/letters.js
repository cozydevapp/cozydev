// A glyph theme of characters in 4 × 6 pt cells and two densities, 1 and 1.5: a 40 × 100 canvas (160 × 600 pt; 60 × 150
// cells in 1.5) anchored at the bottom, its characters " .|_#A'" asked for with chars. A tone from the top whose last
// step is "#", in a dim blue; a particles field of "." in its top 30 rows (a field's area and length are in density 1's cells); a still that puts each character once, in white,
// from column 2 of the row 20 above the bottom, in the set's order; and the question and the urgency as rows of "_".
function generate() {
  const g = cozy.glyphs({
    name: "letters", title: "Letters", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: {columns: 40, rows: 100, anchor: "bottom", cell: [4, 6], densities: [1, 1.5]},
    chars: " .|_#A'",
  });
  g.rim([[-6, 0], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
  g.ink("#000000");  // ink 0, the black under everything
  const blue = g.ink(["#141c34", "#28345a"]);
  const mist = g.ink(["#3a4466", "#6a7490"]);
  const white = g.ink("#ffffff");

  g.tone({name: "sky", from: "top", length: 100, ramp: [
    {at: 0, ink: blue, mark: "char", char: " "},
    {at: 0.5, ink: blue, mark: "char", char: "."},
    {at: 0.8, ink: blue, mark: "char", char: "#"},
  ]});
  g.particles({
    name: "motes", count: 20, area: {column: 0, row: 0, columns: 40, rows: 30},
    velocity: [1, 0], spread: 0.2, life: 3, mark: "char", char: ".", ink: mist,
  });
  g.still("letters", (f) => {
    Array.from(g.chars.set).forEach((ch, i) => f.put(2 + i, f.rows - 20, {mark: "char", char: ch, ink: white}));
  });
  g.still("ask", (f) => { for (let c = 0; c < f.columns; c++) f.put(c, f.rows - 40, {mark: "char", char: "_", ink: white}); }).when("asking");
  g.still("hot", (f) => { for (let c = 0; c < f.columns; c++) f.put(c, f.rows - 44, {mark: "char", char: "_", ink: white}); }).when("urgent");
  return g.doc();
}

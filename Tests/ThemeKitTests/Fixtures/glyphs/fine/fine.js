// A glyph theme of 2 × 2 pt cells and one density: a 60 × 150 canvas (120 × 300 pt) anchored at the top, dark but for
// a white block at its right edge, 8 pt wide and 20 pt high, 40 pt down, and the question and the urgency below it.
function generate() {
  const g = cozy.glyphs({
    name: "fine", title: "Fine", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: {columns: 60, rows: 150, anchor: "top", cell: [2, 2]},
  });
  g.rim([[-6, 0], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
  g.ink("#000000");  // ink 0, the black under everything
  const white = g.ink("#ffffff");

  g.still("block", (f) => {
    for (let r = f.row(40); r < f.row(60); r++) for (let c = f.column(112); c < f.columns; c++) {
      f.put(c, r, {mark: "square", size: 1, ink: white, ground: 1});
    }
  });
  g.still("ask", (f) => { for (let c = 0; c < f.columns; c++) f.put(c, 100, {mark: "dot", size: 1, ink: white}); }).when("asking");
  g.still("hot", (f) => { for (let c = 0; c < f.columns; c++) f.put(c, 110, {mark: "dot", size: 1, ink: white}); }).when("urgent");
  return g.doc();
}

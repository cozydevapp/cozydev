// A glyph theme of characters in 4 × 6 pt cells whose word flaps from one picture of letters into another. Its
// characters "ABCDEFGH" are asked for with chars. Both pictures are blocks of 8 × 5 cells in rows 10 to 14, `from`'s in
// columns 2 to 9 in white and `to`'s in columns 5 to 12 in gold, so columns 2 to 4 are `from`'s alone, 10 to 12 `to`'s
// alone and 5 to 9 both's. In column 7 the two put the same white letter; at column 8, row 12 `from` puts a dot where
// `to` puts a letter. The flap's flips and stagger are values (8 and 1), its every 2 and its seed 1; the still "word"
// shows `to` and enters by the flap, and the still "before" shows `from`, so a test can read both pictures.
function generate() {
  const g = cozy.glyphs({
    name: "flap", title: "Flap", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: {columns: 40, rows: 30, anchor: "bottom", cell: [4, 6]},
    chars: "ABCDEFGH",
  });
  g.rim([[-6, 0], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
  g.ink("#000000");
  const white = g.ink("#ffffff");
  const gold = g.ink("#e0b040");
  const set = Array.from(g.chars.set);

  const from = (f) => {
    for (let c = 2; c <= 9; c++) {
      for (let r = 10; r <= 14; r++) {
        if (c === 8 && r === 12) f.put(c, r, {mark: "dot", ink: white});
        else f.put(c, r, {mark: "char", char: set[(c * 3 + r * 5) % 8], ink: white, ground: 2 / 7});
      }
    }
  };
  const to = (f) => {
    for (let c = 5; c <= 12; c++) {
      for (let r = 10; r <= 14; r++) {
        if (c === 7) f.put(c, r, {mark: "char", char: set[(c * 3 + r * 5) % 8], ink: white, ground: 2 / 7});
        else f.put(c, r, {mark: "char", char: set[(c * 5 + r) % 8], ink: gold, through: 3 / 7});
      }
    }
  };
  g.flap("flap", {every: 2, flips: cozy.value("flips", 8), stagger: cozy.value("stagger", 1), seed: 1}, from, to);
  g.still("before", from);
  g.still("word", to).enter("flap");
  g.still("ask", (f) => f.put(0, 0, {mark: "dot", ink: white})).when("asking");
  g.still("hot", (f) => f.put(1, 0, {mark: "dot", ink: white})).when("urgent");
  return g.doc();
}

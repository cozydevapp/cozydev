// The smallest glyph theme the bake's tests need: a 20 × 20 canvas, night and day, a still, a loop that swims out of
// the canvas, a clip, and the question and the urgency in white on black.
function generate() {
  const g = cozy.glyphs({
    name: "tiny", title: "Tiny", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: {columns: 20, rows: 20, anchor: "top"},
  });
  g.rim([[-6, 0], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
  g.ink("#000000");  // ink 0, the black under everything
  const dim = g.ink(["#1c2a22", "#3c5a46"]);
  const fishInk = g.lit("#e0803a", 0.8);
  const white = g.ink("#ffffff");

  // A disc of nine dots.
  g.still("pad", (f) => {
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
      f.put(4 + dx, 14 + dy, {mark: "dot", size: dx === 0 || dy === 0 ? 0.6 : 0.4, ink: dim});
    }
  });

  // A 3 × 3 block whose left column is at k − 2: frame 0 shows its right column, frames 22 and 23 nothing.
  g.loop("fish", {seconds: 1, every: 1}, (f, k) => {
    for (let c = k - 2; c <= k; c++) for (let r = 16; r <= 18; r++) {
      f.shade(c, r, 0.5);
      f.put(c, r, {mark: "dot", size: 0.5, ink: fishInk, ground: 0.25});
    }
  });

  // A row of dashes that grows over half a second.
  g.clip("opens", {seconds: 0.5, every: 1}, (f, k) => {
    for (let c = 0; c <= k; c++) f.put(c, 0, {mark: "dash", size: 1, ink: white});
  });

  // The question: 60 white dots in rows 2–4.
  g.still("lit", (f) => { for (let r = 2; r <= 4; r++) for (let c = 0; c < 20; c++) f.put(c, r, {mark: "dot", size: 1, ink: white}); }).when("asking").enter("opens");

  // The urgency: 120 white dots in rows 6–11.
  g.still("hot", (f) => {
    for (let r = 6; r <= 11; r++) for (let c = 0; c < 20; c++) f.put(c, r, {mark: "dot", size: 1, ink: white});
  }).when("urgent");

  return g.doc();
}

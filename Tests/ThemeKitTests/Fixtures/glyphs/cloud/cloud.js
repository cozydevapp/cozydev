// The smallest glyph theme the cloud's tests need: a 40 × 40 canvas, a loop of cells of three frames in an ink the
// clouds do not use (first made in the loop's second frame, so a bake of one tick numbers the clouds' inks otherwise),
// one camera that turns in 30 s, a cloud of a dozen points of which two shine, a second small cloud on the same
// camera, and a still each for the question and the urgency.
function generate() {
  const g = cozy.glyphs({
    name: "cloud", title: "Cloud", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: {columns: 40, rows: 40, anchor: "top"},
  });
  g.rim([[-6, 0], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
  g.ink("#000000");  // ink 0, the black under everything
  g.glow({near: {reach: 6, gain: 2}});

  // Three frames of one dot each, the ink of the later ones made when the second frame is drawn.
  g.loop("flicker", {seconds: 0.125, every: 1}, (f, k) => {
    f.put(2 + k, 2, {mark: "dot", size: 0.5, ink: g.ink(k === 0 ? "#202020" : "#303030")});
  });

  const camera = g.camera({eye: [0, 2, -12], look: [0, 2, 0], fov: 40, centre: [60, 60], motion: {turn: {period: 30}}});
  const leaf = g.ink("#8fbf8a");
  const bark = g.ink("#6b4f3a");
  const lamp = g.ink("#ffd27a");

  // A dozen points, each with a normal; the fifth and the tenth shine.
  const normal = [0, 1, 0];
  g.cloud("grove", {camera, sizeAt: 12, light: [1, 2, -1], ambient: 0.3, back: 0.5, lit: 0.5}, (c) => {
    for (let k = 0; k < 12; k++) {
      const shines = k === 4 || k === 9;
      c.point(k - 6, 1 + (k % 3) * 0.5, (k % 4) - 1.5, {
        ink: shines ? lamp : k % 2 === 0 ? leaf : bark, size: shines ? 1 : 0.5 + k * 0.25, light: 1 - k / 24,
        normal: k === 0 ? normal : [1 - k / 6, 0.5, k % 2 === 0 ? 1 : -1], emit: shines,
      });
    }
  }).emits({strength: 1, reach: "near"});

  g.cloud("drift", {camera, sizeAt: 12}, (c) => {
    for (let k = 0; k < 3; k++) c.point(k, 4, 2, {ink: leaf, size: 0.5});
  }).when("asking");

  // What shows the question, so the fixture passes the check's A1 and A3 (its clouds are drawn in the core too, but a
  // point that small changes no cell).
  g.still("ask", (f) => {
    for (let r = 14; r <= 15; r++) for (let c = 0; c < 40; c++) f.put(c, r, {mark: "dot", size: 1, ink: leaf});
  }).when("asking");

  g.still("hot", (f) => {
    for (let r = 6; r <= 11; r++) for (let c = 0; c < 40; c++) f.put(c, r, {mark: "dot", size: 1, ink: leaf});
  }).when("urgent");

  return g.doc();
}

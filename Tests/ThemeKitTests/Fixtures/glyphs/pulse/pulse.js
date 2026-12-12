// tiny's shape with an urgency that pulses: a loop of one second whose 60 white dots are brightest at frame 0 and
// weakest at frame 12, where they keep FLOOR of their light.
const FLOOR = 0.6;

function generate() {
  const g = cozy.glyphs({
    name: "pulse", title: "Pulse", author: "cozydev", version: "1.0.0", license: "MIT",
    canvas: {columns: 20, rows: 20, anchor: "top"},
  });
  g.rim([[-6, 0], [15, 0.9]]);
  g.stops([{elevation: -10, side: "both", light: "#5a6480"}, {elevation: 10, side: "both", light: "#ffffff"}]);
  g.ink("#000000");  // ink 0, the black under everything
  const dim = g.ink(["#1c2a22", "#3c5a46"]);
  const white = g.ink("#ffffff");

  // A disc of nine dots.
  g.still("pad", (f) => {
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
      f.put(4 + dx, 14 + dy, {mark: "dot", size: dx === 0 || dy === 0 ? 0.6 : 0.4, ink: dim});
    }
  });

  // A row of dashes that grows over half a second.
  g.clip("opens", {seconds: 0.5, every: 1}, (f, k) => {
    for (let c = 0; c <= k; c++) f.put(c, 0, {mark: "dash", size: 1, ink: white});
  });

  // The question: 60 white dots in rows 2–4.
  g.still("lit", (f) => { for (let r = 2; r <= 4; r++) for (let c = 0; c < 20; c++) f.put(c, r, {mark: "dot", size: 1, ink: white}); }).when("asking").enter("opens");

  // The urgency: 60 dots in rows 6–8, white times FLOOR + (1 − FLOOR) × (0.5 + 0.5 cos(2πk / 24)).
  const pulse = [];
  for (let k = 0; k < 24; k++) {
    const v = Math.round(255 * (FLOOR + (1 - FLOOR) * (0.5 + 0.5 * Math.cos(2 * Math.PI * k / 24))));
    pulse.push(g.ink("#" + v.toString(16).padStart(2, "0").repeat(3)));
  }
  g.loop("hot", {seconds: 1, every: 1}, (f, k) => {
    for (let r = 6; r <= 8; r++) for (let c = 0; c < 20; c++) f.put(c, r, {mark: "dot", size: 1, ink: pulse[k]});
  }).when("urgent");

  return g.doc();
}

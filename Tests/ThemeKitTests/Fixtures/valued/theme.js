// The valued scene: the planted one with three values, `rock.w`, `tower.side` and `drift.farX`. The planted scene: tiny's theme, which has what a theme must have to bake (the rim, a palette, the alarm and its
// beam layer, and the man), and four things the measures are proved on. The tests plant a fault in each by changing
// the doc after it is read (`EyeChart.cases` in ThemeKit), and hold each measure to the clean scene and the planted
// one.
//
// - `drift`: one dot on a track of two keys, at 0 s and at 10 s, 240 scene pixels apart, looping every 20 s: a pixel
//   a tick, the reader's cap of 24 a second exactly, so every tick lands on a whole pixel and the steps are even.
// - `held`: another dot on a track of the same form, so the layer changes on every tick.
// - `blink`: a dot that stands still and shows a flipbook of 12 frames at 12 a second, its one shape's tone going 0,
//   1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1 sixths of the way from dark to light: seven levels.
// - `rock`: a plate in the land layer, for the diff's stray change.

function generate(input) {
  const t = cozy.theme({
    name: "planted", title: "Planted", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4,
  });
  t.rim([[-6, 0.9], [15, 0.9]]);
  t.palette("land", [
    [-10, ["#05070c", "#0a0e16"]],
    [10, ["#506070", "#8090a0"]],
  ]);
  // Seven tones from dark to light, a sixth of the way apart, the same at every elevation.
  t.palette("tones", [
    [0, ["#101010", "#363636", "#5c5c5c", "#828282", "#a8a8a8", "#cecece", "#f4f4f4"]],
  ]);

  const hill = t.plate("hill", "land", 40, 30);
  hill.ellipse(20, 20, 16, 10, 1);
  hill.box(0, 20, 40, 10, 2, cozy.screen(4, 45, 0.5));
  hill.line(4, 26, 36, 26, 1, 1);

  const tower = t.plate("tower", "land", 20, 30);
  tower.taper(6, 2, 28, 4, 12, 1);
  tower.poly([[2, 28], [6, 20], [8, 28]], 2, cozy.screen(4, 30, 0.2, {x0: 2, y0: 20, x1: 8, y1: 28, to: 0.8}));
  tower.mirror();
  tower.stripes(0, 28, 20, 2, [1, 2], 1);

  const rock = t.plate("rock", "land", cozy.value("rock.w", 12), 8); rock.fill(1);
  // (the plate is filled, so a wider plate is a wider rock)

  t.flipbook("wave", "land", 10, 10, 2, (k, f) => {
    f.ellipse(5, 5, 3 + k, 3, 2);
  }, {fps: 4});

  t.flipbook("dot", "land", 4, 4, 1, (k, f) => {
    f.box(0, 0, 4, 4, 2);
  }, {fps: 1});

  const levels = [0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1];
  t.flipbook("blinker", "tones", 6, 6, 12, (k, f) => {
    f.box(0, 0, 6, 6, levels[k] + 1);
  }, {fps: 12});

  t.place("rocks", {x: 100, y: 0, fromRight: true});
  t.place("lamp", {x: 100, y: 120, fromRight: true});
  t.place("driftFrom", {x: 200, y: 200});
  t.place("driftTo", {x: cozy.value("drift.farX", 440), y: 200});
  t.place("heldFrom", {x: 200, y: 160});
  t.place("heldTo", {x: 440, y: 160});
  t.place("blinkAt", {x: 300, y: 100});

  t.track("drift", 20, [{t: 0, place: "driftFrom"}, {t: 10, place: "driftTo"}]);
  t.track("held", 20, [{t: 0, place: "heldFrom"}, {t: 10, place: "heldTo"}]);

  t.layer({name: "sky", kind: "sky", cadence: 240});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "lamp", lamp: {x: -5, y: -5, w: 10, h: 10}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    {id: "hill", plate: "hill", anchor: {x: 0, y: 0}},
    {id: "tower", plate: "tower", anchor: {x: cozy.value("tower.side", "left") === "left" ? 50 : 90, y: 0}},
    {id: "rock", plate: "rock", anchor: {x: 120, y: 0}},
  ]});
  t.layer({name: "sea", kind: "sprites", cadence: 6, items: [{id: "wave", sprite: "wave", at: "rocks"}]});
  t.layer({name: "drift", kind: "sprites", cadence: 1, items: [{id: "drifter", sprite: "dot", track: "drift"}]});
  t.layer({name: "held", kind: "sprites", cadence: 1, items: [{id: "holder", sprite: "dot", track: "held"}]});
  t.layer({name: "blink", kind: "sprites", cadence: 1, items: [{id: "blinker", sprite: "blinker", at: "blinkAt"}]});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.alarm({place: "rocks", pose: "lantern", beamLayer: "beam"});
  // An event only the variant with the tower on the right has: a moment that forces it lints only with that value.
  if (cozy.value("tower.side", "left") === "right") {
    t.schedule("bell", {salt: 7, slotSeconds: 3600, chance: 0, seconds: 10});
  }
  return t.doc();
}

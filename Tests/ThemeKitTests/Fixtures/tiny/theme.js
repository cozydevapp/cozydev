// The smallest theme written against cozy.js: a sky, a plate of a few shapes with one screened, a place,
// the alarm, the man and a two-frame flipbook of shapes. CozyLibraryTests bakes it, and `theme check` finds it
// clean: the rim holds at 0.9 through the twilight, the land is darker than the night sky, and the lantern
// stands above the horizon, so its beam reaches out past the flash. Its lamp, 10 scene pixels square round the lens,
// is what tells asking from urgent in a still: standing still the beam points right and away from you, as
// solar-clawd's does, and its flash alone is too small to (A1).

function generate(input) {
  const t = cozy.theme({
    name: "tiny", title: "Tiny", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4,
  });
  t.rim([[-6, 0.9], [15, 0.9]]);
  t.palette("land", [
    [-10, ["#05070c", "#0a0e16"]],
    [10, ["#506070", "#8090a0"]],
  ]);

  const hill = t.plate("hill", "land", 40, 30);
  hill.ellipse(20, 20, 16, 10, 1);
  hill.box(0, 20, 40, 10, 2, cozy.screen(4, 45, 0.5));
  hill.line(4, 26, 36, 26, 1, 1);

  // Every other kind of shape, a ramped screen mirrored, and stripes, so the reader decodes them all.
  const tower = t.plate("tower", "land", 20, 30);
  tower.taper(6, 2, 28, 4, 12, 1);
  tower.poly([[2, 28], [6, 20], [8, 28]], 2, cozy.screen(4, 30, 0.2, {x0: 2, y0: 20, x1: 8, y1: 28, to: 0.8}));
  tower.mirror();
  tower.stripes(0, 28, 20, 2, [1, 2], 1);

  t.flipbook("wave", "land", 10, 10, 2, (k, f) => {
    f.ellipse(5, 5, 3 + k, 3, 2);
  }, {fps: 4});

  t.place("rocks", {x: 100, y: 0, fromRight: true});
  t.place("lamp", {x: 100, y: 120, fromRight: true});

  t.layer({name: "sky", kind: "sky", cadence: 240});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "lamp", lamp: {x: -5, y: -5, w: 10, h: 10}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    {id: "hill", plate: "hill", anchor: {x: 0, y: 0}},
    {id: "tower", plate: "tower", anchor: {x: 50, y: 0}},
  ]});
  t.layer({name: "sea", kind: "sprites", cadence: 6, items: [{id: "wave", sprite: "wave", at: "rocks"}]});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.alarm({place: "rocks", pose: "lantern", beamLayer: "beam"});
  return t.doc();
}

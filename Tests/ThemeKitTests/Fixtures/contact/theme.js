// The contact scene: what the sight of the theme tool is proved on, which thing drew a pixel and what touches what.
// It bakes as the planted scene does (the rim, a palette, the alarm with its beam layer, the man's layer) and has no
// routine, so he stands at the first place by name, `a-stand`, until a signal sends him to the alarm's, `rocks`.
//
// - `floor` (60 × 6) has its top row on his feet's row at `a-stand`; `floor.drop` lowers it, and he floats.
// - `table` (30 × 10) and `mug` (4 × 5) standing on its top row at `tabletop`; `mug.lift` raises the mug off it.
// - `flag` (6 × 6) shows only while asking, in open sky, or behind the post with `flag.hidden`.
// - `cup` (4 × 5) appears with `cup.on`, like the flag, standing on the table's top row beside the mug; `cup.lift`
//   sets it down in the air.
// - `wall` (40 × 20) stands behind the table and the mug with `wall.on`, so the row under the mug holds both the
//   table and, drawn behind it, the wall.
// - `crate` (20 × 20) stands half outside the left edge, so its box is clipped.
// - `post` (4 × 40) stands where he stands at the alarm's place, in front of him; with `post.inFront` false it is in
//   the land layer instead, behind him.
// - `box` (6 × 6) is a thing he carries in his arms: staged in his hands at `a-stand`, the alarm has him set it down
//   there on the floor, or over nothing with `floor.drop`.
//
// Every plate is filled, so each covers its whole box. `rocks` counts from the left edge, 400, so a window 200
// points wide leaves it outside.

function generate(input) {
  const t = cozy.theme({
    name: "contact", title: "Contact", author: "cozydev", version: "1.0.0", license: "MIT", horizon: 0.4,
  });
  t.rim([[-6, 0.9], [15, 0.9]]);
  t.palette("land", [
    [-10, ["#05070c", "#0a0e16", "#101820"]],
    [10, ["#506070", "#8090a0", "#a07050"]],
  ]);

  const drop = cozy.value("floor.drop", 0);
  const lift = cozy.value("mug.lift", 0);
  const flagHidden = cozy.value("flag.hidden", false);
  const cupOn = cozy.value("cup.on", false);
  const cupLift = cozy.value("cup.lift", 0);
  const postInFront = cozy.value("post.inFront", true);
  const wallOn = cozy.value("wall.on", false);

  t.plate("floor", "land", 60, 6).fill(1);
  t.plate("table", "land", 30, 10).fill(2);
  t.plate("mug", "land", 4, 5).fill(3);
  t.plate("flag", "land", 6, 6).fill(3);
  t.plate("crate", "land", 20, 20).fill(2);
  t.plate("post", "land", 4, 40).fill(1);
  t.plate("wall", "land", 40, 20).fill(1);
  t.plate("box", "land", 6, 6).fill(2);
  t.carried("box", {plate: "box", held: "arms", grip: {x: 3, y: 3}});

  t.place("a-stand", {x: 160, y: 20});
  t.place("rocks", {x: 400, y: 0});
  t.place("tabletop", {x: 253, y: 60});
  t.path("a-stand", "rocks", "walk");
  t.place("lamp", {x: 405, y: 60});

  const post = {id: "post", plate: "post", anchor: {x: 410, y: 40}};
  const land = [
    {id: "floor", plate: "floor", anchor: {x: 140, y: 20 - drop}},
    ...(wallOn ? [{id: "wall", plate: "wall", anchor: {x: 235, y: 70}}] : []),
    {id: "table", plate: "table", anchor: {x: 240, y: 60}},
    {id: "mug", plate: "mug", anchor: {x: 253, y: 65 + lift}},
    {id: "flag", plate: "flag", anchor: flagHidden ? {x: 409, y: 30} : {x: 300, y: 150}, when: ["not-at:a-stand"]},
    {id: "crate", plate: "crate", anchor: {x: -10, y: 100}},
  ];
  if (cupOn) land.push({id: "cup", plate: "mug", anchor: {x: 262, y: 65 + cupLift}, when: ["not-at:a-stand"]});
  if (!postInFront) land.push(post);

  t.layer({name: "sky", kind: "sky", cadence: 240});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "lamp", lamp: {x: -5, y: -5, w: 10, h: 10}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: land});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: postInFront ? [post] : []});
  t.alarm({place: "rocks", pose: "lantern", beamLayer: "beam"});
  return t.doc();
}

// Mountain Hut: a hut of tarred timber on a shelf of snow and rock above the tree line. One stands on the snowfield a
// little below it and looks up at it; behind its shoulder the far peaks stand pale, rank behind rank, and dissolve
// under the text. He reads on the bench by the door; when Claude asks he steps to the window, and the window is what
// lights. x counts from the window's RIGHT edge, negative leftward; y is up from the horizon row.
//
// generate lays the sixteen layers back to front and leaves each part its own file: sky.js (the sky and the inks),
// fells.js, hut.js, things.js, slope.js, snowman.js, night.js, neighbours.js, routine.js and roof.js. A part takes (t, ctx)
// and returns what the layers need of it.

const HORIZON = 0.36;
// The strip that is the theme's own: the text ends 240 pt from the right edge in a window 960 wide. The far peaks
// are whole to FADE.full and gone by each rank's own `gone`, the palest reaching furthest (640).
const FADE = {full: -252};
// The snow's edge toward the text: from the shelf's brow down to under a full screen's lower edge.
const EDGE = landEdge([-266, -8], [-372, -366], 26, 84, 0.42);
// The hut's middle, and the terrace's floor that his feet stand on.
const HUT = {x: -128, floor: 14};

function generate(input) {
  const t = cozy.theme({name: "mountain-hut", title: "Mountain Hut", author: "cozydev", version: "0.1.0", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);

  // A place's anchor from the hut's middle and the terrace's floor: x counts to the right of the middle, y up.
  const at = (x, y) => ({x: Math.round(-(HUT.x + x)), y: HUT.floor + y, fromRight: true});
  // skyParts adds I, the palettes' inks by name, which every other part reads.
  const ctx = {sky, HUT, HORIZON, FADE, EDGE, at};

  skyParts(t, ctx);
  const things = thingParts(t, ctx);
  const slope = slopeParts(t, ctx);
  const fells = fellParts(t, ctx, slope, things);
  const neighbours = neighbourParts(t, ctx, fells);
  // The places in the vision's order: his, the pane's, then the glass's (hutParts).
  const routine = routineParts(t, ctx);
  // His run down the slalom and up the lift's line, carved once the crest's place is laid; the tracks he leaves, timed
  // by it; its script; and the small button lift up his way back (slope.js).
  const ride = rideParts(t);
  const snow = snowParts(t, ctx, ride);
  skiParts(t, ctx, ride, snow);
  const lift = liftParts(t, ctx, ride);
  const night = nightParts(t, ctx);
  const hut = hutParts(t, ctx, things);
  const snowman = snowmanParts(t, ctx);
  // Every other ride's slot, the roof round: up the ladder with his skis on his back, off the eave and over the jump,
  // and up the lift (roof.js), its own things laid last.
  const roof = roofParts(t, ctx, routine.roof, things, snow, lift);

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "back", kind: "plates", cadence: 0, items: fells.items});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: hut.beam});
  // The fell on the bench and his skis on the wall stand over the hut's plate; the skis on the wall, the pair laid
  // on the snow and his poles at the crest are items of their own, which his ski script shows and hides. The lift stands first, at the left, and its wheel at rest is
  // hidden while the turning one in `front` shows.
  t.layer({name: "land", kind: "plates", cadence: 0, items: [...lift.land, hut.items[0], night.windowLit, ...hut.items.slice(1), hut.ladderItem, night.paneLit, night.lampLit, things.fellItem, things.skisItem, things.skisLyingItem, things.polesItem, ...roof.land, ...snowman.items]});
  // The night's soft lights over the plates they light (night.js): the lit window and door pane and their warmth on
  // the terrace and the snow, and the snow lantern by the snowman. Only the lantern burns while he sleeps.
  t.layer({name: "lights", kind: "lights", cadence: 2, params: night.lights});
  // The stove is out while he sleeps on the bench, so no smoke rises then (R22).
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "chimney", size: 9, strength: 0.7, when: ["not-asleep"]}});
  // His tracks lie behind him; the raven on its ledge; the snowman's balls rolling down the slope when he topples it
  // (snowman.js). Drawn every tick, so a track's piece comes on the tick he has passed it, and a ball moves a point at
  // a time.
  t.layer({name: "life", kind: "sprites", cadence: 1, items: [...snow.life, ...roof.life, ...neighbours.life, ...snowman.balls]});
  t.layer({name: "man", kind: "man", cadence: 1});
  // What stands in front of him: the lift's hanger, from the bar in his hands up to the cable, and its wheel while it
  // turns (slope.js, liftParts).
  // The lump of the snowman's newest part in his hand while he lays it (snowman.js).
  t.layer({name: "front", kind: "sprites", cadence: 1, items: [...lift.front, ...roof.front, ...snowman.front]});
  // No sky events of cozydev's own (the kite, the balloon, the plane, the UFO and the rest): they are Lighthouse's, and a
  // theme has events of its own [the owner, 2026-11-18: "alla teman har sina egna unika events"].
  // Whatever the weather, what falls here is snow, and the thunder brings no lightning.
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {falls: "snow", lightning: false}});
  return t.doc();
}

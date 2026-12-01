// Lighthouse's keeper: where he can be, the ways between, his day and his night, and the alarm; then generate, which
// puts the theme together.
//
// The man is cozydev's, MAN.w × MAN.h scene pixels as the engine draws him (his 23 × 22 pt box, narrower and
// taller than fyr's 24 × 16 keeper). A place is his left edge and the row his feet stand on, on his grid (whole multiples
// of COZY_MAN_GRID, which the bake gives from SceneGrid.manScale), here counted from the right edge, as the
// lighthouse is. fyr places its keeper by his feet's middle in units of s from the tower's middle
// (keeper.ts:81-88, night.ts:10-34, storm.ts:9, catch.ts:55-160, surf.ts:60-68), and at s = 32 its points are
// these scene pixels, so a spot dx from the tower's middle is the place 115 − dx + HALF_MAN from the right,
// rounded to his grid: the places are solar-clawd's [the owner, Checkpoint B].
//
// fyr's keeper is 6 of his cells wide and 4 tall, a cell floor(0.13 s) = 4 pt at s = 32 (keeper.ts:66,
// keeperCell); where fyr says a cell, this says CELL.

// Half the man's width: his middle stands this far right of his place.
const HALF_MAN = MAN.w / 2;
// One of fyr's keeper's cells.
const CELL = Math.max(1, Math.floor(0.13 * FYR.s));
// The man's grid in scene pixels.
const GRID = globalThis.COZY_MAN_GRID;

function onGrid(v) {
  return GRID * Math.round(v / GRID);
}

function placeAt(dx, y) {
  return {x: onGrid(FYR.R - dx + HALF_MAN), y: onGrid(y), fromRight: true};
}

// His feet's middle at a place, as the walker puts him: dx from the tower's middle (his place's left edge and half
// his width) and the row his feet stand on.
function feetAt(place) {
  return [FYR.R + HALF_MAN - place.x, place.y];
}

// Where one of his points is, his front hand, his back hand or his eyes, in a frame of a pose, as he stands with his
// feet's middle at `feet`: dx from the tower's middle and y up from the horizon, the middle of the pixel that the
// sheet names. cozy.manPoint gives it in his box's pixels from its top left, y down, mirrored as he faces; his box is
// MAN.w wide, HALF_MAN either side of his feet's middle, and MAN.h tall from the row his feet stand on.
function manAt(feet, pose, frame, which, facingRight) {
  const [px, py] = cozy.manPoint(pose, frame, which, facingRight);
  return [feet[0] - HALF_MAN + px + 0.5, feet[1] + MAN.h - py - 0.5];
}

// Where his feet's middle stands, [dx, y], for one of his points to be at `at` in a frame of a pose: manAt turned
// round, so a place can be found from what he holds.
function feetFor(at, pose, frame, which, facingRight) {
  const [x, y] = manAt([0, 0], pose, frame, which, facingRight);
  return [at[0] - x, at[1] - y];
}

// An engine's point (the lens, the grill's fire, the line's ends, the ground's events), not his left edge; places
// are on his grid all the same.
function pointAt(dx, y) {
  return {x: onGrid(FYR.R - dx), y: onGrid(y), fromRight: true};
}

// The way at `hatch`, from his left edge and his feet's row on the gallery's deck: he is seen only over the deck (the
// clip's bottom is the deck's walking surface) and a little either side of the hatch, and the clip reaches 60 up,
// over him and the klump on his cap at the top of his launch [the owner, "uppskjuten! Alltid!"]. Out, facing left: the
// hatch's two leaves snap open while he waits under the deck, 38 down; he shoots up over the deck to 15 over it,
// slowing, hangs there while the leaves fall shut, drops onto them from rest, looks round as he lands and stands
// 0.3 s. In: he looks round, then, facing left, a small hop while the leaves open, a drop through from rest to 38
// down, and the leaves shut over him. He comes to the hatch facing right from the lantern and facing left on his
// day's round, and a way's keys face him with no turn of the walker's, so the look round hides the change either
// way; facing left he comes out of the door below already facing his rod. The hop leaves the deck by a single
// point, since the tick before the way he stands on it off the way, where he moves at most a point a tick. Out takes
// 27 ticks and in 19, inside the edges' seconds, which stay as they were.
function hatchWay(t) {
  const tick = (k) => k / 24;
  const at = (k, dy, pose, facingRight, open) => ({t: tick(k), dx: 0, dy, pose, facingRight, open});
  const rise = t.arc({from: [0, 38], to: [0, -15], seconds: tick(7), t0: tick(2), pose: "stand", facingRight: false, open: 1});
  const fall = t.arc({from: [0, -15], to: [0, 0], seconds: tick(5), t0: tick(12), pose: "stand", facingRight: false, ease: "in"});
  const drop = t.arc({from: [0, 0], to: [0, 38], seconds: tick(6), t0: tick(9), pose: "stand", facingRight: false, open: 1, ease: "in"});
  return {
    out: [
      at(0, 38, "stand", false, 0),
      at(2, 38, "stand", false, 1),
      ...rise.slice(1),
      at(12, -15, "stand", false, 0),
      ...fall.slice(1),
      at(18, 0, "turn", false, 0),
      at(21, 0, "stand", false, 0),
      at(27, 0, "stand", false, 0),
    ],
    into: [
      at(0, 0, "turn", false, 0),
      ...[0, -1, -4, -6, -5, -3].map((dy, k) => at(3 + k, dy, "stand", false, k / 6)),
      ...drop,
      at(19, 38, "stand", false, 0),
    ],
    clip: {x: -8, y: -60, width: 40, height: 60},
  };
}

// The way at `door`, from his left edge and his feet's row before the door: he is seen only inside the opening, the
// klump tucked under his cap, since the arch (29 tall, lighthouse.js) has no room for it on his cap. The opening's
// middle stands 12 right of his place and its jambs 13.6 either side; the clip's right edge is 23, where the arch
// still stands over his cap's top (22 up, 11.8 from the middle) and where the right leaf's strip begins wide open, so
// he goes behind the leaf and nothing of him is drawn over the wall; its top is the arch's crown. In: he turns to
// the door as its leaves swing open (6 ticks), walks right on the level until the jamb hides all of him (20 ticks;
// he does not climb while any of him shows), and the leaves shut (4 ticks). Out is the same backwards: the leaves
// open while he is still hidden (4 ticks), he walks out to the left (20 ticks), and turns to stand as they shut (6
// ticks). 30 ticks each way. Going in toward the balcony that and the wall's way out (2.25 s) are the 3.5 s the edge's
// 4 s allowed; coming down from the balcony the wall's way in (2.58 s) and this way out need 3.83 s, so that edge
// takes 4.5 s (BALCONY.door).
function doorWay() {
  const key = (k, dx, pose, facingRight, open) => ({t: k / 24, dx, dy: 0, pose, facingRight, open});
  const inside = 23;
  return {
    into: [
      key(0, 0, "turn", true, 0), key(6, 0, "walk", true, 1),
      key(26, inside, "walk", true, 1), key(30, inside, "walk", true, 0),
    ],
    out: [
      key(0, inside, "walk", false, 0), key(4, inside, "walk", false, 1),
      key(24, 0, "turn", false, 1), key(30, 0, "stand", false, 0),
    ],
    clip: {x: -2, y: -29, width: 2 + inside, height: 29},
    tucked: true,
  };
}

function keeperPlaces(t, parts) {
  const {s} = FYR;
  // On the ground: fishing on the rocks left of the tower, the sea beyond them (keeper.ts:81); lying on his
  // back beside it under an aurora (night.ts:30); before the door at the tower's foot; at his grill between it
  // and the door (catch.ts:155-161); under his hammock and in it (night.ts:20-25).
  t.place("fish", placeAt(-1.6 * s, 0));
  t.place("lie", placeAt(-1.45 * s, 0));
  t.place("door", placeAt(0, 0));
  t.place("griller", placeAt(0.5 * s, 0));
  t.place("hammockFoot", placeAt(parts.hammock.x, 0));
  t.place("hammock", placeAt(parts.hammock.x, parts.hammock.y + 0.05 * s));
  // On the gallery. Lighthouse walks him round the lantern on a circle whose radius puts his outer edge at the deck's
  // end at the sides (keeper.ts:84-88, galleryAt: 0.62 s − 3 cells), and his spot is radius × sin(angle) from the
  // middle. Here the deck is top C's, DECK_HALF either side, and the man HALF_MAN, so the radius is their
  // difference. In front of the room at its middle (angle 2π) is where the stairs come out and where he looks out
  // to sea; at the deck's two ends (angle π/2 and 3π/2) he is as far round as he can go in front of the room;
  // on watch in a storm he stands 1.25 rad round to the right, the wind's side (storm.ts:9). At the lantern he
  // stands on the gallery outside its glass, at the deck's left end as fyr's keeper does (night.ts:10-13), the lit
  // lantern behind him and round his right shoulder [the owner, after Task 22's Step 2: inside the glass he looked
  // shut in a prison]. There too, at the railing, he looks up at the stars by night, where Lighthouse's keeper sat on the
  // deck's edge with binoculars (night.ts:26-33): from `lamp` he lights the lantern without a step. `lamp` and
  // `galleryLeft` are one spot but two places, joined only through the hatch, so it is `lamp` the night's track names.
  const radius = parts.deckHalf - HALF_MAN;
  const gallery = (angle) => placeAt(radius * Math.sin(angle), parts.deck);
  t.place("hatch", gallery(0));
  t.place("galleryLeft", gallery(-Math.PI / 2));
  t.place("galleryRight", gallery(Math.PI / 2));
  t.place("watch", gallery(1.25));
  t.place("lamp", gallery(-Math.PI / 2));
  // Points for the engine and for Tasks 23–25: the lens, the lamp's middle, where the beam turns; the grill's
  // fire (catch.ts:155); the fish line's ends, a ring in the tower's wall and the post's top (catch.ts:55-57);
  // the ground's events on the rocks left of the tower; the surf's water past the rocks' end (surf.ts:60-68),
  // not on his ways until the visits come.
  t.place("lens", pointAt(0, parts.deck + (parts.glass.bottom + parts.glass.top) / 2));
  t.place("grill", pointAt(1.15 * s, 0.04 * s));
  t.place("lineFrom", pointAt(0.47 * s, 2.2 * s));
  t.place("lineTo", pointAt(parts.hammock.postX, parts.hammock.postTop + 0.13 * s));
  // The ground's events' place, on the rocks left of the tower, sized by the sky's unit. Lighthouse leaves the flag and the
  // maypole out (the events layer's `without`, below), so nothing stands here now; the place is where they stood:
  // the flag's cloth flew 2.7 u right of its pole, so the pole stood that far and 3 more left of the tower's foot
  // (0.6 s from its middle), just left of him as he fishes, its foot on the rock, rounded down to his grid.
  const groundX = -(0.6 * s + 2.7 * FYR.u + 3);
  t.place("ground", {x: pointAt(groundX, 0).x, y: GRID * Math.floor(rockTopAt(groundX) / GRID), fromRight: true});
  t.place("board", placeAt(-2.42 * s, -0.55 * s));

  // His ways (walk.ts:17-246): along the ground; in through the door (its way, doorWay) and up the stairs inside, out
  // of sight for the door's 2 s and the stairs' 6 s, to the hatch on the gallery; round the gallery; and through the
  // room's door onto its sill.
  t.path("fish", "door", "walk");
  t.path("fish", "lie", "walk");
  t.path("door", "griller", "walk");
  t.path("griller", "hammockFoot", "walk");
  t.path("hammockFoot", "hammock", "walk");
  t.path("door", "hatch", "door", 8, {from: doorWay(), to: hatchWay(t)});
  t.path("hatch", "galleryLeft", "walk");
  t.path("hatch", "galleryRight", "walk");
  t.path("hatch", "watch", "walk");
  t.path("hatch", "lamp", "walk");
}

// The islet's four places and the balcony's three, and the spots cozydev's own doings ask for: his tea at the
// balcony's railing, the garden's ground as its two ends, and where he conjures the garden's waiting mushrooms, the
// jetty's foot at the islet's rim (the jetty's two places keep the plank's names). To the islet he walks down the
// rock's face from his grill, 10 down over 38 across, onto the jetty's far end on the rock's lower edge, and then
// straight down the jetty, 9 rows with no step sideways: a walk into depth on a surface drawn as a top, where every row
// is ground. No hidden edge and no door. (From the hammock's foot the same 10 down are over 13 across, a drop he would
// sink down rather than walk.)
//
// To his tea he goes in at the door and up inside the tower, out of sight for the door edge's seconds, and comes out
// from behind the tower's left wall onto the balcony [the owner, "Bakifrån runt tornet på balkongen"]: both edges that end
// at `balcony` carry a way there, which has him walk left out of the wall to the railing's left spot, where the last
// column of him is clear of the wall, seen only left of the wall (the clip), and then the walk edges take him right, behind the railing in front of the tower, through
// `railMid` to `tea` at the standing table (lighthouse.js says more). Going in, he turns at the spot and walks right
// behind the wall. The ways play inside the edges' seconds; the door edge's grew from 4 s to 4.5 s when the door got
// its own way (doorWay), the hatch edge's stay as they were.
//
// At `tea` he faces the table and pours. `tea` is found from the pot: he stands where his front hand, held out to the
// spout in `pour` frame 0, is level with the pot's spout's tip. He keeps the mug from the pour on and carries it from
// there. Then he leans at the railing at three spots, the way the design orders them: right at `tea`, facing the
// table's way; left at `balcony`, where he came out, facing left; and in the middle at `railMid`, midway between the
// two, facing left. The spots are joined by walk edges only, since he carries his mug between them. When the tea
// ends he carries it in behind the tower's wall at `balcony`, and asked while he leans he runs with it along the
// railing (`hurry`) and walks the way in behind the wall at its own pace: the mug is in his hand whenever he is seen.
//
// From the balcony to the gallery he takes the stairs inside, without going down to the door first. The edge takes
// 6 s, a door's 2 s and the 114 rows of stairs at the pace of the door's way up (6 s for its 164), about 4 s more, and
// the ways at both its ends play inside them.
// The edge's door is at the hatch, where the stairs come out, and the hatch's way takes the place of its doorway:
// going up he goes in behind the tower's wall and is launched up through the double hatch; going down to his tea he
// hops and drops through it, its leaves swinging as the way's keys say. At 6 s the way from the door to the hatch
// through the balcony weighs more than the door's own way up at either pace (the walker weighs a door edge as its
// length and its seconds walked), so he never climbs from the ground that way; after his tea the day's next place
// is the gallery, so he goes up from the balcony and is not seen at the door below.
function isletPlaces(t, islet, balcony) {
  const [fx, fy] = islet.plank.from, [tx, ty] = islet.plank.to;
  t.place("plankTop", placeAt(fx, fy));
  t.place("plankFoot", placeAt(tx, ty));
  // The hand at the spout is what places him: in `pour` frame 0 his front hand is level with the pot's spout's tip,
  // which puts his feet where the tea place has always been.
  const [pourAt] = feetFor([balcony.pot[0], balcony.pot[1]], "pour", 0, "front", true);
  const tea = placeAt(pourAt, balcony.row), out = placeAt(balcony.out, balcony.row);
  t.place("tea", tea);
  t.place("balcony", out);
  t.place("railMid", {x: onGrid((tea.x + out.x) / 2), y: tea.y, fromRight: true});
  const [g0, g1] = islet.garden;
  t.place("gardenLeft", pointAt(g0, islet.ground(g0)));
  t.place("gardenRight", pointAt(g1, islet.ground(g1)));
  t.path("griller", "plankTop", "walk");
  t.path("plankTop", "plankFoot", "walk");
  // The way at `balcony`, from his left edge and his feet's row there: he is seen only left of the tower's wall,
  // which stands `wall` right of his place (the clip ends there, exclusive), and the clip reaches 44 up, over him and
  // the klump on his cap. Out, he walks left from wholly behind the wall to the place at his walking pace, 12 a second;
  // in, he turns there and walks right behind it.
  const wall = out.x - Math.round(FYR.R - balcony.wall), behind = wall + 1;
  const behindTheTower = {
    out: [
      {t: 0, dx: behind, dy: 0, pose: "walk", facingRight: false},
      {t: 2 * behind / 24, dx: 0, dy: 0, pose: "walk", facingRight: false},
    ],
    into: [
      {t: 0, dx: 0, dy: 0, pose: "turn", facingRight: false},
      {t: 8 / 24, dx: 0, dy: 0, pose: "walk", facingRight: true},
      {t: (8 + 2 * behind) / 24, dx: behind, dy: 0, pose: "walk", facingRight: true},
    ],
    clip: {x: -60, y: -44, width: 60 + wall, height: 60},
  };
  t.path("door", "balcony", "door", balcony.door, {from: doorWay(), to: behindTheTower});
  t.path("balcony", "railMid", "walk");
  t.path("railMid", "tea", "walk");
  t.path("hatch", "balcony", "door", 6, {from: hatchWay(t), to: behindTheTower});
  t.spots({
    tea: "tea", teaFacingRight: true,
    rail: [
      {place: "tea", facingRight: true}, {place: "balcony", facingRight: false},
      {place: "railMid", facingRight: false},
    ],
    garden: ["gardenLeft", "gardenRight"], conjure: "plankFoot",
    railTall: BALCONY.rail, tableTall: TEA_TABLE.top, gazeTall: RAIL_TALL,
  });
}

// His day, fyr's 90 s loop (routine.ts:9-75), twice over as two fishing passes that take turns, A upright and B
// leaning back behind the same grip, so the loop is 180 s. In each pass he fishes on the rocks until he reels in at
// 38.5, sets off as the reel ends, goes in at the door and up the stairs, out on the gallery by 52 (no key stands him at
// the door, so that after his tea the next place is the gallery and he goes up from the balcony); in front
// of the lantern's middle he looks out to sea one way from 56 and the other from 58, as Lighthouse has him (lap 4–8 at angle
// 2π); from 60 he goes round to the right, where fyr takes him behind the room and out of sight, which one man layer
// cannot (the room is under him), so he stands at the deck's right end until he goes down; out of the door by 74,
// and back to his rod by 86, where he casts as he arrives, in the next pass's stance. A bite comes once a pass, 17 s
// into the first and 28 s into the second. His walk is cozydev's pace, so Lighthouse's slow 10 s trudge from the door is
// 4 s here and he stands at the door until he sets off. A walk key has him arrive at its time, so he sets off as long
// before it as the walk takes; every key walks, so that wherever the scene starts him, the key in charge says where
// he belongs (a key at the place he is at walks nowhere). A key naming a script starts it once a loop as he stands
// there (catch.js has the scripts).
const FISH_PASS = 90;
const BITE_AT = [17, 28];

// A key at his rod in stance `frame`, starting `script` if one is named.
function atRod(t, frame, script) {
  const key = {t, place: "fish", walk: true, pose: "fish", facingRight: false, frame};
  if (script) key.script = script;
  return key;
}

function dayTrack(t) {
  const keys = [];
  for (const f of [0, 1]) {
    const o = f * FISH_PASS;
    keys.push(
      atRod(o, f),
      atRod(o + BITE_AT[f], f, "bite"),
      atRod(o + 38.5, f, "reel"),
      {t: o + 52, place: "hatch", walk: true, pose: "stand"},
      {t: o + 56, place: "hatch", walk: true, pose: "look", facingRight: false},
      {t: o + 58, place: "hatch", walk: true, pose: "look", facingRight: true},
      {t: o + 61, place: "galleryRight", walk: true, pose: "stand", facingRight: true},
      {t: o + 74, place: "door", walk: true, pose: "stand"},
      atRod(o + 86, 1 - f, "cast"),
    );
  }
  t.track("day", 2 * FISH_PASS, keys);
  // By a full moon he fishes all night, casting again about once a minute: a cast, a bite and a reel in stance A,
  // then the same in B. The reel at the end of each half ends as the next cast is due.
  t.track("moonFish", 120, [
    atRod(0, 0, "cast"), atRod(31, 0, "bite"), atRod(58.75, 0, "reel"),
    atRod(60, 1, "cast"), atRod(78, 1, "bite"), atRod(118.75, 1, "reel"),
  ]);
}

// What he is about, by fyr's precedence (routine.ts:81-89): at the lantern while Claude waits (the alarm), on
// watch in a storm, asleep in his hammock, his day, and the night's three: on his back under an aurora,
// fishing by a full moon, else at the lantern's railing looking up at the stars. His surf and the UFO's visit are
// scripts their schedules start (visits.js).
//
// The stars are a track of 40 s at `lamp`, facing left: `gaze` frame 0, both hands on the rail and his head back,
// and once a loop, from 28 s, frame 1 for 1.6 s, pointing at a star. Every key walks, as his rod's do, so that
// the key in charge brings him to the railing wherever the night finds him.
const STARS = {loop: 40, pointAt: 28, pointFor: 1.6};

function starsTrack(t) {
  const key = (at, frame) => ({t: at, place: "lamp", walk: true, pose: "gaze", facingRight: false, frame});
  t.track("stars", STARS.loop, [key(0, 0), key(STARS.pointAt, 1), key(STARS.pointAt + STARS.pointFor, 0)]);
}

function keeperRoutine(t) {
  starsTrack(t);
  t.routine([
    {name: "storm", when: ["storm"], place: "watch", pose: "brace", facingRight: false},
    {name: "asleep", when: ["asleep"], place: "hammock", pose: "sleep", facingRight: true},
    {name: "day", when: ["not-dark"], track: "day"},
    {name: "aurora", when: ["aurora"], place: "lie", pose: "lie", facingRight: true},
    {name: "moon", when: ["fullMoon"], track: "moonFish"},
    {name: "stars", when: ["always"], track: "stars"},
  ]);
  t.alarm({place: "lamp", pose: "lantern", beamLayer: "beam"});
}

// Where Lighthouse's rain lands hard and splashes: across the bell roof's shoulder, along the gallery's deck, on the
// rocks' top either side of the tower's foot, two chords a side from 2.1 s left of its middle to 2 s right of it,
// the tower's foot standing between them, along the islet's sloping top, and on the balcony's floor. A land lies on
// the row of its thing's top pixels, so the splashes hop in the pixel or two over it. All eight of the format's
// eight.
function rainLands(parts, islet, balcony) {
  const {s, R} = FYR;
  // The columns from dx0 up to dx1 right of the tower's middle, on the rows y0 and y1 up from the horizon at its
  // ends: lands laid end to end share no column.
  const land = (dx0, y0, dx1, y1) => ({
    from: {x: R - dx0, y: Math.round(y0), fromRight: true},
    to: {x: R - dx1 + 1, y: Math.round(y1), fromRight: true},
  });
  const level = (line) => land(-line.half, line.y, line.half, line.y);
  // A chord of the rocks' top between two spots in units of s, its ends as high as the rock under its end columns.
  const rock = (from, to) => {
    const a = Math.round(from * s), b = Math.round(to * s);
    return land(a, rockTopAt(a + 0.5), b, rockTopAt(b - 0.5));
  };
  const on = (line) => land(line.from[0], line.from[1], line.to[0], line.to[1]);
  return [
    level(parts.roof), level(parts.gallery), rock(-2.1, -1.3), rock(-1.3, -0.6), rock(0.6, 1.3), rock(1.3, 2.0),
    on(islet.top), on(balcony.floor),
  ];
}

function generate(input) {
  const t = cozy.theme({
    name: "lighthouse", title: "Lighthouse", author: "cozydev", version: "0.1.0", license: "MIT",
    // fyr's own horizon, 0.62 of the height down (common.ts:64) [the owner, Checkpoint B]: 0.32 made room for a
    // 300-pt tower, which the lighthouse at s = 32 no longer needs.
    horizon: 0.38,
    unit: FYR.u,
  });
  // The glyph rim follows the day [mitt]: none from 10° under the horizon, 0.4 at 6° under it, 0.65 at sunrise
  // and sunset, 0.9 from 15° up. The plan's stops (0 at −6°, 0.5 at 3°, 0.9 from 15°) left the light text
  // #f4f1ea under 4.9:1 (theme check R1) at six moments in both weathers: midsummer 04:00, 21:30 and 23:30,
  // when the twilit sky stays bright, and December 08:45 and 15:00, under a low sun.
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);

  lighthousePalettes(t);
  const parts = lighthousePlates(t);
  const islet = isletPlates(t);
  const balcony = balconyPlates(t);
  keeperPlaces(t, parts);
  isletPlaces(t, islet, balcony);
  dayTrack(t);
  keeperRoutine(t);
  const things = keeperThings(t, parts);
  const caught = keeperCatch(t, parts);
  const storm = keeperStorm(t, parts);
  const visits = keeperVisits(t, parts);

  // Back to front: the sky, the sea, the beam (behind everything of the lighthouse, as Lighthouse draws it,
  // sea.ts:148-153), the rocks, the tower, the fish line and its top with the glass shown while the lantern is off,
  // so that lit the beam's lamp fills the glass's rect, his rod leaning on the rocks while he is away from it, the
  // balcony's slab, its standing table and the pot on it (hidden while the pot is in his hand), the grill's stones
  // behind its pit, the pit and its embers, and the jetty to the islet,
  // which he walks on; the grill's fire and smoke; the door as he goes through it, the lantern's glint, the snore, the
  // fish on the line, his rod as he fishes, landing a fish, swinging it and casting, his own cast, bite and reel, the
  // grill's stones before it, its grate and the fish on it, and his tongs, with the dolphins and the storm's
  // whitecaps, fin and breakers under them, and his surf's wave and board, the storm's wind curls and the UFO with its
  // beam over them (one sprites layer holds them all, as the format's 16 layers are taken); the man; what stands in
  // front of him (the railing, the hammock, his lantern, the islet's rock, which lies over the
  // jetty's end, and the balcony's railing, whose top and posts cross the table's pole);
  // the sky's front events (a milestone's confetti, the kite, the balloon and the rest, but not the flag or the
  // maypole) and the weather. That is the format's 16 layers: the grill's smoke is drawn by its fire's layer.
  const it = parts.items;
  const {line, grill} = caught;
  skyLayers(t);
  seaLayer(t);
  // The beam turns about the lens, Lighthouse's unit s, in Lighthouse's lights: orange asking, the paper's white done
  // (sea.ts:139), and the owner's redder urgent; while it is on the glass is full of its light: the lamp is the
  // glass's rect, from the lens.
  const lens = pointAt(0, 0).x;
  const g = parts.glass;
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {
    origin: "lens", size: FYR.s, asking: "#ff6c2f", done: "#fff7e6", urgent: "#f2352a",
    lamp: {x: g.x + (lens - FYR.R), y: -(g.top - (g.bottom + g.top) / 2), w: g.w, h: g.top - g.bottom},
  }});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    it.rock, it.post, it.tower, line.line, it.glass, it.top, line.rodLaid, balcony.items.balcony,
    balcony.items.table, balcony.items.pot, grill.back, grill.heap, grill.glow, islet.items.jetty,
  ]});
  grillFireLayer(t);
  t.layer({name: "props", kind: "sprites", cadence: 1, items: [
    ...visits.sea, ...storm.sea, storm.breaker,
    it.door, it.hatch, things.glint, things.snore, ...line.fish, line.rod, line.landing, ...line.swings, line.cast, line.castAgain, line.biting, line.reeling,
    grill.front, grill.raw, grill.fish, grill.bones, grill.tongs,
    ...visits.surf, ...storm.air, ...visits.ufo,
  ]});
  t.layer({name: "man", kind: "man", cadence: 1});
  t.layer({name: "front", kind: "plates", cadence: 0, items: [
    it.rail, it.hammock, things.fishLantern, islet.items.rock, balcony.items.rail,
  ]});
  // Lighthouse raises no flag on the national day and no maypole at Midsummer [the owner, 2026-11-11]: "Vi kan skippa svenska
  // flaggan hissas på flaggdagar och midsommarstången!"
  t.layer({name: "events", kind: "eventsFront", cadence: 1, params: {ground: "ground", without: ["flag", "maypole"]}});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false, lands: rainLands(parts, islet, balcony)}});
  return t.doc();
}

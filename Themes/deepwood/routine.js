// Where he lives his day: every place he uses, the paths between them, the routine, the alarm, the spots and where the
// rain lands hard. A place counts from the home's middle and foot (ctx.at): x is his left edge right of the trunk's
// middle, y the row his feet stand on over the home's foot (under it is nearer).
//
// The places, measured on the baked scene before what they stand on was drawn:
// - `door`: before the root door, on its step at the foot row, his middle at the door's middle (-9).
// - `seat`: on the log by the door, his body over the log's middle as he sits facing left.
// - `glass`, `pipe`: the round window's middle (the beam's origin) and the pipe's cap (the smoke's), points.
// - `balcony`: on the floor before the balcony door, his middle at the door's middle; the door edge's end.
// - `tea`: found from the pot, so that his front hand in `pour` 0, facing the table at the trunk end, is at the
//   spout's tip, as Lighthouse's tea is (Themes/lighthouse/routine.js, isletPlaces).
// - `railOut`: at the rail's outer post, facing left, where his mug on the rail in `cup` stands over the post.
// - `railMid`: midway between the two.
// - `cot`: lying in the cot, his feet's row two over the cloth's lowest point; the hatch is over him.
// - `shelter`: under the balcony on the foot row, between its post and the root, sitting on its log.
// - `pile`: before the chopping block by the path, at its right on the block's row (its foot), facing it.
// - `blockBack`: a place he only passes, 13 rows farther than `pile` and plumb over it, so that every way to the block
//   comes down to it from straight behind and none passes behind the block, its axe or the heap at his right.
// - `conjure`: at the garden's right end, six rows nearer than its line, facing it.
// - `gardenLeft`, `gardenRight`: the garden's ends, 50 apart, 6 rows nearer than the home's foot.
// - `rootFront`: a place he only passes, on the forest floor in front of the left root's toe, so that his walks from the
//   door to the shelter, the block and the garden go round the toe's front and never through it.
// - `stack`: before the woodpile's right end, 4 rows nearer than its foot and clear of the garden's bed, facing left to
//   it; where he takes the wood when the conversation compacts (wood.js).
// - `toeFront`: a place only the carrying passes, in front of the left root's toe nearer the door than `rootFront`.
// - `woodStep`: on the root door's step, on `door`'s own pixel, so that the root door's way and its clip fit it; the
//   carrying's end of a door edge to `door`. Only `toeFront` walks to it.
//
// The ways (Vägarna in the spec): he walks along the ground between the door, the seat and the places left of the
// root; he goes in at the root door and comes out of the balcony door onto its floor, and walks the floor to the tea
// and the rail, which is the tea's alone; and he goes down to the cot through the hatch in the balcony's floor, from
// the root door or from the balcony door, and up out of it the same way.

// His half width: his feet's middle stands this far right of his place.
const HALF_MAN = 23 / 2;

// Where his feet's middle stands, [x, y], for one of his points (cozy.manPoint) in a frame of a pose to be at `at`:
// x from the trunk's middle and y up from its foot, as Lighthouse's feetFor.
function feetFor(at, pose, frame, which, facingRight) {
  const [px, py] = cozy.manPoint(pose, frame, which, facingRight);
  return [at[0] - (-HALF_MAN + px + 0.5), at[1] - (22 - py - 0.5)];
}

function routineParts(t, ctx, things) {
  const {HOME, at} = ctx;
  const BY = BALCONY.y, BD = BALCONY.door;
  // On the ground.
  t.place("door", at(Math.floor((ROOT_DOOR.x0 + ROOT_DOOR.x1) / 2 - HALF_MAN), 0));
  t.place("seat", at(31, 0));
  t.place("shelter", at(-96, 0));
  t.place("pile", at(BLOCK.x1, BLOCK.y));
  t.place("blockBack", at(BLOCK.x1, BLOCK.y + 13));
  t.place("conjure", at(-98, -12));
  t.place("gardenLeft", {x: -(HOME.x + GARDEN.left), y: HOME.foot + GARDEN.rise, fromRight: true});
  t.place("gardenRight", {x: -(HOME.x + GARDEN.right), y: HOME.foot + GARDEN.rise, fromRight: true});
  // Points for the engine.
  t.place("glass", {x: -(HOME.x + WIN.x), y: HOME.foot + WIN.y, fromRight: true});
  t.place("pipe", {x: -(HOME.x + 50), y: HOME.foot + 120, fromRight: true});
  // On the balcony's floor.
  t.place("balcony", at(Math.round((BD.x0 + BD.x1) / 2 - HALF_MAN), BY));
  const [teaFeet] = feetFor(things.spout, "pour", 0, "front", true);
  const tea = Math.round(teaFeet - HALF_MAN);
  t.place("tea", at(tea, BY));
  // The mug on the rail in `cup` reaches 4 past his front hand (Lighthouse's BALCONY.mug); facing left it stands over the post.
  const [hand] = cozy.manPoint("cup", 0, "front", false);
  const railOut = BALCONY.x0 + 4 - hand;
  t.place("railOut", at(railOut, BY));
  t.place("railMid", at(Math.round((tea + railOut) / 2), BY));
  // In the cot under the hatch.
  t.place("cot", at(HATCH.x0, 54));

  // In front of the left root's toe (kit.js, giantTrunk: an ellipse round 53 left of the trunk's middle and 1 over its
  // foot, 19 by 7), 10 rows nearer than the foot, where his feet's middle is under the toe's middle, 4 rows in front of
  // its lowest edge.
  t.place("rootFront", at(-65, -10));
  // The carrying's way (wood.js): `stack` is before the woodpile's right end, 4 rows nearer than its foot and right of
  // the garden bed (forest.js: from -155 to -95), facing left to the pile. `toeFront` has his feet's middle at -40.5, 11
  // rows nearer than the foot, 5 rows in front of the toe's lowest edge; the line to it from `stack` passes 1.8 rows in
  // front of the toe, and the line from it to the door's step 4.9 rows under the toe's right end.
  t.place("stack", at(-98, -4));
  t.place("toeFront", at(-52, -11));
  t.place("woodStep", at(Math.floor((ROOT_DOOR.x0 + ROOT_DOOR.x1) / 2 - HALF_MAN), 0));

  // On the ground.
  t.path("seat", "door", "walk");
  t.path("door", "rootFront", "walk");
  t.path("rootFront", "shelter", "walk");
  t.path("rootFront", "conjure", "walk");
  // To the block: down from `blockBack`, plumb, and to `blockBack` from the door, from `rootFront` and from the woodpile.
  // A line that ended at the block from the left or from the door's side would pass behind the block's top and axe, or
  // behind the heap, with him drawn over them. No line to `blockBack` comes nearer the left root's toe than `rootFront`
  // itself, 4 rows in front of it; the shelter and the garden come by `rootFront`.
  t.path("blockBack", "pile", "walk");
  t.path("door", "blockBack", "walk");
  t.path("rootFront", "blockBack", "walk");
  t.path("blockBack", "stack", "walk");
  // The carrying's way to the root door: to the woodpile, round the toe's front and up to the door's step.
  t.path("rootFront", "stack", "walk");
  t.path("stack", "toeFront", "walk");
  t.path("toeFront", "woodStep", "walk");
  // Up through the tree to the balcony, and along its floor.
  const rootDoor = rootDoorWay(), balconyDoor = balconyDoorWay(), hatch = hatchWay(t);
  t.path("door", "balcony", "door", WAY_SECONDS.balcony, {from: rootDoor, to: balconyDoor});
  t.path("balcony", "tea", "walk");
  t.path("tea", "railMid", "walk");
  t.path("railMid", "railOut", "walk");
  // Down through the hatch into the cot, from either door.
  t.path("door", "cot", "door", WAY_SECONDS.cot, {from: rootDoor, to: hatch});
  t.path("balcony", "cot", "door", WAY_SECONDS.balconyCot, {from: balconyDoor, to: hatch});
  // In at the root door with the wood and out again: a door edge from `woodStep` to `door`, the root door's way at both
  // ends. The walker takes it because the way round on foot, back past the woodpile, is longer: a walk costs its length
  // and a door edge its length plus its seconds at his walk (Walker.shortest), here 0 + 3.5 × 12 = 42 against 154.
  // Nothing else he does comes this way: every other walk to or from it goes past the woodpile, longer than the ground.
  t.path("woodStep", "door", "door", WAY_SECONDS.wood, {from: rootDoor, to: rootDoor});

  dayTrack(t);
  // First that holds: in a storm he stands in shelter under the balcony; asleep in the cot; in rain he sits there and
  // reads (from `sit` no tea starts, so he does not go out to the rail in the rain); in the evening on the seat by the
  // door with his book; else his day's round on the ground. The balcony is the tea's.
  t.routine([
    {name: "storm", when: ["storm"], place: "shelter", pose: "stand", facingRight: false},
    {name: "asleep", when: ["asleep"], place: "cot", pose: "sleep", facingRight: true},
    {name: "wet", when: ["wet"], place: "shelter", pose: "sit", facingRight: false},
    {name: "evening", when: ["dark"], place: "seat", pose: "sit", facingRight: false},
    {name: "day", when: "always", track: "day"},
  ]);
  t.alarm({place: "seat", pose: "lantern", beamLayer: "beam"});
  t.spots({
    tea: "tea", teaFacingRight: true,
    rail: [
      {place: "tea", facingRight: true}, {place: "railOut", facingRight: false},
      {place: "railMid", facingRight: false},
    ],
    railTall: cozy.reach.teaRail, tableTall: cozy.reach.teaTable,
    garden: ["gardenLeft", "gardenRight"], conjure: "conjure",
  });

  // Where the rain lands hard: the top of the little roof over the door (home.js: its top runs 4 inside its eaves on
  // each side, with its moss up to 42 over the step), and the balcony's floor.
  const land = (x0, x1, y) => ({from: {x: -(HOME.x + x0), y: HOME.foot + y, fromRight: true}, to: {x: -(HOME.x + x1) + 1, y: HOME.foot + y, fromRight: true}});
  const lands = [land(ROOT_DOOR.x0 - 4, ROOT_DOOR.x1 + 4, ROOT_DOOR.h + 11), land(BALCONY.x0, BALCONY.x1, BY)];

  return {lands};
}

// The door edges' seconds: room for the ways at both ends and half a second out of sight. Up to the balcony through the
// tree 82 rows; down from the root door to the cot; from the balcony's floor to the cot under it; and in at the root
// door with the wood and out again, two ways of 34 ticks and half a second (at least 3.34).
const WAY_SECONDS = {balcony: 4, cot: 3.5, balconyCot: 3, wood: 3.5};

// His day, a round on the ground, 600 s, twice over: he stands at the door and looks out to the left, walks to the
// garden's right end and looks at the mushrooms, goes to the chopping block and looks at it, and walks back to the door. A
// walk key has him arrive at its time, so he sets off as long before it as the walk takes (7 s at most); every key
// walks, so wherever the scene starts him the key in charge brings him to its place. Each stop is about 93–100 s.
const ROUND = 300;

function dayTrack(t) {
  const keys = [];
  for (const o of [0, ROUND]) {
    keys.push(
      {t: o, place: "door", walk: true, pose: "stand", facingRight: true},
      {t: o + 50, place: "door", walk: true, pose: "look", facingRight: false},
      {t: o + 100, place: "conjure", walk: true, pose: "look", facingRight: false},
      {t: o + 200, place: "pile", walk: true, pose: "look", facingRight: false},
    );
  }
  t.track("day", 2 * ROUND, keys);
}

// The way at `door`, from his left edge and his feet's row before the root door: he is seen only inside its opening
// (x -22..4 from the trunk's middle, his place -21, so the clip is from -1 to 25), up to its arch's crown 31 over the
// step; the klump is tucked, since the arch has no room for it on his cap. In: he turns to the door as it swings open
// (6 ticks), walks right until the right jamb hides all of him (24 ticks), and it shuts (4 ticks). Out is the same
// backwards: it opens while he is hidden (4 ticks), he walks out to the left (24 ticks), and turns to stand as it
// shuts (6 ticks). 34 ticks each way, as Lighthouse's doorWay.
function rootDoorWay() {
  return doorWay(25, 31, -1);
}

// The way at `balcony`, before the balcony door (x -30..-8, his place -30, so the clip is from 0 to 22, 28 up to the
// arch's crown), as the root door's: he comes out to the left and goes in to the right, behind its right jamb. Its
// poses are walk, turn and stand, which keep his mug, since this is the end of the rail's floor.
function balconyDoorWay() {
  return doorWay(22, 28, 0);
}

function doorWay(inside, crown, left) {
  const key = (k, dx, pose, facingRight, open) => ({t: k / 24, dx, dy: 0, pose, facingRight, open});
  return {
    into: [
      key(0, 0, "turn", true, 0), key(6, 0, "walk", true, 1),
      key(30, inside, "walk", true, 1), key(34, inside, "walk", true, 0),
    ],
    out: [
      key(0, inside, "walk", false, 0), key(4, inside, "walk", false, 1),
      key(28, 0, "turn", false, 1), key(34, 0, "stand", false, 0),
    ],
    clip: {x: left, y: -crown, width: inside - left, height: crown},
    tucked: true,
  };
}

// The way at `cot`, from his left edge and his feet's row in the cot: he is seen only under the balcony's floor (the
// clip's top is its underside, 25 over the cot) and over the hatch's opening, 24 wide. Out (into the cot): the hatch
// opens while he is still hidden on the floor (4 ticks), he drops the 28 from the floor's walking surface from rest,
// facing right as he will lie, lands standing in the cot and the hatch shuts over him. In (out of the cot): he stands
// up in it for 6 ticks while the hatch opens, rises through it slowing (Lighthouse's hatchWay rises so) until he is gone over
// the floor's underside, and it shuts.
function hatchWay(t) {
  const tick = (k) => k / 24;
  const at = (k, dy, open) => ({t: tick(k), dx: 0, dy, pose: "stand", facingRight: true, open});
  const fall = t.arc({from: [0, -28], to: [0, 0], seconds: tick(7), t0: tick(4), pose: "stand", facingRight: true, open: 1, ease: "in"});
  const rise = t.arc({from: [0, 0], to: [0, -28], seconds: tick(6), t0: tick(6), pose: "stand", facingRight: true, open: 1});
  return {
    out: [
      at(0, -28, 0),
      ...fall,
      at(14, 0, 1),
      at(18, 0, 0),
      at(20, 0, 0),
    ],
    into: [
      at(0, 0, 0),
      ...rise,
      at(15, -28, 0),
    ],
    clip: {x: 0, y: -25, width: 24, height: 25},
    tucked: true,
  };
}

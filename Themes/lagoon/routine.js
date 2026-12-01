// His places, his path, his routine and the alarm.
//
// The places, each x his left edge counted from the window's right edge and y the row his feet stand on over the
// horizon (rows under it are depth: lower is nearer). Measured on the baked scene at 960 x 600, the horizon on row
// 396, so his feet's row on the screen is 396 - y and his box's left column 960 - x. WALK (-12) is the row he walks
// along the spit, GROUND (-9) the row a little behind it where the hut's stilts, the palm and the boulders stand.
// - `bench`: on the bench under the eave (SEAT, hut.js), two in from its left end, facing left to the table at its
//   left end (TABLE: its near edge 13.5 from his middle). The eave's fringe runs from 865 to 956 on the screen; the
//   bench from 919 to 946 and he from 921 to 943.
// - `bed`: a row over `bench`, for the sleeping pose: there his body's lowest pixels lie on the plank's lit top row
//   (405) and his cap hangs over its front; at `bench` his body would lie a row into the plank.
// - `launch`: the alarm's, at the basket by the palm's foot, facing left (the probe's: his left edge 139). The basket
//   stands six rows nearer than his feet (palm.js, BASKET_Y), its bundle's top row (401) a row under `hold`'s front hand.
// - `stockDown`: left of the basket, facing right: the bundle in his arms (his hand (25, 14) on its grip) lies at
//   columns 809 to 820 and rows 401 to 408, its foot on the basket's top row (408): STOCK is that box, where the
//   plate `stock` stands with the bundle's own pixels. His lowest pixels on the basket's foot's row.
// - `door`, `doorstep`: one pixel on the sill, his middle on the door's (897), his feet on the platform's lit top row.
// - `stepIn`, `stepFoot`: one pixel on the sand at the steps' foot, plumb under the door, 13 rows down the two treads.
//   They are not joined to each other, so the walker takes the door edge from `door` to `doorstep`.
// - `post`: by the hut's left corner post (872 to 875), in sight, facing it, his front hand on its left side.
// - `rocks`: right of the great boulder (its right edge at 774 by its foot), on the dry sand before the palm, facing
//   left along the spit to the garden, the small boulder at the water's edge and the lagoon past the tip.
// - `hammockFoot`: on WALK before the hammock's right half; `hammockEdge`: in the loaded cloth (hammock.js, SUNK and
//   SIT), his body over its middle, his lowest pixels on row 397, two rows over the sunk cloth's foot; the walk between
//   them 13 across and 11 up (40 degrees). `hammock` is `hammockEdge`'s pixel and the nest he rests in: the only way
//   to it is the script edge from `hammockEdge`, which plays `lieDown` going in and `getUp` (or `getUpQuick`, when the
//   lantern calls him) coming out (life.js). The sunk cloth shows while he is at `hammock` (`at:hammock`).
// - `gardenLeft`, `gardenRight`: the garden's ground before the great boulder's foot (GARDEN, spit.js), 18 apart.
// - `conjure`: `rocks`' own pixel, facing left to the garden, his left edge 6 right of its right end; the klump's box
//   over his cap (rows 376 to 391, columns 780 to 794) is sky: the boulder's right edge is at 774 or less there,
//   the palm lantern's lowest cap ends on row 375 and its tassel begins at column 796.
// - `bucket`: on the sand left of the castle, facing right: the bucket at rest (`bucketRest`, castle.js) lies where
//   his hands hold it, BUCKET_REST (columns 868 to 877, rows 411 to 421), its foot two rows over his feet's.
// - `fill`: at the wash's edge, where the spit's middle tongue of foam reaches the row under his feet at its highest.
// - `castleDown`: left of the castle, facing right, the bucket in his arms (columns 881 to 890) over its left edge.
// - `castleView`: a step back from it, his box 21 clear of the castle's.
// - `castleRight`: right of the castle, facing left, his box from its right edge on; reached from the bench, down
//   the sand in front of the steps, so that he never passes behind or through the castle.
// - points: `lamp` (the palm's lantern), `pane` (the window), `castle` (the castle's foot, its middle: CASTLE).

const HALF_MAN = 23 / 2;
// His front hand in `hold`, standing, facing right (ManHold.hand): the pixel of his box, from its top left, where a
// thing in his arms has its grip.
const HOLD_HAND = {x: 25, y: 14};
// Where a thing in his arms lies, as a plate's anchor, when he stands at `place` facing right holding it by `grip`:
// his box's top row is 22 rows over his feet's row (the engine draws his 22 rows from feetRow - 22; measured at the
// set-down in moment `stock`, where 21 left the carried bundle a row over the plate), so the plate's top edge is
// 22 - (hand.y - grip.y) over the place's.
const heldAt = (place, grip) => ({x: place.x - (HOLD_HAND.x - grip.x), y: place.y + 22 - (HOLD_HAND.y - grip.y), fromRight: true});

// The places, from the window's right edge (x his left edge) and up from the horizon (y his feet's row).
const BENCH = {x: -(HUT.x + SEAT.x0 + 2), y: WALK};
const DOOR_AT = {x: -Math.round(HUT.x + (DOOR.x0 + DOOR.x1) / 2 - HALF_MAN), y: GROUND + HUT.floor + 1};
const PLACES = {
  bench: BENCH,
  bed: {x: BENCH.x, y: BENCH.y + 1},
  launch: {x: -Math.round(LX + 0.5 - 11.5), y: WALK},
  stockDown: {x: 165, y: BASKET_Y + 1},
  door: DOOR_AT,
  doorstep: DOOR_AT,
  stepIn: {x: DOOR_AT.x, y: WALK},
  stepFoot: {x: DOOR_AT.x, y: WALK},
  post: {x: 110, y: WALK},
  rocks: {x: 184, y: WALK - 6},
  hammockFoot: {x: 107, y: WALK},
  hammock: {x: 120, y: SUNK.feet},
  hammockEdge: {x: 120, y: SUNK.feet},
  gardenLeft: {x: -GARDEN.left, y: GARDEN.row},
  gardenRight: {x: -GARDEN.right, y: GARDEN.row},
  conjure: {x: 184, y: WALK - 6},
  bucket: {x: 108, y: WALK - 15},
  fill: {x: 120, y: WALK - 16},
  castleDown: {x: 95, y: CASTLE.foot},
  castleView: {x: 116, y: CASTLE.foot},
  castleRight: {x: -CASTLE.x1, y: CASTLE.foot},
};
// Where the bundle lies on the basket and the bucket at rest, each as he holds it at his place.
const STOCK = heldAt(PLACES.stockDown, BUNDLE_GRIP);
const BUCKET_REST = heldAt(PLACES.bucket, BUCKET_GRIP);

function routine(t) {
  for (const [name, p] of Object.entries(PLACES)) t.place(name, {x: p.x, y: p.y, fromRight: true});
  t.place("lamp", {x: -(LAN.x0 + 7), y: LAN.y0 + 9, fromRight: true});
  t.place("pane", {x: -(HUT.x + Math.round((WIN.x0 + WIN.x1) / 2)), y: GROUND + Math.round((WIN.y0 + WIN.y1) / 2), fromRight: true});
  t.place("castle", {x: -CASTLE.mid, y: CASTLE.foot, fromRight: true});

  // The ways. Along WALK from the bench under the eave: past the steps' foot (`stepIn` and `stepFoot`, one pixel), the
  // hut's corner post and the hammock's foot, the basket at the palm's foot (`launch`), to where he lays
  // the bundle on it (`stockDown`, two rows deeper) and on to the boulders (`rocks`, where he also conjures). Off it:
  // up onto the bench's plank to sleep (1 plumb), up to the hammock's middle (13 across and 11 up) and into it by its
  // scripts, whoever sends him, and down from the post over the sand to the castle's places by the wash (Task 8's: the
  // bucket at rest, the castle, the water's edge).
  t.path("bench", "bed", "walk");
  t.path("bench", "stepIn", "walk");
  t.path("stepIn", "post", "walk");
  t.path("bench", "stepFoot", "walk");
  t.path("stepFoot", "post", "walk");
  t.path("post", "hammockFoot", "walk");
  t.path("hammockFoot", "hammockEdge", "walk");
  t.path("hammockEdge", "hammock", "script", {into: "lieDown", out: "getUp", outQuick: "getUpQuick"});
  t.path("post", "launch", "walk");
  t.path("launch", "stockDown", "walk");
  t.path("stockDown", "rocks", "walk");
  t.path("rocks", "conjure", "walk");
  t.path("post", "bucket", "walk");
  t.path("bucket", "castleDown", "walk");
  t.path("bucket", "castleView", "walk");
  t.path("castleView", "fill", "walk");
  // Down from the bench to the castle's right side, behind nothing of it: his box stays right of its box.
  t.path("bench", "castleRight", "walk");
  // Up the two treads to the door and down again: `stepIn` and `stepFoot` are one pixel at the steps' foot, plumb
  // under `door` and `doorstep` (one pixel on the sill), and are not joined to each other, so the walker goes from
  // `door` to `doorstep` through the hut: a walk costs its length and a door edge its length plus its seconds at his
  // walk (Walker.shortest), 0 + 5 x 12 = 60, against the way round on foot, down the treads (13), along to the bench and
  // back (35 + 35) and up them again (13), 96; by the post 98. He goes up by `stepIn` and comes down by `stepFoot`.
  t.path("stepIn", "door", "walk");
  t.path("doorstep", "stepFoot", "walk");
  t.path("door", "doorstep", "door", DOOR_SECONDS, {from: doorWay(), to: doorWay()});

  dayTrack(t);
  // First that holds: in a storm he braces by the hut's corner post, in sight; asleep in the rain on the bench under
  // the eave; asleep else in the hammock; in rain he sits on the bench under the eave; in the dark he reads there in
  // the light from the window; else his round.
  t.routine([
    {name: "storm", when: ["storm"], place: "post", pose: "brace", facingRight: true},
    {name: "asleep-wet", when: ["asleep", "wet"], place: "bed", pose: "sleep", facingRight: false},
    {name: "asleep", when: ["asleep"], place: "hammock", pose: "sleep", facingRight: false},
    {name: "wet", when: ["wet"], place: "bench", pose: "sit", facingRight: false},
    {name: "evening", when: ["dark"], place: "bench", pose: "sit", facingRight: false},
    {name: "day", when: "always", track: "day"},
  ]);
  t.alarm({place: "launch", pose: "lantern", beamLayer: "beam", asking: "launch", done: "launchDone"});
  // The tea is drunk sitting on the bench, facing the small table at its left end; the garden is the beach grass
  // before the great boulder's foot, and he conjures from the sand right of the boulder, facing it.
  t.spots({
    tea: "bench", teaFacingRight: false, tableTall: cozy.reach.teaTable,
    garden: ["gardenLeft", "gardenRight"], conjure: "conjure",
  });
}

// The door edge's seconds: the two ways (34 ticks each) and about two seconds inside. Asked as he turns to go in, he
// cannot turn back inside the edge and finishes it first (Walker.go), then runs from `doorstep` down by `stepFoot` and
// along WALK to the basket (about 2.7 s) and lights the lantern 5 s after he is there: at 6 s the lantern pose came
// 14.21 s after the ask (moment `asked-at-the-door`), 0.29 s inside the 14.5 the design keeps under A3's 15, so the
// edge is a second shorter (13.21 s).
const DOOR_SECONDS = 5;

// The way at `door` and at `doorstep`, from his left edge and his feet's row on the sill: he is seen only inside the
// door's frame (hut.js, DOOR: the opening 13..37 of the hut, his place 14, so the clip is from -3 to 23, below), up to
// the frame's top, 29 over his feet; the klump is tucked, since the frame has no room for it on his cap. In: he turns
// to the door as it swings open (6 ticks), walks right until the right jamb hides all of him (24 ticks), and it shuts
// (4 ticks). Out is the same backwards: it opens while he is hidden (4 ticks), from a quarter open on its first tick,
// so that what he carries out ahead of him, past his box, is first seen in the dark of the opening and never on the
// shut door; he walks out to the left (24 ticks), and turns to stand as it shuts (6 ticks). Sea Railway's door's way,
// mirrored. The clip's right side is the opening's own edge, not the frame's: what he carries reaches past his box,
// and would show on the frame's right jamb while he is behind it. Its left side keeps the frame, which is where the
// bundle in his arms reaches as he stands in the doorway facing left (3 past his box).
function doorWay() {
  const place = -DOOR_AT.x - HUT.x;                       // his left edge, from the hut's left end
  const left = DOOR.x0 - 2 - place, right = DOOR.x1 - place, crown = DOOR.top + 2 - (HUT.floor + 1);
  const behind = right + 4;                               // his left edge 4 past the clip's right side: his cap's brim
                                                          // reaches 3 out of his box at his front as he faces left
  const key = (k, dx, pose, facingRight, open) => ({t: k / 24, dx, dy: 0, pose, facingRight, open});
  return {
    into: [
      key(0, 0, "turn", true, 0), key(6, 0, "walk", true, 1),
      key(30, behind, "walk", true, 1), key(34, behind, "walk", true, 0),
    ],
    out: [
      key(0, behind, "walk", false, 0.25), key(4, behind, "walk", false, 1),
      key(28, 0, "turn", false, 1), key(34, 0, "stand", false, 0),
    ],
    clip: {x: left, y: -crown, width: right - left, height: crown},
    tucked: true,
  };
}

// His day, a round of 600 s in two halves of 300 that take turns. In the first he reads on the bench under the eave,
// goes from it to the steps' foot, where the key starts the script `stock` (life.js: in at the door, out with a bundle
// of folded lanterns, along the spit to the basket to lay it there), rests in the hammock, and walks out along the spit
// to the boulders and stands looking out over the water until the half is out. In the second he reads on the bench,
// stands at the boulders, and rests in the hammock until he walks back to the bench for the next round. A walk key has
// him arrive at its time, so he sets off as long before it as the way takes (bench to boulders about 12 s, boulders to
// hammock or hammock to bench about 9 s, its way in or out counted); every key walks, so that wherever the scene starts
// him, the key in charge says where he belongs. He gets into the hammock and out of it by its scripts (life.js), which
// the edge to `hammock` plays as he goes along it, so a key need only send him there or away. The hammock's key in the
// first half is due while `stock` still has him: a script holds him, so he sets off from the basket as it ends and
// lies down at about 56.7 s; the boulders' key after it is timed so that he gets up at 132 s. The stays: bench 28 s
// and about 88 s, boulders about 147 s and 87 s (234 s, 39 % of the round: cozydev's own doings start only from a calm
// pose, and `look` is his calm one here), hammock about 75 s and 94 s.
const HALF = 300;

function dayTrack(t) {
  const key = (t, place, pose, more) => Object.assign({t, place, walk: true, pose, facingRight: false}, more || {});
  t.track("day", 2 * HALF, [
    key(0, "bench", "sit"),
    key(28, "stepIn", "stand", {script: "stock"}),
    key(57.2, "hammock", "lie"),
    key(141.25, "rocks", "look"),
    key(HALF, "bench", "sit"),
    key(HALF + 100, "rocks", "look"),
    key(HALF + 196.2, "hammock", "lie"),
  ]);
}

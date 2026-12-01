// His places, his ways and his day: he fishes at the deck's left end, walks over the boardwalk to the bench under the
// tree and reads there, and goes back; once a round he goes into the house on the way and comes out again. In rain
// and in a storm he is in the shelter; asleep and in the dark on the bench. When asked he goes to the lamp's post.
//
// The places, each x his left edge counted from the window's right edge and y the row his feet stand on over the
// horizon (rows under it are depth: lower is nearer). Measured on the baked scene at 960 x 600, horizon on row 420:
// - `bench`: on the bench under the tree (BENCH, 28 wide), his middle 66.5 from the right edge, facing left.
// - `tea`: the bench's own seat, where he drinks his tea facing the table at its left end (TEA_TABLE: its near
//   edge at 77, 10.5 from his middle). The same point as `bench`: the tea is drunk where he reads.
// - `shore`: at the boardwalk's top on the islet's shore, his middle on the boardwalk's.
// - `deck`: at the boardwalk's foot on the deck's walk row (the deck's top runs from PL.back to PL.lip; he walks on
//   PL.walk, its middle row, along its whole length, 238 to 62).
// - `post`: the alarm's, at the lamp's foot: `rod`'s own point, his middle on the post's shaft (a point left of its
//   middle), so that asked at the rod he lights the lamp where he stands, and from anywhere else he walks to the post's
//   foot and not past it. In front of the post (its foot is 4 rows deeper than PL.walk), his raised hands at either
//   side of the shaft, the glass 27 rows over his cap: the lantern pose reaches no higher.
// - `rod`: at the deck's left end, his left edge 236 from the right edge (the deck ends at 238), facing left. He
//   stands in front of the lamp's foot; the glass (232..215, rows -6..11) is 30 rows over his cap.
// - `wave`: on the deck right of the name board (it ends at 153), in front of the boardwalk's foot, his right edge
//   at 130, two points left of where the standing train's nose comes to (128).
// - `seat`: on the shelter's seat (SEAT), his body in its middle, his feet two rows nearer than its walls' foot;
//   sitting, his cap is two rows under the inner wall's top and four under the roof.
// - `goods`: on the deck between the lamp and the name board, facing right to where the goods stand: under the
//   name board, 182 to 155, between the posts and in front of them, so he stands beside them without hiding them
//   and the standing train (from 128 rightward) is never in front of them.
// - `door`: on the house's step, his middle on the door's (146), his feet on the step's lit top row.
// - `bed`: on the bench's seat, 1 over `bench`: the sleeping pose (a hammock's curve) leaves empty rows under his body
//   in its box, so 1 over, not the seat's 4 (islet.js), lays his body's lowest pixels on the seat's top row; his cap,
//   hanging at the seat's left, comes down over the plank's front. As Mountain Hut's `bed` is its bench.
// - `seatTop`: a point, the seat's top row under his body's middle as he sleeps; moment `asleep` holds him to it.
// - `setDownChurn`, `setDownChurn2`, `setDownBicycle`, `setDownSack`, `setDownParcel`, `setDownCrate`,
//   `setDownBasket`, `setDownBarrel`: on the walk row, where he sets each thing of the goods down (goods.js,
//   `setDownPlaces`), so that it lands where his hands held it; the crate's is the suitcase's too, and the barrel's
//   the plant's.
// - `pileView`: left of every set-down place, where he looks at the pile after setting a thing down, so that the
//   thing, which lands where his hands held it at his body's edge, stands clear of him (judge 2): the things' boxes
//   begin at -182 (the churn and the bicycle), at column 22 of his box there, and his body ends at about 19.
// - `doorstep`: `door`'s own pixel, the other end of the door edge: he goes in at `door` and comes out here.
// - `stepFoot`: `shore`'s own pixel, the foot of the way down from `doorstep` to the deck that only the step takes.
// - `lawn`: a place he only passes, on the grass in front of the garden's bed (two rows nearer than its near edge),
//   on the line from the boardwalk's top to the bench, so the way to the bench is the same with it or without it.
// - `gardenLeft`, `gardenRight`: the garden's ends on its bed under the clothesline (GARDEN), 28 apart on one row.
// - `conjure`: on the grass right of the sand path, before the house's right corner, his right edge three points
//   left of the garden's left end, facing it; two rows nearer than the bed's near edge.
// - `windsock`: a point, the windsock's foot (WINDSOCK), the middle of its mast.

const HALF_MAN = 23 / 2;

// Where he looks at the pile from, his left edge from the right edge: 22 left of the things' leftmost box (-182).
const PILE_VIEW = 204;

function routine(t) {
  const wx = Math.round((WALKWAY.x0 + WALKWAY.x1) / 2 - HALF_MAN);
  const bench = {x: -(BENCH.x0 + 2), y: BENCH.y, fromRight: true};
  const door = {x: -Math.round(HX + 17 - HALF_MAN), y: G + 2, fromRight: true};
  t.place("bench", bench);
  t.place("tea", bench);
  t.place("bed", {x: bench.x, y: BENCH.y + 1, fromRight: true});
  t.place("shore", {x: -wx, y: WALKWAY.top, fromRight: true});
  t.place("deck", {x: -wx, y: PL.walk, fromRight: true});
  t.place("post", {x: -(POST + 4), y: PL.walk, fromRight: true});
  t.place("rod", {x: -ROD_X, y: PL.walk, fromRight: true});
  t.place("wave", {x: 153, y: PL.walk, fromRight: true});
  t.place("seat", {x: -Math.round((SEAT.x0 + SEAT.x1) / 2 - HALF_MAN), y: SEAT.feet, fromRight: true});
  t.place("goods", {x: 207, y: PL.walk, fromRight: true});
  const SET_DOWN = setDownPlaces();
  for (const [name, x] of SET_DOWN) t.place(name, {x, y: PL.walk, fromRight: true});
  t.place("pileView", {x: PILE_VIEW, y: PL.walk, fromRight: true});
  t.place("door", door);
  t.place("doorstep", door);
  t.place("stepFoot", {x: -wx, y: WALKWAY.top, fromRight: true});
  t.place("lawn", {x: 104, y: GARDEN.near - 2, fromRight: true});
  t.place("gardenLeft", {x: -GARDEN.left, y: GARDEN.row, fromRight: true});
  t.place("gardenRight", {x: -GARDEN.right, y: GARDEN.row, fromRight: true});
  t.place("conjure", {x: -(GARDEN.left - 3 - 23), y: GARDEN.near - 2, fromRight: true});
  t.place("windsock", {x: -(WINDSOCK.x + 1), y: WINDSOCK.foot, fromRight: true});
  t.place("seatTop", {x: -(BENCH.x0 + 18), y: BENCH.y + 4, fromRight: true});

  // The ways. Along the deck's walk row from its left end: the rod, the lamp's post, the goods' spot, the boardwalk's
  // foot; the wave's spot a point right of it, and the shelter's seat two rows deeper to the right. Up the boardwalk to
  // the shore, and over the grass: to the step, to where he conjures, and past the garden's bed to the bench, where
  // the tea is (the same point), and up onto its seat to sleep (1 plumb).
  t.path("rod", "post", "walk");
  t.path("post", "goods", "walk");
  t.path("goods", "pileView", "walk");
  // From the look at the pile through each set-down place, left to right, to the boardwalk's foot.
  ["pileView", ...SET_DOWN.map(([name]) => name), "deck"].reduce((from, to) => (t.path(from, to, "walk"), to));
  t.path("deck", "wave", "walk");
  t.path("deck", "seat", "walk");
  t.path("deck", "shore", "walk");
  t.path("shore", "door", "walk");
  t.path("shore", "conjure", "walk");
  t.path("shore", "lawn", "walk");
  t.path("lawn", "bench", "walk");
  t.path("bench", "tea", "walk");
  t.path("bench", "bed", "walk");
  t.path("doorstep", "lawn", "walk");
  // Down from the step to the deck: `stepFoot` is the shore's own pixel, a second place there that only the step
  // reaches, so that he comes out of the door with a thing and walks straight down to the deck instead of back in
  // through the house (the door edge's 72 is shorter than the way round by the lawn). Going from the door to the step
  // the door edge stays the shortest: 72 against 11 + 38 + 38 + 11 = 98 down to the deck and back up this way.
  t.path("doorstep", "stepFoot", "walk");
  t.path("stepFoot", "deck", "walk");
  // In at the door and out again: a door edge from `door` to `doorstep`, on one pixel, with the door's way at both
  // ends. The walker takes it to go from one to the other because the way round on foot, down to the shore, along to
  // the lawn and back up to the step, is longer: a walk costs its length and a door edge its length plus its seconds
  // at his walk (Walker.shortest), here 0 + 6 x 12 = 72 against 11 + 50 + 53 = 114. Nothing else he does comes this
  // way: from the step to anywhere he walks, and only the round's key at `doorstep` asks for it.
  t.path("door", "doorstep", "door", DOOR_SECONDS, {from: doorWay(), to: doorWay()});

  dayTrack(t);
  // First that holds: in a storm he braces in the shelter, in sight; asleep on the bench's seat under the tree; in rain he
  // sits in the shelter on its seat; in the dark he reads on the bench in the light from the window; else his round.
  t.routine([
    {name: "storm", when: ["storm"], place: "seat", pose: "brace", facingRight: false},
    {name: "asleep", when: ["asleep"], place: "bed", pose: "sleep", facingRight: false},
    {name: "wet", when: ["wet"], place: "seat", pose: "sit", facingRight: true},
    {name: "evening", when: ["dark"], place: "bench", pose: "sit", facingRight: false},
    {name: "day", when: "always", track: "day"},
  ]);
  t.alarm({place: "post", pose: "lantern", beamLayer: "beam"});
  // The tea is drunk sitting on the bench, facing the table at its left end; the garden is the bed under the
  // clothesline, and he conjures from the grass before the house's corner.
  t.spots({
    tea: "tea", teaFacingRight: false, tableTall: cozy.reach.teaTable,
    garden: ["gardenLeft", "gardenRight"], conjure: "conjure",
  });
}

// The door edge's seconds: the two ways (34 ticks each) and about three seconds inside. Asked as he turns to go in,
// he cannot turn back inside the edge and finishes it first (Walker.go), then runs from `doorstep` down by `stepFoot`
// to the lamp: the lantern pose 11.17 s after the ask (measured 2026-11-19 in moment `asked-at-the-door`; 14.96 s
// in Sea Railway's first pass, before the way down by `stepFoot`), inside A3's 15. With a thing in his arms, asked
// as he comes out of the door, 6.6 s (moment `asking-carrying`). At 9 s it was about 17.6 s.
const DOOR_SECONDS = 6;

// The way at `door` and at `doorstep`, from his left edge and his feet's row on the step: he is seen only inside the
// door's frame (house.js, DOOR: the opening 7..27 from the house's middle and its frame 2 round it, his place 6, so
// the clip is from 1 to 23 (below), up to the frame's
// top, 29 over his feet; the klump is tucked, since the frame has no room for it on his cap. In: he turns to the door
// as it swings open (6 ticks), walks left until the left jamb hides all of him (24 ticks), and it shuts (4 ticks). Out
// is the same backwards: it opens while he is hidden (4 ticks), from a quarter open on its first tick, so that what
// he carries out ahead of him, past his box, is first seen in the dark of the opening and never on the shut door; he
// walks out to the right (24 ticks), and turns to stand as it shuts (6 ticks). Deepwood's root door's way, mirrored.
// The clip's left side is the opening's own edge, not the frame's (judge 2): what he carries reaches past his box,
// and would show on the frame's left jamb; its right side keeps the frame, for his cap as he stands in the doorway.
function doorWay() {
  const place = Math.round(HX + 17 - HALF_MAN) - HX;      // his left edge, from the house's middle
  const left = DOOR.x0 - place, right = DOOR.x1 + 2 - place, crown = DOOR.y1 + 2 - 2;
  const behind = left - 23;                               // his right edge one left of the clip
  const key = (k, dx, pose, facingRight, open) => ({t: k / 24, dx, dy: 0, pose, facingRight, open});
  return {
    into: [
      key(0, 0, "turn", false, 0), key(6, 0, "walk", false, 1),
      key(30, behind, "walk", false, 1), key(34, behind, "walk", false, 0),
    ],
    out: [
      key(0, behind, "walk", true, 0.25), key(4, behind, "walk", true, 1),
      key(28, 0, "turn", true, 1), key(34, 0, "stand", true, 0),
    ],
    clip: {x: left, y: -crown, width: right - left, height: crown},
    tucked: true,
  };
}

// His day, a round of 600 s in two halves of 300 that take turns, as Lighthouse's: he fishes at the deck's left end, in
// stance A in the first half and B in the second, for about the half's first 160 s; then he walks along the deck, up
// the boardwalk and over the grass to the bench, and reads there until he walks back for the next half. In the first
// half he goes up to the house's step on the way, stands at the door, goes in and comes out again after about three
// seconds, and walks on to the bench from the step. A walk key has him arrive at its time, so he sets off as long
// before it as the way takes (from the rod to the bench about 16 s, to the door 11 s); every key walks, so that
// wherever the scene starts him, the key in charge says where he belongs.
//
// At the rod his fishing's scripts start on the keys, as Lighthouse's routine.js has them (fishing.js has the scripts): he
// casts as he comes to his rod; a fish bites (and he strikes too late) 24 s into the first half and 40 s into the
// second; in the first half only he reels in a fish at 45 s, holds it up, throws it to the gull and casts again;
// and he reels up before he goes and sets the rod against the lamp's post. The reel-up's 1.25 s and the set-by's
// 10/24 s end at 161.0 and 459.0 s, as his walks to the door (key 172) and the bench (key 475) are due to begin; a
// script holds him, so he looks ahead and sets off a third of a second later (161.33 and 459.33 s, measured), with
// nothing between. The keys are whole ticks (n / 24 s), as the steps are.
const HALF = 300;
const FISH = {bite: [24, 40], catch: 45, reelUp: [3824 / 24, 3776 / 24]};

function atRod(t, frame, script) {
  const key = {t, place: "rod", walk: true, pose: "fish", facingRight: false, frame};
  if (script) key.script = script;
  return key;
}

function dayTrack(t) {
  const keys = [];
  for (const f of [0, 1]) {
    const o = f * HALF;
    keys.push(atRod(o, f, "cast"), atRod(o + FISH.bite[f], f, "bite"));
    if (f === 0) keys.push(atRod(o + FISH.catch, f, "reel"));
    keys.push(atRod(o + FISH.reelUp[f], f, "reelUp"));
    if (f === 0) {
      keys.push(
        {t: o + 172, place: "door", walk: true, pose: "stand", facingRight: false},
        {t: o + 190, place: "doorstep", walk: true, pose: "stand", facingRight: true},
        {t: o + 205, place: "bench", walk: true, pose: "sit", facingRight: false},
      );
    } else {
      keys.push({t: o + 175, place: "bench", walk: true, pose: "sit", facingRight: false});
    }
  }
  t.track("day", 2 * HALF, keys);
}

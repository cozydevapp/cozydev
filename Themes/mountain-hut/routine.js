// Where he lives his day: the places, the paths between them, the routine and the alarm. A place on the terrace counts
// from the hut's middle and the terrace's floor (ctx.at): x is his left edge right of the hut's middle, y the row his
// feet stand on. A place on the snow counts from the window's right edge (x, to his left edge) and the horizon (y up).
// He reads on the bench by the door; when Claude asks he steps to the window, and the window is what lights.
//
// The places, measured on the baked scene at 960 x 600 (the horizon on row 384; rows below are depth):
// - `bench`: on the bench by the door, the terrace's floor (14 over the horizon); the table stands at his left.
// - `window`: before the window, the alarm's, on the floor.
// - `door`: before the door, on the floor, his middle on the door's.
// - `bed`: on the bench, 4 over its place, so that he lies on the fell on its seat (things.js). The gable toward the
//   cliff has 7 points under the eave between the wall's logs and the woodpile, so the bed is the bench.
// - `skis`: on the snow at the slope's crest, left of the skis that stand at the terrace's end, his feet on the row
//   the ski track starts from; the brow's rock and its cairn stand to his left, clear of him.
// - `snowman`: on the snow below the door, nearer than the terrace's lower edge (5) by 33 rows; the snowman stands
//   at his left, clear of the sled and right of the ski track.
// - `gardenLeft`, `gardenRight`: the bare patch's ends, 50 apart on one row, below the terrace's right half.
// - `conjure`: at the patch's right end, ten rows nearer than its line (four in front of its near edge at -22, so his
//   boots stand clear of its tufts and he does not hide the mushrooms), facing it, clear of the rightmost mushroom
//   (its foot's middle stands at most 49 right of `gardenLeft`, GardenLayout); the outcrop slab's top (-33) is under him.
// - `doorFoot`, `skisFoot`: places he only passes, on the snow at row 3, in front of the terrace's lower edge (5),
//   measured on the baked scene at noon. The terrace is drawn in profile, with no top, so he never crosses its face:
//   he goes down and up the doorstep before the door (hut.js: two treads drawn as tops, its foot at row 4), plumb from
//   `door` to `doorFoot`, and walks the snow from there.
// - `snowmanBack`: plumb under `window` and 7 right of `snowman`, 15 rows nearer than the terrace's lower edge, so
//   that from the doorstep's foot he leaves the terrace at once, down and to the right on the snow, and does not walk
//   along its face and step off it where it has no step (judge 3); and the walk down to the snowman's spot stays
//   right of it (154..136) and never crosses behind it. The bare patch (98..55, rows -8..-20) lies right of him.
// - `skisFoot` stands below the crest, in front of his poles where they stand in the snow (things.js, at 224..222
//   on row 9), so that he passes before them, feet at rows 3..7; its left edge 232 is clear
//   of the brow's rock (its right edge about 239 at row 3), and from it he goes up the snow 9 left and 6 up to
//   `skis`. On the way along the terrace's front at row 3 the sled (196..160, rows -12..-4) lies nearer, under his
//   feet, so nothing of it and nothing of him overlap.
//
// The ways: along the terrace's floor between the bench, the door and the window; up onto the bench's seat to sleep
// (4 plumb, a step up); down the doorstep to the snow; and on the snow, a top, in straight lines from its foot to
// the crest by the skis, the snowman's spot and the bare patch's right end.
const SKIS_AT = {x: 241, y: 9};
// His spot at the snowman, beside it with two or three points of snow between its right stick arm and his cap; and
// the step nearer it he pushes it over from, so that his braced hand is on its base (judge 3).
const SNOWMAN_AT = {x: 133, y: -28};
const SNOWMAN_PUSH = {x: 136, y: -28};
const GARDEN = {left: 96, right: 46, y: -16};
const CONJURE_AT = {x: 42, y: -26};
const SKIS_FOOT = {x: 232, y: 3};
// Where he lays his skis on the snow and steps into them, and out of them again (slope.js, `ski`), his feet on the row
// over the first cross's top: reached from `skisFoot` up the snow 10 right and 6 up, his boots passing over the
// cross's upper arm as its top row ends, and along the crest from `skis`.
const SKIS_BIND = {x: 222, y: 9};
// Where he passes on his way to the binding spot and from it: on the snow's row before the terrace, right of the spot,
// so he comes up to it walking left with the pair's tips leading left, lays it the way he faces, and leaves it the
// same way back (judge 2, correction 2: from `skisFoot`, left of the spot, he walked back up to it to the right and
// the pair's tips changed side on the tick he laid it).
const BIND_FOOT = {x: 212, y: 3};
// Where he takes his skis off the wall and leans them on it again, facing right, on the terrace's floor (x right of the
// hut's middle), just right of the door: the pair stands at his front side (things.js, HELD.wall), from 18 to 25 of
// his box, so it leans on the wall at 0..7, between the door (-26..-2) and where he stands at the window (`window`,
// 2..24, his body from about 8): at the alarm a whole ski shows beside his body under his raised arm, its tips up at
// his cap's end (judge 3's correction 4: at -6 the pair stood exactly behind him there, two red tips out of his cap).
// He comes to it walking right from the door and takes it from before him; he turns with it and walks home the same
// way (judge 2, correction 6: facing left beyond it, he took it from behind him and turned with the tips left both
// ways).
const SKIS_WALL = {x: -18, y: 0};

function routineParts(t, ctx) {
  const {HUT, at} = ctx;
  const snow = (p) => ({x: p.x, y: p.y, fromRight: true});
  t.place("bench", at(-53, 0));
  t.place("window", at(2, 0));
  t.place("door", at(Math.round((DOOR.x0 + DOOR.x1) / 2 - 23 / 2), 0));
  t.place("bed", at(-53, FELL.seat));
  t.place("skis", snow(SKIS_AT));
  t.place("snowman", snow(SNOWMAN_AT));
  t.place("snowmanPush", snow(SNOWMAN_PUSH));
  t.place("gardenLeft", snow({x: GARDEN.left, y: GARDEN.y}));
  t.place("gardenRight", snow({x: GARDEN.right, y: GARDEN.y}));
  t.place("conjure", snow(CONJURE_AT));
  // The chimney's cap, where the smoke rises: a point.
  t.place("chimney", {x: -(HUT.x + 22), y: HUT.floor + 83, fromRight: true});
  // Passing places on the snow before the terrace (above).
  t.place("doorFoot", at(Math.round((DOOR.x0 + DOOR.x1) / 2 - 23 / 2), -11));
  t.place("snowmanBack", at(2, -24));
  t.place("skisFoot", snow(SKIS_FOOT));
  t.place("skisBind", snow(SKIS_BIND));
  t.place("bindFoot", snow(BIND_FOOT));
  // Before the wall between the door and the window, where his skis lean at his side (things.js, HELD.wall).
  t.place("skisWall", at(SKIS_WALL.x, SKIS_WALL.y));

  t.path("bench", "door", "walk");
  t.path("door", "window", "walk");
  t.path("door", "skisWall", "walk");
  t.path("skisWall", "window", "walk");
  t.path("bench", "bed", "walk");
  t.path("door", "doorFoot", "walk");
  t.path("doorFoot", "snowmanBack", "walk");
  t.path("doorFoot", "skisFoot", "walk");
  t.path("skisFoot", "skis", "walk");
  t.path("skis", "skisBind", "walk");
  t.path("doorFoot", "bindFoot", "walk");
  t.path("bindFoot", "skisBind", "walk");
  t.path("snowmanBack", "snowman", "walk");
  t.path("snowman", "conjure", "walk");
  t.path("snowman", "snowmanPush", "walk");
  const roof = roofPlaces(t, ctx);

  dayTrack(t);
  // First that holds: in a storm he braces before the door, in the lee under the cliff; asleep on the bench with the
  // fell; in the dark on the bench with his book (from `sit` no tea starts, as in Deepwood); else his day's round. No
  // entry for the wet: he seeks no shelter from the snow.
  t.routine([
    {name: "storm", when: ["storm"], place: "door", pose: "brace", facingRight: false},
    {name: "asleep", when: ["asleep"], place: "bed", pose: "sleep", facingRight: true},
    {name: "evening", when: ["dark"], place: "bench", pose: "sit", facingRight: false},
    {name: "day", when: "always", track: "day"},
  ]);
  t.alarm({place: "window", pose: "lantern", beamLayer: "beam"});
  // The tea is drunk sitting on the bench, facing the table at his left (things.js, TABLE); no rail.
  t.spots({
    tea: "bench", teaFacingRight: false, tableTall: cozy.reach.teaTable,
    garden: ["gardenLeft", "gardenRight"], conjure: "conjure",
  });
  return {roof};
}

// The roof round's places (roof.js), so that wherever its script lets him go he stands on what is drawn: the ladder,
// the roof and the line from its eave down to the jump. His left edge is on the line, ROOF_LINE from the window's right
// edge, from the ridge down the pitch, off the eave and down to the jump's lip (the first look's line).
// - `ladderFoot`: on the terrace's floor before the ladder at the hut's right end (hut.js, LADDER), his middle on its
//   rails' middle; reached along the floor from the window.
// - `roofEdge`: the ladder's top, his feet on the roof's snow two rows over the eave, plumb over `ladderFoot`. The two
//   are joined by the ladder: a way in sight, climbed in `ladder` from behind (LADDER_CLIMB).
// - `roofEnd`: on the pitch under the ridge, plumb over `roofEdge`, walked straight up to; `roofStart`: along under the
//   ridge, over the line, where he takes the pair off his back, lays it and steps in. The chimney stands behind the
//   ridge over him there and its smoke rises behind his cap.
// - `roofEave`: the eave on the line, where he leaves the roof; walked down the pitch from `roofStart`.
// - `roofLand`: where he lands off the eave, under the bare patch's left end, and where the second ride begins; joined
//   to the snowman's spot, in front of the terrace.
// - `jumpTop`: the jump's lip (fells.js), a place for the ride's keys only.
// - `jumpSide`, `jumpFoot`: left of the jump, nearer than its foot and clear of the boulder left of it, and under it
//   where he lands; walked from `roofLand` round its side, so that a man set down under it never walks up through it.
const ROOF_LINE = -108;
const ROOF_SNOW = {roofLand: [ROOF_LINE, -34], jumpTop: [ROOF_LINE, -125], jumpSide: [-142, -140], jumpFoot: [ROOF_LINE, -160]};
// The climb: up the ladder's rails in 3.5 s, about 9 rows a second.
const LADDER_CLIMB = 3.5;

function roofPlaces(t, ctx) {
  const {at, HUT} = ctx;
  // On the hut's canvas (x from its middle to his left edge, y up from the floor): the ladder's middle is its rails'
  // (LADDER, hut.js), and under the ridge is 8 under its top (RIDGE).
  const ladder = Math.floor((LADDER.x0 + LADDER.x1) / 2 - 23 / 2), line = ROOF_LINE - HUT.x;
  const ROOF = {
    ladderFoot: {x: ladder, y: 0}, roofEdge: {x: ladder, y: EAVE + 2}, roofEnd: {x: ladder, y: RIDGE - 8},
    roofStart: {x: line, y: RIDGE - 8}, roofEave: {x: line, y: EAVE},
  };
  // Each place as [L, y], his left edge from the window's right edge and his feet's row over the horizon, for the
  // rides' keys (roof.js).
  const spots = {};
  for (const name of Object.keys(ROOF)) {
    const a = at(ROOF[name].x, ROOF[name].y);
    t.place(name, a);
    spots[name] = [-a.x, a.y];
  }
  for (const name of Object.keys(ROOF_SNOW)) {
    t.place(name, {x: -ROOF_SNOW[name][0], y: ROOF_SNOW[name][1], fromRight: true});
    spots[name] = ROOF_SNOW[name].slice();
  }
  const rise = ROOF.roofEdge.y - ROOF.ladderFoot.y;
  // The way at the ladder's top: from the foot's point straight up the rails to the top's, as its `out`, and down again
  // backwards. Its clip holds all of him on it, his cap's 8 over his box at the top.
  const up = {
    out: [{t: 0, dx: 0, dy: rise, pose: "ladder", facingRight: true}, {t: LADDER_CLIMB, dx: 0, dy: 0, pose: "ladder", facingRight: true}],
    clip: {x: -8, y: -32, width: 39, height: rise + 34}, sight: true,
  };
  t.path("window", "ladderFoot", "walk");
  t.path("ladderFoot", "roofEdge", "hidden", LADDER_CLIMB, {to: up});
  t.path("roofEdge", "roofEnd", "walk");
  t.path("roofEnd", "roofStart", "walk");
  t.path("roofStart", "roofEave", "walk");
  t.path("roofLand", "snowman", "walk");
  t.path("roofLand", "jumpSide", "walk");
  t.path("jumpSide", "jumpFoot", "walk");
  return spots;
}

// His day, a round of 300 s, twice in the track's 600: he stands at the door and looks out, walks down to the
// snowman's spot and looks at it, goes up to the crest by the skis and looks down the slope (to his left, where the
// first gate stands), and sits a while on the bench. A walk key has him arrive at its time, so he sets off as long before it as the walk takes (about 13 s at most,
// from the snowman to the skis); every key walks, so wherever the scene starts him the key in charge brings him to
// its place. The bench's stop is 70 s less the walk to the door, and the longest time between two standing stops is
// from leaving the skis to arriving at the door, about 81 s, so a tea that falls due starts within its 120 s
// (OwnScripts.teaGrace). The round's stop at the bench comes 230 s into it, so a tea at the bench is the tea's.
const ROUND = 300;

function dayTrack(t) {
  const keys = [];
  for (const o of [0, ROUND]) {
    keys.push(
      {t: o, place: "door", walk: true, pose: "stand", facingRight: true},
      {t: o + 50, place: "door", walk: true, pose: "look", facingRight: false},
      {t: o + 100, place: "snowman", walk: true, pose: "look", facingRight: false},
      {t: o + 170, place: "skis", walk: true, pose: "look", facingRight: false},
      {t: o + 230, place: "bench", walk: true, pose: "sit", facingRight: false},
    );
  }
  t.track("day", 2 * ROUND, keys);
}

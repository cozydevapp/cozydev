// The roof round (the trick design, 2026-11-29): on every other slot of the ride's schedule, after the slalom by name,
// he takes the pair off the wall and his poles at the crest, swings both onto his back, walks to the ladder at the
// hut's right end and climbs it, takes them off under the ridge, lays the pair and steps in, skis down the pitch and
// off the eave with a trick, lands under the bare patch's left end, rides straight down to the jump and over it with a
// bigger one, out under the window's lower edge between the fourth cross and the slab, up the lift, and home as from
// the slalom. Its places are routine.js's (roofPlaces); the lift, the snow's answers and the crest's things are
// slope.js's and things.js's, given their own timing here.
//
// Two rides, joined at the landing under the eave: a rigid track holds only its first key's place in a low window,
// and the landing's row (-34) is above the 72 rows under the horizon that a window 200 tall shows, so nothing of the
// second ride moves there; any later seam would. The seam's few ticks standing still are the landing's, on deep knees.
// Each ride step names a list of tracks, the round's number (its slot halved) picking one: three off the eave and
// eight places over the jump, so two rounds in a row differ in both tricks and a pair comes again after twenty-four.
// Every track of a list shares the first's ground line and marks (roofRides refuses one that does not).

// The flight off the eave: the ground under him falls by the eave's height over the landing on the tick he leaves it
// and stays there, while he is drawn on a parabola `top` over the eave down to it, in `ticks` ticks; 32 is the
// fewest in which the last tick's fall stays within a fall's 6 a tick. The trick is held in its middle third.
const DROP = {ticks: 32, top: 3};
// The flight over the jump, by the research's table for a kicker: 31 ticks, its top 20 over the lip, the ground
// under him going on 31 rows down the slope as he flies, a pixel a tick.
const KICK = {ticks: 31, top: 20, length: 31};

// The roof's tricks, each its flight's frames [tick, frame] from the tick he leaves (0), the trick in the middle
// third where he hangs and the turning at its edges (the research's numbers for 24 frames a second).
// - The grab with crossed skis: out of the push in two ticks of three, held from 6 to 19, and let go to the push's
//   long legs to land in.
// - The spread eagle, the same way: a star held from 6 to 19.
// - The 360: eight steps of 45°, three ticks each but the first's four, his back to us for the four from 180°; facing
//   us again at 25, and the legs under him at 28 to land in.
function roofTricks(F) {
  return [
    [[0, F.eavePop], [3, F.grabIn], [6, F.grab], [20, F.grabIn], [25, F.eavePop]],
    [[0, F.eavePop], [3, F.spreadIn], [6, F.spread], [20, F.spreadIn], [25, F.eavePop]],
    [[0, F.eavePop], [3, F.spin45], [7, F.spin90], [10, F.spin135], [13, F.spinBack0], [16, F.spinBack45],
      [19, F.spinBack90], [22, F.spinBack135], [25, F.spin0], [28, F.eavePop]],
  ];
}
// The jump's tricks, built in JUMP_TRACKS's order.
// - The backflip, eight steps of 45° at 3, 3, 3, 3, 5 (upside down at the top, ticks 12 to 16), 3, 3, 2 ticks, and
//   6 ticks with his legs under him again to land in.
// - The 720 with the grab: two turns of eight steps, the skis across (90° and 270°) on two ticks each and the
//   others' on one or two, and between the turns, at the top, the crossed skis' grab held four ticks; facing us
//   again at 27, and the legs under him at 29.
// - The cork 720: the body laid on its side from 3 to 24, the skis along it and across it in turn every two or three
//   ticks, a quarter turn each, eight in all; up through the last of the turn, his back to us, to face us at 27.
// - The held grab: two in-betweens of three ticks into it, held 14 ticks over the top (9 to 22), let go at 23 and
//   the legs under him from 27.
function jumpTricks(F) {
  const hold = [[0, F.eavePop], [3, F.air], [6, F.holdIn], [9, F.hold], [23, F.holdIn], [27, F.eavePop]];
  return {
    flip: [[0, F.eavePop], [3, F.flip45], [6, F.flip90], [9, F.flip135], [12, F.flip180], [17, F.flip225], [20, F.flip270],
      [23, F.flip315], [25, F.eavePop]],
    spin: [[0, F.eavePop], [2, F.spin45], [3, F.spin90], [5, F.spin135], [6, F.spinBack0], [8, F.spinBack45],
      [9, F.spinBack90], [11, F.spinBack135], [13, F.grab], [17, F.spin45], [18, F.spin90], [20, F.spin135],
      [21, F.spinBack0], [23, F.spinBack45], [24, F.spinBack90], [26, F.spinBack135], [27, F.spin0], [29, F.eavePop]],
    cork: [[0, F.eavePop], [3, F.cork1], [6, F.cork0], [8, F.cork1], [11, F.cork0], [14, F.cork1], [17, F.cork0],
      [19, F.cork1], [22, F.cork0], [25, F.spinBack135], [27, F.spin0], [29, F.eavePop]],
    hold, holdWobble: hold,
  };
}
// The jump's tracks, a round each in turn: the four tricks twice over, the held grab landed in a wobble the second
// time (the design: the wobbly landing once in eight roof rounds, always after the same trick). A track's name and
// its trick, and whether it lands in a wobble.
const JUMP_TRACKS = [
  {name: "roofB0", trick: "flip"}, {name: "roofB1", trick: "spin"}, {name: "roofB2", trick: "cork"},
  {name: "roofB3", trick: "hold"}, {name: "roofB3w", trick: "holdWobble", wobble: true},
];
const JUMP_ORDER = ["roofB0", "roofB1", "roofB2", "roofB3", "roofB0", "roofB1", "roofB2", "roofB3w"];

// The first ride's points: from under the ridge straight down the pitch, sunk over the eave's last six rows, pushed off
// it, and onto the snow, where the landing on deep knees holds two ticks more to where the second ride begins.
function dropPoints(F, S, frames) {
  const [L, ridge] = S.roofStart, eave = S.roofEave[1], land = S.roofLand[1] + 2;
  return [
    {at: [L, ridge]}, {at: [L, eave + 10]}, {at: [L, eave + 6], frame: F.eaveSink},
    {at: [L, eave], mark: "eave", fly: {to: [L, land], ticks: DROP.ticks, top: DROP.top, drop: eave - land, frames}},
    {at: [L, land], frame: F.landDeep}, {at: S.roofLand, frame: F.landDeep},
  ];
}

// The second ride's points: up off his deep knees, straight down the fall line to the jump's lip, tucked over the deck's
// last rows, the flight, the landing, then round to the left under the fourth cross, in front of its foot and behind
// the slab's top (between them a man's width, as the slalom passes), onto the slalom's line and on along it as the
// slalom has it: under the lower edge to the lift's foot, up the cable and to a stop where he bound his skis on at the
// crest. The landing is two ticks on deep knees and six rising or, in a wobble, his back hand down in the snow,
// leaning on it, for four ticks and coming up off it for four. A track's keys fall where its drawing changes and its
// line is rounded between them, so every landing has its points, and keys, on the same rows: marked two and four
// rows down, whatever is drawn there.
function jumpPoints(F, S, frames, wobble) {
  const [L, start] = S.roofLand, lip = S.jumpTop[1], land = lip - KICK.length;
  const course = COURSE(F);
  const join = course.findIndex((p) => p.at[0] === -162 && p.at[1] === -206);
  if (join < 0) throw new Error("roof.js: the slalom's course has no point at the fourth cross [-162, -206]");
  const [touch, down, up] = wobble ? [F.landHand0, F.landHand0, F.landHand1] : [F.landDeep, F.land, F.land];
  return [
    {at: [L, start], frame: F.land}, {at: [L, start - 6]}, {at: [L, lip + 14]}, {at: [L, lip + 13], frame: F.tuck},
    {at: [L, lip], mark: "lip", fly: {to: [L, land], ticks: KICK.ticks, top: KICK.top, drop: 0, frames}},
    {at: [L, land], frame: touch}, {at: [L, land - 2], frame: down, mark: "rise"}, {at: [L, land - 4], frame: up, mark: "risen"},
    {at: [L, land - 8]},
    ...course.slice(join),
  ];
}

// Both rides' variants, carved on rigid tracks named roofA0…, roofB0…, all facing left as the slalom does (the lift's
// rod is laid for it). Every variant of a ride keeps the first's ground under him and its marks, so that what the ride
// shows (its tracks, puffs, shadow, the lift's books) is one set for all; a variant that differs fails the bake.
function roofRides(t, S) {
  const F = cozy.skiFrame, table = cozy.headings("ski");
  const places = Object.assign({}, RUN_PLACES, S);
  const carve = (name, points) => t.carve(name, {places, points, table, pose: "ski", facingRight: false});
  const same = (list, what) => {
    const first = list[0];
    list.forEach((r, k) => {
      if (k === 0) return;
      const ground = (f) => f.map((p) => p[0] + "," + p[1]).join(" ");
      if (JSON.stringify(r.marks) !== JSON.stringify(first.marks) || r.seconds !== first.seconds || ground(r.feet) !== ground(first.feet)) {
        throw new Error("roof.js: " + what + " variant " + k + " does not keep the first's ground and marks");
      }
    });
    return list;
  };
  const drop = same(roofTricks(F).map((frames, k) => carve("roofA" + k, dropPoints(F, S, frames))), "roofA");
  const tricks = jumpTricks(F);
  const jump = same(JUMP_TRACKS.map((r) => carve(r.name, jumpPoints(F, S, tricks[r.trick], r.wobble === true))), "roofB");
  return {drop, jump, dropNames: drop.map((_, k) => "roofA" + k), jumpNames: JUMP_ORDER};
}

function roofParts(t, ctx, places, things, snow, lift) {
  const S = places;
  const {drop, jump, dropNames, jumpNames} = roofRides(t, S);
  const A = drop[0], B = jump[0];
  const F = cozy.skiFrame, C = cozy.skiCarryFrame, K = cozy.skiBackFrame;
  const ticksA = Math.round(A.seconds * 24);
  // The second ride's step begins as the first's ends, RIDE_HOLD ticks after its last key: its tick 0 is that many of
  // the first's ticks on, which the first ride's books count by.
  const startB = ticksA + RIDE_HOLD;

  // The pair laid under the ridge and the poles standing there: the very pixels his frames have of them where he lets
  // go of them, facing left as at the crest (things.js, HELD), so nothing moves on the tick they change hands. His
  // `backPlantPoles` facing right plants them at his back side, on the pixels `polesTake` facing left takes them from.
  const at = {x: -S.roofStart[0], y: S.roofStart[1]};
  const skisOnRoof = Object.assign(held(t, "skisOnRoof", HELD.laid, things.skiInks, at, false), {hidden: true});
  const polesOnRoof = Object.assign(held(t, "polesOnRoof", HELD.poles, things.skiInks, at, false), {hidden: true});

  // What the snow answers: tracks after him on the roof's snow and on the slope, a puff where he lands each time, and
  // his shadow on the ground under him in each flight. The first ride's tracks fade as the slalom's do, while he rides
  // the lift in the second, counted on the first ride's clock.
  const onA = {on: startB + B.marks.on, off: startB + B.marks.off};
  const answerA = snow.answer(A, {name: "roof", lift: onA, until: A.feet.length - 1, landings: true});
  // Over the jump's planks, the lip's lower half, he leaves no track: its deck has snow on its upper half (fells.js).
  const lip = S.jumpTop[1];
  const answerB = snow.answer(B, {name: "jump", landings: true, bare: (f) => f.y >= lip && f.y < lip + 8});
  // The lift's turning wheel, its hanger and the rod he lets go, timed by the second ride.
  const books = lift.timed(B, "Roof");

  // Snow and an icicle falling from the eave as he leaves it: a few clumps of the lip's snow and an icicle from under
  // the eave's board where his skis pass, falling as things fall from the tick he pushes off, onto the terrace's floor,
  // where the clumps lie a moment and fade and the icicle breaks in two.
  const {snowy} = ctx.I;
  const E = inkSet(t, sky, "eaveFall", [
    ["lit", snowy([1.12, 1.12, 1.14], 0.62, 0.03)], ["snow", snowy([0.96, 0.98, 1.05], 0.62, 0.03)],
    ["shade", snowy([0.62, 0.72, 0.93], 0.62, 0.03)], ["ice", snowy([0.78, 0.88, 0.98], 0.5, 0.03)],
  ]);
  const eave = A.marks.eave, edge = S.roofEave[1] - 3, floor = ctx.HUT.floor + 1;
  const G = 0.22, fallTicks = Math.ceil(Math.sqrt(2 * (edge - floor) / G)), lie = 14;
  // Each piece: its column from his left edge, how late it leaves the eave, and its size.
  const pieces = [[4, 0, 2], [9, 1, 1], [14, 0, 2], [18, 2, 1], [11, 3, 1]];
  const icicle = {x: 7, late: 1, length: 4};
  const W = 30, H = edge - floor + 8;
  const fall = flip(t, "eaveFall", "eaveFall", W, H, 2, H - 2, eave + fallTicks + lie + 9, (k, c) => {
    const n = k - eave;
    if (n < 0) return;
    const drop = (m) => Math.min(edge - floor, 0.5 * G * Math.max(0, m) * Math.max(0, m));
    const sc = n >= fallTicks + lie ? cozy.screen(3, 45, n < fallTicks + lie + 4 ? 0.55 : 0.25) : undefined;
    if (n >= fallTicks + lie + 8) return;
    for (const [x, late, size] of pieces) {
      const y = Math.round(edge - drop(n - late)) - floor;
      const down = y <= 0;
      c.box(x, y, x + size + (down ? 1 : 0), y + (down ? 1 : size), E.shade, sc);
      if (!down) c.box(x, y + size - 1, x + size, y + size, E.lit, sc);
    }
    const iy = Math.round(edge - drop(n - icicle.late)) - floor;
    if (iy > 0) {
      c.box(icicle.x, iy - icicle.length, icicle.x + 1, iy, E.ice, sc);
    } else {
      c.box(icicle.x - 1, 0, icicle.x + 1, 1, E.ice, sc);
      c.box(icicle.x + 2, 0, icicle.x + 3, 1, E.ice, sc);
    }
  }, {fps: 24, hold: true});
  const eaveItem = fall.item("eaveFall", S.roofEave[0], floor, {hidden: true});

  // The script, step by step as the hand-overs' table has them (the design, Task 4): the pair and the poles each in
  // one place, changing it by his hand or foot on its tick.
  const ridge = (frame, seconds, more) => Object.assign({seconds, place: "roofStart", pose: "skiBack", frame, facingRight: true}, more || {});
  const bindRoof = (frame, seconds, more) => Object.assign({seconds, place: "roofStart", pose: "ski", frame, facingRight: false}, more || {});
  const bind = (frame, seconds, more) => Object.assign({seconds, place: "skisBind", pose: "ski", frame, facingRight: false}, more || {});
  // Every step lasts whole ticks, so that the rides begin on a tick: a ride step begun between two ticks has its
  // track's clock between them on every tick, and the eave's drop, one tick on the track, came over two.
  const whole = (steps) => steps.map((step) => Object.assign({}, step, {seconds: Math.round(step.seconds * 24) / 24}));
  t.script("skiRoof", whole([
    // The pair off the wall, under his arm to the crest, where he turns to face his poles at his back side.
    {seconds: 0.8, place: "skisWall", pose: "skiCarry", frame: C.wallTake, facingRight: true, hide: ["skisStanding"]},
    {seconds: 0.3, place: "skisBind", pose: "skiCarry", frame: C.turn, facingRight: false, carry: "skis"},
    // His back hand takes the poles; he stands the pair up, hoists both over his cap and settles them on his back.
    {seconds: 0.6, place: "skisBind", pose: "skiBack", frame: K.backTakePoles, facingRight: true, hide: ["polesStanding"]},
    {seconds: 0.4, place: "skisBind", pose: "skiBack", frame: K.swingUp0, facingRight: true},
    {seconds: 0.4, place: "skisBind", pose: "skiBack", frame: K.swingUp1, facingRight: true},
    {seconds: 0.5, place: "skisBind", pose: "skiBack", frame: K.swingUp2, facingRight: true},
    // To the ladder with them on his back, up it, up the pitch and along under the ridge over the line, where he turns.
    {seconds: 0.3, place: "roofStart", pose: "skiBack", frame: K.turn, facingRight: false, carry: "skisOnBack"},
    // Off his back the way they came on, the poles set in the snow at his back side and let go of.
    ridge(K.takeDown0, 0.4), ridge(K.takeDown1, 0.4), ridge(K.backPlantPoles, 0.5), ridge(K.backTakePoles, 0.3),
    // A turn with the pair under his arm, the poles standing; the pair laid down the pitch, the poles taken, and in.
    {seconds: 0.3, place: "roofStart", pose: "skiCarry", frame: C.turn, facingRight: true, show: ["polesOnRoof"]},
    bindRoof(F.layDown, 0.8), bindRoof(F.laid, 0.6, {show: ["skisOnRoof"]}), bindRoof(F.polesTake, 0.6, {hide: ["polesOnRoof"]}),
    bindRoof(F.stepInToe, 0.7), bindRoof(F.stepInHeel, 0.7, {hide: ["skisOnRoof"]}), bindRoof(F.push, 0.5),
    // Off the eave, and on over the jump, out, up the lift and to a stop at the crest. The first ride shows its own
    // answers and the eave's falling snow; the second its own, the lift's books timed by it and the turning wheel.
    {seconds: A.seconds + RIDE_HOLD / 24, ride: dropNames, pose: "ski", facingRight: false, show: [...answerA.ids, "eaveFall"]},
    {seconds: B.seconds + RIDE_HOLD / 24, ride: jumpNames, pose: "ski", facingRight: false,
      show: ["wheelRoof", "hangerRoof", "rodFreeRoof", ...answerB.ids], hide: ["wheelStill"]},
    // Home as from the slalom (slope.js, `ski`).
    bind(across(-5), 0.5, {hide: ["wheelRoof", "hangerRoof"], show: ["wheelStill"]}),
    bind(F.stepOutHeel, 0.7, {hide: ["rodFreeRoof"]}),
    bind(F.stepOutToe, 0.7, {show: ["skisLying"]}),
    bind(F.polesPlant, 0.5),
    bind(F.polesTake, 0.3),
    bind(F.pickUp, 0.7, {hide: ["skisLying"], show: ["polesStanding"]}),
    {seconds: 0.3, place: "skisBind", pose: "skiCarry", frame: C.stand, facingRight: false, carry: "skis"},
    {seconds: 0.8, place: "skisWall", pose: "skiCarry", frame: C.wallLean, facingRight: true, carry: "skis"},
  ]), {schedules: ["ski"]});

  return {
    land: [polesOnRoof, skisOnRoof],
    life: [...answerA.life, eaveItem, ...answerB.life],
    front: [books.wheel, books.hanger, books.rodFree],
  };
}

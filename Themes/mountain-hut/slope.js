// The slope from the terrace's steps down toward the eye: the slalom he skis, the trail's crosses that are its gates,
// the large bump he flies over, and the way he comes up again along the lift's line. slopeParts gives the drawers
// fellParts calls (the track into the snow's plate, the bump and the gates into the scatter); skiParts lays the
// places, the walks, the track `run`, the script `ski` and its schedule, once the places he lives at are laid.
//
// Everything here is measured on the whole frame at 960 x 600 and at full screen (task-11's report): rows below the
// horizon are depth, so the course and the lift's line run down the picture, and he is one size at every depth. A
// spot is [L, y]: L his left edge in scene points from the window's right edge (negative leftward), y the row his
// feet are on, up from the horizon. He is drawn over the scatter, so wherever his box crosses a rock, a cross or a tuft
// his feet are nearer than its foot (lower in the picture), never farther.

// A pole of the winter trail with its red cross, its foot at (x, y), h tall.
function trailCross(c, x, y, h, I) {
  c.box(x + 1, y - 1, x + 3, y + h - 1, I.key);
  c.box(x, y, x + 2, y + h, I.pole);
  c.box(x + 1, y, x + 2, y + h, I.poleShade);
  const cy = y + h - 7, s = 6, w = 1.7, mx = x + 1;
  c.poly([[mx - s + 1, cy + s - w - 1], [mx - s + w + 1, cy + s - 1], [mx + s + 1, cy - s + w - 1], [mx + s - w + 1, cy - s - 1]], I.key);
  c.poly([[mx - s, cy + s - w], [mx - s + w, cy + s], [mx + s, cy - s + w], [mx + s - w, cy - s]], I.red);
  c.poly([[mx + s, cy + s - w], [mx + s - w, cy + s], [mx - s, cy - s + w], [mx - s + w, cy - s]], I.redLit);
  c.ellipse(x + 1, y, 5, 1.6, I.snow);
}

// The gates: the trail's crosses, one size at every depth. [x, y of the foot, height]. In a projection whose rows are
// depth a cross covers the 34 rows over its foot, so he passes each one beside it while he is farther than its foot
// and crosses its column only in front of it; each stands on the inside of its turn, in turn on his right and on his
// left: the first by the crest, the second at the outcrop's foot, the third over the bump, the fourth after it.
const GATES = [[-206, -26, 34], [-195, -100, 34], [-172, -150, 34], [-180, -210, 34]];
// The large bump: a drift across the course whose crest he takes off from, [x, y of its foot, rx, ry].
const BUMP = [-186, -162, 20, 6];

// His run, the control points of the line he skis (t.carve), from where he binds his skis on round to it again,
// facing left all the way (the step's facing holds for a ride, and the table's entries are mirrored): along the
// crest to its edge, down the slalom round the trail's crosses and over the bump, out under the window's lower edge
// to the lift's foot, up the lift's cable, and off it onto the crest. Each [L, y] is his left edge and the row his
// feet are on; the curve goes through every point, and his drawing comes from its heading and lean, except where a
// point names a frame of cozy.skiFrame, which holds to the next point. `lift` raises him over the snow (the air over
// the bump). Down the slalom the curve goes through one point beside each cross, on the inside of its turn, so that
// it bends most there and he leans most there (round 1A, after judge 1: the old keys' three or four points a gate
// made straights joined by tight corners). Where a traverse must cross the next cross's column it has one point in
// its middle, set so that his box crosses a cross's column only nearer than its foot; and one point ends the
// landing, since a point's frame holds to the next point. Under the
// lower edge he swings round under the lift's foot, which lies under a full screen's 353 rows with his box, and
// takes the rod there. The lift is a straight stretch whose line, moved by the rod's top in his box, is the cable
// (liftParts); its top is on the crest's row, so he lets go on the cable a few points under it and glides off level
// to where he bound his skis on, with no climbing (R15b). `on` is where he takes the rod, `off` where he lets go of
// it, `top` the cable's top where it leaves him, and `end` the ride's end, which the lift, the hanger and his tracks
// are timed by.
const COURSE = (F) => [
  // Along the crest, and over its brow in one rounded turn, about 10° a tick at most: the curve's own, not a straight
  // stretch that meets it in a corner (judge 2's correction 4). He is past L −234 before he leaves the crest's row,
  // so his box never crosses the first cross's column while he is farther than its foot; and he swings out to −244 to
  // round it, the same way he then turns round the first cross on his right.
  {at: [-222, 9]},
  {at: [-226, 9]}, {at: [-234, 9]}, {at: [-244, 0]},
  {at: [-236, -26]},
  // Across in front of it, over the second cross's top, to the second cross, on his left at the outcrop's foot.
  {at: [-202, -40]}, {at: [-181, -92]},
  // Back across, in front of the second and over the third's top, to the third, on his right. The middle point is
  // far enough down that the swing back after the second cross does not start inside its rows, and the third's
  // point a little wide of it, so the turn round it is long enough to lean through (round 2A).
  {at: [-205, -116]}, {at: [-207, -146]},
  // The tuck, and the air over the bump: up 5 and 7 points, down, landing, so that he and his shadow on the snow
  // part by a gap that shows (judge 3's correction 3: at 3 and 4 the air did not read as air). He faces left and
  // flies down to the right, so the air is airBack, whose skis point against his facing: the way he flies.
  {at: [-203, -152], frame: F.tuck}, {at: [-197, -156], frame: F.airBack}, {at: [-191, -161], lift: 5, frame: F.airBack},
  {at: [-185, -166], lift: 7, frame: F.airBack}, {at: [-179, -171], lift: 4, frame: F.airBack},
  // The landing carries the air's way on down to the right for six points before the line bends back (judge 2's
  // correction 4: it turned about 50° on the tick he landed).
  {at: [-170, -176], frame: F.land}, {at: [-165, -182]},
  // Round the fourth cross, on his left, wide and tight enough to lean two steps in, and out under the window's
  // lower edge toward the lift's foot.
  {at: [-162, -206]}, {at: [-215, -240]}, {at: [-337, -372]},
  // Round under the lift's foot, the rod in his hand from the lowest point, and onto its line.
  {at: [-372, -398], frame: F.liftTake, mark: "on"}, {at: [-386, -394], frame: F.liftTake}, {at: [-375, -387], frame: F.liftTake},
  // Up the cable: he rides from behind, the button between his legs, and lets go six rows under its top.
  {at: [-372, -381], frame: F.liftRide, straight: true},
  {at: [-240, 3], frame: F.liftLetGo, straight: true, mark: "off"},
  {at: [-238, 9], frame: F.liftLetGo, straight: true},
  // Off the lift along the crest, gliding to the right with his skis that way (glideOffBack, as he faces left), and
  // to a stop where he bound his skis on: he swings his skis across his way, a step of the table at a time, down to
  // the right, straight down and down to the left, and skids to a stop with them down and across the slope to the
  // left, as they lie when he steps out of them (judge 2, correction 5: the plough's V, then both skis swung round
  // on one tick under a man standing still).
  {at: [-237, 9], frame: F.glideOffBack, straight: true, mark: "top"},
  {at: [-233, 9], frame: across(2)}, {at: [-229, 9], frame: across(0)}, {at: [-225, 9], frame: across(-3)},
  {at: [-222, 9], frame: across(-5), mark: "end"},
];
// The run table's upright drawing whose skis point `step` steps of heading to the screen's right, as he faces left on
// the crest: the entry at the mirrored heading (cozy.headings). The stop at the lift's top names these.
function across(step) {
  const table = cozy.headings("ski");
  const unit = Math.min(...table.map((r) => Math.abs(r.heading)).filter((h) => h > 0));
  const e = table.find((r) => r.lean === 0 && Math.abs(r.heading + step * unit) < 1e-6);
  if (!e) throw new Error("the run table has no upright drawing at " + step + " steps");
  return e.frame;
}
// The places the ride's keys name, [L, y], each laid with t.place from here so that the two cannot disagree: where he
// binds his skis on (routine.js, SKIS_BIND), and along the course and the lift's line no more than 64 apart on
// either axis from every key. They are also his way back from wherever a ride is cut short (skiParts).
const RUN_PLACES = {
  skisBind: [-222, 9],
  run1: [-236, -26], run2: [-181, -92], run3: [-205, -146], run4: [-168, -204], run5: [-205, -248], run6: [-271, -310],
  run7: [-350, -385],
  lift1: [-347, -300], lift2: [-312, -200], lift3: [-277, -100], lift4: [-257, -45],
};
// The crest by the skis (routine.js, SKIS_AT), where he stands beside them on his round and where the groove begins.
const CREST = [-241, 9];

function slopeParts(t, ctx) {
  const {Sn, K} = ctx.I;
  return {
    // The ski track from the crest down the slalom toward the eye: two grooves under his feet, one width all the way,
    // and his poles' marks beside them, his run's line smoothed.
    track: (c) => {
      // From the crest by the skis through the course's points down to where he takes the rod, under the lift's
      // foot (not the crest's way along to the binding spot): the way up is on the lift, and leaves no groove.
      const course = COURSE(cozy.skiFrame);
      const on = course.findIndex((p) => p.mark === "on");
      const off = course.findIndex((p) => p.at[1] < CREST[1]);
      const mid = [CREST, ...course.slice(off, on + 1).map((p) => p.at)].map(([L, y]) => [L + 11.5, y]);
      // Catmull-Rom through the spots, six samples a leg.
      const line = [];
      for (let k = 0; k + 1 < mid.length; k++) {
        const p0 = mid[Math.max(0, k - 1)], p1 = mid[k], p2 = mid[k + 1], p3 = mid[Math.min(mid.length - 1, k + 2)];
        for (let q = 0; q < 6; q++) {
          const u = q / 6, u2 = u * u, u3 = u2 * u;
          line.push([0, 1].map((i) => 0.5 * (2 * p1[i] + (p2[i] - p0[i]) * u + (2 * p0[i] - 5 * p1[i] + 4 * p2[i] - p3[i]) * u2
            + (3 * p1[i] - p0[i] - 3 * p2[i] + p3[i]) * u3)));
        }
      }
      line.push(mid[mid.length - 1]);
      const cuts = [40, ...DEPTH_ROWS, -400];
      for (const off of [-2.5, 2.5]) {
        // In pieces of 14 samples, so that no strip passes the plate's 64 points.
        for (let from = 0; from + 1 < line.length; from += 13) {
          const piece = line.slice(from, from + 14);
          const a = piece.map(([x, y]) => [x + off - 0.8, y]), b = piece.map(([x, y]) => [x + off + 0.8, y]);
          const strip = [...a, ...b.reverse()];
          for (let g = 0; g < 4; g++) {
            const part = clipBand(strip, 1, cuts[g + 1], cuts[g]);
            if (part) c.poly(part, Sn["track" + g]);
          }
        }
      }
      for (let q = 4; q < line.length - 1; q += 4) {
        const [x, y] = line[q];
        const sx = (q / 4) % 2 ? -7 : 7;
        c.box(Math.round(x + sx), Math.round(y), Math.round(x + sx) + 1, Math.round(y) + 1, Sn["print" + depthOf(y)]);
      }
    },
    gates: (c) => {
      // The bump: a drift lit from the left, its right flank in shade so that it stands out of the snow it is.
      const [bx, by, rx, ry] = BUMP;
      hummock(c, bx, by, rx, ry, {deep: K.snowShade, body: K.snow, lit: K.snowLit});
      const flank = [];
      for (let k = 0; k <= 6; k++) {
        const a = Math.PI * 0.42 * (1 - k / 6);
        flank.push([bx + rx * Math.cos(a), by + ry * Math.sin(a)]);
      }
      c.poly([...flank, [bx + rx * 0.3, by]], K.snowShade);
      for (const [x, y, h] of GATES) trailCross(c, x, y, h, K);
    },
  };
}


// The ride: the run places, laid from RUN_PLACES, and the line through COURSE carved onto the rigid track `run`, which
// keeps its shape at every window height (he may be under the lower edge while it holds him). Returns t.carve's
// {seconds, feet, marks}, which the lift, his tracks and the script are timed by.
function rideParts(t) {
  const bind = RUN_PLACES.skisBind;
  if (bind[0] !== -SKIS_BIND.x || bind[1] !== SKIS_BIND.y) throw new Error("RUN_PLACES.skisBind is not routine.js's SKIS_BIND");
  for (const name of Object.keys(RUN_PLACES)) {
    if (name !== "skisBind") t.place(name, {x: -RUN_PLACES[name][0], y: RUN_PLACES[name][1], fromRight: true});
  }
  return t.carve("run", {
    places: RUN_PLACES, points: COURSE(cozy.skiFrame), table: cozy.headings("ski"), pose: "ski", facingRight: false,
  });
}

// The ticks the ride's step holds him at its end, where he stopped, before the next step takes him: a ride whose
// clock is a tick behind the step's still leaves him at its own last spot, and he does not walk the last points to the
// binding spot without his skis. The track's first key is that spot too, so past its last key he stays there.
const RIDE_HOLD = 3;

// The run's script and schedule, and his way back from wherever a ride is cut short: the run places in order, from
// the crest round to the crest. He walks it, never on skis: the alarm or a compaction takes him off them first.
function skiParts(t, ctx, ride, snow) {
  const ring = ["skis", ...Object.keys(RUN_PLACES).filter((n) => n !== "skisBind"), "skis"];
  for (let k = 1; k < ring.length; k++) t.path(ring[k - 1], ring[k], "walk");
  const F = cozy.skiFrame;

  // The whole of it with his skis (spec 14 and 14a): they are in one place at a time, and each change of place is
  // his hand's or his foot's, on its tick. His hand takes the pair off the wall; he carries it under his arm to the
  // crest, lays it on the snow there pointing down the slope, takes his poles and steps in, toe and then heel; he
  // pushes off and skis the run and rides the lift up, and glides to a stop where he set off; then he steps out, heel
  // and then toe, sets his poles back, picks the pair up, carries it home and leans it on the wall. The pair on the
  // wall, on the snow and his poles standing are plates of the very pixels his frames have of them there
  // (things.js, HELD), so showing or hiding one on its tick moves nothing. The wall's pair comes back as the script
  // ends, on the tick his hand leaves it.
  const C = cozy.skiCarryFrame;
  const bind = (frame, seconds, more) => Object.assign({seconds, place: "skisBind", pose: "ski", frame, facingRight: false}, more || {});
  t.script("ski", [
    {seconds: 0.8, place: "skisWall", pose: "skiCarry", frame: C.wallTake, facingRight: true, hide: ["skisStanding"]},
    bind(F.layDown, 0.8, {carry: "skis"}),
    bind(F.laid, 0.6, {show: ["skisLying"]}),
    bind(F.polesTake, 0.6, {hide: ["polesStanding"]}),
    bind(F.stepInToe, 0.7),
    bind(F.stepInHeel, 0.7, {hide: ["skisLying"]}),
    // A push on his poles where he stands, before he glides off.
    bind(F.push, 0.5),
    // The lift turns and its hanger runs with him while he rides (liftParts): the wheel at rest gives way to the one
    // that turns as the ride begins, and comes back as it ends. His tracks (snowParts) are shown with the ride, and
    // keep their own time to him. The ride ends gliding off the lift to a stop where he set off.
    {seconds: ride.seconds + RIDE_HOLD / 24, ride: "run", pose: "ski", facingRight: false, show: ["wheel", "hanger", "rodFree", ...snow.ids], hide: ["wheelStill"]},
    bind(across(-5), 0.5, {hide: ["wheel", "hanger"], show: ["wheelStill"]}),
    // By now the rod he let go has gone round the wheel and faded (liftParts), and its book holds an empty drawing.
    bind(F.stepOutHeel, 0.7, {hide: ["rodFree"]}),
    bind(F.stepOutToe, 0.7, {show: ["skisLying"]}),
    // He pushes his poles back into the snow and lets go of them with his hand still where he took them.
    bind(F.polesPlant, 0.5),
    bind(F.polesTake, 0.3),
    bind(F.pickUp, 0.7, {hide: ["skisLying"], show: ["polesStanding"]}),
    // Standing up with the pair under his arm before he sets off, so the look before a walk is drawn with it there,
    // never on his skis again (judge 1, correction 2).
    {seconds: 0.3, place: "skisBind", pose: "skiCarry", frame: C.stand, facingRight: false, carry: "skis"},
    {seconds: 0.8, place: "skisWall", pose: "skiCarry", frame: C.wallLean, facingRight: true, carry: "skis"},
  ], {schedules: ["ski"]});
  // Once in twenty-five minutes by day, out of a strong wind. SKI_SECONDS (below) is the whole of it, from the event
  // to the script's end: the walk to the wall from his round, the carrying up and home and the run; it is within the
  // activities' 8 % (the reader refuses more). The event only starts the script, which then plays to its
  // end (ruling, task-11).
  t.schedule("ski", {salt: 41, slotSeconds: 1500, chance: 1, seconds: SKI_SECONDS, activity: true, when: {sun: "day", windBelow: 9}});
}

// How long a round on the schedule `ski` lasts, from the event to the wall again, the longer of its two scripts'. The
// slalom's `ski`: its steps' own 46.7 s (the ride 37.8 of them), the carry from the wall to the crest of 8.6 s and home
// of 9.8 s, and the walk to the wall from the farthest spot of his round, the bare patch's conjuring spot, about 16 s;
// with his turns about 82 s (`run`, starting at the door, takes 68 s since he no longer walks past the binding spot
// and back, judge 2's correction 2). The roof round's `skiRoof` (roof.js) is longer: its steps' own 51 s (the rides
// 37.3 of them), the carry to the crest, 13 s on to the ladder with the pair on his back, 3.5 s up it and 4 s over
// the roof; 89 s from the door (`roof-round`), about 104 s from the conjuring spot. Held at 110, 7 % of the slot.
const SKI_SECONDS = 110;

// ---- the lift ----
// A small button lift up the line he rides (the ride's `on` to `top`): a cable over the line, two slim wooden pylons
// that carry it on arms from their left, and at its top, by the cairn, the stand whose wheel turns it. Riding up from
// behind he holds the rod, whose top is cozy.skiFrame.rodTop in his box (mirrored, as he faces left), and the rod's
// top is on the cable: his line on the lift is the cable moved by that pixel's middle, (L - 4.5, y + 15.5) for a box
// 23 wide and 22 tall facing left. The cable runs from under a full screen's lower edge up to the wheel's rim, where
// the ride's top leaves it. Its parts have a palette of their own, and the hanger's rod is in his face's colours, as
// his bar is.
// The cable's middle at its two ends, under a full screen's lower edge and at the wheel's rim, as the owner saw it at
// Mountain Hut's stop: the course's line up the lift is laid so that the rod's top is on it.
const CABLE = {foot: [-373.5, -358], top: [-242.5, 24]};
// The pylons, by the row of their foot (each stands on the snow left of the cable, its arm ARM rows over its foot),
// and the wheel: its middle and its radius, with the stand's feet a row in front of the brow's foot.
const PYLONS = [-62, -150];
const ARM = 42;
const WHEEL = {x: -247, y: 26, r: 5, foot: -18};

// The rod's top pixel in his box as the ride faces him (left): cozy.skiFrame.rodTop mirrored about his box's middle,
// as the engine mirrors his drawing (ManSprites.mirrored).
function rodTopFacingLeft() {
  return {x: 22 - cozy.skiFrame.rodTop.x, y: cozy.skiFrame.rodTop.y};
}

function liftParts(t, ctx, ride) {
  const {pale, key, mix, night} = ctx.sky;
  const dim = (c) => pale(c, 0.62, 0.03, 0.9);
  const snowy = (c) => { const a = pale(c, 0.62, 0.03, 1.2), b = pale(c, 0.62, 0.03, 1.6); return (e) => mix(a(e), b(e), night(e)); };
  const L = inkSet(t, sky, "lift", [
    ["wood", dim([0.56, 0.43, 0.33])], ["woodLit", dim([0.74, 0.60, 0.45])], ["woodShade", dim([0.33, 0.24, 0.25])],
    ["iron", dim([0.22, 0.22, 0.30])], ["ironLit", dim([0.48, 0.48, 0.58])], ["cable", dim([0.20, 0.20, 0.27])],
    ["snow", snowy([0.96, 0.98, 1.05])], ["snowShade", snowy([0.62, 0.72, 0.93])],
    ["key", key(0.58)],
    ["rodLit", manInk("face", 2)], ["rodLine", manInk("outline", 0)], ["button", skiInk(1)],
  ]);

  // The cable's middle: x at the row y, along the line through its two ends.
  const A = CABLE.foot, B = CABLE.top;
  const slope = (B[0] - A[0]) / (B[1] - A[1]);
  const cableX = (y) => A[0] + (y - A[1]) * slope;
  const cableY = (x) => A[1] + (x - A[0]) / slope;
  // The rod's top in scene points from his spot: the middle of its pixel, its column rod.x from his left edge and its
  // row rod.y under his box's top, 22 rows over his feet. At both ends of his line up the lift it lies on the cable.
  const rod = rodTopFacingLeft();
  const up = 22 - rod.y - 0.5, dx = rod.x + 0.5;
  const course = COURSE(cozy.skiFrame);
  for (const end of [course.find((p) => p.frame === cozy.skiFrame.liftRide && p.straight), course.find((p) => p.mark === "off")]) {
    const [x, y] = [end.at[0] + dx, end.at[1] + up];
    const off = Math.abs((x - A[0]) * (B[1] - A[1]) - (y - A[1]) * (B[0] - A[0])) / Math.hypot(B[0] - A[0], B[1] - A[1]);
    if (off > 0.5) throw new Error("the rod's top at [" + end.at + "] is " + off.toFixed(2) + " pt off the cable");
  }

  // The pylons: a post two wide with its key, a snow mound at its foot, a brace, and the arm out over the cable.
  const pylons = stand(t, "liftPylons", "lift", 80, 230, 320, 40);
  const sheaves = [];
  for (const f of PYLONS) {
    const cx = cableX(f + ARM), px = Math.round(cx) - 7, arm = f + ARM + 5;
    sheaves.push([Math.round(cx), f + ARM]);
    const c = pylons.c;
    c.ellipse(px + 2, f - 0.2, 4.2, 1.4, L.snowShade);
    c.box(px + 2, f - 1, px + 3, arm - 1, L.key);
    c.box(px, f, px + 1, arm, L.woodLit);
    c.box(px + 1, f, px + 2, arm, L.woodShade);
    c.ellipse(px + 1, f + 0.4, 3, 1, L.snow);
    // The arm, lit on top, and its brace down to the post.
    c.box(px - 1, arm - 2, Math.round(cx) + 3, arm, L.wood);
    c.box(px - 1, arm - 1, Math.round(cx) + 3, arm, L.woodLit);
    c.box(px, arm - 3, Math.round(cx) + 3, arm - 2, L.key);
    c.poly([[px + 2, arm - 7], [px + 2, arm - 5.6], [px + 5.4, arm - 2], [px + 3.8, arm - 2]], L.woodShade);
  }

  // The wheel's stand: one timber from the snow in front of the brow's foot up to the wheel's axle, on two short
  // feet, with the axle's block. The cable crosses in front of it on its way down, as it comes from nearer.
  const W = WHEEL;
  const standP = stand(t, "liftStand", "lift", 30, 50, 262, W.y + 4);
  {
    const c = standP.c;
    c.ellipse(W.x + 0.5, W.foot - 0.3, 7, 1.5, L.snowShade);
    c.box(W.x + 1, W.foot - 1, W.x + 2, W.y - 2, L.key);
    c.box(W.x - 1, W.foot, W.x, W.y, L.woodLit);
    c.box(W.x, W.foot, W.x + 1, W.y, L.woodShade);
    for (const [x0, x1, ink] of [[W.x - 5, W.x - 1, L.woodLit], [W.x + 5, W.x + 1, L.woodShade]]) {
      c.poly([[x0, W.foot], [x0 + (x0 < x1 ? 1.6 : -1.6), W.foot], [x1, W.foot + 7], [x1, W.foot + 5]], ink);
    }
    c.box(W.x - 2, W.y - 3, W.x + 2, W.y - 1, L.wood);
    c.ellipse(W.x - 3, W.foot + 0.3, 2.2, 0.9, L.snow);
    c.ellipse(W.x + 3.5, W.foot + 0.3, 2.2, 0.9, L.snow);
    // A small lamp hung on a bracket from the timber's right side under the axle: an iron box with a pane, which the
    // lights layer lights at night while he is up (night.js, `liftLamp`).
    c.box(W.x + 2, W.y - 8, W.x + 4, W.y - 7, L.iron);
    c.box(W.x + 4, W.y - 12, W.x + 7, W.y - 7, L.iron);
    c.box(W.x + 5, W.y - 11, W.x + 6, W.y - 8, L.ironLit);
  }

  // The cable, a pixel wide, from under a full screen's lower edge up to the wheel's rim: a run of rows a column, so
  // it is as crisp as his rod and the rod's top lands on its pixel. It lies over the pylons' posts and the stand,
  // which it passes in front of, and under its sheaves.
  const BOTTOM = -384;
  const line = stand(t, "liftLine", "lift", 150, B[1] - BOTTOM + 2, 390, B[1] + 1);
  for (let x = Math.floor(cableX(BOTTOM)); x <= Math.floor(B[0]); x++) {
    const y0 = Math.max(BOTTOM, Math.round(cableY(x))), y1 = Math.min(Math.round(B[1]) + 1, Math.round(cableY(x + 1)));
    if (y1 > y0) line.c.box(x, y0, x + 1, y1, L.cable);
  }
  for (const [x, y] of sheaves) {
    line.c.ellipse(x + 0.5, y + 1.6, 1.8, 1.6, L.iron);
    line.c.ellipse(x + 0.1, y + 2, 0.7, 0.6, L.ironLit);
  }

  // The wheel, turned by `a` (radians): an iron rim, four spokes and the hub. Drawn into a 14 x 14 frame or plate whose
  // (0, 0) is the wheel's middle.
  const drawWheel = (c, a) => {
    for (let k = 0; k < 16; k++) {
      const u = (k / 16) * 2 * Math.PI, v = ((k + 1) / 16) * 2 * Math.PI;
      c.line(W.r * Math.cos(u), W.r * Math.sin(u), W.r * Math.cos(v), W.r * Math.sin(v), 1.3, k < 4 || k > 13 ? L.ironLit : L.iron);
    }
    for (let k = 0; k < 4; k++) {
      const u = a + k * Math.PI / 2;
      c.line(0, 0, (W.r - 0.6) * Math.cos(u), (W.r - 0.6) * Math.sin(u), 1, L.iron);
    }
    c.ellipse(0, 0, 1.4, 1.4, L.iron);
    c.ellipse(-0.4, 0.4, 0.6, 0.6, L.ironLit);
  };
  const still = stand(t, "wheelStill", "lift", 14, 14, 7, 7);
  drawWheel(still.c, 0);
  // Turning while he rides up: at rest to the tick he takes the rod, then a sixteenth of a turn a drawing, six a
  // second, clockwise, as the cable he rides runs into the wheel's near side, and at rest again from the ride's end.
  // It is in `front`, which is drawn every tick: in `life`, then at cadence 4, it came a tick or more after the land
  // layer had hidden the wheel at rest, and the stand stood without a wheel for that tick. Nothing of him passes over it.
  // The books that keep time with a ride up the cable, counted from its tick 0 by its marks: `on`, where he takes the
  // rod; `top`, where the cable leaves him; `end`, where the ride stops. The slalom's are named as they always were.
  const timed = (ride, suffix) => {
    const FPS = 6, STEP = Math.PI / 8;
    const from = Math.ceil(ride.marks.on * FPS / 24), to = Math.ceil(ride.marks.end * FPS / 24);
    const wheel = flip(t, "liftWheel" + suffix, "lift", 14, 14, 7, 7, to + 1, (k, c) => {
      drawWheel(c, k < from || k >= to ? 0 : -((k - from) % 4) * STEP);
    }, {fps: FPS, hold: true});

    // The hanger: the rod's grip on the cable, over the rod's top in his box, from the tick he takes the rod to the tick
    // the ride's top leaves him (his lift frames all end the rod there); empty before and after. A frame 3 wide and 2
    // tall over his live spot: the grip's lit top a row over the rod's top, and its cheeks either side of it, which the
    // rod in his drawing goes up between.
    t.flipbook("hanger" + suffix, "lift", 3, 2, ride.marks.top + 1, (k, f) => {
      if (k < ride.marks.on || k >= ride.marks.top) return;
      f.box(0, 0, 3, 1, L.ironLit);
      f.box(0, 1, 1, 1, L.iron);
      f.box(2, 1, 1, 1, L.iron);
    }, {fps: 24, hold: true});

    // The rod he let go (R15b): from the ride's top, where it leaves him, it springs up, shortening toward its grip on
    // the cable, while the grip runs on up into the wheel's rim and round over its top, a point a tick at most; then it
    // goes on down the wheel's far side out of the cable's way and through the halftone to nothing. Its foot rises
    // every tick until the grip is over the wheel. Drawn in a frame round the wheel's middle, at the scene's spot, so
    // nothing of it follows him.
    const FREE = {rise: 17, fall: 10, fade: 2, from: 6, to: 2};
    const gripAt = (k) => {
      // The grip's middle on the rim, round from the cable's top, in points from the wheel's middle.
      const r = Math.hypot(B[0] - W.x, B[1] - W.y), a0 = Math.atan2(B[1] - W.y, B[0] - W.x);
      const a = k <= FREE.rise ? a0 + (Math.PI / 2 - a0) * k / FREE.rise : Math.PI / 2 + (k - FREE.rise) / r;
      return [r * Math.cos(a), r * Math.sin(a)];
    };
    const freeEnd = ride.marks.top + FREE.rise + FREE.fall + FREE.fade;
    const free = flip(t, "rodFree" + suffix, "lift", 20, 24, 10, 12, freeEnd + 1, (k, c) => {
      const n = k - ride.marks.top;
      if (n < 0 || k >= freeEnd) return;
      const sc = n >= FREE.rise + FREE.fall ? cozy.screen(3, 45, n === FREE.rise + FREE.fall ? 0.55 : 0.25) : undefined;
      const [gx, gy] = gripAt(n);
      const x = Math.floor(gx), y = Math.floor(gy);
      // The rod hangs straight under its grip, shortening a row every other tick from its length as he let go of it: a
      // hairline in his outline's ink, as the rod in his hand is (judge 1, correction 4).
      const len = Math.max(FREE.to, FREE.from - Math.floor(n / 2));
      c.box(x, y - len, x + 1, y, L.rodLine, sc);
      // Its button at its free end, the disc of the skis' red that was between his legs, so the eye follows the rod
      // up and round the wheel (judge 2, correction 7).
      c.ellipse(x + 0.5, y - len, 1.5, 1.5, L.button, sc);
      // The grip on the cable or the rim: its cheeks and its lit top.
      c.box(x - 1, y, x, y + 1, L.iron, sc);
      c.box(x + 1, y, x + 2, y + 1, L.iron, sc);
      c.box(x, y, x + 1, y + 1, L.rodLit, sc);
      c.box(x - 1, y + 1, x + 2, y + 2, L.ironLit, sc);
    }, {fps: 24, hold: true});

    return {
      wheel: wheel.item("wheel" + suffix, W.x, W.y, {hidden: true}),
      hanger: {id: "hanger" + suffix, sprite: "hanger" + suffix, hidden: true, followsMan: true, anchor: {x: rod.x - 1, y: 22 - rod.y + 1}},
      rodFree: free.item("rodFree" + suffix, W.x, W.y, {hidden: true}),
    };
  };
  const run = timed(ride, "");
  return {
    wheelAt: W,
    land: [pylons.item("liftPylons", 0, 0), standP.item("liftStand", 0, 0), line.item("liftLine", 0, 0),
      still.item("wheelStill", W.x, W.y)],
    front: [run.wheel, run.hanger, run.rodFree],
    // The turning wheel, the hanger and the rod let go for another ride up the same cable (roof.js), timed by its
    // marks, each named with `suffix` after the slalom's: the cable, the pylons and the wheel at rest are shared.
    timed,
  };
}

// ---- what the slope answers him with ----
// The snow he throws up (R12) and his tracks (R13), flipbooks at fixed anchors along the course, which the ride's
// step shows: a hidden book plays from that step's start, which is the ride's tick 0, so each one's frames count the
// ride's ticks, and each is timed by what t.carve returns (his feet and his frame a tick), so the snow keeps time
// with him when a point moves. Every book ends on an empty drawing and holds it, so nothing is left for the script's
// end to take away.

// A puff lasts PUFF.ticks from the tick it is thrown, a drawing every PUFF.hold ticks (eight a second).
const PUFF = {ticks: 24, hold: 3};

// His tracks: laid in pieces of at most TRAIL.piece points of his way, each TRAIL.lag ticks after he has passed its
// end; two lines TRAIL.gauge either side of his middle, as the groove's are (slopeParts' track), so the fresh tracks
// lie in the old groove and dissolve back into it. At most TRAIL.pieces pieces a book (two shapes a piece, of the 64 a
// drawing may hold). While he rides the lift each book goes through TRAIL.levels of a halftone to nothing, the oldest
// first: from TRAIL.from ticks after he takes the rod, a step every TRAIL.every ticks, each book TRAIL.stagger after
// the one before.
const TRAIL = {piece: 8, lag: 3, gauge: 2.5, width: 1.2, pieces: 28, levels: [0.7, 0.45, 0.2], from: 48, every: 72, stagger: 36};

function snowParts(t, ctx, ride) {
  const {snowy, groove, DEPTH_V} = ctx.I;
  const P = inkSet(t, sky, "spray", [
    ["lit", snowy([1.12, 1.12, 1.14], 0.62, 0.03)], ["snow", snowy([0.96, 0.98, 1.05], 0.62, 0.03)],
    ["shade", snowy([0.62, 0.72, 0.93], 0.62, 0.03)], ["deep", snowy([0.48, 0.58, 0.86], 0.62, 0.03)],
    // The fresh tracks, a little deeper than the groove (sky.js's track inks) at each of the snow's depths.
    ...[0, 1, 2, 3].map((g) => ["trail" + g, groove([0.40, 0.50, 0.82], DEPTH_V[g])]),
  ]);
  const run = rideAnswers(t, P, ride, {});
  // The same for another ride (roof.js), in the same inks: its books named from `name` (its tracks name + "Trail1",
  // its puffs name + "Puff1", its shadow name + "Shadow"), its tracks fading while he rides the lift at `lift`'s
  // ticks of the books' clock (the ride's own marks when it has the lift), its pieces laid up to `until` and broken
  // where `bare` holds of his feet, and a puff also on each tick he lands from a flight.
  return Object.assign(run, {answer: (other, opts) => rideAnswers(t, P, other, opts)});
}

// What the snow answers a ride with, as snowParts says: its tracks, its puffs and its shadow in the air, every book
// counted from the ride's tick 0. `opts` is empty for the slalom's `run`, whose names are the plain ones.
function rideAnswers(t, P, ride, opts) {
  const {feet, frames} = ride;
  const marks = opts.lift ? Object.assign({}, ride.marks, opts.lift) : ride.marks;
  const named = (what, n) => opts.name === undefined ? what + (n === undefined ? "" : n) : opts.name + what[0].toUpperCase() + what.slice(1) + (n === undefined ? "" : n);
  const until = opts.until === undefined ? marks.on : opts.until;
  // His feet's middle on the snow at the ride's tick k (the air's lift left out), as the track puts him.
  const at = (k) => {
    const f = feet[Math.max(0, Math.min(feet.length - 1, Math.round(k)))];
    return {x: f[0] + 11.5, y: f[1], lift: f[2]};
  };

  // His way down on the snow tick by tick, broken where he is in the air, to where he takes the rod.
  const pieces = [];
  let start = null;
  for (let k = 0; k <= until; k++) {
    const here = at(k);
    if (here.lift > 0 || (opts.bare !== undefined && opts.bare(here))) {
      if (start !== null && k - 1 > start) pieces.push({from: start, to: k - 1});
      start = null;
      continue;
    }
    if (start === null) { start = k; continue; }
    const a = at(start);
    if (Math.hypot(here.x - a.x, here.y - a.y) > TRAIL.piece) { pieces.push({from: start, to: k - 1}); start = k - 1; }
  }
  if (start !== null && until > start) pieces.push({from: start, to: until});
  // The books, TRAIL.pieces pieces each, in the order he lays them.
  const books = [];
  for (let b = 0; b * TRAIL.pieces < pieces.length; b++) books.push(pieces.slice(b * TRAIL.pieces, (b + 1) * TRAIL.pieces));
  const strip = (piece, off) => {
    const pts = [];
    for (let k = piece.from; k <= piece.to; k++) pts.push(at(k));
    // The line's width across its own way, so a traverse is as thick as a schuss.
    const side = (k, s) => {
      const p = pts[Math.max(0, Math.min(pts.length - 1, k))], q = pts[Math.max(0, Math.min(pts.length - 1, k + 1))], o = pts[Math.max(0, k - 1)];
      const dx = q.x - o.x, dy = q.y - o.y, m = Math.hypot(dx, dy) || 1;
      return [p.x + off + s * (-dy / m) * TRAIL.width / 2, p.y + s * (dx / m) * TRAIL.width / 2];
    };
    const left = pts.map((_, k) => side(k, 1)), right = pts.map((_, k) => side(k, -1));
    return [...left, ...right.reverse()];
  };
  const tracks = [], ids = [], last = [];
  books.forEach((laid, b) => {
    const id = named("trail", b + 1);
    const polys = laid.map((piece) => ({piece, lines: [-TRAIL.gauge, TRAIL.gauge].map((off) => strip(piece, off)),
      ink: P["trail" + depthOf(at((piece.from + piece.to) / 2).y)]}));
    const xs = polys.flatMap((p) => p.lines.flat(2).filter((_, i) => i % 2 === 0));
    const ys = polys.flatMap((p) => p.lines.flat(2).filter((_, i) => i % 2 === 1));
    const X0 = Math.floor(Math.min(...xs)) - 1, Y0 = Math.ceil(Math.max(...ys)) + 1;
    const BW = Math.ceil(Math.max(...xs)) + 1 - X0, BH = Y0 - (Math.floor(Math.min(...ys)) - 1);
    const fade = marks.on + TRAIL.from + b * TRAIL.stagger;
    const gone = fade + TRAIL.levels.length * TRAIL.every;
    last.push(gone);
    const book = flip(t, id, "spray", BW, BH, 0, 0, gone + 1, (k, c) => {
      if (k >= gone) return;
      const step = k < fade ? -1 : Math.floor((k - fade) / TRAIL.every);
      const sc = step < 0 ? undefined : cozy.screen(3, 45, TRAIL.levels[step]);
      for (const p of polys) {
        if (p.piece.to + TRAIL.lag > k) continue;
        for (const line of p.lines) c.poly(line.map(([x, y]) => [x - X0, y - Y0]), p.ink, sc);
      }
    }, {fps: 24, hold: true});
    tracks.push(book.item(id, X0, Y0, {hidden: true}));
    ids.push(id);
  });
  if (Math.max(...last) >= marks.off) throw new Error("the tracks are not gone before he lets go of the lift");

  // ---- the puffs ----
  // One at the end of each turn, on the tick his lean leaves its deepest, two steps: he sets his edges and the outer
  // ski throws its snow out of the turn, to the side away from his lean on the screen (he faces left, so the table's
  // lean is mirrored). The third turn ends in the tuck, so its lean leaves two steps for no lean of the table. And one
  // on the tick he lands from the air, round both his skis.
  const table = cozy.headings("ski");
  const leanOn = (k) => { const e = table.find((r) => r.frame === frames[k]); return e ? -e.lean : null; };
  const airs = [cozy.skiFrame.air, cozy.skiFrame.airBack];
  const puffs = [];
  for (let k = 1; k <= until; k++) {
    const a = leanOn(k - 1), b = leanOn(k);
    if (a !== null && Math.abs(a) === 2 && b !== a) puffs.push({tick: k, side: -Math.sign(a)});
    if (airs.includes(frames[k - 1]) && frames[k] === cozy.skiFrame.land) puffs.push({tick: k, side: 0});
    else if (opts.landings && at(k - 1).lift > 0 && at(k).lift === 0) puffs.push({tick: k, side: 0});
  }
  // A puff's frame: W wide with his middle at OX, his feet OY rows under its top; room for the fan's root to follow
  // his feet for its first drawings, SPRAY.follow ticks of a point each.
  const W = 76, H = 32, OX = 38, OY = 22;
  const drawPuff = (c, p, d, seed, dx, dy) => {
    const n = PUFF.ticks / PUFF.hold, u = (d + 1) / n;
    const r = rng(seed);
    // The last two drawings go through the halftone as the snow settles.
    const sc = d === n - 2 ? cozy.screen(3, 45, 0.55) : d === n - 1 ? cozy.screen(3, 45, 0.25) : undefined;
    const landing = p.side === 0;
    const sides = landing ? [-1, 1] : [p.side];
    for (const side of sides) {
      const x0 = dx + side * SPRAY.edge;
      // The fan off the outer ski's edge: a sheet of snow thrown up and out from under his boot, standing on the snow
      // for the first half of its reach and rising off it only toward its tip, so it is thick at the ski; it grows
      // for three drawings to its full SPRAY.reach x SPRAY.height and then breaks up. Its shade lies under it and
      // round it, its lit face on top. At the landing he throws no fan, only the ring and low clumps.
      if (!landing && d < 4) {
        const grow = [0.45, 0.75, 1, 1][d];
        const R = SPRAY.reach * grow, Ht = SPRAY.height * grow, drop = d === 3 ? 2 : 0;
        // Its outer edge rises from the ski to its top two thirds of the way out and curls down at its tip.
        const outer = (v) => Math.max(0, (v <= 0.6 ? Ht * (1 - (1 - v / 0.6) ** 2) : Ht - Ht * 0.55 * ((v - 0.6) / 0.4) ** 2) - drop);
        // Its underside: on the snow to half its reach, then rising toward the tip to under the outer edge.
        const under = (v, thin) => v <= 0.5 ? 0 : Math.max(0, outer(v) - thin) * ((v - 0.5) / 0.5) ** 1.5;
        const fan = (top, bottom, dyTop, dyBottom) => {
          const pts = [];
          for (let k = 0; k <= 8; k++) { const v = k / 8; pts.push([x0 + side * R * v, dy + top(v) + dyTop]); }
          for (let k = 8; k >= 0; k--) { const v = k / 8; pts.push([x0 + side * (R * v - 1), dy + bottom(v) + dyBottom]); }
          return pts;
        };
        c.poly(fan(outer, (v) => under(v, 1.5), 0, -1), P.deep, sc);
        c.poly(fan(outer, (v) => under(v, 1.5), 0, 0), P.shade, sc);
        c.poly(fan(outer, (v) => Math.max(under(v, 1.5), outer(v) - 3.2 * (0.6 + (1 - v)) * grow), 0.4, 0), P.lit, sc);
      }
      // The clumps it breaks into: each flies on out on a low arc and comes down on the snow, the larger ones lit
      // with their shade under them, the small ones flecks of shade. At the landing they stay low.
      const count = landing ? 8 : SPRAY.clumps;
      for (let q = 0; q < count; q++) {
        const out = 4 + r() * (SPRAY.reach - 2) * (landing ? 0.75 : 1), late = 0.15 + r() * 0.25;
        const peak = landing ? 1 + r() * (SPRAY.landingPeak - 1) : 2 + r() * 6;
        const v = Math.min(1, Math.max(0, (u - late) / (1 - late)));
        if (v <= 0) continue;
        const x = Math.round(x0 + side * out * Math.sqrt(v)), y = Math.round(dy + peak * 4 * v * (1 - v));
        if (q % 3 !== 2 && v < 0.85) {
          c.box(x - 1, y, x + 1, y + 1, P.deep, sc);
          c.box(x - 1, y + 1, x + 1, y + 3, P.lit, sc);
        } else {
          c.box(x, y, x + 1, y + 1, P.shade, sc);
        }
      }
    }
    // The landing's ring round his skis, out past his box from the first drawing, widening as it settles.
    if (landing && d < 5) {
      const rx = 13 + 2 * d;
      c.ellipse(dx, dy - 0.5, rx, 1.6, P.deep, sc);
      c.ellipse(dx, dy + 0.5, rx - 1, 1.2, P.lit, sc);
    }
  };
  const life = [];
  puffs.forEach((p, i) => {
    const id = named("puff", i + 1), from = p.tick, f = at(from);
    const book = flip(t, id, "spray", W, H, OX, OY, from + PUFF.ticks + 1, (k, c) => {
      const phase = k - from;
      if (phase < 0 || phase >= PUFF.ticks) return;
      // Its root at his feet on each of its first SPRAY.follow ticks, so the snow comes off his ski as he goes on;
      // then it stands where it left him and breaks.
      const g = at(from + Math.min(phase, SPRAY.follow - 1));
      drawPuff(c, p, Math.floor(phase / PUFF.hold), 91 + 13 * i, Math.round(g.x) - Math.round(f.x), g.y - f.y);
    }, {fps: 24, hold: true});
    life.push(book.item(id, Math.round(f.x), f.y, {hidden: true}));
    ids.push(id);
  });

  // ---- his shadow in the air ----
  // On the snow under him while he is off it over the bump: a flat ellipse in the snow's deep shade (the bump's flank
  // and the old groove under it are in the lighter shade) where his feet would be without the lift, a drawing a tick
  // from his first tick off the snow to the last, so that the gap between him and it says he flies (judge 3's
  // correction 3). Before and after it draws nothing.
  const air = [];
  for (let k = 0; k <= until; k++) if (at(k).lift > 0) air.push(k);
  if (air.length > 0) {
    const first = air[0], last = air[air.length - 1], o = at(first);
    const xs = air.map((k) => Math.round(at(k).x) - Math.round(o.x)), ys = air.map((k) => at(k).y - o.y);
    const SX = Math.max(...xs.map(Math.abs)) + SHADOW.width, SY = Math.max(...ys.map(Math.abs)) + 4;
    const shadow = opts.name === undefined ? "airShadow" : named("shadow");
    const book = flip(t, shadow, "spray", 2 * SX, 2 * SY, SX, SY, last + 2, (k, c) => {
      if (k < first || k > last || at(k).lift <= 0) return;
      const g = at(k);
      c.ellipse(Math.round(g.x) - Math.round(o.x), g.y - o.y, SHADOW.width / 2, SHADOW.height / 2, P.deep);
    }, {fps: 24, hold: true});
    life.unshift(book.item(shadow, Math.round(o.x), o.y, {hidden: true}));
    ids.push(shadow);
  }
  return {life: [...tracks, ...life], ids};
}

// The fan a turn throws: its root at the outer ski's edge, `edge` points out from his middle, it reaches `reach` out
// from there and rises `height` rows at its fullest, and breaks into `clumps` (a size the owner's "lite flashiga
// svängar" asked for at the stop). Its root follows his feet for its first `follow` ticks, two drawings, and the
// landing's clumps rise `landingPeak` rows at most (judge 3's correction 2).
const SPRAY = {edge: 4, reach: 22, height: 14, clumps: 14, follow: 6, landingPeak: 3};
// His shadow on the snow in the air, in points.
const SHADOW = {width: 9, height: 2};

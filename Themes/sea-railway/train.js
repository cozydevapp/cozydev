// The train: its cars, their mirror, its track and its schedule, and the script that has him wave to it. It comes in
// from the right edge, stands at the deck, and goes on to the left over the water, fading toward the text's edge.

// ---- the train: a motor car and a trailer, in three books on one track (a frame holds 64 shapes) ----
// Their boxes are the same, so the three stand in one place; (0, 0) is the nose's foot on the near rail.
const TRAIN_BOX = {w: 2 * TRAIN.car + TRAIN.gap + 10, h: 50, ox: 5, oy: 33};
function trainCar(c, x0, I, lead) {
  const L = TRAIN.car, x1 = x0 + L;
  // The frame under the floor, the wheels, a little foam where they cut the water.
  c.box(x0 + 2, 1, x1 - 2, 5, I.under);
  for (const x of [x0 + 9, x0 + 17, x1 - 17, x1 - 9]) {
    c.ellipse(x, 2.5, 2.5, 2.5, I.wheel);
    c.box(x - 1, 2, x + 1, 3, I.under);
    c.box(x - 3, -1, x + 3, 0, I.foam);
  }
  // The body: bottle green under the windows, lit toward its left end, a cream band with the windows in it.
  c.box(x0 + 1, 3, x1 + 1, 4, I.key);
  c.box(x0, 4, x1, 14, I.g1);
  c.box(x0, 4, x0 + 22, 14, I.g0);
  c.box(x1 - 14, 4, x1, 14, I.g2);
  c.box(x0, 4, x1, 5, I.g2);
  c.box(x0, 14, x1, 24, I.cream);
  c.box(x1 - 14, 14, x1, 24, I.creamShade);
  c.box(x0, 13, x1, 14, I.g2);
  // A pane: dark glass by day, warm from a low sun down (the palette's `pane`), a glint in its upper corner.
  const pane = (xa, xb) => {
    c.box(xa, 16, xb, 22, I.pane);
    c.box(xa + 1, 20, Math.min(xb, xa + 4), 21, I.paneLit);
  };
  for (const xa of [x0 + 11, x0 + 20, x0 + 40, x0 + 49]) pane(xa, xa + 7);
  // The door in its middle.
  c.box(x0 + 29, 5, x0 + 38, 23, I.g2);
  c.box(x0 + 30, 5, x0 + 37, 22, I.g0);
  pane(x0 + 31, x0 + 36);
  c.box(x0 + 35, 11, x0 + 36, 13, I.brass);
  // The cab at the outer end: a wide pane, a lamp, a red beam at the buffers.
  const cab = lead ? x0 : x1 - 9, out = lead ? x0 : x1;
  pane(cab + 2, cab + 8);
  c.box(out - 1, 3, out + 1, 6, I.red);
  c.box(lead ? x0 : x1 - 3, 8, lead ? x0 + 3 : x1, 11, I.lampC);
  // The roof: grey, rounded at its ends, a raised lantern roof along its middle with small lights.
  c.poly([[x0 - 1, 24], [x1 + 1, 24], [x1 - 3, 28], [x0 + 3, 28]], I.roof);
  c.poly([[x0 - 1, 24], [x0 + 24, 24], [x0 + 24, 28], [x0 + 3, 28]], I.roofLit);
  c.poly([[x1 - 16, 24], [x1 + 1, 24], [x1 - 3, 28], [x1 - 16, 28]], I.roofShade);
  c.box(x0 - 1, 24, x1 + 1, 25, I.roofShade);
  c.box(x0 + 12, 28, x1 - 12, 31, I.roof);
  c.box(x0 + 12, 30, x0 + 30, 31, I.roofLit);
  for (let x = x0 + 15; x < x1 - 15; x += 7) c.box(x, 28, x + 4, 29, I.cream);
}
function train(ctx) {
  const {t, P} = ctx, I = P.train, B = TRAIN_BOX, L = TRAIN.car, len = 2 * L + TRAIN.gap;
  flip(t, "carA", "train", B.w, B.h, B.ox, B.oy, 1, (k, c) => {
    trainCar(c, 0, I, true);
    // The bellows between the cars.
    c.box(L, 5, L + TRAIN.gap, 23, I.under);
    c.box(L + 1, 5, L + 2, 23, I.wheel);
  }, {fps: 1, hold: true});
  flip(t, "carB", "train", B.w, B.h, B.ox, B.oy, 1, (k, c) => trainCar(c, L + TRAIN.gap, I, false), {fps: 1, hold: true});
  // The mirror under it, in broken runs of the water's own rows: the green nearest, the cream band, the roof. A run
  // in the cream band that lies under a pane is the pane's colour, so the evening train's lit panes are in the water too.
  const PANES = [];
  for (const x0 of [0, L + TRAIN.gap]) for (const xa of [11, 20, 31, 40, 49]) PANES.push([x0 + xa, x0 + xa + 7]);
  PANES.push([2, 8], [L + TRAIN.gap + L - 7, L + TRAIN.gap + L - 1]);
  const underPane = (xa, xb) => PANES.some(([pa, pb]) => (xa + xb) / 2 >= pa && (xa + xb) / 2 <= pb);
  flip(t, "trainMirror", "train", B.w, B.h, B.ox, B.oy, 1, (k, c) => {
    const r = rng(9);
    for (let d = 1; d <= 7; d++) {
      const i = d <= 3 ? I.mGreen : d <= 5 ? I.mCream : I.mRoof;
      let x = 1 + 4 * r();
      while (x < len - 4) {
        const w = d === 1 ? 26 : 5 + 10 * r();
        const xa = Math.round(x), xb = Math.round(Math.min(len - 1, x + w));
        c.box(xa, -2 * d - 1, xb, -2 * d, i === I.mCream && underPane(xa, xb) ? I.mPane : i);
        x += w + (d === 1 ? 2 : 2 + d * 1.6 * r());
      }
    }
  }, {fps: 1, hold: true});

  // Its way, a track counted from the right edge (trainWay, below): out of sight right of the edge for a few seconds, braking evenly in to a nose TRAIN.stop from the edge, standing there, and gathering speed evenly to
  // 24 a second and on over the water until the nose is TRAIN.gone from the edge, past where the fade is nought in
  // every window up to 1920 wide, so a window's track ends with nothing of the train in sight. It holds there to the
  // event's end.
  const way = trainWay(t, TRAIN_SEEN, TRAIN_STAND);
  const keys = way.keys.map(([s, , place], i) => ({t: i === 0 ? 0 : s + 1 / 96, place}));
  // A quarter of a tick late, so that no pixel's turn falls on a tick, where a millisecond decides it.
  keys.splice(1, 0, {t: 1 / 96, place: "train0"});
  keys.push({t: TRAIN_EVENT + 0.5, place: "trainGone"});
  // The way back to the first key, which no event shows, wraps at no more than 24 a second.
  t.track("train", Math.ceil(TRAIN_EVENT + 0.5 + (TRAIN.gone + 8) / 24 + 1), keys);
  // Twice an hour, by day and in the dusk, not at night nor in a storm.
  t.schedule("train", {salt: 61, slotSeconds: 1800, chance: 1, seconds: TRAIN_EVENT, when: {elevationAbove: -6, windBelow: 14}});

  // He waves to it: from where he is to `wave`, mid-deck left of where its nose will stand, waving as it comes in,
  // standing while it stands, and looking after it as it leaves. The steps count from his arrival; from the rod (about
  // 7 s away) the wave ends as it stops and the look begins as it leaves, from the bench (about 16 s) a little later.
  // It waits (`waits`): a train that comes while he reels in a fish or carries a thing out does not take him from it;
  // he goes once he is free, where the train's clock stands then, late, or not at all once it has gone.
  t.script("greet", [
    {seconds: GREET.wave, place: "wave", pose: "wave", facingRight: true},
    {seconds: GREET.stand, place: "wave", pose: "stand", facingRight: true},
    {seconds: GREET.look, place: "wave", pose: "look", facingRight: false},
  ], {schedules: ["train"], waits: true});

  return ["trainMirror", "carB", "carA"].map((id) => ({id, sprite: id, track: "train", schedule: "train", when: ["not-compacting"], fade: TRAIN.fade}));
}

// The train's seconds: out of sight before it comes, standing at the deck, and the whole event:
// 8 + 10.7 + 30 + 10.7 + 37.3 = 96.8 s on the track, held to the event's 100.
const TRAIN_SEEN = 8, TRAIN_STAND = 30, TRAIN_EVENT = 100;

// ---- its way, shared by the timetable's train and the compaction's ----
// In from 8 points beyond the right edge it brakes evenly from 24 a second to a stop with its nose TRAIN.stop from
// the edge [the owner at the stop: "Tåget ser lite hackigt ut när den bromsar in och i början när den åker iväg"]:
// each stretch keeps a steady number of ticks a pixel, and the stretches follow a constant braking from one to the
// next (24, 19.2, 16, 12, 9.6, 8, 6, 4.8, 4, 3 and 2 a second), so no speed is followed by one half as fast. It
// leaves by the same stretches reversed, gathering speed evenly to 24 a second, and goes on at 24 to TRAIN.gone.
// TRAIN_BRAKE is [pixels, ticks a pixel] for each stretch, from 24 a second down: 136 pixels in 10.7 s.
const TRAIN_BRAKE = (() => {
  const D = 8 - TRAIN.stop, ladder = [1, 1.25, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 12];
  // Under a constant braking from 24 to nought over D pixels the time a pixel takes, in ticks, is 1 / sqrt(1 - x/D)
  // at x pixels in; a stretch of the ladder runs from where that is half-way from the step below to half-way to the
  // step above.
  const xs = [0];
  for (let k = 0; k + 1 < ladder.length; k++) {
    const g = (ladder[k] + ladder[k + 1]) / 2;
    xs.push(Math.max(xs[xs.length - 1], Math.round(D * (1 - 1 / (g * g)))));
  }
  xs.push(D);
  const legs = [];
  ladder.forEach((n, k) => { if (xs[k + 1] > xs[k]) legs.push([xs[k + 1] - xs[k], n]); });
  return legs;
})();
const trainPlaced = {};
// The way's keys as [seconds, nose from the right edge, place], with its places made once for both trains, and the
// seconds it stops, leaves and is TRAIN.gone.
function trainWay(t, seen, stand) {
  const B = TRAIN_BOX, top = RAIL.near + 1 + B.oy;
  const spot = (name, nose) => {
    if (!trainPlaced[name]) t.place(name, {x: Math.round(-(nose - B.ox)), y: top, fromRight: true});
    trainPlaced[name] = true;
  };
  const keys = [];
  let nose = 8, at = 0;
  const key = (place) => { spot(place, nose); keys.push([at, nose, place]); };
  key("train0");
  at += seen;
  key("train0");
  TRAIN_BRAKE.forEach(([far, n], k) => { nose -= far; at += far * n / 24; key("in" + (k + 1)); });
  if (nose !== TRAIN.stop) throw new Error(`the train's way stops its nose ${-nose} from the right edge, not TRAIN.stop's ${-TRAIN.stop}`);
  const stop = at;
  at += stand;
  keys.push([at, nose, "in" + TRAIN_BRAKE.length]);
  const leave = at;
  for (let k = TRAIN_BRAKE.length - 1; k >= 0; k--) {
    const [far, n] = TRAIN_BRAKE[k];
    nose -= far;
    at += far * n / 24;
    key("out" + k);
  }
  at += (nose + TRAIN.gone) / 24;
  nose = -TRAIN.gone;
  key("trainGone");
  return {keys, stop, leave, end: at};
}
// The greeting's steps, from his arrival at `wave`.
const GREET = {wave: 15, stand: 24, look: 30};

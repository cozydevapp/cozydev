// His things: the bench by the door with its fell and its tea table, his skis on the wall and his poles at the crest,
// the sledge pulled up below the terrace, and the bare patch in the snow below the terrace's right
// half where his garden comes up. thingParts gives the drawers that the hut's and the scatter's plates call where they
// stood in the vision: the bench and the table on the hut's canvas (x from the hut's middle, y up from the terrace's
// floor), the sledge and the patch in the scatter (x from the window's right edge, y up from the horizon). The fell
// and the skis are items of their own: the fell has inks the hut's full palette cannot hold, and his ski script shows
// and hides the skis and poles as his hand and foot take them (slope.js).

// The tea table at the bench's left end, where he faces as he sits: its top's ends, x from the hut's middle. Its near
// edge stands 17.5 from his middle (the bench's place is at -53, his middle 11.5 right of it), clear of the book.
const TABLE = {x0: -67, x1: -59, top: 9};
// The fell on the bench: its ends, x from the hut's middle. The bench's seat is 4 tall (things.bench), so he lies on
// the fell 4 over the bench's place (routine.js, `bed`).
const FELL = {x0: -55, x1: -30, seat: 4};

// His colours, copied by hand from Sources/CozyCore/Man/ManPalette.swift so that the skis at the gable are the pair
// under his feet: his body's ramp, which the pose `ski` paints the skis with (its middle ink most, as his frames show
// them), his outline, and his face's ramp, which it paints the poles with, by day and by night. Between them the twilight is 72 % of the way from the night to the day, and the
// sun's elevation blends them as ManPalette.man does: night at and below -12, twilight from -4 to 4, day from 10.
const MAN_BLUE = {
  day: {body: ["#3a56a0", "#4f6fc0", "#7593de"], face: ["#0e1128", "#161a38", "#262d5a"], outline: ["#1d2550"]},
  night: {body: ["#28366c", "#34478c", "#4d62aa"], face: ["#090b1c", "#0f1230", "#1d2350"], outline: ["#0f1430"]},
};
function manInk(ramp, k) {
  const day = sky.rgb(MAN_BLUE.day[ramp][k]), night = sky.rgb(MAN_BLUE.night[ramp][k]);
  const twilight = mixc(night, day, 0.72);
  return (e) => {
    if (e <= -12) return night;
    if (e < -4) return mixc(night, twilight, (e + 12) / 8);
    if (e <= 4) return twilight;
    if (e < 10) return mixc(twilight, day, (e - 4) / 6);
    return day;
  };
}

// The skis' own red, copied by hand from ManPalette.skiInks: by day the base, at night 55 % of the way to his night's
// outline, between them by the same weight as his night (0 at -12 and below, 1 at +10 and above); the shadow 35 %
// toward that outline, the light 30 % toward white.
const SKI_DAY = "#d8443a";
function skiInk(k) {
  const day = sky.rgb(SKI_DAY), outline = sky.rgb(MAN_BLUE.night.outline[0]);
  return (e) => {
    const t = Math.min(Math.max((e + 12) / 22, 0), 1);
    const base = mixc(mixc(day, outline, 0.55), day, t);
    return k === 0 ? mixc(base, outline, 0.35) : k === 2 ? mixc(base, [1, 1, 1], 0.3) : base;
  };
}

// What his drawing has of his skis and poles where his hand or foot hands them over, copied pixel for pixel from his
// sheet (Sources/CozyCore/Resources/Man/man@1x.sheet, baked from ManFigure+Poses.swift) with the rest of him left
// out: rows top down, in his box facing right, from column `col` and row `row` of it (row 21 is its bottom row,
// where his boots are). Their inks are his: `#` his outline's, the poles' hairlines and, under the skis, their key of
// a pixel (the skis have no line round them: judge 2, correction 3), `s` `R` `r` the skis' shadow, red and light,
// `a` `b` `c` his face's ramp, which paints the bindings.
// - wall: skiCarry's wallTake and wallLean, the same pair in both, standing on its tails at his front side, 28 rows of
//   red leaning 3 in 31 (ManFigure.Drawings.wallFoot, wallTall, wallLean), each ski two of red with one between them,
//   no line round them, and their tips cut at a slant, as the owner liked the pair on the wall (judge 1, correction 6;
//   judge 2, correction 3), its bindings over his hand's row.
// - laid: ski's binding frames, stepInToe, stepInHeel, stepOutHeel and stepOutToe alike: the pair across the slope,
//   the run's widest heading (ManFigure.Drawings.crest, ruling R14), drawn facing right, so facing left it points down
//   to the left, its tails behind his boots and its tips under his box.
// - poles: ski's polesTake, both poles in his hand, two hairlines in his outline's ink a pixel apart at the snow and
//   three at the grips (ManFigure.Drawings.polesStand), their tips on his feet's row; polesPlant pushes them deeper as
//   he sets them back, and he lets go in polesTake.
const HELD = {
  wall: {col: 18, row: -7, rows: [
    "....r...", "r..rR...", "Rr.RR...", "RR.RR...", "RR.RR...", "RR.RR...", "RR.sR...", "sRr#Rr..",
    "#RR.RR..", ".RR.RR..", ".RR.RR..", ".RR.RR..", ".RR.RR..", ".RR.RR..", ".RR.RR..", ".RR.RR..",
    ".RR.RR..", ".sR#sb#.", ".#bb#bb#", ".#bR.RR.", "..RR.RR.", "..RR.RR.", "..RR.RR.", "..RR.RR.",
    "..RR.RR.", "..RR.RR.", "..RR.RR.", "..ss.ss.", "..##.##."
  ]},
  laid: {col: 6, row: 20, rows: [
    "sr.....rr..........", "#srr...ssr.........", ".#ssr..##srr.......", "..##srr..#ssr......",
    "....#ssr..##srr....", ".....##srr..#ssr...", ".......#ssrr.##srr.", "........##sRr..#sRr",
    "..........#sRr..#ss", "...........#ss...##", "............##....."
  ]},
  poles: {col: 21, row: 14, rows: [
    "#...#", "#...#", "#...#", "#...#", ".#.#.", ".#.#.", "##.##", ".#.#."
  ]},
};

// A plate of a HELD drawing where he stands at `spot` (x from the window's right edge to his box's left edge, y his
// feet's row over the horizon), mirrored about his box's middle as the engine mirrors him when he does not face
// right (ManSprites.mirrored), each run of one ink a box of whole pixels; returns its item for a plates layer.
function held(t, name, drawing, inks, spot, facingRight) {
  const W = drawing.rows[0].length, H = drawing.rows.length;
  if (drawing.rows.some((r) => r.length !== W)) throw new Error(name + ": its rows are not all " + W + " wide");
  const p = t.plate(name, "skis", W, H);
  drawing.rows.forEach((row, y) => {
    const line = facingRight ? row : row.split("").reverse().join("");
    for (let x = 0; x < W;) {
      const ch = line[x];
      let n = 1;
      while (x + n < W && line[x + n] === ch) n++;
      if (ch !== ".") p.box(x, y, n, 1, inks[ch]);
      x += n;
    }
  });
  // Mirrored, column c of his box is column 22 - c, so the drawing's leftmost column is 22 less its rightmost.
  const left = facingRight ? drawing.col : ManBox.w - 1 - (drawing.col + W - 1);
  return {id: name, plate: name, anchor: {x: spot.x - left, y: spot.y + ManBox.h - drawing.row, fromRight: true}};
}
// His box in points (ManSprites.pointSize): a place's x is its left edge, and its y the row just under its bottom row.
const ManBox = {w: 23, h: 22};

function thingParts(t, ctx) {
  const {K, H} = ctx.I;
  const {HUT} = ctx;
  const {pale} = ctx.sky;
  const dim = (c) => pale(c, 0.58, 0.03, 0.9);

  // The fell's own inks: a sheepskin, cream wool lit from the left, and the skis' and poles' in his colours.
  const Th = inkSet(t, sky, "things", [
    ["wool", dim([0.86, 0.80, 0.68])], ["woolLit", dim([0.97, 0.93, 0.84])], ["woolShade", dim([0.62, 0.55, 0.50])],
    ["woolDeep", dim([0.44, 0.38, 0.38])],
  ]);
  const S = inkSet(t, sky, "skis", [
    ["shade", skiInk(0)], ["ski", skiInk(1)], ["lit", skiInk(2)],
    ["outline", manInk("outline", 0)], ["dark", manInk("face", 0)], ["pole", manInk("face", 1)], ["poleLit", manInk("face", 2)],
  ]);

  // The fell over the bench's seat: a lump of wool lying on it and its edge hanging over the seat's front, ragged at
  // the bottom, the bench's dark ends and the dark edge under its seat showing past it. Its plate stands on the hut's canvas coordinates.
  const fell = stand(t, "fell", "things", FELL.x1 - FELL.x0 + 4, 10, -FELL.x0 + 2, 8);
  {
    const c = fell.c, {x0, x1, seat} = FELL;
    c.poly([[x0, seat], [x0 + 1, seat + 1.6], [x0 + 6, seat + 2.2], [x1 - 6, seat + 2.2], [x1 - 1, seat + 1.6], [x1, seat],
      [x1 - 1, 3], [x1 - 4, 2], [x1 - 7, 3], [x1 - 11, 2], [x1 - 15, 3], [x0 + 9, 2], [x0 + 5, 3], [x0 + 2, 2], [x0 + 1, 3]], Th.wool);
    // The shade toward the door, the lit top toward the light, and a fold where it hangs over the seat's edge.
    c.poly([[x1 - 8, seat + 2.2], [x1 - 1, seat + 1.6], [x1, seat], [x1 - 1, 3], [x1 - 4, 2], [x1 - 7, 3], [x1 - 8, 3]], Th.woolShade);
    c.box(x0 + 2, seat + 1, x1 - 9, seat + 2, Th.woolLit);
    c.box(x0 + 1, seat - 1, x1 - 1, seat, Th.woolDeep);
    for (const x of [x0 + 6, x0 + 13, x1 - 5]) c.box(x, 2, x + 1, seat - 1, x > x1 - 9 ? Th.woolDeep : Th.woolShade);
  }

  // His skis and poles where they wait for him: the pair leaning on the wall between the door and the window, the
  // pair lying on the snow at the crest where he steps into it, and his poles standing in the snow beside it. Each
  // is the pixels his own drawing has of it where his hand or foot hands it over (HELD, below), drawn into a plate
  // at the spot those pixels have in his box where he stands then, so nothing moves on the tick it changes hands
  // (spec 14a and line 8).
  const inks = {"#": S.outline, R: S.ski, r: S.lit, s: S.shade, a: S.dark, b: S.pole, c: S.poleLit};
  const pair = held(t, "skisStanding", HELD.wall, inks, ctx.at(SKIS_WALL.x, SKIS_WALL.y), true);
  const lying = held(t, "skisLying", HELD.laid, inks, {x: SKIS_BIND.x, y: SKIS_BIND.y}, false);
  const poles = held(t, "polesStanding", HELD.poles, inks, {x: SKIS_BIND.x, y: SKIS_BIND.y}, false);

  return {
    // The pair on the wall, the pair laid on the snow (hidden until the script lays it) and his poles, plates in
    // the land.
    skisItem: pair, skisLyingItem: Object.assign(lying, {hidden: true}), polesItem: poles,
    // The inks of the pair and the poles, for the roof round's own (roof.js).
    skiInks: inks,
    // The bench by the door, 3 tall, at the wall's lit end (HW and DOOR are the hut's, hut.js), and the tea table at
    // its left end: a top of two boards on two legs, and his red kettle standing on it.
    bench: (c) => {
      // Its seat runs 2 past the fell at each end, where its timber ends show dark, and a dark edge under the seat's
      // front shows below the fell's hem, so it reads as a bench when he is not on it.
      const b0 = FELL.x0 - 2, b1 = FELL.x1 + 2;
      c.box(b0, 1, b1, 2, H.seam);
      c.box(b0, 2, b1, 3, H.woodShade);
      c.box(b0, 3, b1, 4, H.woodLit);
      c.box(b0, 0, b0 + 2, 4, H.seam);
      c.box(b1 - 2, 0, b1, 4, H.seam);
      c.box(b0, 3, b0 + 2, 4, H.woodShade);
      c.box(b1 - 2, 3, b1, 4, H.woodShade);
      const {x0, x1, top} = TABLE;
      c.box(x0 + 1, 0, x0 + 2, top - 2, H.woodShade);
      c.box(x1 - 2, 0, x1 - 1, top - 2, H.woodShade);
      c.box(x0 + 2, top - 4, x1 - 2, top - 3, H.woodShade);
      c.box(x0, top - 2, x1, top, H.wood);
      c.box(x0, top - 1, x1, top, H.woodLit);
      // The kettle: a round red body with a lid, a knob, a spout toward the bench and a bail over it.
      c.box(x0 + 2, top, x0 + 7, top + 3, H.door);
      c.box(x0 + 5, top, x0 + 7, top + 3, H.doorDark);
      c.box(x0 + 3, top + 3, x0 + 6, top + 4, H.door);
      c.box(x0 + 4, top + 4, x0 + 5, top + 5, H.white);
      c.box(x0 + 7, top + 1, x0 + 8, top + 2, H.doorDark);
      c.box(x0 + 8, top + 2, x0 + 9, top + 3, H.doorDark);
      c.box(x0 + 2, top + 5, x0 + 7, top + 6, H.seam);
      c.box(x0 + 2, top + 4, x0 + 3, top + 5, H.seam);
      c.box(x0 + 6, top + 4, x0 + 7, top + 5, H.seam);
    },
    // His sledge, pulled up below the terrace: two runners turned up at the front, a deck of red slats on posts.
    sled: (c) => {
      const x = -176, y = -10;
      c.ellipse(x, y, 15, 1.8, K.snowShade);
      c.box(x - 10, y, x + 10, y + 1, K.twig);
      c.box(x - 11, y + 1, x - 10, y + 2, K.twig);
      c.box(x - 12, y + 2, x - 11, y + 5, K.twig);
      c.box(x - 11, y + 5, x - 9, y + 6, K.twig);
      for (const px of [-6, 1, 8]) c.box(x + px, y + 1, x + px + 1, y + 4, K.twig);
      c.box(x - 9, y + 4, x + 10, y + 7, K.sledShade);
      c.box(x - 9, y + 5, x + 10, y + 7, K.sled);
      c.box(x - 9, y + 6, x + 4, y + 7, K.redLit);
      c.line(x - 12, y + 4, x - 21, y + 0.5, 1, K.rope);
    },
    // The bare patch where the wind has swept the snow off the ground, below the terrace's right half: heath and dry
    // grass lying on the snow plane, so drawn as its top, wide and shallow, with a lip of snow along its far edge and
    // a few stones in it. The garden's mushrooms stand on its middle row, from `gardenLeft` to `gardenRight`
    // (routine.js); nothing in it is taller than a tuft, so they stand clear.
    patch: (c) => {
      // Its ends 3 outside the garden's, so it is 56 long, the spec's most: the outline is laid out on 64 steps
      // and X(u) maps them onto it, whole points where a run must meet the grid.
      const L = -(GARDEN.left + 3), R = -(GARDEN.right - 3), y = GARDEN.y;
      const X = (u) => L + (R - L) * u / 64;
      // Its outline: lobed, the snow reaching into it in tongues, wider than deep as a thing lying on the plane is.
      const edge = [[X(0), y + 0.5], [X(3), y + 3.4], [X(9), y + 4.6], [X(13), y + 3.2], [X(17), y + 5.4], [X(27), y + 5], [X(31), y + 3.6],
        [X(35), y + 4.8], [X(46), y + 5.6], [X(54), y + 4], [X(59), y + 4.4], [X(63), y + 2], [X(64), y - 0.6], [X(61), y - 3.4], [X(55), y - 4],
        [X(51), y - 2.6], [X(47), y - 4.6], [X(36), y - 5.2], [X(28), y - 3.8], [X(22), y - 5], [X(12), y - 4.4], [X(7), y - 2.4], [X(2), y - 2.8]];
      // The snow's bank along its far edge in shade, where the ground lies a little under the snow.
      c.poly(shift(edge, 0, 1.2), K.snowShade);
      c.poly(edge, K.grassDark);
      // Smaller bare spots by it, within its ends, where the wind has swept the snow thin, so it lies in the snow as ground does.
      for (const [sx, sy, w] of [[X(3), y - 7, 6], [X(52), y + 6.4, 5], [X(26), y - 8, 9], [X(46), y - 9, 4]]) {
        const spot = [[sx, sy], [sx + 1, sy + 1.4], [sx + w - 1, sy + 1.6], [sx + w, sy + 0.4], [sx + w - 1, sy - 1], [sx + 1, sy - 1.2]];
        c.poly(shift(spot, 0.5, 1), K.snowShade);
        c.poly(spot, K.grassDark);
        c.box(Math.round(sx + 1), Math.round(sy), Math.round(sx + w - 2), Math.round(sy) + 1, K.grass);
      }
      // Dry grass lying in level runs, lighter toward the light, and the earth and the heath between them.
      for (const [x0, x1, row, ink] of [[X(2), X(14), 2, K.grass], [X(18), X(30), 3, K.grass], [X(36), X(52), 3, K.grass], [X(5), X(24), 0, K.grass],
        [X(30), X(44), 1, K.grass], [X(50), X(61), 0, K.grass], [X(3), X(10), -2, K.grass], [X(16), X(34), -2, K.grass], [X(40), X(56), -2, K.grass],
        [X(26), X(31), 1, K.earth], [X(12), X(16), -1, K.earth], [X(44), X(49), -3, K.earth], [X(56), X(59), 2, K.earth],
        [X(8), X(13), 3, K.heath], [X(34), X(38), 0, K.heath], [X(22), X(27), -3, K.heath], [X(52), X(55), -1, K.heath]]) {
        c.box(Math.round(x0), y + row, Math.round(x1), y + row + 1, ink);
      }
      // Islands of snow left in it, and a stone or two.
      for (const [sx, sy, rx, ry] of [[X(20), y + 0.6, 3.2, 1.1], [X(46), y + 2.4, 2.6, 1], [X(41), y - 3.2, 2.4, 0.9]]) {
        c.ellipse(sx, sy, rx, ry, K.snow);
        c.box(Math.round(sx - rx * 0.6), Math.round(sy), Math.round(sx), Math.round(sy) + 1, K.snowLit);
      }
      for (const [sx, sy, w] of [[X(9), y - 4, 3], [X(58), y - 2, 2]]) {
        const x = Math.round(sx);
        c.box(x, sy, x + w, sy + 2, K.k4);
        c.box(x, sy + 1, x + 1, sy + 2, K.k1);
      }
      // Dry grass standing in it, low, on its far half and at its ends, clear of the mushrooms' row.
      for (const [tx, ty] of [[X(3), y + 2], [X(15), y + 3.4], [X(29), y + 3], [X(44), y + 4], [X(57), y + 2.4], [X(6), y - 2.4], [X(59), y - 2]]) {
        const sz = 3 + (Math.abs(tx * 7) % 3) * 0.6;
        tuft(c, tx + 1, ty - 1, sz, 500 + Math.round(tx), K.grassDark);
        tuft(c, tx, ty, sz, 500 + Math.round(tx), K.grass);
      }
    },
    // The fell, as an item of the land layer, over the hut's plate.
    fellItem: fell.item("fell", HUT.x, HUT.floor),
  };
}

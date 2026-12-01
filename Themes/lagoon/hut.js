// The hut on its stilts, its roof of palm leaf, his things (the water jar and the bananas), and the bench he
// reads on with the small table at its left end.

// The door and the window, in the hut's own coordinates (x from its platform's left end, y up from GROUND); the
// bench's seat and the table, the same. The bench stands 8 further right than the probe's, so that the table fits
// between it and the steps' lower tread (which ends at 41): he sits at its left end facing the table, its near edge
// (47) 13.5 from his middle (60.5), its top 10 over the sand (`cozy.reach.teaTable`). The table stands two rows
// nearer than the bench, so that its top is not on the upper tread's rows and reads as a table, not a third tread.
const DOOR = {x0: 13, x1: 37, top: HUT.floor + 28};
const WIN = {x0: 46, y0: 21, x1: 61, y1: 35};
const SEAT = {x0: 47, x1: 75};
const TABLE = {x0: 41, x1: 47, foot: WALK - GROUND - 2, top: WALK - GROUND - 2 + cozy.reach.teaTable};
// The latch's lower left on the door (`door`, kit.js).
const LATCH = {x: DOOR.x1 - 4, y: HUT.floor + 1 + Math.round((DOOR.top - HUT.floor - 1) * 0.4)};

function drawHut(ctx) {
  const {patch} = ctx;
  const {Hu, Th, Tg} = ctx.I;
  // ---- the hut on its stilts ----
  const hut = patch("hut", "hut", HUT.x - 6, GROUND - 5, HUT.x + 86, GROUND + HUT.wall + 2);
  {
    const c = offset(hut.c, HUT.x, GROUND);
    const F = HUT.floor;
    // The stilts, each lit on its left, and a brace between the middle two.
    for (const x of [3, 27, 51, 73]) {
      c.box(x + 1, -2, x + 4, F, Hu.key);
      c.box(x, -1, x + 3, F, Hu.post);
      c.box(x, -1, x + 1, F, Hu.postLit);
      c.box(x + 2, -1, x + 3, F, Hu.postShade);
    }
    // The platform: its edge, lit along the top, and the dark under it.
    c.box(-1, F - 3, 81, F - 2, Hu.under);
    c.box(-2, F - 2, 82, F + 1, Hu.deck);
    c.box(-2, F, 82, F + 1, Hu.deckLit);
    c.box(44, F - 2, 82, F - 1, Hu.deckShade);
    for (let x = 6; x < 80; x += 9) c.box(x, F - 2, x + 1, F, Hu.deckShade);
    // The wall: bamboo canes side by side, toned across, a gap between each two.
    const W0 = 8, W1 = 68, TOP = HUT.wall;
    c.box(W1, F, W1 + 1, TOP - 1, Hu.key);
    const base = (x) => (x < 20 ? 0 : x < 34 ? 1 : x < 48 ? 2 : x < 60 ? 3 : 4);
    toned(c, [[W0, F + 1], [W1, F + 1], [W1, TOP], [W0, TOP]], 0, W0, W1, (x) => base(x) + ((Math.floor(x) - W0) % 4 === 3 ? 10 : 0), (q) => (q >= 10 ? Hu["gap" + (q - 10)] : Hu["b" + q]));
    // The lashings across the canes, and the shade under the eave.
    c.box(W0, F + 8, W1, F + 9, Hu.lash);
    c.box(W0, TOP - 9, W1, TOP - 8, Hu.lash);
    c.box(W0, TOP - 4, W1, TOP, Hu.gap3);
    // The corner posts that carry the roof.
    for (const [x, lit] of [[0, true], [76, false]]) {
      c.box(x + 1, F, x + 4, TOP, Hu.key);
      c.box(x, F + 1, x + 3, TOP, Hu.post);
      c.box(x, F + 1, x + 1, TOP, lit ? Hu.postLit : Hu.post);
      c.box(x + 2, F + 1, x + 3, TOP, Hu.postShade);
    }
    // The door, coral red, and the steps down from it to the sand: two treads seen from above, the lower wider.
    door(c, DOOR.x0, DOOR.x1, F + 1, DOOR.top, {frame: Hu.frame, leaf: Hu.door, leafDark: Hu.doorDark, brass: Hu.brass}, {frame: 2, plank: 6, handle: "right"});
    c.box(DOOR.x0 - 1, F - 5, DOOR.x1 + 2, F - 2, Hu.key);
    c.box(DOOR.x0 - 2, F - 4, DOOR.x1 + 2, F - 2, Hu.deck);
    c.box(DOOR.x0 - 2, F - 3, DOOR.x1 + 2, F - 2, Hu.deckLit);
    c.box(DOOR.x0 - 3, -4, DOOR.x1 + 4, 1, Hu.key);
    c.box(DOOR.x0 - 4, -3, DOOR.x1 + 4, 1, Hu.deck);
    c.box(DOOR.x0 - 4, -1, DOOR.x1 + 4, 1, Hu.deckLit);
    c.box(DOOR.x0 - 4, -3, DOOR.x1 + 4, -2, Hu.deckShade);
    // The window: dark glass in a pale frame, with a shutter of woven leaf propped open over it.
    c.box(WIN.x0, WIN.y0, WIN.x1, WIN.y1, Hu.glass);
    c.poly([[WIN.x0 + 2, WIN.y0 + 3], [WIN.x0 + 6, WIN.y0 + 3], [WIN.x0 + 12, WIN.y1 - 2], [WIN.x0 + 8, WIN.y1 - 2]], Hu.glassLit);
    windowFrame(c, WIN.x0, WIN.y0, WIN.x1, WIN.y1, {frame: Hu.frame, frameShade: Hu.frameShade}, {frame: 2, bars: [1, 0]});
    c.box(WIN.x0 - 3, WIN.y1 + 2, WIN.x1 + 3, WIN.y1 + 5, Hu.gap2);
    c.box(WIN.x0 - 3, WIN.y1 + 4, WIN.x1 + 3, WIN.y1 + 5, Hu.b1);
    for (let x = WIN.x0 - 2; x < WIN.x1 + 3; x += 3) c.box(x, WIN.y1 + 2, x + 1, WIN.y1 + 4, Hu.gap4);
  }

  // The roof of palm leaf: courses of thatch, each with a ragged lower edge, toned across; a roll along the ridge
  // and crossed poles at its ends.
  const roofP = patch("roof", "thatch", HUT.x - 12, GROUND + HUT.eave - 8, HUT.x + 92, GROUND + HUT.ridge + 14);
  {
    const c = offset(roofP.c, HUT.x, GROUND), r = rng(31);
    const X0R = -7, X1R = 85, Y0 = HUT.eave, Y1 = HUT.ridge, IN = 25;
    const tone = (x) => Math.max(0, Math.min(7, Math.round(7 * Math.pow(Math.max(0, (x - X0R - 6) / (X1R - X0R)), 0.85))));
    roof(c, X0R, X1R, Y0, Y1, IN, IN, tone, (q) => Th["h" + q], {key: Th.key});
    const left = (y) => X0R + IN * (y - Y0) / (Y1 - Y0), right = (y) => X1R - IN * (y - Y0) / (Y1 - Y0);
    // The courses: a broken dark line under each, and straws hanging over it.
    for (const y of [Y0 + 6, Y0 + 12, Y0 + 18, Y0 + 24]) {
      let x = left(y) + 1;
      while (x < right(y) - 2) {
        const len = 3 + Math.round(6 * r());
        c.box(Math.round(x), y, Math.min(Math.round(x + len), Math.round(right(y) - 1)), y + 1, Th.course);
        x += len + 1 + Math.round(2 * r());
      }
      for (let xs = left(y) + 2; xs < right(y) - 2; xs += 2 + Math.round(3 * r())) {
        const xi = Math.round(xs), len = 1 + Math.round(2 * r());
        c.box(xi, y + 1, xi + 1, y + 1 + len, tone(xi) < 4 ? Th.straw : Th.strawShade);
      }
    }
    // The eave's fringe: straws of uneven length, hanging.
    for (let x = X0R; x < X1R; x += 1 + Math.round(1.4 * r())) {
      const len = 1 + Math.round(3.4 * r());
      c.box(x, Y0 - len, x + 1, Y0 + 1, x % 3 === 0 ? Th.course : Th["h" + Math.min(7, tone(x) + 1)]);
    }
    c.box(X0R, Y0, X1R, Y0 + 1, Th.course);
    // The ridge's roll, and the crossed poles at its ends.
    const RA = X0R + IN - 3, RB = X1R - IN + 3;
    c.box(RA + 1, Y1 - 2, RB + 1, Y1 + 2, Th.key);
    toned(c, [[RA, Y1 - 1], [RB, Y1 - 1], [RB, Y1 + 3], [RA, Y1 + 3]], 0, RA, RB, tone, (q) => Th["h" + Math.max(0, q - 1)]);
    c.box(RA, Y1 - 1, RB, Y1, Th.course);
    for (const x of [RA + 3, RB - 3]) {
      c.poly([[x - 5, Y1 - 2], [x - 3, Y1 - 2], [x + 5, Y1 + 9], [x + 3, Y1 + 9]], Th.pole);
      c.poly([[x + 5, Y1 - 2], [x + 3, Y1 - 2], [x - 5, Y1 + 9], [x - 3, Y1 + 9]], Th.poleLit);
    }
  }

  // His things: the water jar on the deck and bananas under the eave.
  const things = patch("things", "things", HUT.x - 6, WALK - 2, HUT.x + 86, GROUND + HUT.wall + 2);
  {
    const c = offset(things.c, HUT.x, GROUND);
    const F = HUT.floor + 1;
    // The jar: a round belly, a neck and a lid, on the deck by the wall's end.
    c.ellipse(70.5, F + 5, 4.5, 5, Tg.key);
    c.ellipse(69.5, F + 5.5, 4.5, 5.5, Tg.jar);
    c.ellipse(68, F + 6.5, 2, 3, Tg.jarLit);
    c.box(72, F + 2, 74, F + 9, Tg.jarShade);
    c.box(67, F + 10, 73, F + 12, Tg.jar);
    c.box(66, F + 12, 74, F + 13, Tg.jarShade);
    c.box(66, F + 12, 69, F + 13, Tg.jarLit);
    // A hand of bananas hanging from the eave by the corner post: a stub of stalk and four fingers side by side,
    // a dark gap between each two, their tips turned in.
    c.box(6, 33, 8, HUT.eave - 2, Tg.bananaDark);
    c.box(2, 32, 12, 34, Tg.bananaDark);
    for (let q = 0; q < 4; q++) {
      const x = 1 + q * 3, outer = q === 0 || q === 3, top = outer ? 32 : 33, bot = outer ? 24 : 22, xin = x + (q < 2 ? 1 : -1);
      if (q > 0) c.box(x - 1, bot + 3, x, top, Tg.bananaDark);
      c.box(x, bot + 2, x + 2, top, q === 0 ? Tg.bananaLit : Tg.banana);
      c.box(xin, bot, xin + 2, bot + 2, q === 0 ? Tg.bananaLit : Tg.banana);
      c.box(xin, bot - 1, xin + 2, bot, Tg.bananaDark);
    }
  }
  // The bench he reads on, a plank on two stubs on the sand before the hut, under the eave; and at its left end the
  // small table his tea stands on: a board on two legs, lit along its top, and a clay cup on it.
  const bench = patch("bench", "things", HUT.x + TABLE.x0, GROUND + TABLE.foot - 2, HUT.x + SEAT.x1 + 2, GROUND + TABLE.top + 4);
  {
    const c = offset(bench.c, HUT.x, GROUND);
    const B = WALK - GROUND;
    // Its back, in bamboo, not the seat's wood: a post at each end rising behind the seat and a rail across them under
    // the platform's edge, so that empty it reads as a bench and not as a third tread beside the steps.
    for (const x of [SEAT.x0 + 1, SEAT.x1 - 3]) {
      c.box(x, B + 3, x + 2, B + 7, Tg.bamboo);
      c.box(x + 1, B + 3, x + 2, B + 7, Tg.bambooShade);
    }
    c.box(SEAT.x0, B + 6, SEAT.x1, B + 9, Tg.bamboo);
    c.box(SEAT.x0, B + 8, SEAT.x1, B + 9, Tg.bambooLit);
    c.box(SEAT.x0, B + 6, SEAT.x1, B + 7, Tg.bambooShade);
    for (const x of [SEAT.x0 + 1, SEAT.x1 - 3]) c.box(x, B + 6, x + 2, B + 9, Tg.rope);
    c.box(SEAT.x0 + 1, B - 1, SEAT.x1 + 1, B + 2, Tg.key);
    c.box(SEAT.x0 + 3, B, SEAT.x0 + 6, B + 2, Tg.woodShade);
    c.box(SEAT.x1 - 6, B, SEAT.x1 - 3, B + 2, Tg.woodShade);
    c.box(SEAT.x0, B + 2, SEAT.x1, B + 3, Tg.woodLit);
    c.box(SEAT.x0, B + 1, SEAT.x1, B + 2, Tg.wood);
    const {x0, x1, foot, top} = TABLE;
    c.box(x0 + 1, foot - 1, x1, foot, Tg.key);
    c.box(x0 + 1, foot, x0 + 2, top - 2, Tg.woodShade);
    c.box(x1 - 2, foot, x1 - 1, top - 2, Tg.woodShade);
    c.box(x0 + 1, top - 5, x1 - 1, top - 4, Tg.wood);
    c.box(x0, top - 2, x1, top, Tg.wood);
    c.box(x0, top - 1, x1, top, Tg.woodLit);
    c.box(x0, top - 2, x1, top - 1, Tg.woodShade);
    c.box(x0 + 1, top, x0 + 4, top + 3, Tg.jar);
    c.box(x0 + 1, top, x0 + 2, top + 3, Tg.jarLit);
    c.box(x0 + 3, top, x0 + 4, top + 3, Tg.jarShade);
  }
  return {hut: hut.item(), roof: roofP.item(), things: things.item(), bench: bench.item(), doors: hutDoors(ctx)};
}

// ---- the door as it swings for him (routine.js, the door edge from `door` to `doorstep`) ----
// The leaf is hung at its left jamb (its handle is at the right). Open, it turns out toward you about that jamb,
// narrower frame by frame to a strip 3 wide, a tone darker turned from the light, its free edge in the frame's shade,
// and the dark inside shows beside it. He walks in to the right, behind the right jamb, and comes out the same way
// (routine.js, doorWay). Frame 0 draws nothing, so shut the hut's own door shows. One book for
// each end of the edge, since a door item swings for one place, and a frame more in the second, so check's M5 does
// not read the two as loops of one length side by side.
const DOOR_FRAMES = 6;

function hutDoors(ctx) {
  const {book} = ctx;
  const {Do} = ctx.I;
  const F = HUT.floor + 1;
  const doorBook = (name, frames) => book(name, "door", HUT.x + DOOR.x0 - 2, GROUND + F, HUT.x + DOOR.x1 + 2, GROUND + DOOR.top + 2, frames, (k, c0) => {
    if (k === 0) return;
    const c = offset(c0, HUT.x, GROUND);
    const open = k / (frames - 1), w = Math.max(3, Math.round((DOOR.x1 - DOOR.x0) * Math.cos(open * Math.PI / 2)));
    c.box(DOOR.x0, F, DOOR.x1, DOOR.top, Do.under);
    c.box(DOOR.x0, F, DOOR.x0 + w, DOOR.top, Do.doorDark);
    c.box(DOOR.x0 + w - 1, F, DOOR.x0 + w, DOOR.top, Do.frameShade);
    // The latch goes with the leaf: on the first drawing where the shut door has it, after it narrowed as the leaf
    // is, on whole pixels, and turned out of sight on the last.
    const turn = open * Math.PI / 2, s = w / (DOOR.x1 - DOOR.x0), out = -Math.round(2 * Math.sin(turn));
    const X = k === 1 ? (x) => x : (x) => Math.round(DOOR.x0 + (x - DOOR.x0) * s) + out;
    if (k < frames - 1) { const a = X(LATCH.x); c.box(a, LATCH.y, Math.max(a + 1, X(LATCH.x + 2)), LATCH.y + 3, Do.brass); }
  }, {fps: 24});
  return [
    Object.assign(doorBook("doorIn", DOOR_FRAMES), {door: "door"}),
    Object.assign(doorBook("doorOut", DOOR_FRAMES + 1), {door: "doorstep"}),
  ];
}

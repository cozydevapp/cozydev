// The hut: the terrace of dry stone, the wall of tarred logs, the red door, the window and its glass, the woodpile under
// the eave, and the roof with its snow, its icicles and the chimney. Its canvas counts x from its middle and y up from
// the terrace's floor. The wall is 112 wide: the bench at its lit end, the door, room for him between the door and the
// window, and the window. The bench and the tea table are drawn on the same canvas by thingParts.

const HW = 56, WALL = 30, EAVE = 30, RIDGE = 56;
const DOOR = {x0: -26, x1: -2, top: 27};
const WIN = {x0: 34, y0: 9, x1: 52, y1: 26};
// The ladder against the front eave, which he climbs to the roof: at its right end, between the window and the
// woodpile. Its rails' outer ends, x from the hut's middle; its foot on the terrace near the floor's front edge, its
// top 6 over the eave, as a ladder stands that one steps off onto a roof.
const LADDER = {x0: 55, x1: 63, foot: -5, top: 36};

function hutParts(t, ctx, things) {
  const {HUT} = ctx;
  const {H, R} = ctx.I;
  const smooth = ctx.sky.smoothstep;

  const hut = stand(t, "hut", "hut", 184, 110, 92, 96);
  {
    const c = hut.c;
    // The terrace: dry stone, swept, its top the floor.
    c.box(-74 + 1, -9, 74 + 1, -1, H.key);
    toned(c, [[-74, -8], [74, -8], [74, 0], [-74, 0]], 0, -74, 74, (x) => Math.round(3 * smooth(-10, 66, x)), (q) => [H.stone, H.stoneB, H.stoneC, H.stoneShade][q]);
    for (const [x, y, w] of [[-70, -4, 9], [-58, -4, 13], [-42, -4, 8], [-31, -4, 12], [-16, -4, 10], [-3, -4, 9], [9, -4, 12], [24, -4, 8], [35, -4, 13], [51, -4, 9], [63, -4, 9],
      [-66, -8, 12], [-51, -8, 9], [-39, -8, 13], [-23, -8, 9], [-11, -8, 12], [4, -8, 10], [17, -8, 12], [32, -8, 9], [44, -8, 12], [59, -8, 12]]) {
      c.box(x + w, y, x + w + 1, y + 4, H.joint);
    }
    c.box(-74, -5, 74, -4, H.joint);
    c.box(-74, -1, 74, 0, H.stoneLit);
    // The doorstep before the door: two treads of stone down from the floor to the snow, drawn as their tops (each 3
    // rows deep in the top's light ink, a row of shade under it as its riser), the lowest riser's foot on the snow at
    // 10 under the floor, a row nearer than the terrace's own lower edge. He walks it plumb (routine.js, door to
    // doorFoot), so every row his boots cross is a tread or a riser of one.
    {
      // The lower tread is 3 wider at each end than the upper, so the two read as steps and not as one slab.
      const s0 = DOOR.x0 - 2, s1 = DOOR.x1 + 3, w = 3;
      c.box(s0 + 1, -6, s1 + 1, -1, H.key);
      c.box(s0 - w + 1, -11, s1 + w + 1, -5, H.key);
      c.box(s0, -2, s1, -1, H.stoneShade);
      c.box(s0, -5, s1, -2, H.stoneLit);
      c.box(s0 - w, -6, s1 + w, -5, H.stoneShade);
      c.box(s0 - w, -9, s1 + w, -6, H.stoneLit);
      c.box(s0 - w, -10, s1 + w, -9, H.stoneShade);
      c.box(s0 + 12, -5, s0 + 13, -2, H.joint);
      c.box(s0 + 19, -9, s0 + 20, -6, H.joint);
    }
    // The step down to the snow at its lit end.
    c.box(-84, -8, -74, -4, H.stone);
    c.box(-84, -5, -74, -4, H.stoneLit);
    // The key along the wall's shade end.
    c.box(HW + 3, 0, HW + 4, WALL - 1, H.key);
    // The wall of logs, toned across in whole columns, round the window's hole.
    const toneAt = (x) => Math.round(7 * smooth(-34, HW, x));
    wall(c, -HW, 0, HW, WALL, [WIN], toneAt, (q) => H["w" + q]);
    for (let y = 5; y < WALL - 2; y += 5) {
      c.box(-HW, y, DOOR.x0 - 2, y + 1, H.seam);
      c.box(DOOR.x1 + 2, y, WIN.x0 - 2, y + 1, H.seam);
      c.box(WIN.x1 + 2, y, HW, y + 1, H.seam);
      if (y < WIN.y0 - 2 || y > WIN.y1 + 2) c.box(WIN.x0 - 2, y, WIN.x1 + 2, y + 1, H.seam);
    }
    // The eave's shadow on the wall.
    c.box(-HW, WALL - 3, WIN.x0 - 2, WALL, H.seam);
    c.box(WIN.x1 + 2, WALL - 3, HW, WALL, H.seam);
    c.box(WIN.x0 - 2, WIN.y1 + 2, WIN.x1 + 2, WALL, H.seam);
    // The logs' ends at the corners.
    for (let y = 0; y < WALL - 2; y += 5) {
      c.box(-HW - 3, y + 1, -HW, y + 5, H.wood);
      c.box(-HW - 3, y + 1, -HW, y + 2, H.w2);
      c.box(HW, y + 1, HW + 3, y + 5, H.w7);
    }
    // The door: red, in a white frame, with a small pane.
    // A lantern on the wall over the bench's right end, its glass dark by day (night.js lights it), and a candle in
    // a holder on the tea table by the kettle.
    c.box(-29, 26, -28, 28, H.seam);
    c.box(-31, 24, -26, 25, H.seam);
    c.box(-30, 20, -27, 24, H.glass);
    c.box(-31, 19, -26, 20, H.seam);
    c.box(-63, 9, -60, 10, H.seam);
    c.box(-62, 10, -61, 12, H.white);
    door(c, DOOR.x0, DOOR.x1, 0, DOOR.top, {frame: H.white, leaf: H.door, leafDark: H.doorDark, glass: H.glass, brass: H.brass}, {pane: true, handle: "right"});
    things.bench(c);
    // The window: a white frame round the hole, a cross of bars, a sill with snow on it.
    windowFrame(c, WIN.x0, WIN.y0, WIN.x1, WIN.y1, {frame: H.white, frameShade: H.whiteShade}, {bars: [1, 1]});
    c.box(WIN.x0 - 4, WIN.y0 - 4, WIN.x1 + 4, WIN.y0 - 2, H.woodShade);
    c.box(WIN.x0 - 4, WIN.y0 - 3, WIN.x1 + 4, WIN.y0 - 2, H.snow);
    c.box(WIN.x0 - 3, WIN.y0 - 2, WIN.x0 + 4, WIN.y0 - 1, H.snowLit);
    // The woodpile under the eave at the wall's shade end, snow on it.
    c.box(HW + 4, 0, HW + 26, 17, H.woodShade);
    for (let row = 0; row < 4; row++) {
      for (let col = 0; col < 5; col++) {
        const x = HW + 6.5 + col * 4.4 + (row % 2) * 2, y = 2.5 + row * 4;
        if (x > HW + 24) continue;
        c.ellipse(x, y, 2.1, 2.1, col < 2 ? H.woodLit : H.wood);
        c.box(Math.round(x) - 0.5, Math.round(y) - 0.5, Math.round(x) + 0.5, Math.round(y) + 0.5, H.woodShade);
      }
    }
    c.box(HW + 3, 0, HW + 4, 19, H.seam);
    c.box(HW + 26, 0, HW + 27, 19, H.seam);
    c.poly([[HW + 2, 17], [HW + 28, 17], [HW + 27, 20], [HW + 20, 21.5], [HW + 9, 21.5], [HW + 3, 20]], H.snow);
    c.poly([[HW + 2, 17], [HW + 12, 17], [HW + 9, 21.5], [HW + 3, 20]], H.snowLit);
    c.box(HW + 18, 17, HW + 28, 18, H.snowShade);
    // Snow swept up against the terrace's ends and along the wall's foot.
    c.ellipse(-80, -8, 12, 3, H.snow);
    c.ellipse(-84, -7.4, 6, 1.4, H.snowLit);
    c.ellipse(70, -1, 16, 4, H.snow);
    c.ellipse(64, 0.4, 8, 1.6, H.snowLit);
    c.ellipse(80, -1.6, 8, 2, H.snowShade);
  }
  const roofPlate = stand(t, "roof", "roof", 184, 110, 92, 96);
  {
    const c = roofPlate.c;
    // The chimney behind the ridge: stone, lit to the left, a slab on it and snow on the slab.
    c.box(15, RIDGE - 4, 31, 76, R.key);
    c.box(14, RIDGE - 4, 22, 76, R.stone);
    c.box(22, RIDGE - 4, 30, 76, R.stoneShade);
    c.box(14, RIDGE - 4, 16, 76, R.stoneLit);
    for (const y of [64, 70]) c.box(14, y, 30, y + 1, R.stoneShade);
    c.box(18, 66, 19, 70, R.stoneShade);
    c.box(25, 60, 26, 64, R.stone);
    c.box(12, 76, 32, 78, R.timber);
    c.poly([[12, 78], [32, 78], [31, 80], [26, 81.5], [17, 81.5], [13, 80]], R.s2);
    c.poly([[12, 78], [20, 78], [17, 81.5], [13, 80]], R.s0);
    // The roof's own boards, where they show at its ends, and the board along the eave.
    c.poly([[-HW - 8, EAVE - 2], [-HW - 4, EAVE - 2], [-HW - 1, RIDGE + 1], [-HW - 5, RIDGE + 1]], R.board);
    c.poly([[HW + 8, EAVE - 2], [HW + 4, EAVE - 2], [HW + 1, RIDGE + 1], [HW + 5, RIDGE + 1]], R.timber);
    c.box(-HW - 7 + 1, EAVE - 4, HW + 7 + 1, EAVE - 1, R.key);
    c.box(-HW - 7, EAVE - 3, HW + 7, EAVE, R.timber);
    c.box(-HW - 7, EAVE - 1, 20, EAVE, R.board);
    // The snow on the roof: a thick slab from the eave to over the ridge, rounded at its lip and its top.
    const slab = [
      [-HW - 9, EAVE + 1], [-HW - 10, EAVE + 4], [-HW - 7, RIDGE - 4], [-HW - 3, RIDGE + 3], [-40, RIDGE + 5.5], [-20, RIDGE + 6], [2, RIDGE + 5.4], [24, RIDGE + 6.2],
      [44, RIDGE + 5.2], [HW + 2, RIDGE + 3.4], [HW + 6, RIDGE - 3], [HW + 10, EAVE + 4], [HW + 9, EAVE + 1], [40, EAVE - 0.2], [10, EAVE + 0.8], [-22, EAVE - 0.4], [-46, EAVE + 0.6],
    ];
    c.poly(shift(slab, 1.5, -1.5), R.key);
    toned(c, slab, 0, -HW - 10, HW + 10, (x) => Math.round(5 * smooth(-30, HW + 10, x)), (q) => R["s" + q]);
    // Its lip in shade over the eave, and what the wind has done to its top.
    c.poly([[-HW - 9, EAVE + 1], [-46, EAVE + 0.6], [-22, EAVE - 0.4], [10, EAVE + 0.8], [40, EAVE - 0.2], [HW + 9, EAVE + 1], [HW + 9, EAVE + 2.6], [40, EAVE + 1.6], [10, EAVE + 2.6], [-22, EAVE + 1.6], [-46, EAVE + 2.4], [-HW - 9, EAVE + 2.6]], R.lip);
    c.ellipse(-30, RIDGE - 5, 22, 2, R.s0);
    c.ellipse(-22, RIDGE - 7.6, 24, 1, R.s2);
    c.ellipse(34, RIDGE - 9, 18, 1.6, R.s3);
    c.ellipse(30, RIDGE - 11, 20, 0.9, R.s5);
    c.ellipse(-44, EAVE + 9, 10, 1.2, R.s2);
    // Icicles along the eave: whole columns, uneven, none over the window or where he stands.
    const r = rng(41);
    for (let x = -HW - 5; x < HW + 6; x += 3 + Math.round(4 * r())) {
      const len = 2 + Math.round(4 * r());
      if (x > 2 && x < 56) continue;
      c.box(x, EAVE - 3 - Math.min(len, x < -27 ? 4 : 6), x + 1, EAVE - 3, R.ice);
    }
  }

  // The ladder: two rails, lit on their left, with a rung every 5 rows from the foot, and a little snow at the foot
  // and on the top rung. Its own plate in the land, in front of the roof's lip that its top leans on.
  const ladder = stand(t, "ladder", "hut", LADDER.x1 - LADDER.x0 + 4, LADDER.top - LADDER.foot + 6, -LADDER.x0 + 1, LADDER.top + 1);
  {
    const c = ladder.c, {x0, x1, foot, top} = LADDER;
    for (const rx of [x0, x1 - 2]) {
      c.box(rx + 1, foot - 1, rx + 3, top - 1, H.key);
      c.box(rx, foot, rx + 2, top, H.wood);
      c.box(rx, foot, rx + 1, top, H.woodLit);
      c.box(rx + 1, foot, rx + 2, foot + 2, H.woodShade);
    }
    for (let y = foot + 4; y < top - 1; y += 5) {
      c.box(x0 + 2, y - 1, x1 - 2, y, H.woodShade);
      c.box(x0 + 2, y, x1 - 2, y + 1, H.wood);
    }
    c.ellipse((x0 + x1) / 2, foot + 0.5, (x1 - x0) / 2 + 1.5, 1.2, H.snow);
    c.box(x0 + 2, top - 6, x1 - 2, top - 5, H.snowLit);
  }

  // The window's glass, and the lamp behind it that is the alarm's light: the place `glass` at the hole's middle.
  const lamp = windowLamp(t, "glass", "hut", WIN, HUT.x, HUT.floor, {glass: H.glass, glassLit: H.glassLit});
  return {beam: lamp.beam, items: [lamp.glassItem, hut.item("hut", HUT.x, HUT.floor), roofPlate.item("roof", HUT.x, HUT.floor)],
    ladderItem: ladder.item("ladder", HUT.x, HUT.floor)};
}

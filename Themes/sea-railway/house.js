// The house C: whitewashed walls 62 high with a window below, left of the door, and two above, each with its
// shutters; the hipped roof of tiles with a chimney at each end of the ridge; the door and its step.

// The windows, in the house's own coordinates (x from its middle, y up from its foot): the lower one, which is lit
// in the evening (night.js), and the two above.
const PANE = {x0: -30, x1: -18, y0: 11, y1: 27};
const UPPER = [[-29, 38, -17, 52], [12, 38, 24, 52]];

// ---- the house ----
function drawHouse(ctx) {
  const {area, P, t} = ctx, C = P.house, R = P.roof, {hw, wall: WH, eave, ridge, over, hip} = HOUSE;
  const a = area("house", "house", HX - hw - 6, G - 2, HX + hw + 6, G + WH + 2), c = offset(a.c, HX, G);
  c.box(hw, -1, hw + 1, WH - 2, C.key);
  c.box(-hw + 1, -1, hw + 1, 0, C.key);
  const toneAt = (x) => Math.round(7 * smooth(-26, hw, x));
  wall(c, -hw, 0, hw, WH, [], toneAt, (q) => C["w" + q]);
  c.box(-hw, WH - 5, hw, WH, C.wallShadow);
  c.box(-hw, 0, hw, 3, C.plinth);
  // Where the plaster is worn.
  for (const [x, y, w, h] of [[-40, 26, 5, 3], [-20, 46, 7, 2], [30, 8, 6, 4], [34, 30, 5, 2], [-6, 27, 4, 2]]) c.box(x, y, x + w, y + h, C.worn);
  const win = (x0, y0, x1, y1) => {
    c.box(x0 - 4, y0 - 1, x0 - 1, y1 + 1, C.shutter);
    c.box(x1 + 1, y0 - 1, x1 + 4, y1 + 1, C.frame);
    c.box(x0 - 4, Math.round((y0 + y1) / 2), x0 - 1, Math.round((y0 + y1) / 2) + 1, C.frameShade);
    c.box(x1 + 1, Math.round((y0 + y1) / 2), x1 + 4, Math.round((y0 + y1) / 2) + 1, C.frameShade);
    c.box(x0, y0, x1, y1, C.glass);
    c.poly([[x0 + 1, y1 - 1], [x0 + 4, y1 - 1], [x0 + 7, y0 + 1], [x0 + 4, y0 + 1]], C.glassLit);
    windowFrame(c, x0, y0, x1, y1, {frame: C.frame, frameShade: C.frameShade}, {frame: 1, bars: [1, 1]});
    c.box(x0 - 2, y0 - 2, x1 + 2, y0 - 1, C.step);
  };
  for (const [x0, y0, x1, y1] of UPPER) win(x0, y0, x1, y1);
  win(PANE.x0, PANE.y0, PANE.x1, PANE.y1);
  // The box of geraniums under the lower window.
  {
    const x0 = PANE.x0 - 1;
    c.box(x0, 5, x0 + 14, 8, C.box);
    for (let q = 0; q < 4; q++) {
      c.ellipse(x0 + 2 + q * 3.4, 8.8, 2, 1.5, C.green);
      c.box(Math.round(x0 + 1 + q * 3.4), 9, Math.round(x0 + 1 + q * 3.4) + 2, 11, C.bloom);
    }
  }
  // The door and its step.
  door(c, 7, 27, 3, 29, {frame: C.frameShade, leaf: C.leaf, leafDark: C.leafDark, glass: C.glass, brass: C.brass}, {pane: true, handle: "left", plank: 5});
  c.box(3, 0, 31, 3, C.step);
  c.box(3, 2, 31, 3, C.stepLit);
  // The clothesline's hook.
  c.box(hw - 2, LINE.y - G - 1, hw, LINE.y - G + 1, C.frameShade);

  // The roof: hipped, of tiles, a whitewashed chimney at each end of the ridge.
  const b = area("roof", "roof", HX - hw - over - 3, G + eave - 4, HX + hw + over + 3, G + ridge + 16), rc = offset(b.c, HX, G);
  for (const x of [-30, 21]) {
    rc.box(x + 1, ridge - 5, x + 9, ridge + 10, R.key);
    rc.box(x, ridge - 5, x + 8, ridge + 11, R.white);
    rc.box(x + 5, ridge - 5, x + 8, ridge + 11, R.whiteShade);
    rc.box(x - 1, ridge + 11, x + 9, ridge + 13, R.cap);
    rc.box(x - 1, ridge + 12, x + 4, ridge + 13, R.capLit);
    rc.box(x + 2, ridge + 13, x + 6, ridge + 15, R.cap);
  }
  const E0 = -hw - over, E1 = hw + over;
  roof(rc, E0, E1, eave, ridge, hip, hip, (x) => Math.round(5 * smooth(-30, E1, x)), (q) => R["s" + q], {key: R.key, eave: R.eave, board: R.board});
  const rr = rng(77);
  for (let y = eave + 4; y < ridge - 1; y += 4) {
    const inset = hip * (y - eave) / (ridge - eave);
    rc.box(E0 + inset + 1, y, E1 - inset - 1, y + 1, R.course);
  }
  for (let q = 0; q < 30; q++) {
    const row = Math.floor(5 * rr()), y = eave + 1 + row * 4, inset = hip * (y + 3 - eave) / (ridge - eave);
    const x = Math.round(E0 + inset + 3 + (E1 - E0 - 2 * inset - 10) * rr());
    rc.box(x, y, x + 3, y + 3, x < 0 ? (q % 3 ? R.tileLit : R.s1) : (q % 3 ? R.s5 : R.s3));
  }
  rc.box(E0 + hip - 1, ridge - 1, E1 - hip + 1, ridge + 1, R.course);
  rc.box(E0 + hip - 1, ridge, 4, ridge + 1, R.tileLit);
  t.place("chimney", {x: -(HX - 26), y: G + ridge + 17, fromRight: true});
  return [a.item(), b.item()];
}

// ---- the door as it swings for him (routine.js, the door edge from `door` to `doorstep`) ----
// The leaf is hung at its right jamb (its handle is at the left). Open, it turns out toward you about that jamb,
// narrower frame by frame to a strip 3 wide, a tone darker turned from the light, its free edge in the frame's shade,
// and the dark inside shows beside it. He walks in to the left, behind the left jamb, and comes out the same way
// (routine.js, doorWay). Frame 0 draws nothing, so shut the house's own door shows. One book for each end of the edge,
// since a door item swings for one place, and a frame more in the second, so check's M5 does not read the two as loops
// of one length side by side.
const DOOR = {x0: 7, x1: 27, y0: 3, y1: 29};
const DOOR_FRAMES = 6;

function houseDoors(ctx) {
  const {t, P} = ctx, C = P.house, fw = 2;
  const ox = -(DOOR.x0 - fw), oy = DOOR.y1 + fw, W = DOOR.x1 - DOOR.x0 + 2 * fw, H = DOOR.y1 + fw - DOOR.y0;
  const book = (name, frames) => flip(t, name, "house", W, H, ox, oy, frames, (k, c) => {
    if (k === 0) return;
    const open = k / (frames - 1), w = Math.max(3, Math.round((DOOR.x1 - DOOR.x0) * Math.cos(open * Math.PI / 2)));
    c.box(DOOR.x0, DOOR.y0, DOOR.x1, DOOR.y1, C.glass);
    c.box(DOOR.x1 - w, DOOR.y0, DOOR.x1, DOOR.y1, C.leafDark);
    c.box(DOOR.x1 - w, DOOR.y0, DOOR.x1 - w + 1, DOOR.y1, C.frameShade);
  }, {fps: 24});
  return [
    book("doorIn", DOOR_FRAMES).item("doorIn", HX, G, {door: "door"}),
    book("doorOut", DOOR_FRAMES + 1).item("doorOut", HX, G, {door: "doorstep"}),
  ];
}

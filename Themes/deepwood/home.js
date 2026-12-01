// His home: the giant spruce with its round window and the glass behind it, the door between the roots, the stovepipe,
// the bracket fungi that are the tree's own and the balcony on the lit side. x counts from the trunk's middle and y up
// from its foot. The seat, the tea table and the woodpile are drawn over the same plate by thingsParts.
//
// The two doors he goes through swing in the `props` layer, each in its frame, which stays on the home's plate. The root
// door's leaf is a flipbook whose frame 0 draws, on the home's grid, the pixels its plate drew. The balcony door's shut
// leaf stays a plate in `land`, under the lights: the round lit pane (night.js, homeLight) and the doorPane's soft light
// lie over it there, and a leaf in `props` would cover both. Its flipbook draws nothing shut and the opening from frame
// 1 on, over the leaf, the pane and their light.

const WIN = {x: 13, y: 49, r: 9};
// The balcony's floor: from its outer post across the trunk's face to past the balcony door, its walking surface 82
// over the home's foot. `door` is the balcony door's leaf in the trunk, from x0 to x1.
const BALCONY = {x0: -98, x1: -4, y: 82, door: {x0: -30, x1: -8}};
// The root door's leaf, its arch's height and the row its arch springs from.
const ROOT_DOOR = {x0: -22, x1: 4, h: 31, spring: 19};

function homeParts(t, ctx) {
  const {HOME} = ctx;
  const {Hm, near, bark} = ctx.I;
  const trunk = giant(t, "home", {half: 36, flare: 26, seed: 43, boughsFrom: 300, boughW: 104, tiers: 15, furrows: 26, mossTo: 40,
    hole: {x0: WIN.x - WIN.r, x1: WIN.x + WIN.r, y0: WIN.y - WIN.r, y1: WIN.y + WIN.r},
    clear: [{x0: -34, x1: 12, y0: 0, y1: 46}, {x0: -34, x1: -4, y0: 78, y1: 116}, {x0: 2, x1: 26, y0: 34, y1: 62}]}, near, bark("b"));
  wholePixels(trunk.p, [[218, 327, 1], [219, 329, 2], [76, 330, 1], [67, 360, 5], [74, 424, 1], [76, 451, 5], [234, 452, 1], [71, 481, 5], [88, 486, 4]]);

  // ---- his home's own things, over the trunk: x from the trunk's middle, y up from its foot ----
  const things = stand(t, "things", "home", 230, 150, 134, 136);
  {
    const c = things.c;
    roundHole(c, WIN.x, WIN.y, WIN.r, Hm.bark5);
    ring(c, WIN.x, WIN.y, WIN.r + 1, 2.2, Hm.pale);
    c.box(WIN.x - 0.5, WIN.y - WIN.r, WIN.x + 0.5, WIN.y + WIN.r, Hm.pale);
    c.box(WIN.x - WIN.r, WIN.y - 0.5, WIN.x + WIN.r, WIN.y + 0.5, Hm.pale);
    c.box(WIN.x - 9, WIN.y - 13, WIN.x + 10, WIN.y - 11, Hm.wood);
    for (let q = 0; q < 5; q++) c.ellipse(WIN.x - 7 + q * 3.6, WIN.y - 10.4, 1.4, 1.3, q % 2 ? Hm.cap : Hm.mossLit);
    // The door between the roots: its step and its frame here, its leaf a plate of its own (below).
    const DX0 = ROOT_DOOR.x0, DX1 = ROOT_DOOR.x1, DH = ROOT_DOOR.h, spring = ROOT_DOOR.spring;
    c.box(DX0 - 5, -3, DX1 + 5, 0, Hm.stoneShade);
    c.box(DX0 - 5, -1, DX1 + 5, 0, Hm.stoneLit);
    c.poly(arch(DX0, DX1, spring, 2.5), Hm.frame);
    // A little roof of bark over the door, mossed.
    c.poly([[DX0 - 8, DH + 4], [DX1 + 8, DH + 4], [DX1 + 4, DH + 10], [DX0 - 4, DH + 10]], Hm.frame);
    c.poly([[DX0 - 8, DH + 5], [DX1 + 8, DH + 5], [DX1 + 4, DH + 10], [DX0 - 4, DH + 10]], Hm.woodShade);
    c.poly([[DX0 - 7, DH + 8], [DX1 - 2, DH + 8], [DX1 - 5, DH + 11.5], [DX0 - 4, DH + 11.5]], Hm.moss);
    c.ellipse(DX0 + 4, DH + 11, 7, 1.6, Hm.mossLit);
    // A lantern on a hook by the door, unlit: his own.
    c.box(DX1 + 7, 27, DX1 + 12, 28, Hm.frame);
    c.box(DX1 + 10, 24, DX1 + 11, 27, Hm.frame);
    c.box(DX1 + 8, 17, DX1 + 13, 24, Hm.frame);
    c.box(DX1 + 9, 18, DX1 + 12, 23, Hm.brass);
    // The stovepipe out of the trunk's shaded side, up to its cap.
    c.box(30, 84, 52, 88, Hm.pipe);
    c.box(48, 84, 52, 112, Hm.pipe);
    c.box(48, 84, 49.5, 112, Hm.pipeLit);
    c.box(30, 87, 48, 88, Hm.pipeLit);
    c.box(45, 112, 55, 114, Hm.pipe);
    c.poly([[45, 114], [55, 114], [50, 119]], Hm.pipe);
    // Bracket fungi up the lit side, the tree's own: he does not climb them.
    for (const [x, y, w] of [[-44, 12, 13], [-41, 26, 12], [-39, 40, 12], [-38, 54, 11], [-37, 68, 11]]) {
      c.poly([[x, y], [x + w, y], [x + w, y + 2], [x + 3, y + 3]], Hm.fungus);
      c.poly([[x + 1, y - 3], [x + w, y - 4.5], [x + w, y], [x, y]], Hm.fungusShade);
    }
    // The balcony on the lit side: a floor of planks on a brace, from its outer post across the trunk's face to past
    // the balcony door, so that he steps out of the door onto it. Its railing is drawn in front of him.
    const BX0 = BALCONY.x0, BX1 = BALCONY.x1, BY = BALCONY.y, BD = BALCONY.door;
    // A short bracket at the trunk's edge and a post at its outer end, so the cot can hang under it.
    c.poly([[-36, BY - 3], [-36, BY - 13], [-47, BY - 3]], Hm.woodShade);
    c.box(BX0, 0, BX0 + 2, BY - 3, Hm.wood);
    c.box(BX0 + 1, 0, BX0 + 2, BY - 3, Hm.woodShade);
    c.box(BX0 + 1, BY - 4, BX1 + 1, BY - 1, Hm.key);
    c.box(BX0, BY - 3, BX1, BY, Hm.woodShade);
    c.box(BX0, BY - 1, BX1, BY, Hm.woodLit);
    // The balcony door's frame; its leaf is a plate of its own (below).
    c.poly(arch(BD.x0, BD.x1, 16, 2).map(([x, y]) => [x, y + BY]), Hm.frame);
    // A small window over the pipe: dark glass by day.
    c.box(12, 95, 23, 106, Hm.pale);
    c.box(13.5, 96.5, 21.5, 104.5, Hm.glass);
  }

  // The root door's leaf: planks, a round pane and a brass knob, hung at its left jamb (the knob is at the right). Open,
  // it turns out toward you about the jamb, narrower frame by frame to a strip 3 wide, a tone darker turned from the
  // light, its free edge in the frame's dark, and the dark inside shows beside it. He walks in to the right, behind
  // the right jamb (routine.js, rootDoorWay). Frame 0 lies in the home's plate's grid, so shut it draws the pixels the
  // leaf's plate drew.
  const DOOR_FRAMES = 6;
  t.flipbook("door", "home", 30, 34, DOOR_FRAMES, (k, f) => {
    const c = canvas(f, 23, 33, 30, 34), DX0 = ROOT_DOOR.x0, DX1 = ROOT_DOOR.x1, spring = ROOT_DOOR.spring;
    const shape = arch(DX0, DX1, spring, 0);
    if (k === 0) {
      c.poly(shape, Hm.door);
      for (let x = DX0 + 5; x < DX1; x += 5) c.box(x, 0, x + 1, spring + 6, Hm.doorDark);
      c.box(DX0, 0, DX1, 1, Hm.doorDark);
      c.ellipse((DX0 + DX1) / 2, spring + 2, 4, 4, Hm.frame);
      c.ellipse((DX0 + DX1) / 2, spring + 2, 2.8, 2.8, Hm.glass);
      c.ellipse(DX1 - 4, 11, 1.6, 1.6, Hm.brass);
      return;
    }
    swungLeaf(c, shape, DX0, DX1, k / (DOOR_FRAMES - 1), Hm);
  }, {fps: 24});
  // The balcony door's shut leaf, dark, with its pane of dark glass: a plate under the lights (above).
  const balconyLeaf = stand(t, "balconyLeaf", "home", 26, 32, 31, 31);
  {
    const c = balconyLeaf.c, BD = BALCONY.door;
    c.poly(arch(BD.x0, BD.x1, 16, 0), Hm.doorDark);
    c.box(-24, 11, -14, 22, Hm.frame);
    c.box(-23, 12, -15, 21, Hm.glass);
  }
  // The balcony door swinging, hung at its left jamb as the root door is: nothing shut, so the plate shows.
  // A frame more than the root door's, so check's M5 does not read the two as loops of one length side by side.
  const BALCONY_FRAMES = DOOR_FRAMES + 1;
  t.flipbook("balconyDoor", "home", 26, 32, BALCONY_FRAMES, (k, f) => {
    if (k === 0) return;
    const c = canvas(f, 31, 31, 26, 32), BD = BALCONY.door;
    swungLeaf(c, arch(BD.x0, BD.x1, 16, 0), BD.x0, BD.x1, k / (BALCONY_FRAMES - 1), Hm);
  }, {fps: 24});

  // The root door as it swings for the wood he carries in (routine.js, the edge from `woodStep`): the root door's own
  // swing, drawn over its leaf, which stays shut in `door` underneath. Nothing shut, so the root door shows; from frame 1
  // on its dark inside and the turned leaf cover the whole opening. Two frames more than the root door's and one more
  // than the balcony door's, so check's M5 does not read any two of them as loops of one length.
  const WOOD_DOOR_FRAMES = BALCONY_FRAMES + 1;
  t.flipbook("woodDoor", "home", 30, 34, WOOD_DOOR_FRAMES, (k, f) => {
    if (k === 0) return;
    const c = canvas(f, 23, 33, 30, 34), DX0 = ROOT_DOOR.x0, DX1 = ROOT_DOOR.x1;
    swungLeaf(c, arch(DX0, DX1, ROOT_DOOR.spring, 0), DX0, DX1, k / (WOOD_DOOR_FRAMES - 1), Hm);
  }, {fps: 24});

  // The glass behind the round window: dark by day, and while the window is lit the engine's light takes its place.
  const glass = stand(t, "glass", "home", 18, 18, 0, 18);
  glass.c.box(0, 0, 18, 18, Hm.glass);
  glass.c.poly([[2, 3], [7, 3], [14, 16], [9, 16]], Hm.glassLit);

  return {
    glass: glass.item("glass", HOME.x + WIN.x - 9, HOME.foot + WIN.y - 9, {when: ["not-lit"]}),
    home: trunk.item("home", HOME.x, HOME.foot),
    things: things.item("things", HOME.x, HOME.foot),
    door: {id: "door", sprite: "door", anchor: {x: Math.round(-HOME.x + 23), y: HOME.foot + 33, fromRight: true}, door: "door"},
    woodDoor: {id: "woodDoor", sprite: "woodDoor", anchor: {x: Math.round(-HOME.x + 23), y: HOME.foot + 33, fromRight: true}, door: "woodStep"},
    balconyLeaf: balconyLeaf.item("balconyLeaf", HOME.x, HOME.foot + BALCONY.y),
    balconyDoor: {id: "balconyDoor", sprite: "balconyDoor", anchor: {x: Math.round(-HOME.x + 31), y: HOME.foot + BALCONY.y + 31, fromRight: true}, door: "balcony"},
    c: things.c,
  };
}

// A door's arch over [x0, x1], its sides plumb from the foot (y 0) to `sp` and its head a half ellipse up to the root
// door's height; `grow` widens it all round, for its frame.
function arch(x0, x1, sp, grow) {
  const pts = [[x0 - grow, 0], [x0 - grow, sp]];
  const mid = (x0 + x1) / 2, rad = (x1 - x0) / 2 + grow;
  for (let k = 1; k < 12; k++) {
    const a = Math.PI * (1 - k / 12);
    pts.push([mid + rad * Math.cos(a), sp + (ROOT_DOOR.h - ROOT_DOOR.spring + grow) * Math.sin(a)]);
  }
  pts.push([x1 + grow, sp], [x1 + grow, 0]);
  return pts;
}

// A door's leaf swung `open` (0 shut, 1 wide) about its left jamb x0: the dark inside, in the panes' dark glass, over
// the whole opening `shape`, and the leaf, narrower as it turns out toward you, down to a strip 3 wide, a tone darker,
// its free edge in the frame's dark. Whole columns, so the leaf's edge is plumb and crisp.
function swungLeaf(c, shape, x0, x1, open, Hm) {
  const w = Math.max(3, Math.round((x1 - x0) * Math.cos(open * Math.PI / 2)));
  c.poly(shape, Hm.glass);
  const leaf = clipBand(shape, 0, x0, x0 + w);
  if (leaf) c.poly(leaf, Hm.doorDark);
  const edge = clipBand(shape, 0, x0 + w - 1, x0 + w);
  if (edge) c.poly(edge, Hm.frame);
}

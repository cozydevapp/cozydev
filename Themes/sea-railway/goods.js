// The goods on the deck: ten things waiting for the train, one for each tenth of the agent's context, and the script
// `load` that has him set each one down.
//
// They stand on the deck's back rows under the name board, from the lamp's side of it (x -182) to the boardwalk's
// foot (-150), behind the row he walks on (PL.walk, -58), so that he passes in front of them and stands left of
// them when he sets one down (`goods`, his box -207..-184). The deck is only five rows deep there, so the things
// stand on three rows and overlap a little, the far ones showing over the near ones:
//   - row -54, between the name board's posts: the crate, the suitcase lying on its lid and the parcel on the
//     suitcase, so that the pile's top rises as the context fills, up to the board's lower edge;
//   - row -55: the churns (left), the barrel (right, in front of the right post) and the plant on its lid;
//   - row -57: the sack, the basket of apples and the bicycle, low, in front, the bicycle's bar on the board's lower
//     left corner.
// Each thing's x0..x1 and its feet's row y0 and top y1 are its own box (with its key, a row under and a column right
// of it). A thing drawn later but farther than one already there is drawn under it: every plate draws all its things
// far to near, cut to its own box.

const GOODS = (() => {
  // A box in the scene's coordinates, x from the right edge (negative), y up from the horizon, y1 exclusive.
  const thing = (name, x0, x1, y0, h, depth, draw) => ({name, x0, x1, y0, y1: y0 + h, depth, draw});
  return [
    thing("churn", -182, -175, -55, 11, -55, (c, K, b) => churn(c, K, b)),
    thing("churn", -175, -168, -55, 10, -55, (c, K, b) => churn(c, K, b)),
    // Between the name board's posts, as far back as they stand.
    thing("crate", -167, -158, -54, 7, -54, (c, K, b) => crate(c, K, b)),
    thing("sack", -169, -163, -57, 6, -57, (c, K, b) => sack(c, K, b)),
    thing("basket", -164, -157, -57, 5, -57, (c, K, b) => basket(c, K, b)),
    thing("barrel", -157, -151, -55, 8, -55, (c, K, b) => barrel(c, K, b)),
    // The pile rises from here (judge 2): the suitcase lies on the crate's lid and the parcel on the suitcase, as far
    // back as the crate, up against the name board's lower edge and under its letters.
    thing("suitcase", -166, -158, -47, 5, -54, (c, K, b) => suitcase(c, K, b)),
    thing("parcel", -165, -160, -43, 3, -54, (c, K, b) => parcel(c, K, b)),
    // In front of the churns, its front wheel to the right, as he leads it in and leans it (judge 1, round 1), its
    // handlebar under the name board's lower edge, just right of its left post.
    thing("bicycle", -182, -168, -57, 13, -57, (c, K, b) => bicycle(mirror(c, b.x0 + b.x1), K, b)),
    // On the barrel's lid, as near as the barrel.
    thing("plant", -157, -151, -47, 7, -55, (c, K, b) => plant(c, K, b)),
  ];
})();

function goodsInks(t) {
  const v = 0.78, h = 0.02;
  return inkSet(t, sky, "goods", [
    ["key", keyInk(v)],
    ["churn", ink([0.62, 0.66, 0.72], v, h)], ["churnLit", ink([0.86, 0.88, 0.90], v, h)], ["churnShade", ink([0.36, 0.38, 0.50], v, h)],
    ["wood", ink([0.80, 0.66, 0.44], v, h)], ["woodLit", ink([0.92, 0.82, 0.60], v, h)], ["woodDark", ink([0.56, 0.42, 0.32], v, h)],
    ["sack", ink([0.64, 0.64, 0.56], v, h)], ["sackLit", ink([0.80, 0.80, 0.70], v, h)], ["sackShade", ink([0.42, 0.42, 0.40], v, h)],
    ["wicker", ink([0.78, 0.60, 0.36], v, h)], ["wickerDark", ink([0.52, 0.38, 0.26], v, h)],
    ["apple", ink([0.86, 0.22, 0.18], v, h)], ["appleLit", ink([0.98, 0.52, 0.36], v, h)],
    ["stave", ink([0.58, 0.40, 0.28], v, h)], ["staveLit", ink([0.76, 0.56, 0.38], v, h)], ["staveDark", ink([0.36, 0.25, 0.22], v, h)],
    ["iron", ink([0.18, 0.19, 0.25], v, h)],
    ["case", ink([0.48, 0.30, 0.42], v, h)], ["caseLit", ink([0.66, 0.44, 0.56], v, h)], ["caseDark", ink([0.30, 0.18, 0.28], v, h)],
    ["brass", brassInk],
    ["paper", ink([0.66, 0.48, 0.34], v, h)], ["paperShade", ink([0.48, 0.34, 0.27], v, h)], ["string", ink([0.95, 0.92, 0.82], v, h)],
    ["frame", ink([0.80, 0.18, 0.16], v, h)], ["frameLit", ink([0.96, 0.42, 0.32], v, h)],
    ["pot", ink([0.80, 0.42, 0.28], v, h)], ["potShade", ink([0.56, 0.28, 0.22], v, h)],
    ["leaf", warm(ink([0.30, 0.56, 0.28], v, h), 0.5)], ["leafLit", warm(ink([0.58, 0.76, 0.34], v, h), 0.5)],
  ]);
}

// ---- the ten drawings, each in its box b ({x0, x1, y0, y1}); a key a column right and a row under ----

// A milk churn: a body lit to the left with a band round it, shoulders, a neck and a lid. The churns that stood by
// the shelter in the sketch, moved here (judge 1).
function churn(c, K, {x0, x1, y0, y1}) {
  const top = y1 - 2;
  c.box(x0 + 1, y0 - 1, x1 + 1, top - 1, K.key);
  c.box(x0 + 3, top - 1, x1 - 1, y1 - 1, K.key);
  c.box(x0, y0, x1, top - 1, K.churn);
  c.box(x0, y0, x0 + 2, top - 1, K.churnLit);
  c.box(x1 - 2, y0, x1, top - 1, K.churnShade);
  c.box(x0, y0 + 3, x1, y0 + 4, K.churnShade);
  c.box(x0 + 1, top - 1, x1 - 1, top, K.churnShade);
  c.box(x0 + 2, top, x1 - 2, y1 - 1, K.churn);
  c.box(x0 + 1, y1 - 1, x1 - 1, y1, K.churnLit);
}

// A wooden crate: three slats across with dark gaps between, a lit left corner post and a dark right one.
function crate(c, K, {x0, x1, y0, y1}) {
  c.box(x0 + 1, y0 - 1, x1 + 1, y1 - 1, K.key);
  c.box(x0, y0, x1, y1, K.wood);
  c.box(x0 + 1, y0 + 2, x1 - 1, y0 + 3, K.woodDark);
  c.box(x0 + 1, y0 + 4, x1 - 1, y0 + 5, K.woodDark);
  c.box(x0, y1 - 1, x1, y1, K.woodLit);
  c.box(x0, y0, x0 + 1, y1, K.woodLit);
  c.box(x1 - 1, y0, x1, y1 - 1, K.woodDark);
}

// A sack of grey sacking, tied at the neck: a round body narrowing to a tuft, cooler than the crate's wood.
function sack(c, K, {x0, x1, y0, y1}) {
  c.box(x0 + 1, y0 - 1, x1 + 1, y1 - 2, K.key);
  c.box(x0, y0, x1, y1 - 3, K.sack);
  c.box(x0 + 1, y1 - 3, x1 - 1, y1 - 2, K.sack);
  c.box(x0, y0 + 1, x0 + 2, y1 - 3, K.sackLit);
  c.box(x1 - 1, y0, x1, y1 - 3, K.sackShade);
  c.box(x0 + 2, y1 - 2, x1 - 2, y1 - 1, K.sackShade);
  c.box(x0 + 1, y1 - 1, x0 + 3, y1, K.sack);
  c.box(x1 - 3, y1 - 1, x1 - 2, y1, K.sackLit);
}

// A basket of apples: a wicker band heaped with red apples.
function basket(c, K, {x0, x1, y0, y1}) {
  c.box(x0 + 1, y0 - 1, x1 + 1, y1 - 2, K.key);
  c.box(x0, y0, x1, y1 - 2, K.wicker);
  for (let x = x0 + 1; x < x1; x += 2) c.box(x, y0, x + 1, y1 - 2, K.wickerDark);
  c.box(x0, y1 - 3, x1, y1 - 2, K.wicker);
  c.box(x0 + 1, y1 - 2, x1 - 1, y1 - 1, K.apple);
  c.box(x0 + 2, y1 - 1, x1 - 2, y1, K.apple);
  for (const dx of [1, 4]) c.box(x0 + dx, y1 - 2, x0 + dx + 1, y1 - 1, K.appleLit);
  c.box(x0 + 3, y1 - 1, x0 + 4, y1, K.appleLit);
}

// A barrel: staves lit to the left, two iron hoops, its ends a column narrower than its belly.
function barrel(c, K, {x0, x1, y0, y1}) {
  c.box(x0 + 1, y0 - 1, x1 + 1, y1 - 1, K.key);
  c.box(x0 + 1, y0, x1 - 1, y1, K.stave);
  c.box(x0, y0 + 1, x1, y1 - 1, K.stave);
  c.box(x0, y0 + 1, x0 + 1, y1 - 1, K.staveLit);
  c.box(x0 + 1, y0, x0 + 2, y1, K.staveLit);
  c.box(x1 - 1, y0 + 1, x1, y1 - 1, K.staveDark);
  c.box(x0 + 3, y0, x0 + 4, y1, K.staveDark);
  for (const y of [y0 + 1, y1 - 2]) c.box(x0, y, x1, y + 1, K.iron);
  c.box(x0 + 1, y1 - 1, x1 - 1, y1, K.staveLit);
}

// A suitcase lying on its side: a body with a darker rim, brass clasps and a handle on top.
function suitcase(c, K, {x0, x1, y0, y1}) {
  const top = y1 - 1;
  c.box(x0 + 1, y0 - 1, x1 + 1, top - 1, K.key);
  c.box(x0, y0, x1, top, K.case);
  c.box(x0, top - 1, x1, top, K.caseLit);
  c.box(x0, y0 + 1, x1, y0 + 2, K.caseDark);
  c.box(x1 - 1, y0, x1, top - 1, K.caseDark);
  for (const dx of [1, x1 - x0 - 3]) c.box(x0 + dx, y0 + 2, x0 + dx + 1, y0 + 3, K.brass);
  c.box(x0 + 3, top, x1 - 3, y1, K.caseDark);
}

// A parcel in brown paper, tied with a pale string both ways.
function parcel(c, K, {x0, x1, y0, y1}) {
  c.box(x0 + 1, y0 - 1, x1 + 1, y1 - 1, K.key);
  c.box(x0, y0, x1, y1, K.paper);
  c.box(x1 - 1, y0, x1, y1, K.paperShade);
  c.box(x0, y0 + 1, x1, y0 + 2, K.string);
  c.box(x0 + 2, y0, x0 + 3, y1, K.string);
}

// A bicycle seen from the side, its front wheel to the left, leaning with its handlebar on the name board's lower
// left corner: two open wheels (rings, so what stands behind shows through), a red frame, a saddle, and the stem up
// to the bar.
function bicycle(c, K, {x0, x1, y0, y1}) {
  const ring = [[2, 0], [3, 0], [1, 1], [4, 1], [0, 2], [5, 2], [0, 3], [5, 3], [1, 4], [4, 4], [2, 5], [3, 5]];
  for (const wx of [x0, x1 - 6]) for (const [dx, dy] of ring) c.box(wx + dx, y0 + dy, wx + dx + 1, y0 + dy + 1, K.iron);
  const front = x0 + 3, rear = x1 - 3, hub = y0 + 2, crank = x1 - 7, top = y0 + 7;
  // The chain stay from the rear hub to the crank, the seat tube up from it, the down tube to the head, the top tube.
  c.box(crank, hub, rear + 1, hub + 1, K.frame);
  c.box(crank, hub, crank + 1, top + 1, K.frame);
  c.poly([[crank, hub], [crank + 1, hub + 1], [front + 2, top + 1], [front + 1, top]], K.frame);
  c.box(front + 1, top, crank + 1, top + 1, K.frameLit);
  // The fork and head up from the front hub, the saddle over the seat tube, the stem and the bar.
  c.box(front, hub, front + 1, top + 2, K.frame);
  c.box(crank - 1, top + 1, crank + 2, top + 2, K.iron);
  c.box(front, top + 2, front + 1, y1 - 1, K.iron);
  c.box(front - 2, y1 - 1, front + 2, y1, K.iron);
  c.box(front, hub, front + 1, hub + 1, K.iron);
  c.box(rear, hub, rear + 1, hub + 1, K.iron);
}

// A plant in a clay pot on the barrel's lid: the pot, and leaves in a tuft over it.
function plant(c, K, {x0, x1, y0, y1}) {
  const p0 = x0 + 1, p1 = x1 - 1;
  c.box(p0 + 1, y0 - 1, p1 + 1, y0 + 2, K.key);
  c.box(p0 + 1, y0, p1 - 1, y0 + 2, K.pot);
  c.box(p0, y0 + 2, p1, y0 + 3, K.pot);
  c.box(p1 - 2, y0, p1 - 1, y0 + 2, K.potShade);
  c.box(x0 + 1, y0 + 3, x1 - 1, y0 + 5, K.leaf);
  c.box(x0, y0 + 4, x0 + 2, y0 + 5, K.leaf);
  c.box(x1 - 2, y0 + 3, x1, y0 + 4, K.leaf);
  c.box(x0 + 2, y0 + 5, x1 - 2, y1, K.leaf);
  c.box(x0 + 1, y0 + 4, x0 + 3, y0 + 5, K.leafLit);
  c.box(x0 + 2, y0 + 6, x0 + 3, y1, K.leafLit);
  c.box(x1 - 3, y0 + 5, x1 - 2, y0 + 6, K.leafLit);
}

// The box a thing draws in, its key included.
const goodsBox = (g) => ({x0: g.x0, y0: g.y0 - 1, x1: g.x1 + 1, y1: g.y1});

// The things 0..n-1 that reach into the box `into`, drawn far to near (at one depth in their order, so the parcel
// and the plant come after what they stand on), cut to that box.
function drawGoods(c, K, n, into) {
  const meets = (b) => b.x0 < into.x1 && b.x1 > into.x0 && b.y0 < into.y1 && b.y1 > into.y0;
  const order = GOODS.slice(0, n).map((g, i) => ({g, i})).filter(({g}) => meets(goodsBox(g)))
    .sort((a, b) => b.g.depth - a.g.depth || a.i - b.i);
  for (const {g} of order) g.draw(c, K, g);
}

// ---- the plates on what is laid out, and the script `load` ----
// For each L of 1..10: with L things laid out (`laid:L`, what his trips have set down) the deck has the things 1..L,
// one plate over the whole ground, so that no thing stands there before he has set it down.
function goods(ctx) {
  const {t, area} = ctx;
  const K = goodsInks(t);
  const all = GOODS.map(goodsBox).reduce((a, b) => ({
    x0: Math.min(a.x0, b.x0), y0: Math.min(a.y0, b.y0), x1: Math.max(a.x1, b.x1), y1: Math.max(a.y1, b.y1),
  }));
  const items = [], piles = [];
  for (let n = 1; n <= GOODS.length; n++) {
    const pile = area("goods" + n, "goods", all.x0, all.y0, all.x1, all.y1);
    drawGoods(pile.c, K, n, all);
    items.push(pile.item({when: ["laid:" + n]}));
    if (n < GOODS.length) piles.push(...goodsPile(pile, n));
  }
  items.push(...piles);

  // The load, a trip for each fresh tenth, which waits until he is free (`waits`): he walks to the house's door, goes
  // in and comes out again with the thing, carries it down to the goods' spot and stands a moment with it, sets it
  // down reaching toward the pile in LOAD_POSE, and steps back a little to look at the pile (`pileView`, where the thing
  // he set down stands clear of him). The engine counts the thing laid out as the
  // first step that shows anything begins, so the set-down step shows the piles (drawn by what is laid out, they need
  // no showing; the step's show is what lays the thing out). He sets it down at `setDown` (routine.js), where the thing
  // in his hands stands within 3 points of where it then stands on the deck. The carrying steps name no pose, so that
  // he walks, turns and stands in the pose the thing is held in; the thing he carries is chosen by what is laid out as
  // the step begins, and shows from when he was inside the door. Each thing has its own set-down place
  // (`setDownPlaces`), and the steps that name `carried` go to the one of the thing this trip carries.
  const PILES = GOODS.map((g, i) => "goods" + (i + 1));
  const CARRIED = carriedGoods(t, K);
  t.script("load", [
    {seconds: 0.4, place: "door", pose: "stand", facingRight: false},
    {seconds: 0.4, place: "doorstep", facingRight: true, carry: CARRIED},
    {seconds: 0.6, place: "carried", facingRight: true, carry: CARRIED},
    {seconds: 0.5, place: "carried", pose: LOAD_POSE, facingRight: true, show: PILES},
    {seconds: 1.2, place: "pileView", pose: "look", facingRight: true},
  ], {starts: "tenth", waits: true});
  return items;
}

// The things he carries out of the house, each drawn as on the deck by its own drawing and inks, on a plate of its own
// box (its key included) that no layer draws, as it stands on the deck (the bicycle's front wheel to the right). He
// carries thing laid + 1. All but the bicycle he holds in his arms at his front side by its far edge, over his body's
// edge (round 2, the churn as the owner saw it), the grip on the box's last column; the bicycle he leads by the stem's
// top (judge 1, round 1). Each grip's row lays the thing's lowest row where it stands on the deck, held at his stand's
// hand, so that it lands where his hands held it; a thing that stands lower than his hands reach (the sack, the basket)
// he holds by its top row and it is set down a row or two lower, and one that stands on the pile (the suitcase, the
// parcel, the plant) by its lowest row and it is set up onto the pile (3, 7 and 3 rows).
const HOLD_HAND = {arms: [25, 14], led: [22, 10]};   // ManHold.hand and ManLead.hand standing, x from his left edge
const CARRY_IDS = ["carryChurn", "carryChurn2", "carryCrate", "carrySack", "carryBasket", "carryBarrel", "carrySuitcase",
  "carryParcel", "carryBicycle", "carryPlant"];
function carryGrip(g, held) {
  if (held === "led") return [10, 1];
  const b = goodsBox(g), H = b.y1 - b.y0;
  const row = (b.y0 - 22 - PL.walk + HOLD_HAND.arms[1]) + H;
  return [b.x1 - b.x0 - 1, Math.max(0, Math.min(H - 1, row))];
}
const carryHeld = (g) => g.name === "bicycle" ? "led" : "arms";

// Where he stands to set each thing down, his left edge from the right edge on the deck's walk row: where the thing in
// his hands, laid at his hand less its grip, stands in its own box on the deck. Things whose spots fall on one pixel
// share a place (the crate and the suitcase, the barrel and the plant). In order from the left, so that routine.js lays
// the walk row's ways through them: [name, x, the things' indexes].
function setDownPlaces() {
  const spots = [];
  GOODS.forEach((g, i) => {
    const held = carryHeld(g), [gx] = carryGrip(g, held);
    const x = -(goodsBox(g).x0 - HOLD_HAND[held][0] + gx);
    const same = spots.find((p) => p[1] === x);
    if (same) same[2].push(i);
    else spots.push(["setDown" + g.name[0].toUpperCase() + g.name.slice(1) + (GOODS.slice(0, i).some((o) => o.name === g.name) ? "2" : ""), x, [i]]);
  });
  return spots.sort((a, b) => b[1] - a[1]);
}

function carriedGoods(t, K) {
  const placeOf = [];
  for (const [placeName, , things] of setDownPlaces()) for (const i of things) placeOf[i] = placeName;
  return GOODS.map((g, i) => {
    const id = CARRY_IDS[i], held = carryHeld(g), [x, y] = carryGrip(g, held), b = goodsBox(g);
    const s = stand(t, id, "goods", b.x1 - b.x0, b.y1 - b.y0, -b.x0, b.y1);
    g.draw(s.c, K, g);
    t.carried(id, {plate: id, held, grip: {x, y}, when: ["laid:" + i], setDown: placeOf[i]});
    return id;
  });
}

// A canvas drawing through `c` mirrored about the plumb line x = sum / 2.
function mirror(c, sum) {
  return {
    box: (x0, y0, x1, y1, ink, sc) => c.box(sum - x1, y0, sum - x0, y1, ink, sc),
    poly: (pts, ink, sc) => c.poly(pts.map(([x, y]) => [sum - x, y]).reverse(), ink, sc),
  };
}

// The pile of the things 1..j as the compaction's train is loaded (`grill`): the plate `goods<j>` again, hidden until
// the script shows it, and drawn only while more than j things are laid out (the engine keeps them laid out while the
// grill is owed or runs), so that a step that shows it at a smaller pile draws nothing. A condition holds at most 8
// atoms, so "more than 8" is two items, one on each count.
function goodsPile(plate, j) {
  const pile = (id, when) => Object.assign(plate.item({when}), {id, hidden: true});
  if (j >= 8) return [9, 10].filter((n) => n > j).map((n, k) => pile(goodsPileId(j) + (k ? "x" : ""), ["laid:" + n]));
  return [pile(goodsPileId(j), Array.from({length: j + 1}, (_, n) => "not-laid:" + n))];
}
const goodsPileId = (j) => "goodsPile" + j;
const goodsPileIds = (j) => j < 1 || j >= GOODS.length ? [] : j === 8 ? [goodsPileId(8), goodsPileId(8) + "x"] : [goodsPileId(j)];

// Ruling (Task 12): he sets a thing down in `light`, whose front arm reaches low and forward toward the pile at his
// right, as if putting it on the deck — not `point` (the arm level at his shoulder, which reads as showing the pile,
// not setting a thing on it) — one word here, `load.pose`.
const LOAD_POSE = cozy.value("load.pose", "light");

// ---- the compaction: the train comes for the goods ----
// When the agent's context is compacted (the script `grill`) the train comes in from the right edge for the goods:
// the same three books as the timetable's train, as hidden items on a track of their own, `fetch`, that the script
// shows; a track's clock runs from the step that shows its item, so the train comes in as the step begins. It stands
// FETCH.stand seconds, about 8, and goes on to the left over the water, fading toward the text's edge, until its box
// is wholly left of where the fade is nought in every window up to 1920 wide (TRAIN.gone, sky.js) and wholly off
// the left edge of a window 640 wide, which has no strip and so no fade. The timetable's train is not drawn while a
// compaction's is up: its items carry `not-compacting`.
//
// Its way is the timetable's (trainWay, train.js): braking evenly in to the same stand, TRAIN.stop from the right edge,
// and gathering speed evenly out and on at 24 a second to TRAIN.gone; it comes in 2 s after the step that shows it
// and stands FETCH.stand seconds.
const FETCH = {seen: 2, stand: 8};
// The track's keys as [seconds, nose from the right edge, place], the seconds it stops and leaves, the second its tail
// is past the fade's nought in every window up to 1920 wide (`end`), and the second the script hides the train again
// (`hide`), half a second or more on. The places are made with the timetable's, when its way is laid.
let FETCH_WAY = null;
function fetchWay(t) {
  if (!FETCH_WAY) {
    const way = trainWay(t, FETCH.seen, FETCH.stand);
    FETCH_WAY = Object.assign(way, {hide: Math.ceil(way.end * 2) / 2 + 0.5});
  }
  return FETCH_WAY;
}

function fetchTrain(ctx) {
  const {t} = ctx, W = fetchWay(t);
  // A quarter of a tick late, as the timetable's, so that no pixel's turn falls on a tick.
  const keys = W.keys.map(([s, , place], i) => ({t: i === 0 ? 0 : s + 1 / 96, place}));
  keys.splice(1, 0, {t: 1 / 96, place: "train0"});
  keys.push({t: W.hide + 0.5, place: "trainGone"});
  // The way back to the first key, which nothing shows (the script hides the train first), wraps at no more than 24
  // a second; the speed rule counts it.
  t.track("fetch", Math.ceil(W.hide + 0.5 + (TRAIN.gone + 8) / 24 + 1), keys);

  // He goes to `wave`, where he waves to the timetable's train; the train comes in as he waves to it; a second after it has stopped he turns to the pile at his left and reaches toward it in LOAD_POSE, and the
  // things go one a step, newest first (judge 2: the pile must not blink out on one tick): the step of the k-th hides
  // it (the plate of the things 1..k, and the pile of k shown a step before) and
  // shows the pile of the things 1..k-1, which draws only if k or more were laid out; at fewer it hides and shows
  // nothing that is drawn, and he reaches on. Then he turns back to the train and stands while it stands, and
  // looks after it as it goes; when it is past the fade's nought in every window up to 1920 wide the train is
  // hidden again (a shown item's track loops, and the train would slide in again from the right), and he goes
  // on looking the way it went, the step the engine holds while the compaction lasts. What the script hid is put back when the
  // engine releases it; by then the tenths are nought, as an agent's are after a compaction, and nothing stands.
  const TRAIN_IDS = ["fetchMirror", "fetchB", "fetchA"];
  const loading = [];
  for (let k = GOODS.length; k >= 1; k--) {
    const hide = ["goods" + k, ...goodsPileIds(k)];
    loading.push({seconds: FETCH_LOAD.each, place: "wave", pose: LOAD_POSE, facingRight: false, hide, show: goodsPileIds(k - 1)});
  }
  const loaded = FETCH_LOAD.turn + loading.length * FETCH_LOAD.each;
  if (loaded >= FETCH.stand) throw new Error("the goods are loaded in " + loaded + " s, not inside the train's stand");
  t.script("grill", [
    {seconds: 0.5, place: "wave", pose: "stand", facingRight: true},
    {seconds: W.stop + FETCH_LOAD.turn, place: "wave", pose: "wave", facingRight: true, show: TRAIN_IDS},
    ...loading,
    {seconds: W.leave - W.stop - loaded, place: "wave", pose: "stand", facingRight: true},
    {seconds: W.hide - W.leave, place: "wave", pose: "look", facingRight: false},
    {seconds: 4, place: "wave", pose: "look", facingRight: false, hide: TRAIN_IDS},
  ]);

  const fade = TRAIN.fade;
  return [["fetchMirror", "trainMirror"], ["fetchB", "carB"], ["fetchA", "carA"]]
    .map(([id, sprite]) => ({id, sprite, track: "fetch", hidden: true, fade}));
}
// Ruling (judge 2, round 1): he turns to the pile a second into the train's stand, once it has plainly stopped, and the
// things go 0.6 s apart, a step for each of the ten whatever the tenths (a script cannot know them), 6 s in all, so
// that at seven tenths the first goes 1.8 s after he turns and the last 0.6 s before he turns back — a step only for
// the things there are (no condition on a step) — two numbers.
const FETCH_LOAD = {turn: 1, each: 0.6};

// Deepwood: the old forest stands in the window's right strip, as Lighthouse's tower does, and dissolves through a halftone
// into the mist toward the text. He lives in a giant spruce: a door between its roots, a round window, a balcony on its
// lit side. Trunks stand in ranks behind it, each rank paler and reaching further in under the text before it is gone.
// x counts from the window's RIGHT edge, negative leftward; y is up from the horizon row.
//
// generate lays the sixteen layers back to front and leaves each part its own file: sky.js (the sky and the inks),
// forest.js, home.js, things.js, night.js, routine.js, neighbours.js and wood.js. A part takes (t, ctx) and returns
// what the layers need of it.

const HORIZON = 0.30;
const FADE = {full: -246, gone: -480};
// The forest floor's edge toward the text: from the horizon down to the window's lower edge.
const EDGE = landEdge([-270, 6], [-410, -350], 26, 84, 0.42);
// The giant spruce's middle (x from the right edge) and the row its foot stands on (y from the horizon).
const HOME = {x: -122, foot: -36};

function generate(input) {
  const t = cozy.theme({name: "deepwood", title: "Deepwood", author: "cozydev", version: "0.1.0", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);

  // A place's anchor from the home's middle and foot: x counts to the right of the middle, y up from the foot.
  const at = (x, y) => ({x: Math.round(-(HOME.x + x)), y: HOME.foot + y, fromRight: true});
  const ctx = {sky, HOME, HORIZON, FADE, EDGE, at};

  skyParts(t, ctx);
  const forest = forestParts(t, ctx);
  const home = homeParts(t, ctx);
  const things = thingsParts(t, ctx, home);
  const night = nightParts(t, ctx);
  const routine = routineParts(t, ctx, things);
  const neighbours = neighbourParts(t, ctx);
  const wood = woodParts(t, ctx, things);

  // ---- the layers, back to front ----
  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS}});
  t.layer({name: "aurora", kind: "aurora", cadence: 2});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  // The moon stands in front of `back`, so the far trunks' halftone is never laid as dots over its disc, and behind
  // `land`: the night copies of the far trunks where they are whole, the two near spruces and the owl's three plates
  // over them (forest.js, cutCanvas).
  t.layer({name: "back", kind: "plates", cadence: 0, items: forest.items});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {origin: "glass", ray: false, lamp: {x: -9, y: -9, w: 18, h: 18}}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [...forest.night, ...forest.near, ...neighbours.items, home.glass, home.home, home.things, home.balconyLeaf, ...things.logs, ...things.block, things.pot, night.homeLight, night.stoveGlow, ...wood.land]});
  t.layer({name: "lights", kind: "lights", cadence: 2, params: night.lights});
  // The root door, the balcony door and the hatch, which swing as he goes through them, and the flies. Cadence 1, so the
  // doors can swing in it; it is redrawn only when a frame changes, so the flies cost the same as at 4. The owl's
  // blink and look about are in it too, and the squirrel on the neighbour's trunk. The root door's swing for the wood
  // he carries in lies over the root door's own leaf; the stove's smoke while the conversation compacts is in it too.
  t.layer({name: "props", kind: "sprites", cadence: 1, items: [home.door, home.woodDoor, home.balconyDoor, things.hatch, ...wood.props, ...night.props, ...neighbours.props]});
  // The stove is out while he sleeps in the cot, so no smoke rises then.
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "pipe", size: 9, strength: 0.7, when: ["not-asleep"]}});
  t.layer({name: "man", kind: "man", cadence: 1});
  // What stands in front of him: the rail and the cot's lip, books of one drawing, and what he holds, which follows
  // him and lies over him.
  t.layer({name: "front", kind: "sprites", cadence: 1, items: [things.rail, things.cot, ...wood.front]});
  // No sky events of cozydev's own (the kite, the balloon, the plane, the UFO and the rest): they are Lighthouse's, and a
  // theme has events of its own [the owner, 2026-11-18: "alla teman har sina egna unika events"].
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false, lands: routine.lands}});
  // The plates without screens that are mostly empty, cut to what they draw. The ranks, the ground, the rays, the
  // spruces and the home carry screens and keep their size.
  return cutToDrawn(t.doc(), ["flora", "homeLight", "rail", "cot"]);
}

// Cuts each named plate of a finished doc, or flipbook of one drawing, to the box its shapes draw in (with two pixels
// for their smooth edges), and moves its items' anchors by as much, so every pixel stays where it was and the layer's
// box, which the compositor covers every frame, is no larger than the drawing. Only a drawing without screens can be
// cut: a screen's dots are laid on the drawing's own grid, so moving its corner would move every dot under the shapes
// (a 45° screen of pitch 3 repeats at no whole-pixel step). A screened one is refused.
function cutToDrawn(doc, names) {
  for (const name of names) {
    const book = doc.sprites[name];
    const p = doc.plates[name] || book;
    if (!p) throw new Error("cutToDrawn: no plate or flipbook " + name);
    if (p === book && book.frames.length !== 1) throw new Error("cutToDrawn: flipbook " + name + " has more than one drawing");
    const shapes = p === book ? book.frames[0] : p.shapes;
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    const reach = (ax, ay, bx, by) => { x0 = Math.min(x0, ax); y0 = Math.min(y0, ay); x1 = Math.max(x1, bx); y1 = Math.max(y1, by); };
    for (const s of shapes) {
      if (s.screen) throw new Error("cutToDrawn: " + name + " has a screen and cannot be moved");
      if (s.kind === "poly") for (const [x, y] of s.points) reach(x, y, x, y);
      else if (s.kind === "box") reach(s.x, s.y, s.x + s.w, s.y + s.h);
      else if (s.kind === "ellipse") reach(s.cx - s.rx, s.cy - s.ry, s.cx + s.rx, s.cy + s.ry);
      else if (s.kind === "line") {
        const m = s.width / 2;
        reach(Math.min(s.x0, s.x1) - m, Math.min(s.y0, s.y1) - m, Math.max(s.x0, s.x1) + m, Math.max(s.y0, s.y1) + m);
      } else throw new Error("cutToDrawn: " + name + " has a " + s.kind + " it cannot measure");
    }
    const dx = Math.max(0, Math.floor(x0) - 2), dy = Math.max(0, Math.floor(y0) - 2);
    const w = Math.min(p.width, Math.ceil(x1) + 2) - dx, h = Math.min(p.height, Math.ceil(y1) + 2) - dy;
    for (const s of shapes) {
      if (s.kind === "poly") s.points = s.points.map(([x, y]) => [x - dx, y - dy]);
      else if (s.kind === "box") { s.x -= dx; s.y -= dy; }
      else if (s.kind === "ellipse") { s.cx -= dx; s.cy -= dy; }
      else { s.x0 -= dx; s.x1 -= dx; s.y0 -= dy; s.y1 -= dy; }
    }
    p.width = w;
    p.height = h;
    // An anchor counts from the right edge to the plate's left edge, and up from the horizon to its top.
    for (const layer of doc.layers) {
      for (const it of layer.items || []) {
        if (it.plate !== name && it.sprite !== name) continue;
        it.anchor.x += it.anchor.fromRight ? -dx : dx;
        it.anchor.y -= dy;
      }
    }
  }
  return doc;
}

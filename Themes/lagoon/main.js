// Lagoon: a sand spit in a tropical lagoon, seen from the near beach, low, close to the water's level. The spit comes
// in from the window's right edge and ends in a point under the text's right end. On it, from the right: his hut on
// low stilts under a palm-leaf roof, a hammock between the hut's corner post and a palm, the palm leaning out over the
// water with a paper lantern hung from a bamboo arm on its trunk, and two rounded granite boulders at the spit's tip.
// Beyond the spit lies the engine's sea; this side of it the lagoon's shallow water and the beach one stands on are
// the theme's own plates. Far off, under the text, a pale island. When Claude asks, he takes a khom loi from the
// basket at the palm's foot, lights it and lets it go.
//
// generate: the drawings, his day, and the layers back to front.

function generate(input) {
  const t = cozy.theme({name: "lagoon", title: "Lagoon", author: "cozydev", version: "0.1.0", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  // A plate over a box of the scene, drawn in the scene's own coordinates.
  const patch = (name, palette, x0, y0, x1, y1) => {
    const W = Math.round(x1 - x0), H = Math.round(y1 - y0);
    const p = t.plate(name, palette, W, H);
    return {c: canvas(p, -x0, y1, W, H), p, item: (more) => Object.assign({id: name, plate: name, anchor: {x: Math.round(-x0), y: Math.round(y1), fromRight: true}}, more || {})};
  };
  // A flipbook over a box of the scene, each frame drawn in the scene's own coordinates.
  const book = (name, palette, x0, y0, x1, y1, frames, draw, opts) => {
    const W = Math.round(x1 - x0), H = Math.round(y1 - y0);
    return flip(t, name, palette, W, H, -x0, y1, frames, draw, opts || {fps: 6}).item(name, 0, 0);
  };
  const ctx = {t, sky, patch, book, I: lagoonInks(t)};

  const lagoon = drawLagoon(ctx);
  const spit = drawSpit(ctx);
  const palm = drawPalm(ctx);
  const hut = drawHut(ctx);
  const night = drawNight(ctx);
  const hammock = drawHammock(ctx);
  const lanternItems = lanterns(ctx);
  const castle = drawCastle(ctx);
  const creatures = life(ctx);
  routine(t);

  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS, saturation: SAT}});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  t.layer({name: "sea", kind: "sea", cadence: 1});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [...lagoon.back, ...spit, palm.trunk]});
  // The beam layer holds the alarm's three colours and draws nothing: the lanterns are the light.
  t.layer({name: "beam", kind: "beam", cadence: 1, params: {ray: false}});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [
    palm.paper, palm.lit, palm.lantern, hut.hut, night.paneLit, hut.roof, hut.things, hut.bench, hammock.sunk, hammock.restSunk,
    hammock.sit, hammock.knots, palm.basket, palm.stock, ...castle.castle, castle.bucketRest,
  ]});
  t.layer({name: "sway", kind: "sprites", cadence: 4, items: [...palm.crown, ...lagoon.sway]});
  t.layer({name: "glow", kind: "lights", cadence: 2, params: {fade: 4, lights: night.glow}});
  // The alarm's own lights come whole on the tick a lantern is lit, and hand over whole from book to book as the
  // lantern changes hands: no fade, which would let each one come up again from nothing at every hand-over.
  t.layer({name: "lights", kind: "lights", cadence: 1, params: {fade: 0, lights: night.lights}});
  // The hammock swings in life, not sway: its book's own 6 a second shows the same drawings at cadence 1 as at 4, and
  // at cadence 1 it goes on the very tick the sunk one in `land` comes as he lies down in it. The hut's door swings
  // here too, at cadence 1 as he goes through it, and the creatures that come by now and then.
  t.layer({name: "life", kind: "sprites", cadence: 1, items: [hammock.hammock, ...hut.doors, ...lanternItems, ...castle.tip, ...castle.wave, creatures.crab, creatures.turtle, creatures.shoal]});
  t.layer({name: "man", kind: "man", cadence: 1});
  // Over him only the hammock's near edge, while he sits or lies in it.
  t.layer({name: "front", kind: "plates", cadence: 0, items: [hammock.lip, hammock.restLip, hammock.sitLip]});
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false, falls: "rain", lands: rainLands()}});
  return t.doc();
}

// Where the rain lands hard (the spec, "Vädret"): the thatch's ridge roll, its two hips down to the eave's corners and
// the eave's edge (hut.js: the roof from X0R -7 to X1R 85 at the eave, IN 25 in at the ridge, the roll from 15 to 63
// with its top 3 over the ridge); the lower tread before the door, which stands out from under the eave (the deck
// boards themselves lie under it, dry, and he sits beside them in the rain); and the boulders' crowns, the great one's
// in two lines over its top and the small one's in one (spit.js, BOULDERS). A line's ends are scene pixels from the
// right edge (negative leftward) and up from the horizon; an anchor counts the other way, to the pixel's left edge.
// None lies left of the text's edge: the small boulder's crown reaches 231 from the right edge.
function rainLands() {
  const at = (x, y) => ({x: -Math.round(x), y: Math.round(y), fromRight: true});
  const line = (x0, y0, x1, y1) => ({from: at(x0, y0), to: at(x1 - 1, y1)});
  const X = HUT.x, EAVE = GROUND + HUT.eave + 1, RIDGE = GROUND + HUT.ridge + 3;
  const crown = (b, k0, k1) => {
    const [xa, ya] = boulderPoint(b, k0), [xb, yb] = boulderPoint(b, k1);
    // From the pixel holding the one point to the pixel holding the other, both kept, so that the great boulder's two
    // lines meet on the pixel of its top.
    return line(Math.floor(xa), Math.floor(ya), Math.ceil(xb), Math.floor(yb));
  };
  const [great, small] = BOULDERS;
  return [
    line(X + 15, RIDGE, X + 64, RIDGE),
    line(X - 7, EAVE, X + 18, GROUND + HUT.ridge),
    line(X + 60, GROUND + HUT.ridge, X + 85, EAVE),
    line(X - 6, EAVE, X + 84, EAVE),
    line(X + DOOR.x0 - 4, GROUND + 1, X + DOOR.x1 + 4, GROUND + 1),
    crown(great, 13, 7),
    crown(great, 19, 13),
    crown(small, 15, 9),
  ];
}

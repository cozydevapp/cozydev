// Sea Railway: a whitewashed house alone on a grass islet in a shallow, mirror-still sea, and before it a low railway
// halt standing in the water: a deck on piles, a shelter, a name board and a lamp on a post. One stands out in the
// sea at a man's height: the horizon is low and the sky, with a great cumulus behind the islet, is most of the
// window. The water is the engine's sea under the horizon and, below it, the sky's own gradient, which this theme's
// stops turn back toward the sky's upper hue at the window's foot, so that it reads as a mirror. A train of two cars
// comes in over the water from the right edge now and then, stands at the deck and backs out again.
//
// generate: the drawings, his day, and the layers back to front.

function generate(input) {
  const t = cozy.theme({name: "sea-railway", title: "Sea Railway", author: "cozydev", version: "0.1.0", license: "MIT", horizon: HORIZON, unit: 16.5});
  t.rim([[-10, 0], [-6, 0.4], [0, 0.65], [15, 0.9]]);
  // A plate over the box x0..x1, y0..y1 of the scene, drawn in the scene's own coordinates.
  const area = (name, palette, x0, y0, x1, y1) => {
    const s = stand(t, name, palette, Math.round(x1 - x0), Math.round(y1 - y0), -x0, y1);
    return {c: s.c, p: s.p, item: (more) => s.item(name, 0, 0, more)};
  };
  const ctx = {t, area, P: havsInks(t)};

  const clouds = drawClouds(ctx);
  const mirrors = drawMirrors(ctx);
  const islet = drawIslet(ctx);
  const house = drawHouse(ctx);
  const night = drawNight(ctx);
  const garden = drawGarden(ctx);
  const halt = drawHalt(ctx);
  const lamp = drawLamp(ctx);
  const mast = drawWindsock(ctx);
  const track = drawTrack(ctx);
  const fore = drawFore(ctx);

  const fish = fishing(ctx);
  const load = goods(ctx);
  routine(t);

  t.layer({name: "sky", kind: "sky", cadence: 240, params: {stops: SKY_STOPS, saturation: SAT}});
  t.layer({name: "stars", kind: "stars", cadence: 1});
  t.layer({name: "sun", kind: "sun", cadence: 240});
  t.layer({name: "clouds", kind: "clouds", cadence: 1});
  t.layer({name: "moon", kind: "moon", cadence: 240});
  // The sea without the lamp's glitter: the engine lays a lit place's column over its strip at the horizon, behind the
  // deck, where no mirror of a lamp standing on the deck can fall (judge 1, round 1). The lamp's mirror, if it gets one,
  // belongs under the deck with the house's and the tree's.
  t.layer({name: "sea", kind: "sea", cadence: 1});
  t.layer({name: "back", kind: "plates", cadence: 0, items: [...clouds, ...mirrors, ...islet, ...house, ...night.items, ...garden]});
  t.layer({name: "beam", kind: "beam", cadence: 1, params: lamp.L.beam});
  t.layer({name: "land", kind: "plates", cadence: 0, items: [lamp.L.glassItem, ...track, ...halt, ...load, mast, lamp.item, ...fore]});
  t.layer({name: "lights", kind: "lights", cadence: 2, params: {fade: 4, lights: night.lights}});
  // The chimney smokes while he is up, and not while he sleeps.
  t.layer({name: "smoke", kind: "smoke", cadence: 1, params: {at: "chimney", size: 9, strength: 0.7, when: ["not-asleep"]}});
  t.layer({name: "life", kind: "sprites", cadence: 1, items: [lapping(ctx), ...houseDoors(ctx), washing(ctx), gull(ctx), ...fish, windsock(ctx)]});
  t.layer({name: "man", kind: "man", cadence: 1});
  // The train in front of him (the owner, Task 3: "Framför").
  t.layer({name: "train", kind: "sprites", cadence: 1, items: [...train(ctx), ...fetchTrain(ctx)]});
  // No sky events of cozydev's own (the kite, the balloon, the plane, the UFO and the rest): they keep to Lighthouse
  // [the owner at the stop: "vi behöver inte flygplan, luftballong, flygandedrake, ufo etc. i alla andra teman, dem kan
  // hålla sig i fyr"]. The train is the theme's own event, in its own layer.
  t.layer({name: "weather", kind: "weather", cadence: 1, params: {lightning: false, lands: rainLands()}});
  return t.doc();
}

// Where the rain lands hard (the spec, "Vädret"): the house's hipped roof, its two hips and the ridge between the
// chimneys (house.js: the roof's eaves at G + eave, its ridge at G + ridge, `hip` in from each end, the chimneys'
// boxes 10 wide at 30 left and 21 right of the middle); the shelter's tin slab, its top sloping 2 down to the right
// (halt.js); and the deck's walk row from its left end to two points left of where the standing train's nose comes,
// so that no splash falls on the train when it stands in the rain. A line's ends are scene pixels from the right
// edge (negative leftward) and up from the horizon; an anchor counts the other way, to the pixel's left edge.
function rainLands() {
  const at = (x, y) => ({x: -x, y, fromRight: true});
  const line = (x0, y0, x1, y1) => ({from: at(x0, y0), to: at(x1 - 1, y1)});
  const {hw, eave, ridge, over, hip} = HOUSE, E0 = HX - hw - over, E1 = HX + hw + over;
  const S0 = SHELTER.x0 - 4, S1 = SHELTER.x1 + 4, top = PL.back - 2;
  return [
    line(E0, G + eave, E0 + hip, G + ridge),
    line(HX - 21, G + ridge, HX + 21, G + ridge),
    line(E1 - hip, G + ridge, E1, G + eave),
    line(S0, top + 23, S1, top + 21),
    line(PL.x0, PL.walk, TRAIN.stop - 2, PL.walk),
  ];
}

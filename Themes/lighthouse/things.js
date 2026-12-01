// The keeper's things, which show only once he is with them (at:<place>): his lantern on the rocks and its glint
// on the water as he fishes by the full moon, and a z drifting up now and then while he sleeps in his hammock (night.ts:53-90, 132-148). They are held where his sheet has his hands and eyes
// (cozy.manPoint, through manAt), so they follow him when his drawing changes.

// A plate or a flipbook laid with its point (px, py) at the spot dx from the tower's middle, y up from the horizon:
// an anchor by its top left from the right edge.
function thingAnchor(dx, y, px, py) {
  return {x: Math.round(FYR.R - dx + px), y: Math.round(y + py), fromRight: true};
}

function keeperThings(t, parts) {
  const {s} = FYR;
  const c = CELL;

  // His lantern on the rocks beside him as he fishes by night: yellow glass in a frame of the key's indigo with a
  // handle (night.ts:67-90), behind him on the rocks at his back side: the glass LAMP_GAP right of his box (the glass
  // is 2 either side of the lamp's middle) and 0.75 cells up; its glow and its light on the water as flickering dashes
  // in the sea's rows below the rocks. It stood a klump's width further out while the klump sat on the stone there;
  // the klump is under his cap now.
  const fishing = feetAt(placeAt(-1.6 * s, 0));
  const LAMP_GAP = 3;
  const lamp = {dx: fishing[0] + HALF_MAN + LAMP_GAP + 2, y: 0.75 * c};
  const lantern = t.plate("fishLantern", "keep", 10, 14);
  lantern.line(3.8, 6, 4.4, 4.6, 1, 4);
  lantern.line(4.4, 4.6, 5.6, 4.6, 1, 4);
  lantern.line(5.6, 4.6, 6.2, 6, 1, 4);
  lantern.box(3, 6, 4, 6, 4);
  lantern.box(3.8, 7, 2.4, 4, 6);
  const GLINT_W = 24, GLINT_H = 20, glintTop = -0.4 * s;
  // Its light on the water (night.ts:77-81): dotted dashes on the sea's rows under the lantern, brightest straight
  // under it and fading out to the sides over 0.2 of a tower unit, drifting slowly along the rows, each row a step on
  // from the one above, as solar-clawd's sin(x / 0.4u + row · 1.7 − 1.1 t) does, 7.3 pt a second. Its screen's dots
  // stay where they are on the water and light as the dashes pass, a dot every 2 pt where solar-clawd's screen
  // shows. The drift moves a whole point at a time, the same for every row, so its 138 frames at 24 a second draw 42
  // drawings [the owner, Checkpoint C: what blinks at night was choppy; the glint boiled at random six times a second].
  const GLINT = {period: 42, frames: 138};
  t.flipbook("glint", "keep", GLINT_W, GLINT_H, GLINT.frames, (k, f) => {
    const shift = Math.floor((k * GLINT.period) / GLINT.frames);
    for (const [r, row] of [[0, 1], [1, 5], [2, 9], [3, 15]]) {
      for (let x = r % 2; x < GLINT_W; x += 2) {
        const dx = x + 0.5 - GLINT_W / 2;
        const wave = Math.sin((2 * Math.PI * (x - shift)) / GLINT.period + r * 1.7);
        if (Math.exp(-Math.abs(dx) / (0.2 * s)) * smoothstep(0.2, 0.7, wave) >= 0.15) f.box(x, row, 1, 1, 6);
      }
    }
  }, {fps: 24});

  // A z drifting up from him asleep in his hammock now and then, growing as it rises and gone by four fifths of its
  // 4 s (night.ts:132-148): fyr draws one in six slots of 4 s; here two drifts at random, and none four times in ten.
  // It starts from his eyes as he lies in it, facing right (sleep has no face; its eyes are where his face is).
  const bed = parts.hammock;
  const sleeper = manAt(feetAt(placeAt(bed.x, bed.y + 0.05 * s)), "sleep", 0, "eyes", true);
  const zFrom = {dx: sleeper[0], y: sleeper[1]};
  const ZX = 4, ZTOP = 44, ZW = 26, ZH = 50;
  const drift = (shift, rise, frames) => (k, f) => {
    const q = k / frames;
    if (q < 0.04 || q > 0.8) return;
    const size = (0.6 + 0.5 * q) * c;
    const x = ZX + shift * 0.4 * s * q + 0.08 * s * Math.sin(6 * q);
    const y = ZTOP - rise * 1.1 * s * q;
    const h = size / 2;
    f.line(x - h, y - h, x + h, y - h, 1, 3);
    f.line(x + h, y - h, x - h, y + h, 1, 3);
    f.line(x - h, y + h, x + h, y + h, 1, 3);
  };
  // The two last 4 s and 3.5 s, so they never loop side by side alike (M5), at eight drawings a second: a z rises
  // 1.4 pt a drawing, and the storm needs the doc's frames (Task 24).
  t.flipbook("snore1", "keep", ZW, ZH, 32, drift(1, 1, 32), {fps: 8});
  t.flipbook("snore2", "keep", ZW, ZH, 28, drift(0.7, 0.9, 28), {fps: 8});

  // His lantern stands by his spot while he fishes in the dark, and stays lit while a UFO has him from there (by:),
  // as solar-clawd's does (ufo.ts:300-303: lit while the moon is his world and he is at his spot).
  return {
    fishLantern: {id: "fishLantern", plate: "fishLantern", anchor: thingAnchor(lamp.dx, lamp.y, 5, 9), when: ["by:fish", "dark"]},
    glint: {id: "glint", sprite: "glint", anchor: thingAnchor(lamp.dx, glintTop, GLINT_W / 2, 0), when: ["by:fish", "dark"]},
    snore: {
      id: "snore", anchor: thingAnchor(zFrom.dx, zFrom.y, ZX, ZTOP), when: ["at:hammock"],
      variants: {sprites: ["snore1", "snore2"], stops: [{wind: 0, weights: [3, 3], none: 4}], slotSeconds: 4, salt: 11},
    },
  };
}

// The arrow in the dmg window's picture: from cozydev to Applications, drawn as a thing of Sea Railway so that it takes
// the hour's light as the theme's own pale things do. It is not part of the theme that ships: scripts/dmg-window
// copies the theme into build/dmg-window/theme, adds this file and a `DMG` of the window's numbers (its box, the
// picture's size) read from App/dmg/window.json, and stands the arrow in a plates layer of its own in front of the
// rest, so nothing covers it.
//
// It is whitewash, the house's sunlit wall, lighter than the sky behind it, with the theme's key line round it and
// dropped a row down and to the right as the shelter's tin is; a paler band of the same whitewash along its upper
// edges, and a shaded foot (the shaft's lowest rows and the head's lower facet) laid on in a halftone that thickens
// downward, as the theme fades a pale thing. It is drawn on a 64 × 36 grid and scaled to the box.

function drawDmgArrow(ctx) {
  const {t} = ctx;
  const [x, y, w, h] = DMG.arrow, height = DMG.picture[1];
  const horizonRow = height - Math.round(height * HORIZON);
  const WHITE = [[0.99, 0.97, 0.90], [0.70, 0.72, 0.85]];
  const A = inkSet(t, sky, "dmgArrow", [
    ["lit", pale([1, 1, 1], 0.66, 0, 1.5)],
    ["body", pale(WHITE[0], 0.66, 0.02, 1.5)],
    ["shade", pale(WHITE[1], 0.66, 0.02, 1.5)],
    ["key", keyInk(0.66)],
  ]);
  const p = t.plate("dmgArrow", "dmgArrow", w, h);
  const sx = w / 64, sy = h / 36;
  const at = (pts, dx, dy) => pts.map(([px, py]) => [(px + (dx || 0)) * sx, (py + (dy || 0)) * sy]);
  // The outline, its key, and the whitewash inside it.
  const outer = [[1, 12], [37, 12], [37, 1.5], [62.5, 18], [37, 34.5], [37, 24], [1, 24]];
  const inner = [[2.5, 13.5], [38.5, 13.5], [38.5, 4.3], [59.7, 18], [38.5, 31.7], [38.5, 22.5], [2.5, 22.5]];
  p.poly(at(outer, 1, 1), A.key);
  p.poly(at(outer), A.key);
  p.poly(at(inner), A.body);
  // The shaded foot: the shaft's lowest rows and the head's lower facet, a screen that thickens downward.
  const foot = [[2.5, 20], [56.6, 20], [38.5, 31.7], [38.5, 22.5], [2.5, 22.5]];
  p.poly(at(foot), A.shade, cozy.screen(3, 45, 0.3, {x0: 0, y0: 20 * sy, x1: 0, y1: 31 * sy, to: 0.95}));
  // The light along its upper edges.
  p.poly(at([[2.5, 13.5], [38.5, 13.5], [38.5, 16], [2.5, 16]]), A.lit);
  p.poly(at([[38.5, 4.3], [59.7, 18], [56.5, 18], [38.5, 6.8]]), A.lit);
  return [{id: "dmgArrow", plate: "dmgArrow", anchor: {x, y: horizonRow - y}}];
}

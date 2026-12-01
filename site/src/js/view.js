// The view's geometry. A film covers the whole view, anchored at its right and bottom, so its lower right corner is the
// view's and what a view is too small for is cut from the film's top and left. Points of a film are counted from its
// top left. His pixel is a size in points that follows the view's shorter side.
window.VIEW = (function () {
  "use strict";
  var FLOOR = 5.5, CEILING = 10, SIDE = 95.3;

  // The film {w, h} scaled to cover the view {w, h}: {k, dx, dy}, a film point (x, y) lying at (x k + dx, y k + dy).
  function cover(film, view) {
    var k = Math.max(view.w / film.w, view.h / film.h);
    return { k: k, dx: view.w - film.w * k, dy: view.h - film.h * k };
  }

  function point(p, c) { return [p[0] * c.k + c.dx, p[1] * c.k + c.dy]; }

  function pixel(view) {
    return Math.min(CEILING, Math.max(FLOOR, Math.min(view.w, view.h) / SIDE));
  }

  return { cover: cover, point: point, pixel: pixel };
})();

// The page's clouds, printed as the app prints its own (Sources/SceneEngine/Shaders/Weather.metal, fed by
// DocScene+Weather.swift): a pale body that lets the sky through, then two plates of halftone dots, the upper turned
// 75 degrees in the tops' ink and the lower turned 15 degrees in the undersides' ink, a little off register. They stand
// at a distance: about 0.46 of the app's size, 2.2 px between the dots, paler, six of them of which one is the whale,
// in the upper part of the view.
//
// Each cloud is printed once for a sky into its own small canvas, inside a holder as wide as the view and the cloud
// together, and then only moved: a CSS animation slides the holder by its own width, from just off the left edge to
// just off the right, and starts again, each cloud at its own pace and phase. Nothing is drawn while they drift (the
// app's dots stand still while the cloud slides through them; at this distance that does not show). Printing waits
// while the page is held, and the clouds stand where they are then and under reduced motion.
window.CLOUDS = (function () {
  "use strict";
  // The app's inks (Engine.h, from solar-clawd's paint.ts) and its saturation push (DocScene+Sky.swift).
  var BLUE = [0, 0.4706, 0.749], PINK = [1, 0.2824, 0.6902], ORANGE = [1, 0.4235, 0.1843];
  var VIOLET = [0.4627, 0.3569, 0.6549], INDIGO = [0.1804, 0.1922, 0.5725];
  var GREY = [0.604, 0.639, 0.769], WHITE = [1, 1, 1], SHADE = [1, 0.478, 0.541];
  var SATURATION = 1.35;
  // The page's distance: the sketch's sizes, the ones the look was chosen from (sizes 34 to 64 px near, 0.46 of that here).
  var FAR = 0.46, PITCH = 2.2, OPACITY = 0.46, COUNT = 6, WHALE_AT = 3;
  // The whale, a row a number, the first cell in the lowest bit (Weather.metal's CLOUD_SHAPES), and how far its
  // melted puffs reach in sizes from its origin (DocScene+Weather.swift's cloudShapeExtents).
  var WHALE = [0x2800, 0x207e, 0x31ff, 0x1fff, 0x07fe];
  var WHALE_REACH = [-0.65, -0.53, 6.03, 2.68];
  // A view's width in ten minutes at the middle pace; each cloud between 0.7 and 1.3 of it, as the app spreads its own.
  var SECONDS_PER_WIDTH = 600;

  var box = null, held = false, wanted = null, printedFor = "", laid = null, resizeTimer = 0;

  function mix(a, b, t) { return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]; }
  function luminance(c) { return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]; }
  function clamp01(x) { return x < 0 ? 0 : x > 1 ? 1 : x; }
  function vivid(c, k) { var g = luminance(c); return [clamp01(g + (c[0] - g) * k), clamp01(g + (c[1] - g) * k), clamp01(g + (c[2] - g) * k)]; }
  // The app's inkTone: an ink dimmed by k and pushed from its grey.
  function inkTone(c, k) { return vivid([c[0] * k, c[1] * k, c[2] * k], SATURATION); }
  function smoothstep(e0, e1, x) { var t = clamp01((x - e0) / (e1 - e0)); return t * t * (3 - 2 * t); }
  function hex(c) { return [1, 3, 5].map(function (i) { return parseInt(c.slice(i, i + 2), 16) / 255; }); }
  function rand(seed) { var s = seed; return function () { s = (s * 16807) % 2147483647; return s / 2147483647; }; }

  // The inks of one sky, as cloudsDraw feeds them: k is the sky's dim, day and golden the sun's.
  function inks(ink) {
    var k = ink.dim, day = ink.day, golden = ink.golden;
    return {
      day: day, golden: golden,
      top: inkTone(mix(mix(VIOLET, PINK, day), ORANGE, golden * 0.6), k),
      under: inkTone(mix(INDIGO, BLUE, day), k),
      grey: inkTone(GREY, k), white: inkTone(WHITE, k), shade: inkTone(SHADE, k),
      strength: (0.45 + 0.35 * day) * OPACITY,
    };
  }

  // Six clouds laid once: five cumulus with the app's puffs and the whale, across one width of the view.
  function lay(W, H) {
    var r = rand(23), clouds = [];
    for (var n = 0; n < COUNT; n++) {
      var whale = n === WHALE_AT, size = (whale ? 36 : 34 + r() * 30) * FAR, puffs = 3 + Math.floor(r() * 4);
      var radii = [], minY = 1e9, maxY = -1e9, bottom, reach;
      if (whale) {
        var cell = size * 0.42, rr = cell * 0.62;
        WHALE.forEach(function (bits, row) { minY = Math.min(minY, row * cell - rr * 1.6); maxY = Math.max(maxY, row * cell + rr * 1.6); });
        bottom = maxY;
        reach = [WHALE_REACH[0] * size, WHALE_REACH[1] * size, WHALE_REACH[2] * size, Math.min(WHALE_REACH[3] * size, bottom)];
      } else {
        var lo = [1e9, 1e9], hi = [-1e9, -1e9];
        for (var i = 0; i < puffs; i++) {
          var middle = 1 - Math.abs(i / (puffs - 1) - 0.5) * 1.2;
          var rad = size * (0.35 + 0.35 * middle) * (0.8 + r() * 0.4), cx = i * size * 0.55, cy = -rad * 0.45;
          radii.push(rad);
          minY = Math.min(minY, cy - rad * 1.6);
          maxY = Math.max(maxY, cy + rad * 1.6);
          lo = [Math.min(lo[0], cx - rad), Math.min(lo[1], cy - rad)];
          hi = [Math.max(hi[0], cx + rad), Math.max(hi[1], cy + rad)];
        }
        bottom = maxY - (maxY - minY) * 0.35;
        reach = [lo[0], lo[1], hi[0], Math.min(hi[1], bottom)];
      }
      // Spread across the width, one to a sixth with a little play, so they never bunch.
      var x = ((n + 0.15 + r() * 0.7) / COUNT) * W, y = H * (0.07 + r() * 0.34);
      clouds.push({ whale: whale, size: size, radii: radii, minY: minY, bottom: bottom, reach: reach, x: x, y: y,
        pace: 0.7 + r() * 0.6 });
    }
    return clouds;
  }

  // The sky behind a height of the view, as the page's gradient lays its five stops.
  function skyAt(stops, y, H) {
    var t = clamp01(y / H) * 4, i = Math.min(3, Math.floor(t));
    return mix(stops[i], stops[i + 1], t - i);
  }

  // How much of a pixel a halftone dot covers (Engine.h's screenTurned), in device pixels, its edge over one of them.
  function dot(px, py, tone, pitch, c, s) {
    if (tone <= 0.01) return 0;
    if (tone >= 0.99) return 1;
    var u = (c * px + s * py) / pitch, v = (-s * px + c * py) / pitch;
    var du = u - Math.floor(u + 0.5), dv = v - Math.floor(v + 0.5);
    var d = Math.sqrt(du * du + dv * dv) * pitch, r = pitch * Math.sqrt(tone / Math.PI) * 1.1;
    return clamp01(r - d + 0.5);
  }

  // Where a cloud's canvas stands, in device pixels from the view's top left: every pixel its puffs can reach.
  function extent(cloud, dpr) {
    var x0 = Math.floor((cloud.x + cloud.reach[0]) * dpr) - 1, y0 = Math.floor((cloud.y + cloud.reach[1]) * dpr) - 1;
    var x1 = Math.ceil((cloud.x + cloud.reach[2]) * dpr) + 1, y1 = Math.ceil((cloud.y + cloud.reach[3]) * dpr) + 1;
    return { x0: x0, y0: y0, w: x1 - x0, h: y1 - y0 };
  }

  // One cloud into its canvas: scene_clouds_fragment's body and plates, premultiplied as it lays them, then divided out
  // for the canvas.
  function printOne(g, cloud, at, look, stops, H, dpr) {
    var x0 = at.x0, y0 = at.y0, w = at.w, h = at.h;
    var image = g.createImageData(w, h), data = image.data, pitch = PITCH * dpr, shift = [pitch * 0.45, pitch * 0.3];
    var a75 = 75 * Math.PI / 180, a15 = 15 * Math.PI / 180, c75 = Math.cos(a75), s75 = Math.sin(a75), c15 = Math.cos(a15), s15 = Math.sin(a15);
    var size = cloud.size, span = Math.max(1, cloud.bottom - cloud.minY), cell = size * 0.42, rr = cell * 0.62;
    var cells = [];
    if (cloud.whale) WHALE.forEach(function (bits, row) { for (var col = 0; col < 14; col++) if (bits & (1 << col)) cells.push([col * cell, row * cell]); });
    for (var j = 0; j < h; j++) {
      var py = y0 + j + 0.5, yCss = py / dpr, qy = yCss - cloud.y;
      if (qy > cloud.bottom) continue;
      var behind = skyAt(stops, yCss, H), lower = clamp01((qy - cloud.minY) / span);
      var lit = mix(mix(behind, look.grey, 0.22), mix(behind, look.white, 0.6), look.day);
      var shaded = mix(lit, look.shade, look.golden * 0.55), g0 = luminance(behind);
      var colour = mix(lit, mix(shaded, [g0, g0, g0], 0.25), lower);
      for (var i = 0; i < w; i++) {
        var px = x0 + i + 0.5, qx = px / dpr - cloud.x, cover = 0;
        if (cloud.whale) {
          var sum = 0;
          for (var k = 0; k < cells.length; k++) { var ex = qx - cells[k][0], ey = qy - cells[k][1]; sum += rr * rr / (ex * ex + ey * ey + 0.5); }
          cover = smoothstep(0.85, 1.6, sum);
        } else {
          for (var p = 0; p < cloud.radii.length; p++) {
            var rad = cloud.radii[p], cx = p * size * 0.55, cy = -rad * 0.45, ddx = qx - cx, ddy = qy - cy;
            cover = Math.max(cover, smoothstep(rad, rad - Math.max(1, rad * 0.35), Math.sqrt(ddx * ddx + ddy * ddy)));
          }
        }
        if (cover <= 0) continue;
        // The pale body, by alpha in its own colour, then the two plates over it.
        var acc = [0, 0, 0], alpha = 0, mixed = behind;
        var body = clamp01(cover * OPACITY * 0.55);
        acc = [colour[0] * body, colour[1] * body, colour[2] * body]; alpha = body;
        mixed = mix(mixed, colour, body);
        var top = dot(px, py, cover * (1 - lower) * 0.65, pitch, c75, s75);
        if (top > 0) {
          var laid = mix(mixed, look.top, clamp01(look.strength));
          mixed = mix(mixed, look.top, clamp01(top * look.strength));
          acc = [acc[0] * (1 - top) + laid[0] * top, acc[1] * (1 - top) + laid[1] * top, acc[2] * (1 - top) + laid[2] * top];
          alpha = alpha * (1 - top) + top;
        }
        var under = dot(px - shift[0], py - shift[1], cover * lower * 0.6, pitch, c15, s15);
        if (under > 0) {
          var laid2 = mix(mixed, look.under, clamp01(look.strength));
          acc = [acc[0] * (1 - under) + laid2[0] * under, acc[1] * (1 - under) + laid2[1] * under, acc[2] * (1 - under) + laid2[2] * under];
          alpha = alpha * (1 - under) + under;
        }
        if (alpha < 0.5 / 255) continue;
        var o = (j * w + i) * 4;
        data[o] = Math.round(acc[0] / alpha * 255);
        data[o + 1] = Math.round(acc[1] / alpha * 255);
        data[o + 2] = Math.round(acc[2] / alpha * 255);
        data[o + 3] = Math.round(alpha * 255);
      }
    }
    g.putImageData(image, 0, 0);
  }

  function stopsNow() {
    var style = getComputedStyle(document.documentElement);
    return [0, 1, 2, 3, 4].map(function (i) { return style.getPropertyValue("--sky-" + i).trim(); });
  }

  // The clouds laid for the view's width, each in a holder that drifts. Laid again only when the width changes; the
  // height they are laid against is the root's, which a phone's bars do not change.
  function layOut(W, dpr) {
    var H = document.documentElement.clientHeight || innerHeight;
    while (box.firstChild) box.removeChild(box.firstChild);
    laid = { W: W, H: H, dpr: dpr, clouds: [] };
    var v = W / SECONDS_PER_WIDTH;
    lay(W, H).forEach(function (cloud) {
      var at = extent(cloud, dpr);
      if (at.w <= 0 || at.h <= 0) return;
      var left = at.x0 / dpr, cw = at.w / dpr, speed = v * cloud.pace;
      var holder = document.createElement("div"), canvas = document.createElement("canvas");
      canvas.width = at.w; canvas.height = at.h;
      canvas.style.width = cw + "px"; canvas.style.height = at.h / dpr + "px";
      // The holder starts a cloud's width left of the view and is as wide as the view and the cloud: sliding it by its
      // own width takes the cloud from just off the left edge to just off the right. The delay puts it at its place.
      holder.style.top = at.y0 / dpr + "px";
      holder.style.left = -cw + "px";
      holder.style.width = "calc(100vw + " + cw + "px)";
      holder.style.animationDuration = ((W + cw) / speed).toFixed(1) + "s";
      holder.style.animationDelay = (-(left + cw) / speed).toFixed(1) + "s";
      holder.appendChild(canvas);
      box.appendChild(holder);
      laid.clouds.push({ cloud: cloud, at: at, canvas: canvas, holder: holder });
    });
    // The new holders take the drift's state; the print that laid them out draws them once.
    laid.clouds.forEach(function (one) { one.holder.style.animationPlayState = held ? "paused" : ""; });
  }

  // Prints the clouds for an ink ({day, golden, dim}) over a sky (five #rrggbb, top first; the page's own when left
  // out). While held it only remembers what to print. A print draws into the canvases there are; only a new width
  // makes new ones.
  function print(ink, sky) {
    if (!box || !ink) return;
    var stops = sky || stopsNow();
    wanted = { ink: ink, sky: stops };
    if (held) return;
    var W = document.documentElement.clientWidth || innerWidth, dpr = Math.min(2, window.devicePixelRatio || 1);
    if (!laid || laid.W !== W || laid.dpr !== dpr) { layOut(W, dpr); printedFor = ""; }
    var key = [ink.day, ink.golden, ink.dim].concat(stops).join(" ");
    if (key === printedFor) return;
    printedFor = key;
    var look = inks(ink), skies = stops.map(hex);
    laid.clouds.forEach(function (one) {
      printOne(one.canvas.getContext("2d"), one.cloud, one.at, look, skies, laid.H, dpr);
    });
  }

  function hold(on) {
    held = !!on;
    if (laid) laid.clouds.forEach(function (one) { one.holder.style.animationPlayState = held ? "paused" : ""; });
    if (!held && wanted) print(wanted.ink, wanted.sky);
  }

  // The backing store of the clouds' canvases, in bytes.
  function bytes() {
    return laid ? laid.clouds.reduce(function (n, one) { return n + one.at.w * one.at.h * 4; }, 0) : 0;
  }

  function init() {
    box = document.getElementById("clouds");
    if (!box || !document.createElement("canvas").getContext) { box = null; return; }
    // A new width lays the clouds again; a change of height alone (a phone's bars) leaves them where they are.
    addEventListener("resize", function () {
      clearTimeout(resizeTimer);
      resizeTimer = setTimeout(function () {
        var W = document.documentElement.clientWidth || innerWidth;
        if (laid && W !== laid.W && wanted) print(wanted.ink, wanted.sky);
      }, 200);
    });
  }

  init();
  return { print: print, hold: hold, bytes: bytes };
})();

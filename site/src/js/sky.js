// The page's sky. At the top of the page it is what the window shows, toned over in about a second and a half when
// the window changes; as the page scrolls the day goes, to Deepwood's dusk over the first 45 % of the page's length and
// to its night over the rest, the inks with it. It writes --sky-0 ... --sky-4, the stars' opacity and theme-color at
// most once a frame and only what changed, and nothing while held. When a sky has settled (a tween done, a scroll at
// rest) the clouds are printed for it.
window.SKY = (function () {
  "use strict";
  var DUSK_AT = 0.45, TWEEN_MS = 1500, TICK_MS = 42, REST_MS = 250, FIRST = "another-tab", HEADLINE = 3;
  var root = document.documentElement;
  var dusk = null, night = null;
  var from = null, to = null, t0 = 0;        // the top sky's tween: {s: [5 rgb], ink}
  var held = false, tweenTimer = 0, frame = 0, fallback = 0, restTimer = 0;
  var written = { s: [], stars: "", color: "" }, meta = null, stars = null;

  function rgb(c) { return [1, 3, 5].map(function (i) { return parseInt(c.slice(i, i + 2), 16); }); }
  function hex(c) { return "#" + c.map(function (v) { return Math.round(v).toString(16).padStart(2, "0"); }).join(""); }
  function lerp(a, b, t) { return a + (b - a) * t; }
  function blend(A, B, t) {
    return {
      s: A.s.map(function (c, i) { return c.map(function (v, j) { return lerp(v, B.s[i][j], t); }); }),
      ink: { day: lerp(A.ink.day, B.ink.day, t), golden: lerp(A.ink.golden, B.ink.golden, t),
             dim: lerp(A.ink.dim, B.ink.dim, t), stars: lerp(A.ink.stars, B.ink.stars, t) },
    };
  }
  function still() {
    return root.classList.contains("still") || (window.matchMedia && matchMedia("(prefers-reduced-motion: reduce)").matches);
  }

  // A sky from the page's tokens: --<name>-0 ... -4 and --<name>-day, -golden, -dim, -stars.
  function fromTokens(style, name) {
    var v = function (k) { return style.getPropertyValue("--" + name + "-" + k).trim(); };
    return { s: [0, 1, 2, 3, 4].map(function (i) { return rgb(v(i)); }),
             ink: { day: +v("day"), golden: +v("golden"), dim: +v("dim"), stars: +v("stars") } };
  }
  function fromClip(c) {
    return { s: pageCopy(c.sky.map(rgb)), ink: { day: +c.ink.day, golden: +c.ink.golden, dim: +c.ink.dim, stars: +c.ink.stars } };
  }

  // The page's copy of a highlight's sky: where the headline stands (the top two stops), a light sky is deepened just
  // enough for large white text to hold 3:1 (WCAG); a sky that holds already is left as it is. check.py's page_copy
  // is the same rule.
  function luminance(c) {
    var lin = c.map(function (v) { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); });
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2];
  }
  function pageCopy(stops) {
    return stops.map(function (c, i) {
      if (i > 1) return c;
      var f = 1, d = c;
      while (1.05 / (luminance(d) + 0.05) < HEADLINE && f > 0.5) {
        f -= 0.01;
        d = c.map(function (v) { return Math.round(v * f); });
      }
      return d;
    });
  }

  // The top sky as it stands in its tween now.
  function top(now) {
    if (!from) return to;
    var k = Math.min(1, (now - t0) / TWEEN_MS), e = k * k * (3 - 2 * k);
    return blend(from, to, e);
  }
  // What the view shows: the top sky carried towards dusk and night by how far the page is scrolled.
  function current(now) {
    var max = Math.max(1, root.scrollHeight - innerHeight);
    var t = Math.min(1, Math.max(0, (window.scrollY || 0) / max)), day = top(now);
    return t < DUSK_AT ? blend(day, dusk, t / DUSK_AT) : blend(dusk, night, (t - DUSK_AT) / (1 - DUSK_AT));
  }

  function flush() {
    cancelAnimationFrame(frame); clearTimeout(fallback); frame = fallback = 0;
    if (held || !to) return;
    var look = current(performance.now());
    look.s.forEach(function (c, i) {
      var h = hex(c);
      if (written.s[i] !== h) { written.s[i] = h; root.style.setProperty("--sky-" + i, h); }
    });
    var o = Math.max(0, Math.min(1, look.ink.stars)).toFixed(2);
    if (stars && written.stars !== o) { written.stars = o; stars.style.opacity = o; }
    if (meta && written.color !== written.s[0]) { written.color = written.s[0]; meta.setAttribute("content", written.color); }
  }
  // One write at the next frame, or after 50 ms where no frame comes; never two in one frame.
  function request() {
    if (held || frame || fallback) return;
    frame = requestAnimationFrame(flush);
    fallback = setTimeout(flush, 50);
  }

  // The clouds are printed for the sky the view shows once it has settled.
  function settle() {
    clearTimeout(restTimer);
    restTimer = 0;
    if (held || !window.CLOUDS || !to) return;
    var look = current(performance.now());
    CLOUDS.print(look.ink, look.s.map(hex));
  }
  function rest() {
    clearTimeout(restTimer);
    if (!held) restTimer = setTimeout(settle, REST_MS);
  }

  // The tween runs on a timer at the scene's 24 a second, so it goes on where no frame is drawn, and stops when done.
  function step() {
    clearTimeout(tweenTimer);
    tweenTimer = 0;
    if (held || !from) return;
    request();
    if (performance.now() - t0 >= TWEEN_MS) { from = null; rest(); return; }
    tweenTimer = setTimeout(step, TICK_MS);
  }

  // Tones the top of the page to a highlight's sky ({sky: five #rrggbb, ink}); at once under reduced motion.
  function show(clip) {
    var next = fromClip(clip), now = performance.now();
    from = to && !still() ? top(now) : null;
    to = next;
    t0 = now;
    if (from) step(); else { request(); rest(); }
  }

  function hold(on) {
    held = !!on;
    if (held) {
      cancelAnimationFrame(frame); clearTimeout(fallback); clearTimeout(tweenTimer); clearTimeout(restTimer);
      frame = fallback = tweenTimer = restTimer = 0;
      return;
    }
    if (from) step(); else { request(); rest(); }
  }

  // A field of small stars, laid once in the view's own units, lit by the ink's stars.
  function layStars() {
    if (!stars || stars.firstChild) return;
    var s = 11, r = function () { s = (s * 16807) % 2147483647; return s / 2147483647; }, list = [];
    for (var i = 0; i < 72; i++) {
      var a = (0.45 + r() * 0.55).toFixed(2), x = (r() * 100).toFixed(1), y = (r() * 78).toFixed(1), big = r() < 0.15;
      list.push(x + "vw " + y + "vh 0 " + (big ? "0.5px" : "0") + " rgb(255 247 230 / " + a + ")");
    }
    var field = document.createElement("i");
    field.style.boxShadow = list.join(",");
    stars.appendChild(field);
  }

  function init() {
    var style = getComputedStyle(root);
    dusk = fromTokens(style, "dusk");
    night = fromTokens(style, "night");
    meta = document.querySelector('meta[name="theme-color"]');
    stars = document.getElementById("stars");
    layStars();
    // The first highlight's sky until the window says otherwise; the page's own tokens where there is no listing.
    var first = window.CLIPS && CLIPS[FIRST] && CLIPS[FIRST].sky ? CLIPS[FIRST] : null;
    to = first ? fromClip(first) : fromTokens(style, "sky");
    request();
    rest();
    addEventListener("scroll", function () { request(); rest(); }, { passive: true });
    addEventListener("resize", function () { request(); rest(); });
  }

  init();
  return { show: show, hold: hold };
})();

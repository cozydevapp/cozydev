// The page's window, the first sheet: cozydev's tab row and the terminal's text over the shown highlight's clip,
// following the clip's own clock, and the light that flies from his cap to a background tab that waits.
//
// main.js owns the loop (stage.js) and hands this the clip it shows: show(i, clip) when a highlight has become the shown
// one, tick() on the loop's tick, hold(on) when nothing may move. Under reduced motion it is shown with no clip:
// show(i, null) lays the highlight's still, its text as it stands at the end, and a tab's answer standing without the
// flight, as the app shows it. show(-1, clip) is the welcome: the greeting alone, no choice pressed, every tab at work.
// The clips are films that cover the whole window, anchored at its right and bottom (view.js), and what is laid over
// them (the text, the tabs, the flies) is counted in the window's own points. The tab row stands in the bar
// (header.top), which lies at the window's top left, so the tabs' offsets are the window's.
window.WINDOW = (function () {
  "use strict";
  // The light's three colours (track 4, LightColors.swift).
  var LIGHTS = {
    asking: ["#ffcf6b", "#ff8fa3", "#c79bff"],
    done: ["#5dffb0", "#3fd6c9", "#a87bff"],
    urgent: ["#f9824b", "#f96267", "#dd6895"],
  };
  var STATE_LIGHT = { ask: "asking", done: "done", urgent: "urgent" };
  // The swarm as the app flies it (SwarmPath.swift, LightTimeline.swift): 16 flies, 4 s, a 0.6 s tail into the tab.
  var COUNT = 16, FLIGHT = 4, TAIL = 0.6, STEP = 0.1;
  var LATE = 0.3;   // seconds of the clip: a little over two of the loop's ticks
  var NARROW = "(max-width: 599px)";
  var TYPING = 25;   // milliseconds a character of the greeting: 40 a second
  // The films' sizes in points: the wide one and the standing one a phone plays (site/clips.json).
  var WIDE = { w: 1440, h: 810 }, STANDING = { w: 400, h: 780 };
  // One width test for the layout: css/page.css's narrow layout is the same query, and the standing rendition of a
  // clip is played where it holds.
  var narrow = window.matchMedia ? matchMedia(NARROW) : null;
  function isNarrow() { return !!(narrow && narrow.matches); }

  var win = null, text = null, tabs = [], tabrow = null, greeting = null, choices = [], flies = null, glows = [];
  var img = null, source = null, videos = [];
  var typing = null, hushed = false;
  var cur = -1, clip = null, pending = [], lastT = 0, held = false, flights = [], sources = null, welcomeSource = null;

  function el(tag, cls, words) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (words != null) e.textContent = words;
    return e;
  }

  function line(spec) {
    var kind = spec[0], a = spec[1], b = spec[2], l = el("div", "ln " + kind);
    if (kind === "prompt") l.textContent = " ❯ " + a;
    else if (kind === "think") { l.append("✻ " + a + " ", el("small", "", b)); }
    else if (kind === "say") l.append(el("span", "b"), a);
    else if (kind === "tool") l.append(el("span", "b"), el("b", "", a), b || "");
    else if (kind === "gap") l.textContent = " ";
    else l.textContent = a;
    return l;
  }

  function mount() {
    win = document.getElementById("window");
    if (!win || !window.HIGHLIGHTS) return false;
    text = document.getElementById("text");
    tabrow = win.querySelector(".tabrow");
    tabs = [].slice.call(win.querySelectorAll(".tabrow .tab"));
    greeting = document.getElementById("greeting");
    if (!greeting) {
      greeting = el("div", "greeting");
      greeting.id = "greeting";
      win.insertBefore(greeting, text);
    }
    choices = [].slice.call(document.querySelectorAll("#choices button:not(#pause)"));
    videos = [].slice.call(win.querySelectorAll("video.scene"));
    img = win.querySelector(".still img");
    source = win.querySelector(".still source");
    // Each tab carries its light: a tint, and an arc that turns inside a 1.5 pt ring along its edge. The glows behind
    // the tabs and the flies lie under the tab row, above the clip.
    tabs.forEach(function (tab) {
      var light = el("span", "light"), arc = el("span", "arc");
      light.append(el("span", "tint"), arc);
      arc.append(el("span", "conic"));
      tab.insertBefore(light, tab.firstChild);
    });
    var back = el("div", "glows");
    back.setAttribute("aria-hidden", "true");
    glows = tabs.map(function () { var g = el("span", "glow"); back.append(g); return g; });
    flies = el("div", "flies");
    flies.setAttribute("aria-hidden", "true");
    var bar = win.querySelector("header.top") || tabrow;
    win.insertBefore(back, bar);
    win.insertBefore(flies, bar);
    placeGlows();
    addEventListener("resize", function () { placeGlows(); band(); });
    return true;
  }

  // The glows stand behind a tab's middle, six along 150 points of it (FireflyLayer.placeGlows).
  function placeGlows() {
    tabs.forEach(function (tab, n) {
      var mid = tabrow.offsetLeft + tab.offsetLeft + tab.offsetWidth / 2, y = tabrow.offsetTop + tab.offsetTop + 13;
      glows[n].style.transform = "translate(" + (mid - 111) + "px," + (y - 36) + "px)";
    });
  }

  // The clips the loop plays, the narrow rendition where the layout is the narrow one. The objects are the loop's
  // own, so a change of layout reaches the next clip it gives.
  function highlights() {
    if (sources) return sources;
    sources = HIGHLIGHTS.map(function () { return { src: "", poster: "" }; });
    welcomeSource = { src: "", poster: "" };
    function fill() {
      var w = window.CLIPS && CLIPS.welcome, use = w && isNarrow() && w.phone ? w.phone : w;
      welcomeSource.src = use ? use.src : "";
      HIGHLIGHTS.forEach(function (h, i) {
        var c = window.CLIPS && CLIPS[h.clip], use = c && isNarrow() && c.phone ? c.phone : c;
        sources[i].src = use ? use.src : "";
        sources[i].poster = use ? use.poster : "";
      });
    }
    fill();
    if (narrow && narrow.addEventListener) narrow.addEventListener("change", fill);
    return sources;
  }

  // The welcome clip, which leads the round once: live like the highlights, so a turn of the layout reaches it. It has
  // no poster.
  function welcome() { highlights(); return welcomeSource; }

  // A light's colours as the app paints them (TabLightLayer.paint, FireflyLayer.glows): the tint from the first colour
  // to the one at 0.4 along the three, the arc bright where it leads, and six glows along the three.
  function colours(n, light) {
    var cols = LIGHTS[light], c1 = cols[0], c2 = hue(cols, 0.4), tab = tabs[n].style, glow = glows[n].style;
    tab.setProperty("--c1", c1);
    tab.setProperty("--c2", c2);
    tab.setProperty("--bright", mix(c1, "#ffffff", 0.3));
    for (var i = 0; i < 6; i++) glow.setProperty("--g" + i, hue(cols, i / 6));
  }

  // A tab's light: "answer" (after `wait` seconds of flight), "faint", or none.
  function light(n, how, kind, wait) {
    var tab = tabs[n], glow = glows[n];
    tab.classList.remove("answer", "faint");
    glow.classList.remove("answer", "faint");
    if (!how) return;
    colours(n, kind);
    tab.style.setProperty("--wait", (wait || 0) + "s");
    glow.style.setProperty("--wait", (wait || 0) + "s");
    // A class taken away and given back in one frame would not start its animation again.
    void tab.offsetWidth;
    tab.classList.add(how);
    glow.classList.add(how);
  }

  function setTab(n, state) {
    tabs[n].querySelector(".dot").dataset.state = state;
  }

  function begin(i) {
    var h = HIGHLIGHTS[i] || { pre: [], events: [], tabs: ["work", "work", "work"], caption: "" };
    flights.forEach(function (a) { a.cancel(); });
    flights = [];
    flies.textContent = "";
    // The highlight's sentence is the first line under the greeting, set as a comment.
    text.replaceChildren.apply(text, (i < 0 ? [] : [["note", "# " + h.caption]].concat(h.pre)).map(line));
    // The text is hidden from a reader; #caption, a live region, says the sentence only for a choice (main.js), so a
    // turn the loop makes by itself empties it, which is not read.
    var cap = document.getElementById("caption");
    if (cap) cap.textContent = "";
    tabs.forEach(function (tab, n) {
      setTab(n, h.tabs[n]);
      // A background tab that waits when the highlight begins has had its answer: it stands faint.
      light(n, n > 0 && STATE_LIGHT[h.tabs[n]] ? "faint" : null, STATE_LIGHT[h.tabs[n]]);
    });
    pending = h.events.slice();
    lastT = 0;
  }

  function play(e, still) {
    if (e.lines) e.lines.forEach(function (l) { text.append(line(l)); });
    if (e.tab) setTab(e.tab[0], e.tab[1]);
    // The swarm goes only to a tab in the background; a wait in the selected tab lights the alarm in the scene.
    if (e.swarm && e.swarm.to > 0) {
      if (still) light(e.swarm.to, "faint", e.swarm.light);
      else swarm(e.swarm);
    }
  }

  // Shows highlight i: its comment line and first lines, its tabs, the filled choice, the band where its sky needs one,
  // and the page's sky.
  // With a clip, the events follow its clock on tick(); without one (reduced motion), they all stand at once.
  function show(i, video) {
    if (!win) return;
    cur = i;
    clip = video;
    var h = i < 0 ? WELCOME : HIGHLIGHTS[i], c = window.CLIPS && CLIPS[h.clip];
    begin(i);
    if (!greeting.firstChild && !typing && !hushed) greet(false);
    choices.forEach(function (b, n) { b.setAttribute("aria-pressed", n === i ? "true" : "false"); });
    // The choices are one row that is swiped in a phone: the chosen one is brought to its middle.
    var row = choices[i] && choices[i].parentNode;
    if (row && row.scrollWidth > row.clientWidth) {
      row.scrollLeft = choices[i].offsetLeft + choices[i].offsetWidth / 2 - row.clientWidth / 2;
    }
    videos.forEach(function (v) { v.classList.toggle("on", v === video); });
    if (!video) {
      if (c) {
        img.src = c.poster;
        if (source && c.phone) source.srcset = c.phone.poster;
      }
      pending.splice(0).forEach(function (e) { play(e, true); });
    }
    band();
    if (c && c.sky && window.SKY) SKY.show(c);
  }

  function tick() {
    if (!clip || held) return;
    var t = clip.currentTime || 0;
    // The clip went back to its start (it was played again from the end): the text goes back with it.
    if (t < lastT - 0.5) begin(cur);
    lastT = t;
    // An event first seen well after its moment (the clip was further on than the tick knew) stands as it would be
    // by now: its lines and tabs, and a swarm as the faint light it ends in, not a flight from where he no longer is.
    while (pending.length && pending[0].t <= t) {
      var e = pending.shift();
      play(e, t - e.t > LATE);
    }
  }

  // The flight from his cap: up a column (beside the text when he stands under it, else straight up from him), turning
  // 16 points under the tabs and along the row into the tab, which then answers. Each fly is one element moved by a
  // transform along keyframes sampled from the app's path, so the browser runs it without a script.
  function swarm(s) {
    var tab = tabs[s.to], hat = capPlace(s);
    var mid = tabrow.offsetLeft + tab.offsetLeft + tab.offsetWidth / 2;
    var bottom = tabrow.offsetTop + tab.offsetTop + tab.offsetHeight;
    var path = PATH(hat, column(hat[0], win.clientWidth), [mid, bottom - 13], bottom + 16);
    var cols = LIGHTS[s.light];
    for (var n = 0; n < COUNT; n++) {
      var f = el("i", "fly"), w = wing();
      f.style.setProperty("--light", hue(cols, w.h));
      flies.append(f);
      var a = f.animate(frames(path, w, bottom + 16), { duration: (FLIGHT + TAIL) * 1000, easing: "linear", fill: "forwards" });
      a.onfinish = (function (f, a) { return function () { f.remove(); flights.splice(flights.indexOf(a), 1); }; })(f, a);
      if (held) a.pause();
      flights.push(a);
    }
    light(s.to, "answer", s.light, FLIGHT);
  }

  // The text's right edge in the window's points, from #text's own box.
  function textRight() { return text.offsetLeft + text.offsetWidth; }

  // His cap in the window: the swarm's point in the shown film's points, where that film lies in the window's box.
  function capPlace(s) {
    var stand = isNarrow() && s.fromPhone, view = { w: win.clientWidth, h: win.clientHeight };
    return VIEW.point(stand ? s.fromPhone : s.from, VIEW.cover(stand ? STANDING : WIDE, view));
  }

  function column(hatX, width) {
    var right = textRight();
    if (hatX >= right) return hatX;
    var beside = right + 16;
    return beside <= width - 16 ? beside : hatX;
  }

  function wing() {
    var r = function (lo, hi) { return lo + (hi - lo) * Math.random(); };
    return { lag: r(0, 0.09), amp: r(6, 22), ph: r(0, 6), sp: r(1.5, 4), bl: r(0, 6), h: r(0, 1) };
  }

  function mix(a, b, t) {
    var x = parseInt(a.slice(1), 16), y = parseInt(b.slice(1), 16), out = "#";
    [16, 8, 0].forEach(function (s) {
      var u = x >> s & 255, v = y >> s & 255;
      out += Math.round(u + (v - u) * t).toString(16).padStart(2, "0");
    });
    return out;
  }
  function hue(cols, f) {
    return f < 0.5 ? mix(cols[0], cols[1], f * 2) : mix(cols[1], cols[2], (f - 0.5) * 2);
  }

  // One fly's keyframes, every tenth of a second of the flight and its tail.
  function frames(path, w, corridor) {
    var out = [], right = textRight();
    for (var t = 0; t <= FLIGHT + TAIL + 1e-9; t += STEP) {
      var tc = Math.min(Math.max(t, 0), FLIGHT), s = travel(tc / FLIGHT);
      var gather = 1 - Math.pow(tc / FLIGHT, 3);
      var tail = t >= FLIGHT + TAIL ? 0 : Math.min(1, Math.max(0, 1 - (t - FLIGHT) / TAIL));
      var ss = Math.min(1, Math.max(0, s - w.lag * (1 - s))), p = path(ss);
      var o = (Math.sin(tc * w.sp + w.ph) * w.amp + Math.cos(tc * w.sp * 1.3 + w.ph) * w.amp * 0.5) * gather;
      var x = p[0] + p[2] * o, y = p[1] + p[3] * o;
      var blink = 0.55 + 0.45 * Math.sin(5 * t + w.bl);
      // Half as bright behind the text, ramped over 24 points at its edges.
      var inside = Math.min(1, Math.max(0, Math.min((right - x) / 24, (y - corridor) / 24)));
      out.push({ transform: "translate(" + x.toFixed(1) + "px," + y.toFixed(1) + "px)",
                 opacity: +(blink * tail * (1 - 0.5 * inside)).toFixed(3) });
    }
    return out;
  }

  function ease(x) { return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; }
  function travel(x) { var c = Math.min(1, Math.max(0, x)); return 0.15 * c + 0.85 * ease(c); }

  // The path from the cap to the tab as a function of the share of its length: [x, y, normal x, normal y].
  function PATH(hat, col, end, corridor) {
    var r = function (lo, hi) { return lo + (hi - lo) * Math.random(); };
    var way = [hat], rise = corridor - hat[1];
    var step = rise < 0 ? -Math.min(40, -rise / 2) : Math.min(40, rise / 2), easeY = hat[1] + step;
    way.push([col, easeY]);
    for (var k = 0; k < 8; k++) {
      var f = (k + 1) / 9;
      way.push([col + r(-1, 1) * 12, easeY + (corridor - easeY) * f]);
    }
    var corner = [col, corridor];
    way.push(corner);
    var ax = end[0] - corner[0], ay = end[1] - corner[1], len = Math.hypot(ax, ay) || 1;
    for (k = 0; k < 4; k++) {
      var g = (k + 1) / 5, off = r(-1, 1) * 4;
      way.push([corner[0] + ax * g - ay / len * off, corner[1] + ay * g + ax / len * off]);
    }
    way.push(end);
    var kept = [];
    way.forEach(function (p) {
      var last = kept[kept.length - 1];
      if (!last || Math.hypot(p[0] - last[0], p[1] - last[1]) >= 1) kept.push(p);
    });
    var pts = [kept[0]];
    for (var i = 0; i < kept.length - 1; i++) {
      var p0 = kept[Math.max(0, i - 1)], p1 = kept[i], p2 = kept[i + 1], p3 = kept[Math.min(kept.length - 1, i + 2)];
      for (var j = 1; j <= 24; j++) {
        var u = j / 24, u2 = u * u, u3 = u2 * u;
        pts.push([0, 1].map(function (d) {
          return 0.5 * (2 * p1[d] + (p2[d] - p0[d]) * u + (2 * p0[d] - 5 * p1[d] + 4 * p2[d] - p3[d]) * u2
            + (3 * p1[d] - p0[d] - 3 * p2[d] + p3[d]) * u3);
        }));
      }
    }
    pts[pts.length - 1] = end;
    // The climb stays within its wander of the column.
    if (rise < 0) pts.forEach(function (p) { if (p[1] <= easeY && p[1] >= corridor) p[0] = Math.min(Math.max(p[0], col - 12), col + 12); });
    var lengths = [0];
    for (i = 1; i < pts.length; i++) lengths.push(lengths[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
    var total = lengths[lengths.length - 1];
    return function (share) {
      var target = share * total, lo = 1, hi = lengths.length - 1;
      while (lo < hi) { var mid = (lo + hi) >> 1; if (lengths[mid] < target) lo = mid + 1; else hi = mid; }
      var a = pts[lo - 1], b = pts[lo], seg = lengths[lo] - lengths[lo - 1];
      var t = seg > 1e-12 ? Math.min(1, Math.max(0, (target - lengths[lo - 1]) / seg)) : 0;
      var dx = b[0] - a[0], dy = b[1] - a[1], dl = Math.hypot(dx, dy);
      return [a[0] + dx * t, a[1] + dy * t, dl > 1e-12 ? -dy / dl : 1, dl > 1e-12 ? dx / dl : 0];
    };
  }

  // Nothing in the window moves while held: the flies and the tabs' answers stand where they are.
  function hold(on) {
    held = !!on;
    if (win) win.classList.toggle("held", held);
    flights.forEach(function (a) { if (held) a.pause(); else a.play(); });
  }

  // fn() when the layout turns from the wide to the narrow or back (after the clips' own sources are chosen again).
  function layout(fn) { if (narrow && narrow.addEventListener) narrow.addEventListener("change", fn); }

  // Lays the two greeting lines above the text: a character at a time, 40 a second, when typed, else at once.
  function greet(typed) {
    if (!greeting) return;
    hushed = false;
    clearTimeout(typing);
    typing = null;
    var lines = WELCOME.greeting.map(function (w) { return el("div", "ln greet", typed ? "" : w); });
    greeting.replaceChildren.apply(greeting, lines);
    if (!typed) return;
    var at = 0, total = WELCOME.greeting.join("").length;
    (function step() {
      at++;
      var left = at;
      lines.forEach(function (l, n) {
        var w = WELCOME.greeting[n];
        l.textContent = w.slice(0, Math.max(0, Math.min(w.length, left)));
        left -= w.length;
      });
      typing = at < total ? setTimeout(step, TYPING) : null;
    })();
  }

  // Takes the greeting away until greet() is called: the opening's welcome greets only once its door has opened.
  function hush() {
    hushed = true;
    clearTimeout(typing);
    typing = null;
    if (greeting) greeting.replaceChildren();
  }

  // Whether white text between the shares `from` and `to` of the view's height, on a sky of five stops spread evenly
  // from its top to its bottom (as a linear gradient lays them), falls under 4.5:1 anywhere and so stands on the band
  // (--band-fill). check.py's banded is the same rule at the stops the text covers.
  function banded(stops, from, to) {
    var cols = stops.map(function (c) { return [1, 3, 5].map(function (k) { return parseInt(c.slice(k, k + 2), 16); }); });
    var worst = Infinity, a = Math.max(0, Math.min(from, to)), b = Math.min(1, Math.max(from, to));
    for (var n = 0; n <= 64; n++) {
      var at = (a + (b - a) * n / 64) * (cols.length - 1), k = Math.min(cols.length - 2, Math.floor(at)), f = at - k;
      var c = cols[k].map(function (v, j) { return v + (cols[k + 1][j] - v) * f; });
      worst = Math.min(worst, 1.05 / (luminance(c) + 0.05));
    }
    return worst < 4.5;
  }
  function luminance(c) {
    var lin = c.map(function (v) { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); });
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2];
  }

  // The greeting and the comment line stand on the band where the shown clip's sky is too light for them, judged over
  // the part of the film they lie on: their rows in the view are taken through the film's cover (a view wider than the
  // film cuts its top away, so the view's top shows a share of the film further down).
  function band() {
    if (!win || !greeting) return;
    var h = cur < 0 ? WELCOME : HIGHLIGHTS[cur], c = h && window.CLIPS && CLIPS[h.clip];
    var view = { w: win.clientWidth, h: win.clientHeight };
    if (!c || !c.sky || !view.w || !view.h) return;
    var film = isNarrow() && c.phone ? STANDING : WIDE, k = VIEW.cover(film, view);
    var share = function (y) { return (y - k.dy) / k.k / film.h; };
    var note = cur < 0 ? null : text.firstChild;
    var bottom = note ? text.offsetTop + note.offsetTop + note.offsetHeight : greeting.offsetTop + greeting.offsetHeight;
    win.classList.toggle("banded", banded(c.sky, share(greeting.offsetTop), share(bottom)));
  }

  return { mount: mount, greet: greet, hush: hush, banded: banded, highlights: highlights, welcome: welcome, layout: layout, show: show, tick: tick, hold: hold,
           get shown() { return cur; } };
})();

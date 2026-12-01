// The opening: a first visit opens on a plain terminal over the whole view, which the man comes up out of the lower
// edge to take by its corner and turn away from corner to corner, before he comes out of his door in the welcome clip.
//
// OPENING_DATA (opening-data.js, written with his film) holds the timeline's numbers and the film's: times are seconds
// from his first move; points are from the view's lower right corner, x to the right and y up, as sheet.js counts them.
// The pure part (corner, feet, state, box) is held to turn.py through sheet-vectors.json. run() is the opening at
// work, given everything it touches, so that it can be run with stand-ins; begin() lays it in the page.
window.OPENING = (function () {
  "use strict";
  var FPS = 24;
  var FLOOR = 700;      // milliseconds the plain terminal stands, at least, before he comes
  var STALL = 1500;     // milliseconds the film may stand before the opening is ended as a skip ends it
  var RUN_ON = 400;     // milliseconds the sheet takes to finish its turn when the opening is skipped
  var POLL = 50;        // milliseconds between two looks at whether everything has loaded
  var SETTLE = 200;     // milliseconds a view must stand after a change before the terminal's faces are painted again
  var STOOD = 1000;     // milliseconds the welcome clip may stand before the greeting comes without its door
  // When the bar's two quiet things come forward over the sheet (the ledger's ruling): Download three seconds after
  // his first move, while the plain terminal still stands; the wordmark when he has left the view.
  // The plain terminal, as #opening's HTML and CSS draw it (css/page.css).
  var GROUND = "#1e1e1e", INK = "#f2f2f2", CURSOR = "#9a9a9a";
  var FONT = "13px \"JetBrains Mono\", \"JetBrains Mono fallback\", ui-monospace, Menlo, monospace";
  var LINE = 18, PAD_TOP = 8, PAD_LEFT = 10, CURSOR_W = 8, CURSOR_H = 16, CURSOR_DROP = 3;

  function wh(view) { return Array.isArray(view) ? [view[0], view[1]] : [view.w, view.h]; }
  function pixel(v) { return window.VIEW.pixel({ w: v[0], h: v[1] }); }

  function mono(keys, rest) { return window.SHEET.mono(keys, rest); }
  function corner(t, view, data) { return window.SHEET.corner(t, view, data); }

  // Where his feet stand: his hand at the reach until he holds the corner, then on the corner; and while he comes up
  // out of the lower edge, the rise (the timeline's `up`) is added.
  function feet(t, view, data) {
    var v = wh(view), p = pixel(v), b = data.beats;
    var c = t < b.held ? [data.reach[0] * p, data.reach[1] * p] : corner(t, v, data);
    var rise = t < b.down ? mono(data.up)(t) * p : 0;
    return [c[0] - data.hand[0] * p, c[1] - data.hand[1] * p + rise];
  }

  // The opening at second t in a view; door is the welcome clip's own second its door begins to open.
  //   c, feet, p   the corner, his feet and one of his pixels, in points
  //   man          his film has a frame at t
  //   clip         the welcome clip plays (it starts under the sheet, before the corner lifts)
  //   text         the greeting is typed (half a second after the door has begun to open)
  //   done         no part of the sheet is left in the view
  //   download, word   the bar's Download and its wordmark stand over the sheet, together, once he has left the view
  function state(t, view, data, door) {
    var v = wh(view), p = pixel(v), c = corner(t, v, data), f = data.film, b = data.beats, fps = data.fps || FPS;
    return {
      t: t, c: c, feet: feet(t, v, data), p: p,
      man: t >= f.from && t < f.from + f.frames / fps,
      clip: t >= data.clip.start,
      text: t >= data.clip.start + door + data.clip.text_after_door,
      done: window.SHEET.gone(c, v, data.turn.radius * p, data.turn.tilt),
      download: t >= b.out,
      word: t >= b.out,
    };
  }

  // Where the film lies in the view, as SHEET's film() takes it ({x, y} its lower left): laid so that the point his
  // feet stand on (film.feet, in film pixels from the lower left of one half, x right and y up, as opening-data.js
  // gives it) lies on his feet, at film.px film pixels to one of his.
  function box(st, data) {
    var f = data.film, s = st.p / f.px;
    return { x: st.feet[0] - f.feet[0] * s, y: st.feet[1] - f.feet[1] * s, w: f.w * s, h: f.h * s };
  }

  // The first 24th at which the sheet is gone in the view.
  function end(view, data) {
    var v = wh(view), p = pixel(v), fps = data.fps || FPS;
    for (var k = 0; k <= 60 * fps; k++) {
      var t = k / fps;
      if (window.SHEET.gone(corner(t, v, data), v, data.turn.radius * p, data.turn.tilt)) return t;
    }
    return 60;
  }

  // The plain terminal drawn with canvas text exactly as #opening lays it, at the sheet's own backing scale, with its
  // cursor shown or not. Drawn once the face is loaded (run() waits for it), so it is the face the HTML shows.
  function face(view, dpr, when, cursorOff) {
    var v = wh(view), k = window.SHEET.scale(v, dpr), cv = document.createElement("canvas");
    cv.width = Math.max(1, Math.round(v[0] * k));
    cv.height = Math.max(1, Math.round(v[1] * k));
    var g = cv.getContext("2d");
    g.setTransform(cv.width / v[0], 0, 0, cv.height / v[1], 0, 0);
    g.fillStyle = GROUND;
    g.fillRect(0, 0, v[0], v[1]);
    g.font = FONT;
    g.textBaseline = "alphabetic";
    // The baseline where a line box of 18 lays it, as the browsers lay lines: the face's ascent and descent each a
    // whole point, and the leading above them the whole points of its half.
    var m = g.measureText("M");
    var asc = Math.round(m.fontBoundingBoxAscent || 13 * 1.02), desc = Math.round(m.fontBoundingBoxDescent || 13 * 0.3);
    var base = PAD_TOP + Math.floor((LINE - asc - desc) / 2) + asc, prompt = "you@mac ~ % ";
    g.fillStyle = INK;
    g.fillText(window.GATE.login(when), PAD_LEFT, base);
    g.fillText(prompt, PAD_LEFT, base + LINE);
    if (!cursorOff) {
      g.fillStyle = CURSOR;
      g.fillRect(PAD_LEFT + g.measureText(prompt).width, base + LINE + CURSOR_DROP - CURSOR_H, CURSOR_W, CURSOR_H);
    }
    return cv;
  }

  // The opening at work. o:
  //   view, dpr, data (OPENING_DATA by default), door   the view, its pixel ratio, the numbers, the clip's door second
  //   sheet, film, clip         SHEET.mount's sheet, the man's <video>, and the welcome clip (or a function giving it)
  //   now(), after(ms, fn)      the clock
  //   watch                     GATE.watch's: started() says whether it may still begin, give() gives the page at once
  //   font                      a promise of the terminal's face; face(view, dpr, when, off) draws it (face above)
  //   when                      the time the plain terminal's Last login line was counted from
  //   root, cover               <html>, and #opening, the HTML terminal the sheet takes the place of
  //   onShow()                  he first shows (the visit is seen); frame(state) after each drawing
  //   onClip()                  the welcome clip may play; onText(typed) the greeting comes, typed or at once
  //   onDone(how)               the opening is over and its things are gone: "whole", "skip", "lost" or "none" (it
  //                             never began, and the watch has given the page)
  // The film is the clock: the sheet is drawn on its frames, and after its last frame on now() in steps of a 24th,
  // until no part of the sheet is left. Gives {skip(), resize(view, dpr), hidden(on), lost(), at()}.
  function run(o) {
    var data = o.data || window.OPENING_DATA, fps = data.fps || FPS, door = o.door;
    var view = wh(o.view), dpr = o.dpr, sheet = o.sheet, film = o.film;
    var clipOf = typeof o.clip === "function" ? o.clip : function () { return o.clip; };
    var paint = o.face || face;
    var filmEnd = data.film.from + data.film.frames / fps;
    var phase = "loading";            // loading, starting, film, clock, skip, done, off
    var t = 0, first = true, clipped = false, texted = false, primed = false, fontOK = false;
    var hidden = false, hiddenAt = 0, lastFrame = 0, base = 0, baseT = 0, skipAt = 0, skipFrom = 0, skipTo = 0, doneAt = 0;
    var faces = null, cursorOff = false, clipAt = -1, clipMoved = 0;

    // The frame asked for last: a callback still asked for is worked for by Safari as long as the page stays, even on a
    // film taken out and emptied (about 7 % of a core), so it is let go of on every way out.
    var ask = 0;
    function clearFilm() {
      try { if (ask && film.cancelVideoFrameCallback) film.cancelVideoFrameCallback(ask); } catch (e) { /* gone */ }
      ask = 0;
      try { film.pause(); } catch (e) { /* a film that is gone */ }
      film.removeAttribute("src");
      if (film.load) film.load();
    }
    // It never began: the page was given back (or is given now), and nothing of the opening is kept.
    function off() {
      if (phase === "off" || phase === "done") return;
      phase = "off";
      faces = null;
      clearFilm();
      sheet.remove();
      o.onDone("none");
    }
    function finish(how) {
      if (phase === "off" || phase === "done") return;
      phase = "done";
      // The page is unlocked first, so that nothing that fails after it can leave the visitor unable to scroll.
      o.root.classList.remove("opening");
      doneAt = o.now();
      clipMoved = doneAt;
      faces = null;
      // Each step on its own, so that one that fails leaves the others done and onDone still called.
      [clearFilm, function () { sheet.remove(); }, function () { if (o.cover) o.cover.remove(); }].forEach(function (f) {
        try { f(); } catch (e) { /* the rest goes on */ }
      });
      o.onDone(how);
    }
    // Something in the drawing threw: the opening ends as a lost one does, and the page is given whole.
    function failed() {
      if (phase === "off" || phase === "done") return;
      o.root.classList.remove("opening");
      try { atDoor(); } catch (e) { /* the page is unlocked; the rest is best kept */ }
      try { finish("lost"); } catch (e) { phase = "done"; }
    }
    function clip() {
      if (!clipped) { clipped = true; o.onClip(); }
    }
    // The page as a skip leaves it: the clip a little before its door, playing, and the greeting standing.
    function atDoor() {
      var c = clipOf();
      if (c) c.currentTime = Math.max(0, door - 0.3);
      clip();
      if (!texted) { texted = true; o.onText(false); }
    }

    function lay() {
      sheet.size(view, dpr, pixel(view));
      paintFaces();
    }
    function paintFaces() {
      faces = [paint(view, dpr, o.when, false), paint(view, dpr, o.when, true)];
      sheet.face(faces[cursorOff ? 1 : 0]);
    }

    function draw(at) {
      t = at;
      var st = state(t, view, data, door);
      // The cursor blinks once a second, on first, as the HTML's does, until the corner lifts.
      var dark = t < data.beats.lift && Math.floor(t * 2) % 2 === 1;
      if (dark !== cursorOff) { cursorOff = dark; sheet.face(faces[dark ? 1 : 0]); }
      var him = st.man && phase === "film";
      sheet.film(him ? film : null, him ? box(st, data) : null);
      sheet.draw(st.c);
      if (first) { first = false; if (o.cover) o.cover.remove(); }
      if (o.frame) o.frame(st);
      if (st.clip) clip();
      if (st.done) finish(phase === "skip" ? "skip" : "whole");
    }

    function frame(_, meta) {
      if (phase !== "film") return;
      lastFrame = o.now();
      try { draw(data.film.from + meta.mediaTime); } catch (e) { failed(); return; }
      if (phase === "film") ask = film.requestVideoFrameCallback(frame);
    }

    // A 24th's beat while it runs: the clock after the film, the skip's run-on, the stall, and the greeting after.
    function beat() {
      if (phase === "off") return;
      try { step(); } catch (e) { failed(); }
      if (phase === "off" || (phase === "done" && texted)) return;
      o.after(1000 / fps, beat);
    }
    function step() {
      if (!hidden) {
        var now = o.now();
        if (phase === "film") {
          if (film.ended || t >= filmEnd - 1 / fps) { phase = "clock"; base = now; baseT = t; }
          else if (now - lastFrame >= STALL) skip();
        }
        if (phase === "clock") draw(baseT + (now - base) / 1000);
        else if (phase === "skip") {
          var w = Math.min(1, (now - skipAt) / RUN_ON);
          draw(skipFrom + (skipTo - skipFrom) * w);
          if (w >= 1) finish("skip");
        }
        if (phase === "done" && !texted) {
          // The greeting waits for the door on the clip's own clock, however far behind the opening's it runs. Only a
          // clip that has stood still for a second (stalled, or refused its play) once the greeting is due by the
          // opening's clock lets it come without the door.
          var c = clipOf(), at = c ? c.currentTime : 0, due = data.clip.start + door + data.clip.text_after_door;
          if (at !== clipAt) { clipAt = at; clipMoved = now; }
          var stood = !c || now - clipMoved >= STOOD;
          if ((c && at >= door + data.clip.text_after_door) || (stood && t + (now - doneAt) / 1000 >= due)) {
            texted = true;
            o.onText(true);
          }
        }
      }
    }

    function start() {
      phase = "starting";
      Promise.resolve(film.play()).then(function () {
        if (phase !== "starting") return;
        if (!o.watch.started()) { off(); return; }
        try {
          if (o.onShow) o.onShow();
          lay();
          phase = "film";
          lastFrame = o.now();
          // Put away between the play and its answer: the film stands, as setHidden stands it in the film.
          if (hidden) film.pause();
          ask = film.requestVideoFrameCallback(frame);
        } catch (e) { failed(); return; }
        beat();
      }, function () {
        if (phase !== "starting") return;
        o.watch.give();
        off();
      });
    }

    // Everything loaded, the terminal stood long enough, and the tab is seen: he comes.
    function poll() {
      if (phase !== "loading") return;
      var c = clipOf();
      if (!hidden && primed && fontOK && film.readyState >= 4 && c && c.readyState >= 2 && o.watch.stood() >= FLOOR) {
        start();
        return;
      }
      o.after(POLL, poll);
    }

    function skip() {
      if (phase === "loading" || phase === "starting") { o.watch.give(); off(); return; }
      if (phase !== "film" && phase !== "clock") return;
      atDoor();
      clearFilm();
      phase = "skip";
      skipAt = o.now();
      skipFrom = t;
      skipTo = Math.max(t, end(view, data));
    }

    function lost() {
      if (phase === "loading" || phase === "starting") { o.watch.give(); off(); return; }
      if (phase === "off" || phase === "done") return;
      atDoor();
      finish("lost");
    }

    function setHidden(on) {
      on = !!on;
      if (on === hidden) return;
      hidden = on;
      var now = o.now();
      if (on) {
        hiddenAt = now;
        if (phase === "film") film.pause();
        return;
      }
      var gap = now - hiddenAt;
      base += gap; skipAt += gap; lastFrame += gap; doneAt += gap; clipMoved += gap;
      if (phase === "film") Promise.resolve(film.play()).catch(function () { /* the stall ends it */ });
    }

    // While a window edge is dragged the view changes every frame: the sheet is laid again at once and the old faces
    // are stretched over it, and the faces are painted again only once the view has stood still for a moment.
    var relays = 0;
    function resize(v, d) {
      view = wh(v); dpr = d;
      if (phase !== "film" && phase !== "clock" && phase !== "skip") return;
      try {
        sheet.size(view, dpr, pixel(view));
        if (phase === "skip") skipTo = Math.max(t, end(view, data));
        draw(t);
      } catch (e) { failed(); return; }
      var mine = ++relays;
      o.after(SETTLE, function () {
        if (mine !== relays || (phase !== "film" && phase !== "clock" && phase !== "skip")) return;
        try { paintFaces(); draw(t); } catch (e) { failed(); }
      });
    }

    sheet.lost(lost);
    o.watch.given(function () { if (phase === "loading" || phase === "starting") off(); });
    Promise.resolve(o.font).then(function () { fontOK = true; }, function () { fontOK = true; });
    // The film is played a moment and stood again at its start, so that a browser that fetches a film only once it is
    // asked to play fetches it now, and one that refuses it says so before he is due.
    // The welcome clip under the terminal is primed the same way: iOS fetches no frame of a clip it was never asked to
    // play, whatever its preload. A clip whose play is refused stays at its metadata, and the watch gives the page.
    var welcome = clipOf();
    if (welcome && welcome.readyState < 2 && welcome.play) {
      Promise.resolve(welcome.play()).then(function () {
        if (!clipped) { welcome.pause(); welcome.currentTime = 0; }
      }, function () { /* refused: the watch decides */ });
    }
    Promise.resolve(film.play()).then(function () {
      if (phase !== "loading") return;
      film.pause();
      film.currentTime = 0;
      primed = true;
    }, function () {
      if (phase !== "loading") return;
      o.watch.give();
      off();
    });
    poll();

    return { skip: skip, resize: resize, hidden: setHidden, lost: lost, at: function () { return t; } };
  }

  // ---- in the page -------------------------------------------------------------------------------------------------

  // A copy of the bar laid over the sheet, whose Download and wordmark come forward at their times; the bar itself
  // lies under the sheet, in the same place, and takes the presses.
  function barCopy() {
    var top = document.querySelector("#window .top");
    if (!top) return { set: function () {}, remove: function () {} };
    var wrap = document.createElement("div");
    wrap.className = "opening-bar";
    wrap.setAttribute("aria-hidden", "true");
    wrap.inert = true;
    var copy = top.cloneNode(true);
    wrap.appendChild(copy);
    document.body.appendChild(wrap);
    var download = copy.querySelector(".download"), word = copy.querySelector(".word");
    return {
      set: function (st) {
        if (download) download.classList.toggle("on", st.download);
        if (word) word.classList.toggle("on", st.word);
      },
      remove: function () { wrap.remove(); },
    };
  }

  function seek(video, s) {
    return new Promise(function (ok) {
      if (Math.abs(video.currentTime - s) < 1e-3 && video.readyState >= 2) { ok(); return; }
      video.addEventListener("seeked", function () { ok(); }, { once: true });
      video.currentTime = s;
    });
  }
  function loaded(video) {
    return new Promise(function (ok) {
      if (video.readyState >= 2) ok();
      else video.addEventListener("loadeddata", function () { ok(); }, { once: true });
    });
  }

  // Lays the opening in the page, which has html.opening and the welcome clip standing ready under the terminal.
  // hooks: {clip() the welcome clip, onClip(), onText(typed)}. False when it cannot (no WebGL, no numbers): the caller
  // gives the page. With ?t=<s> it draws the opening's still at that second instead and holds there:
  // window.renderAt(t), window.TOTAL and window.ready, as a page made for stills has them.
  function begin(hooks) {
    var data = window.OPENING_DATA, watch = window.GATE && GATE.watching;
    var welcome = window.CLIPS && CLIPS.welcome, door = welcome && welcome.marks && welcome.marks.door;
    if (!data || !data.film || !watch || door == null) return false;
    var root = document.documentElement, cover = document.getElementById("opening");
    var canvas = document.createElement("canvas");
    canvas.className = "opening-sheet";
    canvas.setAttribute("aria-hidden", "true");
    var sheet = window.SHEET.mount(canvas, data.turn);
    if (!sheet) return false;
    var film = document.createElement("video");
    film.className = "opening-film";
    film.muted = true;
    film.playsInline = true;
    film.setAttribute("muted", "");
    film.setAttribute("playsinline", "");
    film.setAttribute("aria-hidden", "true");
    film.preload = "auto";
    film.src = data.film.src;
    document.body.appendChild(canvas);
    document.body.appendChild(film);
    var bar = barCopy();
    function viewNow() { return { w: root.clientWidth || innerWidth, h: innerHeight }; }
    function place(v) { canvas.style.width = v.w + "px"; canvas.style.height = v.h + "px"; }
    var v = viewNow(), font = document.fonts && document.fonts.load ? document.fonts.load(FONT) : null;
    place(v);
    var when = GATE.when || Date.now();

    var still = /[?&]t=(\d+(?:\.\d+)?)(&|$)/.exec(location.search);
    if (still) return stillAt(+still[1]);

    var ends = ["wheel", "touchmove", "keydown", "pointerdown"], r = null, over = false;
    function skip() { if (r) r.skip(); }
    function seenNow() { r.hidden(document.hidden); }
    // At most one laying a frame, however many resize events a drag of the window's edge sends.
    var turning = false;
    function turned() {
      if (turning) return;
      turning = true;
      requestAnimationFrame(function () {
        turning = false;
        if (over) return;
        var w = viewNow(); place(w); r.resize(w, window.devicePixelRatio || 1);
      });
    }
    r = run({
      view: v, dpr: window.devicePixelRatio || 1, data: data, door: door, sheet: sheet, film: film, clip: hooks.clip,
      now: function () { return performance.now(); }, after: function (ms, fn) { setTimeout(fn, ms); },
      watch: watch, font: font, when: when, root: root, cover: cover,
      onShow: function () { GATE.mark(GATE.store()); if (cover) cover.classList.add("shown"); },
      frame: bar.set, onClip: hooks.onClip, onText: hooks.onText,
      onDone: function () {
        over = true;
        ends.forEach(function (e) { removeEventListener(e, skip, true); });
        document.removeEventListener("visibilitychange", seenNow);
        removeEventListener("resize", turned);
        film.remove();
        bar.remove();
      },
    });
    // An opening over before it began (the watch gave the page before this script came) listens to nothing.
    if (over) return true;
    ends.forEach(function (e) { addEventListener(e, skip, { capture: true, passive: true }); });
    document.addEventListener("visibilitychange", seenNow);
    addEventListener("resize", turned);
    seenNow();
    return true;

    // The opening's still at second s: the sheet, his film and the welcome clip sought to it, the bar and the greeting
    // as they stand then. Nothing runs on and nothing is marked seen.
    function stillAt(s0) {
      watch.started();
      var p = data.clip.text_after_door;
      window.TOTAL = data.clip.start + door + p + 1;
      var clipNow = hooks.clip();
      var ready = Promise.all([Promise.resolve(font).catch(function () {}), loaded(film), loaded(clipNow)]).then(function () {
        sheet.size(v, window.devicePixelRatio || 1, pixel(wh(v)));
      });
      window.renderAt = function (s) {
        return ready.then(function () {
          var st = state(s, v, data, door);
          return Promise.all([seek(film, Math.max(0, Math.min(s - data.film.from, (data.film.frames - 1) / (data.fps || FPS)))),
            seek(clipNow, Math.max(0, s - data.clip.start))]).then(function () {
            bar.set(st);
            if (st.text) {
              hooks.onText(false);
              // The loop stays held in a still (its clip stands at the second sought), and a held window stands its
              // lines' fade-in at nothing; the greeting is shown as it stands by then.
              var win = document.getElementById("window");
              if (win) win.classList.remove("held");
            }
            if (cover) cover.remove();
            if (st.done) { canvas.style.visibility = "hidden"; return; }
            canvas.style.visibility = "";
            sheet.face(face(v, window.devicePixelRatio || 1, GATE.when || Date.now(), s < data.beats.lift && Math.floor(s * 2) % 2 === 1));
            sheet.film(st.man ? film : null, st.man ? box(st, data) : null);
            sheet.draw(st.c);
          });
        });
      };
      window.ready = window.renderAt(s0);
      return true;
    }
  }

  return { mono: mono, corner: corner, feet: feet, state: state, box: box, end: end, face: face, run: run, begin: begin };
})();

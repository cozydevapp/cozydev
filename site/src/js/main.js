// The page's first sheet at work: the loop over the window's two clips, the choices, the pause, and the one held
// state that every moving thing on the page answers to.
//
// The page is held while it is hidden or paused by #pause; html.held is set, and SKY, CLOUDS, the window and whoever
// asked through MAIN.held are told. The loop is held for more: also while the window is out of view, under
// reduced motion and while the opening keeps the welcome clip ready. Each is one reason among the others, so one reason ending never lets go of a hold another
// still needs. Nothing ticks while the loop is held.
window.MAIN = (function () {
  "use strict";
  var TICK_MS = 125, FADE_MS = 1400, STALL_MS = 6000;

  // The reasons, and what they add up to: the page held (hidden, paused) and the loop held (that, or the window out
  // of view, or reduced motion). tell({page, loop}) is called when either changes.
  // The window counts as out of view until the first word says otherwise.
  function Holds(tell) {
    var why = { hidden: false, paused: false, away: true, still: false, opening: false }, last = null;
    this.set = function (reason, on) {
      why[reason] = !!on;
      var page = why.hidden || why.paused, now = { page: page, loop: page || why.away || why.still || why.opening };
      if (last && last.page === now.page && last.loop === now.loop) return;
      last = now;
      tell(now);
    };
    this.is = function (reason) { return why[reason]; };
  }

  var heldFns = [], viewFns = [], state = { page: false, loop: true }, inView = false;
  var api = {
    Holds: Holds,
    // fn(held) now and at each change of the page's held state.
    held: function (fn) { heldFns.push(fn); fn(state.page); },
    // fn(inView) now and at each change of whether the window is in view.
    windowInView: function (fn) { viewFns.push(fn); fn(inView); },
  };
  if (typeof document === "undefined" || !document.getElementById || !window.WINDOW || !WINDOW.mount()) return api;

  var root = document.documentElement, win = document.getElementById("window");
  var pause = document.getElementById("pause");
  var reduce = window.matchMedia ? matchMedia("(prefers-reduced-motion: reduce)") : null;
  var videos = [].slice.call(win.querySelectorAll("video.scene"));
  var ticker = 0, current = 0, looped = -1;

  var loop = new STAGE.Loop({
    clips: videos, highlights: WINDOW.highlights(), fade: FADE_MS, stall: STALL_MS,
    now: function () { return performance.now(); },
    after: function (ms, fn) { setTimeout(fn, ms); },
    // A clip that leads the round (i is -1) is no highlight: `current` stays on the highlight shown before it, the first
    // one at the start, so that reduced motion and a turned layout fall back to a highlight.
    show: function (i, clip) { looped = i; if (i >= 0) current = i; WINDOW.show(i, clip); },
  });

  // The opening leads the round with the welcome clip: it is fetched and stands on its first frame while `opening`
  // holds the loop (not the page), and plays when go() lets the hold end. The round goes on from the first highlight,
  // Another tab, though it is of the same theme: the round as the choices list it.
  api.lead = function () {
    holds.set("opening", true);
    loop.lead(WINDOW.welcome(), 0);
    return loop.shown;
  };
  api.go = function () { holds.set("opening", false); };

  function tick() { loop.tick(); WINDOW.tick(); }

  var holds = new Holds(function (now) {
    var pageChanged = now.page !== state.page;
    state = now;
    loop.hold(now.loop);
    WINDOW.hold(now.loop);
    clearInterval(ticker);
    ticker = now.loop ? 0 : setInterval(tick, TICK_MS);
    if (!pageChanged) return;
    root.classList.toggle("held", now.page);
    if (window.SKY) SKY.hold(now.page);
    if (window.CLOUDS) CLOUDS.hold(now.page);
    heldFns.forEach(function (fn) { fn(now.page); });
  });

  // Reduced motion: the stills, the text as it stands at the end, and the answer without the flight. Leaving it, the
  // loop takes up the highlight that is shown.
  function still(on) {
    root.classList.toggle("still", on);
    holds.set("still", on);
    if (on) WINDOW.show(current, null);
    else if (looped === current) WINDOW.show(current, loop.shown);
    else loop.go(current);
  }

  // #pause says what it will do: pause the motion, or play it.
  function paused(on) {
    holds.set("paused", on);
    var words = on ? "Play the motion" : "Pause the motion", icon = pause.querySelector("path");
    pause.setAttribute("aria-label", words);
    pause.title = words;
    icon.setAttribute("d", on ? "M3.5 2.2v7.6L10 6z" : "M3.5 2.5v7M8.5 2.5v7");
    icon.setAttribute("fill", on ? "currentColor" : "none");
    icon.setAttribute("stroke-width", on ? "0" : "2");
  }

  var quiet = 0;
  [].slice.call(document.querySelectorAll("#choices button:not(#pause)")).forEach(function (b, i) {
    b.addEventListener("click", function () {
      // The highlight's sentence is read aloud only for a choice, and again for the same one: #caption is always polite,
      // and its words are written a moment after the press, once the switch below has emptied it.
      var cap = document.getElementById("caption");
      if (cap) { clearTimeout(quiet); cap.textContent = ""; quiet = setTimeout(function () { cap.textContent = HIGHLIGHTS[i].caption; }, 100); }
      // The switch stays inside the press, where iOS allows a clip to play.
      if (holds.is("still")) { current = i; WINDOW.show(i, null); } else loop.go(i);
    });
  });
  if (pause) { pause.addEventListener("click", function () { paused(!holds.is("paused")); }); paused(false); }
  // The layout turned across the width the narrow layout starts at: the clip that plays is of the other crop, so the
  // highlight that is shown starts again with the right one (the next highlight would take it by itself).
  // Under reduced motion the loop forgets the old crop's files as well, so they do not come back when motion does.
  WINDOW.layout(function () { loop.reload(); if (holds.is("still")) WINDOW.show(current, null); });
  // A click on the window starts a clip that was refused its play (iOS in Low Power Mode plays on a touch).
  win.addEventListener("click", function () { loop.tap(); });

  document.addEventListener("visibilitychange", function () { holds.set("hidden", document.hidden); });
  // A page brought back from the back-forward cache: its state is read again, and the loop is asked to play.
  addEventListener("pageshow", function (e) {
    holds.set("hidden", document.hidden);
    if (e.persisted) loop.hold(state.loop);
  });
  holds.set("hidden", document.hidden);

  // The loop waits for the first word of whether the window is in view, whatever the page's state.
  function seen(on) {
    if (on === inView) return;
    inView = on;
    holds.set("away", !on);
    viewFns.forEach(function (fn) { fn(on); });
  }
  if (window.IntersectionObserver) {
    new IntersectionObserver(function (entries) { seen(entries[entries.length - 1].isIntersecting); }).observe(win);
  } else seen(true);

  // The opening (opening.js) turns the plain terminal away over the welcome clip, which stands ready under it from the
  // start and plays when the opening says. Without it after all (the head's watch gave up, the film was refused, a
  // press came before he did, or the opening cannot be laid), the page is as it is without one.
  function opening() {
    var watch = window.GATE && GATE.watching;
    WINDOW.hush();
    api.lead();
    function plain() { api.go(); loop.go(0); WINDOW.greet(false); }
    if (!watch) { root.classList.remove("opening"); plain(); return; }
    watch.given(plain);
    var laid = window.OPENING && OPENING.begin({
      clip: function () { return loop.shown; },
      onClip: api.go,
      onText: function (typed) { WINDOW.greet(typed); },
    });
    if (!laid) watch.give();
  }

  // ?show=<n> shows highlight n (-1, the welcome) as reduced motion shows it, and holds there: a hook for stills.
  var hook = /[?&]show=(-?\d)(&|$)/.exec(location.search);
  if (hook) {
    current = +hook[1];
    still(true);
    return api;
  }
  var startStill = !!(reduce && reduce.matches);
  if (startStill) still(true);
  else if (root.classList.contains("opening")) opening();
  else loop.go(0);
  if (reduce && reduce.addEventListener) reduce.addEventListener("change", function () { still(reduce.matches); });

  return api;
})();

// Whether this visit gets the opening, and the watch that gives the page back if it does not start. Read in the head,
// before anything is drawn: the head's own script asks wants(), sets html.opening and starts the watch, so a script
// that never arrives can never leave the plain terminal standing.
window.GATE = (function () {
  "use strict";
  var KEY = "cozydev.opening";

  // o: {query: "0" | "1" | null, reduced, seen, hash, nav, webgl, frames, film}. Nothing the address says can play it
  // where it cannot be shown: under reduced motion, without WebGL, without the video frame callbacks that are its clock,
  // or without the man's film (opening-data.js). Otherwise ?opening=0 keeps it and ?opening=1 plays it, and without
  // either it is a first visit's alone: not seen before, not opened at a place below the first sheet, not a reload or
  // a step back.
  function wants(o) {
    if (o.reduced || !o.webgl || !o.frames || !o.film) return false;
    if (o.query === "0") return false;
    if (o.query === "1") return true;
    return !o.seen && !o.hash && o.nav !== "reload" && o.nav !== "back_forward";
  }

  // What the address asks of the opening: "0", "1" or null. A page asked for one of its stills (?show=) never gets
  // it, whatever else the address says: stills and the measure pages are of the page without it.
  function query(search) {
    if (/[?&]show=/.test(search)) return "0";
    var asked = /[?&]opening=([01])(&|$)/.exec(search);
    return asked ? asked[1] : null;
  }

  // The browser's storage, or null where even asking for it throws (a private window, storage turned off).
  function store() {
    try { return window.localStorage || null; } catch (e) { return null; }
  }
  function seen(storage) {
    try { return !!storage && storage.getItem(KEY) === "1"; } catch (e) { return false; }
  }
  function mark(storage) {
    try { if (storage) storage.setItem(KEY, "1"); } catch (e) { /* not kept: the next visit is a first one */ }
  }

  // The plain terminal's first line, as a Mac writes it, four minutes before `when` (a Date or milliseconds), in the
  // visitor's own time: `Last login: Mon Nov  3 11:28:03 on ttys000` (the day padded to two places, as ctime does).
  var DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  var MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  function login(when) {
    var d = new Date(+when - 4 * 60 * 1000);
    function two(n) { return (n < 10 ? "0" : "") + n; }
    return "Last login: " + DAYS[d.getDay()] + " " + MONTHS[d.getMonth()] + " " + (d.getDate() < 10 ? " " : "") + d.getDate() +
      " " + two(d.getHours()) + ":" + two(d.getMinutes()) + ":" + two(d.getSeconds()) + " on ttys000";
  }

  // o: {root, now, every, hidden, limit}. Counts the time the page is shown, and unless started() is called within
  // `limit` of it, takes `opening` off root, once: the terminal fades and the page stands. every(fn) calls fn now and
  // then and gives back a function that stops it; tick() is also to be called when the page is hidden or shown again.
  // give() gives the page at once; given(fn) calls fn when the page was given back (at once if it already was);
  // stood() is the time shown so far.
  // A gap between two ticks counts whole when the page was shown at both, however long: a long task on a slow phone
  // is time the visitor looks at the terminal. A gap with the page hidden at either end does not count, so a tab that
  // was put away is not given up on while away. A machine that slept with the page shown counts its sleep and wakes to
  // the page given, which is the page as it is without an opening.
  function watch(o) {
    var counted = 0, last = o.now(), shown = !o.hidden(), state = "waiting", fns = [], stop = null;
    function add() {
      var t = o.now(), now = !o.hidden();
      if (shown && now) counted += Math.max(0, t - last);
      last = t;
      shown = now;
    }
    function end() { if (stop) { stop(); stop = null; } }
    function give() {
      if (state !== "waiting") return;
      state = "given";
      end();
      o.root.classList.remove("opening");
      fns.splice(0).forEach(function (fn) { fn(); });
    }
    var self = {
      tick: function () {
        if (state !== "waiting") return;
        add();
        if (counted >= o.limit) give();
      },
      // True when the opening may go on: the page was not given back first.
      started: function () {
        if (state === "given") return false;
        state = "started";
        end();
        fns.length = 0;               // the page is never given back now; what waited for that is let go
        return true;
      },
      stood: function () { if (state === "waiting") add(); return counted; },
      give: give,
      given: function (fn) { if (state === "given") fn(); else fns.push(fn); },
    };
    if (o.every) stop = o.every(self.tick);
    return self;
  }

  return { wants: wants, query: query, store: store, seen: seen, mark: mark, login: login, watch: watch };
})();

// Which clip the page's window shows and which clips play. Pure logic with no DOM, so it can be tested alone; the page
// (main.js) hands it two video elements, the highlights, a clock and a timer, and what to do when a highlight has become
// the one shown.
//
// Two faults in the sketch shaped it: a switch arriving within about a second of another paused the clip just shown, and
// fifteen clips played at once, more than Safari decodes, so some never started. So a switch never pauses the shown
// clip, however close switches come; a clip refused its play (iOS Low Power Mode) or never answered shows its still and
// starts as soon as it can; a clip that stands still for a while gives way to the next, so the loop never ends on a
// frozen picture; and a number of cards play at most, of the ones in view.
window.STAGE = (function () {
  "use strict";

  // The loop: two clips, the one that shows and the one that fades out or is fetching what comes next.
  //   o.clips      two objects with a video element's own surface (src, poster, preload, paused, ended, currentTime,
  //                onended, play(), pause())
  //   o.highlights [{src, poster}]
  //   o.now()      milliseconds; o.after(ms, fn) the timer
  //   o.show(i, clip) called when highlight i has become the one shown
  //   o.fade       milliseconds a leaving clip keeps playing while the page fades it
  //   o.stall      milliseconds a shown clip may stand before the next takes its turn
  function Loop(o) {
    var self = this;
    var clips = o.clips, hl = o.highlights;
    var NONE = -2;                 // a clip given nothing (-1 is the leading clip)
    var wants = [NONE, NONE];      // which highlight each clip has been given
    var asking = [false, false];   // a play of the clip has been asked and not yet answered
    var shown = -1, index = -1;    // the shown clip's place in clips, and its highlight
    var turn = 0;                  // numbers the switches
    var held = false;
    var lead = null, leadNext = 0;   // the clip outside the round, and the highlight that follows it
    var worked = false, faded = false;   // the shown clip has been seen to play; its switch's fade has passed
    var idle = 0, seen = 0, lastTick = o.now(), lastTry = -1e9;

    Object.defineProperty(this, "shown", { get: function () { return shown < 0 ? null : clips[shown]; } });

    // The clip of highlight i; -1 is the leading clip. And the highlight that follows i.
    function source(i) { return i < 0 ? lead : hl[i]; }
    function after(i) { return i < 0 ? leadNext : (i + 1) % hl.length; }

    function give(k, i, preload) {
      if (wants[k] === i) return;
      wants[k] = i;
      clips[k].src = source(i).src;
      clips[k].preload = preload;
    }

    // Ask a clip to play without waiting for the answer. An answer for a clip that no longer shows (or while the
    // page is held) pauses it again; a refusal leaves the still standing.
    function play(k) {
      var p;
      lastTry = o.now();
      asking[k] = true;
      try { p = clips[k].play(); } catch (e) { p = null; }
      if (!p || !p.then) { asking[k] = false; return; }
      p.then(function () {
        asking[k] = false;
        if ((k !== shown || held) && !clips[k].paused) clips[k].pause();
        else if (k === shown) { worked = true; ahead(); }
      }, function () { asking[k] = false; });
    }

    // Fetch the next highlight's clip on the one that left, but only once the shown clip has been seen to play and the
    // leaving clip has faded: on a slow line, or where plays are refused, nothing is fetched ahead and nothing is
    // fetched again and again.
    function ahead() {
      if (!worked || !faded || shown < 0) return;
      give(1 - shown, after(index), "auto");
    }

    this.go = function (i) {
      if (i === index && shown >= 0) { self.tap(); return; }
      var k = shown < 0 ? 0 : 1 - shown, other = 1 - k, mine = ++turn;
      // A clip that already holds this highlight (fetched ahead, or the one that just left) may stand part way in:
      // a highlight that becomes the shown one always starts from its beginning.
      if (wants[k] === i && clips[k].currentTime) clips[k].currentTime = 0;
      give(k, i, "auto");
      clips[k].poster = source(i).poster || "";
      shown = k; index = i;
      worked = false; faded = false;
      idle = 0; seen = clips[k].currentTime; lastTick = o.now();
      o.show(i, clips[k]);
      if (!held) play(k);
      // The clip that left plays on while the page fades it, then rests and fetches what comes next. A timer of an
      // older switch does nothing: its clip may be the shown one again.
      o.after(o.fade, function () {
        if (mine !== turn) return;
        if (!clips[other].paused) clips[other].pause();
        faded = true;
        ahead();
      });
    };

    // A clip outside the round is shown first, as a highlight; the round goes on from highlight `next` when it ends.
    this.lead = function (source, next) {
      lead = source; leadNext = next;
      self.go(-1);
    };

    // The highlights' files changed (the layout turned across the narrow width): neither clip's file is kept, and the
    // shown highlight starts again from its new one on the other clip.
    this.reload = function () {
      if (shown < 0) return;
      var i = index;
      wants = [NONE, NONE]; index = NONE;
      self.go(i);
    };

    this.tick = function () {
      var t = o.now(), dt = t - lastTick;
      lastTick = t;
      if (held || shown < 0) return;
      var c = clips[shown];
      if (c.currentTime !== seen) { seen = c.currentTime; idle = 0; worked = true; ahead(); } else idle += dt;
      if (idle >= o.stall) { self.go(after(index)); return; }
      if (c.paused && !c.ended && !asking[shown] && t - lastTry >= 1000) play(shown);
    };

    this.hold = function (on) {
      held = !!on;
      lastTick = o.now();
      if (held) {
        clips.forEach(function (c) { if (!c.paused) c.pause(); });
      } else if (shown >= 0 && clips[shown].paused && !clips[shown].ended) {
        play(shown);
      }
    };

    this.tap = function () {
      if (held || shown < 0) return;
      if (clips[shown].paused && !clips[shown].ended) play(shown);
    };

    clips.forEach(function (c, k) {
      c.onended = function () { if (k === shown) self.go(after(index)); };
    });
  }

  // The cards: of the keys in view, the first `most` to have come into view play, the rest stand on their stills.
  //   o.most       how many may play; o.play(key), o.pause(key)
  function Cards(o) {
    var most = o.most, held = false, order = [], playing = {};

    function apply() {
      var want = {};
      if (!held) order.slice(0, most).forEach(function (k) { want[k] = true; });
      Object.keys(playing).forEach(function (k) {
        if (!want[k]) { delete playing[k]; o.pause(k); }
      });
      Object.keys(want).forEach(function (k) {
        if (!playing[k]) { playing[k] = true; o.play(k); }
      });
    }

    this.seen = function (key, inView) {
      var at = order.indexOf(key);
      if (inView && at < 0) order.push(key);
      else if (!inView && at >= 0) order.splice(at, 1);
      apply();
    };
    this.room = function (n) { most = n; apply(); };
    this.hold = function (on) { held = !!on; apply(); };
  }

  return { Loop: Loop, Cards: Cards };
})();

// The opening's sheet: the plain terminal over the whole view, turned from its lower right corner by the one formula
// the private notes' turn.py gives Blender, and drawn with WebGL.
// The maths (corner, front, fold, curl, gone) takes turn.py's arguments and gives its results, and the page is held
// to it through site/tools/sheet-vectors.json. Points are from the view's lower right corner, x to the right and y
// up; a view is [w, h] or {w, h}. The drawing: SHEET.mount(canvas) gives a sheet, or null without WebGL.
window.SHEET = (function () {
  "use strict";

  function wh(view) { return Array.isArray(view) ? [view[0], view[1]] : [view.w, view.h]; }

  // The view's diagonal from the lower right toward the upper left, as a unit way, and its length.
  function diagonal(view) {
    var v = wh(view), L = Math.hypot(v[0], v[1]);
    return { d: [-v[0] / L, v[1] / L], L: L };
  }

  // The monotone cubic through the keys: it never overshoots between them, holds the first value before the first
  // key and runs on at its last slope past the last. With rest it sets off from the first key standing still.
  function mono(keys, rest) {
    var T = keys.map(function (k) { return +k[0]; }), V = keys.map(function (k) { return +k[1]; });
    var n = T.length, d = [], m = [], i;
    for (i = 0; i < n - 1; i++) d.push((V[i + 1] - V[i]) / (T[i + 1] - T[i]));
    m.push(d[0]);
    for (i = 1; i < n - 1; i++) m.push(d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]));
    m.push(d[n - 2]);
    if (rest) m[0] = 0;
    return function (t) {
      if (t <= T[0]) return V[0];
      if (t >= T[n - 1]) return V[n - 1] + (t - T[n - 1]) * m[n - 1];
      var j = 0;
      while (t > T[j + 1]) j++;
      var h = T[j + 1] - T[j], u = (t - T[j]) / h, u2 = u * u, u3 = u2 * u;
      return (2 * u3 - 3 * u2 + 1) * V[j] + (u3 - 2 * u2 + u) * h * m[j] + (-2 * u3 + 3 * u2) * V[j + 1] + (u3 - u2) * h * m[j + 1];
    };
  }

  // C(t): the corner lies still until the lift, comes up to his hand by the hold, then goes along the diagonal.
  function corner(t, view, tl) {
    var b = tl.beats, v = wh(view), p = window.VIEW.pixel({ w: v[0], h: v[1] });
    var rx = tl.reach[0] * p, ry = tl.reach[1] * p;
    if (t <= b.lift) return [0, 0];
    if (t < b.held) {
      var s = (t - b.lift) / (b.held - b.lift), k = s * s * (3 - 2 * s);
      return [k * rx, k * ry];
    }
    var g = diagonal(view), w = mono(tl.way, !!tl.way_from_rest)(t) * g.L;
    return [rx + w * g.d[0], ry + w * g.d[1]];
  }

  // The corner's unit way d, the normal n to it and its length u; a corner still in its place takes the diagonal.
  function fold(c, view) {
    var u = Math.hypot(c[0], c[1]);
    var d = u < 1e-3 ? diagonal(view).d : [c[0] / u, c[1] / u];
    return { d: d, n: [-d[1], d[0]], u: u };
  }

  // How far the fold's front has come when the corner is u along its way (R the roll's radius, tilt in degrees).
  function front(u, R, tilt) {
    if (u <= 0) return 0;
    if (u >= Math.PI * R) {
      var c = Math.cos(tilt * Math.PI / 180);
      return (u + Math.PI * R * c) / (1 + c);
    }
    var lo = 0, hi = Math.PI * R;
    for (var i = 0; i < 60; i++) {
      var mid = (lo + hi) / 2;
      if (mid - R * Math.sin(mid / R) < u) lo = mid; else hi = mid;
    }
    return (lo + hi) / 2;
  }

  // Where a point a behind the front comes to along the way, and how high it stands.
  function lay(a, F, R, tilt) {
    if (a <= 0) return [F - a, 0];
    if (a <= Math.PI * R) return [F - R * Math.sin(a / R), R * (1 - Math.cos(a / R))];
    var over = a - Math.PI * R, r = tilt * Math.PI / 180;
    return [F + over * Math.cos(r), 2 * R + over * Math.sin(r)];
  }

  // A point (x, y) of the flat sheet where the turn lays it: [x, y, z], z its height over the page.
  function curl(x, y, c, view, R, tilt) {
    var f = fold(c, view), F = front(f.u, R, tilt);
    var u = x * f.d[0] + y * f.d[1], w = x * f.n[0] + y * f.n[1], a = F - u;
    var l = a > 0 ? lay(a, F, R, tilt) : [u, 0];
    return [l[0] * f.d[0] + w * f.n[0], l[0] * f.d[1] + w * f.n[1], l[1]];
  }

  // True when no part of the sheet lies in the view: along each line across the fold, every point the line has in
  // the sheet is laid beyond where the view ends on it. Until the front has passed the whole view some flat part is
  // still in it.
  function gone(c, view, R, tilt) {
    var v = wh(view), f = fold(c, view), F = front(f.u, R, tilt);
    var quad = [[0, 0], [-v[0], 0], [-v[0], v[1]], [0, v[1]]].map(function (q) {
      return [q[0] * f.d[0] + q[1] * f.d[1], q[0] * f.n[0] + q[1] * f.n[1]];
    });
    if (F <= Math.max.apply(null, quad.map(function (q) { return q[0]; }))) return false;
    var ws = quad.map(function (q) { return q[1]; }), lo = Math.min.apply(null, ws), hi = Math.max.apply(null, ws);
    var steps = Math.max(1, Math.ceil((hi - lo) / 0.5)), lines = ws.slice(), i, k;
    for (i = 0; i <= steps; i++) lines.push(lo + (hi - lo) * i / steps);
    var half = Math.PI * R / 2;
    for (k = 0; k < lines.length; k++) {
      var w = lines[k], us = [];
      for (i = 0; i < 4; i++) {
        var p0 = quad[i], p1 = quad[(i + 1) % 4];
        if (Math.min(p0[1], p1[1]) - 1e-9 <= w && w <= Math.max(p0[1], p1[1]) + 1e-9)
          us.push(Math.abs(p1[1] - p0[1]) < 1e-12 ? p0[0] : p0[0] + (p1[0] - p0[0]) * (w - p0[1]) / (p1[1] - p0[1]));
      }
      if (!us.length) continue;
      var umin = Math.min.apply(null, us), umax = Math.max.apply(null, us);
      var a0 = F - umax, a1 = F - umin;
      var nearest = Math.min(lay(a0, F, R, tilt)[0], lay(a1, F, R, tilt)[0]);
      if (a0 <= half && half <= a1) nearest = Math.min(nearest, F - R);
      if (nearest <= umax) return false;
    }
    return true;
  }

  // ---- the drawing ----------------------------------------------------------------------------------------------

  var STEP = 8;                       // points between the grid's lines
  var BACK = [0x6c / 255, 0x6e / 255, 0x7a / 255];
  // stage.py's key light, at (-6, 15, 30) units of 100 points from the view's lower left: up and out to the left
  var LIGHT = [-600, 1500, 3000];
  var LOOK = {                        // set against Blender's frames of the same seconds (task 8's ledger)
    base: 0.6,                        // the light's floor under the lambert term: Blender's lamp is large and soft
    back: 1.165,                      // the back's colour at full light, a share of #6c6e7a
    frontDark: 1,                     // how much of the light's fall the face shows, from its flat colour
    bandFrom: 0.53,                   // the shadow on the page: full from the roll's edge to this many radii out,
    bandTo: 2.31,                     // fading to nothing here, both for a light that falls one point out a point down
    shade: 0.82,                      // and this dark where it is full
  };

  var CURL = [
    "uniform vec2 u_d; uniform vec2 u_n; uniform float u_F; uniform float u_R; uniform float u_tilt;",
    "vec2 lay(float a) {",
    "  if (a <= 0.0) return vec2(u_F - a, 0.0);",
    "  float roll = 3.14159265 * u_R;",
    "  if (a <= roll) return vec2(u_F - u_R * sin(a / u_R), u_R * (1.0 - cos(a / u_R)));",
    "  float over = a - roll;",
    "  return vec2(u_F + over * cos(u_tilt), 2.0 * u_R + over * sin(u_tilt));",
    "}",
    // the face's outward normal, in plan (along u) and up (z)
    "vec2 normalAt(float a) {",
    "  if (a <= 0.0) return vec2(0.0, 1.0);",
    "  if (a <= 3.14159265 * u_R) { float th = a / u_R; return vec2(sin(th), cos(th)); }",
    "  return vec2(sin(u_tilt), -cos(u_tilt));",
    "}",
  ].join("\n");

  var SHEET_VS = [
    "precision highp float;",
    "attribute vec2 a_at; uniform vec2 u_view; uniform float u_deep;",
    CURL,
    "varying vec2 v_at; varying vec3 v_p;",
    "void main() {",
    "  v_at = a_at;",
    "  float u = dot(a_at, u_d), w = dot(a_at, u_n);",
    "  vec2 l = lay(u_F - u);",
    "  vec2 p = l.x * u_d + w * u_n;",
    "  v_p = vec3(p, l.y);",
    "  gl_Position = vec4((p.x + u_view.x) / u_view.x * 2.0 - 1.0, p.y / u_view.y * 2.0 - 1.0, -l.y / u_deep, 1.0);",
    "}",
  ].join("\n");

  var SHEET_FS = [
    "precision highp float;",
    "uniform vec2 u_view; uniform sampler2D u_face; uniform vec3 u_light; uniform vec3 u_back;",
    "uniform float u_base; uniform float u_backGain; uniform float u_frontDark;",
    CURL,
    "varying vec2 v_at; varying vec3 v_p;",
    "float lit(vec3 n) { return u_base + (1.0 - u_base) * max(dot(n, normalize(u_light - v_p)), 0.0); }",
    "void main() {",
    "  vec2 nu = normalAt(u_F - dot(v_at, u_d));",
    "  vec3 n = vec3(nu.x * u_d, nu.y);",
    "  if (gl_FrontFacing) {",
    "    float k = lit(n) / lit(vec3(0.0, 0.0, 1.0));",
    "    vec3 face = texture2D(u_face, vec2((v_at.x + u_view.x) / u_view.x, v_at.y / u_view.y)).rgb;",
    "    gl_FragColor = vec4(face * mix(1.0, k, u_frontDark), 1.0);",
    "  } else {",
    "    gl_FragColor = vec4(min(u_back * u_backGain * lit(-n), 1.0), 1.0);",
    "  }",
    "}",
  ].join("\n");

  // The shadow on the page: a band along the fold on the side the sheet has left, darkest under the roll.
  var BAND_VS = [
    "precision highp float;",
    "attribute vec2 a_at; uniform vec2 u_view; uniform vec2 u_d; uniform vec2 u_n; uniform float u_near; uniform float u_far;",
    "varying float v_u;",
    "void main() {",
    "  float u = mix(u_far, u_near, a_at.x); float w = a_at.y;",
    "  v_u = u;",
    "  vec2 p = u * u_d + w * u_n;",
    "  gl_Position = vec4((p.x + u_view.x) / u_view.x * 2.0 - 1.0, p.y / u_view.y * 2.0 - 1.0, 0.0, 1.0);",
    "}",
  ].join("\n");

  var BAND_FS = [
    "precision highp float;",
    "uniform float u_edge; uniform float u_R; uniform float u_from; uniform float u_to; uniform float u_shade;",
    "varying float v_u;",
    "void main() {",
    "  float a = u_shade * (1.0 - smoothstep(u_from, u_to, (u_edge - v_u) / u_R));",
    "  gl_FragColor = vec4(0.0, 0.0, 0.0, a);",
    "}",
  ].join("\n");

  // The man's film: colour in the left half, his mask in the right; laid premultiplied in front of everything.
  var FILM_VS = [
    "precision highp float;",
    "attribute vec2 a_at; uniform vec2 u_view; uniform vec4 u_box; varying vec2 v_uv;",
    "void main() {",
    "  v_uv = a_at;",
    "  vec2 p = u_box.xy + a_at * u_box.zw;",
    "  gl_Position = vec4((p.x + u_view.x) / u_view.x * 2.0 - 1.0, p.y / u_view.y * 2.0 - 1.0, 0.0, 1.0);",
    "}",
  ].join("\n");

  var FILM_FS = [
    "precision highp float;",
    "uniform sampler2D u_film; varying vec2 v_uv;",
    "void main() {",
    "  vec2 uv = vec2(v_uv.x * 0.5, 1.0 - v_uv.y);",
    "  vec3 colour = texture2D(u_film, uv).rgb;",
    "  float a = texture2D(u_film, uv + vec2(0.5, 0.0)).r;",
    "  gl_FragColor = vec4(colour * a, a);",
    "}",
  ].join("\n");

  function program(gl, vs, fs) {
    function shader(type, src) {
      var s = gl.createShader(type);
      gl.shaderSource(s, src); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS) && !gl.isContextLost()) throw new Error(gl.getShaderInfoLog(s));
      return s;
    }
    var p = gl.createProgram();
    gl.attachShader(p, shader(gl.VERTEX_SHADER, vs)); gl.attachShader(p, shader(gl.FRAGMENT_SHADER, fs));
    gl.bindAttribLocation(p, 0, "a_at");
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS) && !gl.isContextLost()) throw new Error(gl.getProgramInfoLog(p));
    var u = {}, n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS) || 0;
    for (var i = 0; i < n; i++) { var info = gl.getActiveUniform(p, i); u[info.name] = gl.getUniformLocation(p, info.name); }
    return { p: p, u: u };
  }

  function texture(gl) {
    var t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return t;
  }

  // How many backing pixels a point of the view gets: at most 2, and at most 2880 x 1800 in all. The face drawn for
  // the sheet (opening.js) is laid at the same scale.
  function scale(view, dpr) {
    var v = wh(view);
    return Math.min(dpr || 1, 2, 2880 / v[0], 1800 / v[1]);
  }

  // turn: {radius, tilt} in his pixels and degrees; by default the opening's numbers.
  function mount(canvas, turn) {
    turn = turn || (window.OPENING_DATA && window.OPENING_DATA.turn);
    if (!turn) return null;
    var gl = null;
    try {
      gl = canvas.getContext("webgl", { alpha: true, premultipliedAlpha: true, antialias: true, depth: true });
    } catch (e) { gl = null; }
    if (!gl) return null;
    var tilt = turn.tilt, R = 0, view = [1, 1], removed = false, lostFns = [];
    var big = gl.getExtension("OES_element_index_uint");
    var sheetP, bandP, filmP;
    try {
      sheetP = program(gl, SHEET_VS, SHEET_FS); bandP = program(gl, BAND_VS, BAND_FS); filmP = program(gl, FILM_VS, FILM_FS);
    } catch (e) {
      var lose = gl.getExtension("WEBGL_lose_context");      // give back the context it will not use
      if (lose) lose.loseContext();
      return null;
    }
    var grid = gl.createBuffer(), index = gl.createBuffer(), count = 0;
    var unit = gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER, unit);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([0, 0, 1, 0, 0, 1, 1, 1]), gl.STATIC_DRAW);
    var band = gl.createBuffer();
    var faceT = texture(gl), filmT = texture(gl), film = null;
    gl.bindTexture(gl.TEXTURE_2D, faceT);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([30, 30, 30, 255]));

    // The loss is not prevented (no preventDefault), so a lost context is never restored: the sheet stands aside
    // for good, and whoever listens ends the opening.
    canvas.addEventListener("webglcontextlost", function () {
      if (removed) return;
      lostFns.forEach(function (fn) { fn(); });
    });

    // A grid over the view, a line every STEP points (wider when a view would need more vertices than the indices
    // can name).
    function build() {
      var W = view[0], H = view[1], step = STEP;
      var nx, ny;
      for (;;) {
        nx = Math.ceil(W / step); ny = Math.ceil(H / step);
        if (big || (nx + 1) * (ny + 1) <= 65536) break;
        step *= 1.25;
      }
      var at = new Float32Array((nx + 1) * (ny + 1) * 2), i, j, k = 0;
      for (j = 0; j <= ny; j++) for (i = 0; i <= nx; i++) { at[k++] = -W + W * i / nx; at[k++] = H * j / ny; }
      var Idx = big ? Uint32Array : Uint16Array, ids = new Idx(nx * ny * 6);
      k = 0;
      for (j = 0; j < ny; j++) for (i = 0; i < nx; i++) {
        var a = j * (nx + 1) + i;
        ids[k++] = a; ids[k++] = a + 1; ids[k++] = a + nx + 2;
        ids[k++] = a; ids[k++] = a + nx + 2; ids[k++] = a + nx + 1;
      }
      gl.bindBuffer(gl.ARRAY_BUFFER, grid); gl.bufferData(gl.ARRAY_BUFFER, at, gl.STATIC_DRAW);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, index); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, ids, gl.STATIC_DRAW);
      count = ids.length;
    }

    var self = {
      // The backing store at most 2 pixels a point and at most 2880 x 1800; R from his pixel p.
      size: function (v, dpr, p) {
        view = wh(v); R = turn.radius * p;
        var k = scale(view, dpr);
        canvas.width = Math.max(1, Math.round(view[0] * k)); canvas.height = Math.max(1, Math.round(view[1] * k));
        gl.viewport(0, 0, canvas.width, canvas.height);
        build();
      },
      // The sheet's face: the plain terminal, drawn over the whole view.
      face: function (source) {
        gl.bindTexture(gl.TEXTURE_2D, faceT);
        gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
        gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, source);
      },
      // The man's film in the box {x, y, w, h}: view points from the lower right corner, x, y its lower left.
      film: function (video, box) { film = video ? { video: video, box: box } : null; },
      // Draws the sheet for the corner at c.
      draw: function (c) {
        if (removed || gl.isContextLost()) return;
        var f = fold(c, view), F = front(f.u, R, tilt), r = tilt * Math.PI / 180;
        var L = Math.hypot(view[0], view[1]), light = [LIGHT[0] - view[0], LIGHT[1], LIGHT[2]];
        // how far out the shadow falls for each point of height, where the roll's edge crosses the corner's way
        var edge = [(F - R) * f.d[0], (F - R) * f.d[1]];
        var slope = Math.max(0.05, ((light[0] - edge[0]) * f.d[0] + (light[1] - edge[1]) * f.d[1]) / light[2]);
        gl.clearColor(0, 0, 0, 0); gl.clearDepth(1);
        gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
        gl.enableVertexAttribArray(0);

        // the shadow on the page, where the sheet has gone from it
        if (F > 0) {
          gl.useProgram(bandP.p);
          gl.uniform2f(bandP.u.u_view, view[0], view[1]);
          gl.uniform2f(bandP.u.u_d, f.d[0], f.d[1]); gl.uniform2f(bandP.u.u_n, f.n[0], f.n[1]);
          gl.uniform1f(bandP.u.u_far, F - R - LOOK.bandTo * slope * R); gl.uniform1f(bandP.u.u_near, F);
          gl.uniform1f(bandP.u.u_edge, F - R); gl.uniform1f(bandP.u.u_R, R);
          gl.uniform1f(bandP.u.u_from, LOOK.bandFrom * slope); gl.uniform1f(bandP.u.u_to, LOOK.bandTo * slope);
          gl.uniform1f(bandP.u.u_shade, LOOK.shade);
          gl.bindBuffer(gl.ARRAY_BUFFER, band);
          gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([0, -L, 1, -L, 0, L, 1, L]), gl.STREAM_DRAW);
          gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
          gl.disable(gl.DEPTH_TEST);
          gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
        }

        // the sheet, curled; its face on the front and its grey on the back
        gl.useProgram(sheetP.p);
        gl.uniform2f(sheetP.u.u_view, view[0], view[1]);
        gl.uniform2f(sheetP.u.u_d, f.d[0], f.d[1]); gl.uniform2f(sheetP.u.u_n, f.n[0], f.n[1]);
        gl.uniform1f(sheetP.u.u_F, F); gl.uniform1f(sheetP.u.u_R, R); gl.uniform1f(sheetP.u.u_tilt, r);
        gl.uniform1f(sheetP.u.u_deep, 4 * L + 4 * R);
        gl.uniform3f(sheetP.u.u_light, light[0], light[1], light[2]);
        gl.uniform3f(sheetP.u.u_back, BACK[0], BACK[1], BACK[2]);
        gl.uniform1f(sheetP.u.u_base, LOOK.base); gl.uniform1f(sheetP.u.u_backGain, LOOK.back);
        gl.uniform1f(sheetP.u.u_frontDark, LOOK.frontDark);
        gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, faceT);
        gl.uniform1i(sheetP.u.u_face, 0);
        gl.bindBuffer(gl.ARRAY_BUFFER, grid); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, index);
        gl.disable(gl.BLEND);
        gl.enable(gl.DEPTH_TEST); gl.depthFunc(gl.LEQUAL);
        gl.drawElements(gl.TRIANGLES, count, big ? gl.UNSIGNED_INT : gl.UNSIGNED_SHORT, 0);

        // the man, in front
        if (film && film.video.readyState >= 2) {
          gl.useProgram(filmP.p);
          gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, filmT);
          gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
          gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, film.video);
          gl.uniform1i(filmP.u.u_film, 1);
          gl.uniform2f(filmP.u.u_view, view[0], view[1]);
          var b = film.box;
          gl.uniform4f(filmP.u.u_box, b.x, b.y, b.w, b.h);
          gl.bindBuffer(gl.ARRAY_BUFFER, unit); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
          gl.disable(gl.DEPTH_TEST);
          gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
          gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
          gl.activeTexture(gl.TEXTURE0);
        }
      },
      lost: function (fn) { lostFns.push(fn); },
      // Gives the context back and takes the canvas out; a loss it causes calls no one.
      remove: function () {
        if (removed) return;
        removed = true;
        var lose = gl.getExtension("WEBGL_lose_context");
        if (lose) lose.loseContext();
        if (canvas.parentNode) canvas.parentNode.removeChild(canvas);
      },
    };
    return self;
  }

  return { corner: corner, mono: mono, front: front, fold: fold, curl: curl, gone: gone, scale: scale, mount: mount, LOOK: LOOK };
})();

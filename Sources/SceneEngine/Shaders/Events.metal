#include "Engine.h"

// The sky's events, the Swedish days and the ISS, ported by reading solar-clawd's hooks/glsl/events.ts. What moves
// with the clock (where a piece is, how it spins, its flicker, a phase) is worked out on the CPU once a frame in
// `Double` (DocScene+Events.swift) and each thing an event draws, a piece, comes as one instance with its own box,
// so a pixel only prints the piece over it. Pieces of one layer are laid over each other in the order main.ts draws
// them, source over.
//
// events.ts inks a shape over the sky (`ink`: opaque inside, its edge antialiased) and fades a glow, a trail or a
// whole thing that dies away by mixing it in (`mix(sky, c, amount)`). Here a shape's ink is laid over what lies
// beneath as the engine knows it (`beneath`: the sky and the aurora) and this piece's own earlier inks, opaque
// inside and partly covering only its edge pixels, and a halftone dot partly covers its rim's pixels by its coverage
// (ruling R44). A substance's fade (a contrail) is the thing's own colour where
// its amount is over the pixel's Bayer threshold, so it averages to events.ts's mix and whatever lies behind shows
// between its dots. Light (a glow, a spark, the comet's nucleus and grains, a trail of light) fades by alpha as
// events.ts's does (ruling R23, `shine`): its colour premultiplied at its amount, which over whatever lies behind is
// events.ts's mix. A light's flicker or twinkle, which never dies away, is its ink's strength, as the stars'
// twinkle is (Celestial.metal).

struct EventsDraw {
    SkyLook sky;         // the gradient beneath, and k in top.w
    AuroraLook aurora;   // the aurora's light beneath, if an aurora layer lies below
    float4 look;         // x: the unit, y: the halftone's pitch, z: the height sky.ts's shares are of, w: 1 on the national day
    float4 more;         // x: the layer's width, y: its height, in scene pixels; z: 1 to print every screen solid
                         // where its tone shows (the tests' oracle for dots' rims, never the app)
};

// One thing an event draws, placed on the CPU; what `at`, `a`, `b` and `c` hold is said at each kind.
struct EventPiece {
    float4 box;   // x0, y0, x1, y1 in scene pixels
    float4 at;
    float4 a;
    float4 b;
    float4 c;
};

struct EventOut {
    float4 position [[position]];
    uint piece [[flat]];
};

vertex EventOut scene_event_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                   constant EngineUniforms &u [[buffer(0)]],
                                   constant EventPiece *pieces [[buffer(2)]]) {
    EventOut out;
    out.position = boxCorner(vid, pieces[iid].box, u);
    out.piece = iid;
    return out;
}

#define EVENT_FRAGMENT(name) \
    fragment float4 scene_event_##name##_fragment(EventOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]], \
                                                  constant EventsDraw &d [[buffer(1)]], \
                                                  constant EventPiece *pieces [[buffer(2)]])

// --- Printing ------------------------------------------------------------------------------

constant float3 SWEDISH_BLUE = float3(0.0, 0.42, 0.66);
constant float3 SWEDISH_YELLOW = float3(1.0, 0.8, 0.0);
constant float3 NIGHT_INK = float3(0.09, 0.08, 0.2);

// What a piece has printed at a pixel: `acc` premultiplied, and `mixed`, events.ts's colour so far, over the
// engine's sky.
struct Print {
    float4 acc;
    float3 mixed;
    float scale;
    float threshold;
    bool solid;     // the screens printed solid where their tone shows, for the tests' oracle
    int edges;      // how many of its shapes' edges pass within a pixel of the pixel's middle
    float cover;    // how much of the pixel its shapes, screens and substances cover, its light left out
};

static inline Print startPrint(EventOut in, float2 p, constant EngineUniforms &u, constant EventsDraw &d) {
    Print pr;
    pr.acc = float4(0.0);
    pr.mixed = skyTone(beneath(p, u.size * u.scale, d.sky, d.aurora), d.sky);
    pr.scale = u.scale;
    pr.threshold = bayer(in.position.xy);
    pr.solid = d.more.z > 0.5;
    pr.edges = 0;
    pr.cover = 0.0;
    return pr;
}

// A shape's distance (scene pixels, below 0 inside) in pixels of the layer, which its edge is antialiased over.
static inline float edgeDistance(float dist, float scale) { return dist / scale; }

// The same from the distance's own slope on the screen, for a shape whose distance is not one to one with scene
// pixels (a tumbling leaf's, squashed across as it turns edge-on), so its edge stays one pixel wide. It must be
// worked out where every pixel of a 2 × 2 quad does the same.
static inline float slopeDistance(float dist) { return dist / max(length(float2(dfdx(dist), dfdy(dist))), 1e-3); }

static inline float coverage(float dist, float scale) { return clamp(0.5 - edgeDistance(dist, scale), 0.0, 1.0); }

// A shape `n` layer pixels from the pixel's middle (below 0 inside), laid at `alpha` over what is beneath: opaque
// inside, partly covering its edge pixels.
static inline void inkAt(thread Print &pr, float3 color, float n, float alpha) {
    if (alpha <= 0.0) return;
    if (abs(n) < 1.0) pr.edges += 1;
    float c = clamp(0.5 - n, 0.0, 1.0);
    if (c <= 0.0) return;
    float3 laid = mix(pr.mixed, color, alpha);
    pr.mixed = mix(pr.mixed, color, c * alpha);
    pr.acc = pr.acc * (1.0 - c) + float4(laid, 1.0) * c;
    pr.cover = pr.cover * (1.0 - c) + c;
}

// events.ts's ink(sky, color, dist, alpha).
static inline void ink(thread Print &pr, float3 color, float dist, float alpha) {
    inkAt(pr, color, edgeDistance(dist, pr.scale), alpha);
}

// A shape that covers its pixels whole, laid at `alpha` (events.ts's mix(sky, color, alpha) inside a hard edge).
static inline void lay(thread Print &pr, float3 color, float alpha) {
    pr.mixed = mix(pr.mixed, color, alpha);
    pr.acc = float4(pr.mixed, 1.0);
    pr.cover = 1.0;
}

// events.ts's mix(sky, color, amount) for a fade: the colour where the amount is over the threshold, covering `c`.
static inline void fade(thread Print &pr, float3 color, float amount, float c = 1.0) {
    if (c <= 0.0 || amount <= 0.0) return;
    pr.mixed = mix(pr.mixed, color, clamp(amount * c, 0.0, 1.0));
    if (amount <= pr.threshold) return;
    if (c < 1.0) pr.edges += 1;
    pr.acc = pr.acc * (1.0 - c) + float4(color, 1.0) * c;
    pr.cover = pr.cover * (1.0 - c) + c;
}

// events.ts's ink(sky, color, dist, amount) where the amount fades the shape away.
static inline void fadeInk(thread Print &pr, float3 color, float dist, float amount) {
    fade(pr, color, amount, coverage(dist, pr.scale));
}

// events.ts's mix(sky, color, amount) for light, a glow, a spark or a trail of light, which fades by alpha
// (ruling R23): the colour laid at the amount over what the piece holds, premultiplied, so over whatever lies
// beneath it is events.ts's mix. A light is no shape's edge and covers nothing, so it adds to neither.
static inline void shine(thread Print &pr, float3 color, float amount, float c = 1.0) {
    float a = clamp(amount * c, 0.0, 1.0);
    if (a <= 0.0) return;
    pr.mixed = mix(pr.mixed, color, a);
    pr.acc = pr.acc * (1.0 - a) + float4(color, 1.0) * a;
}

// events.ts's ink(sky, color, dist, amount) for a shape of light that fades away, a spark or a trail.
static inline void shineInk(thread Print &pr, float3 color, float dist, float amount) {
    shine(pr, color, amount, coverage(dist, pr.scale));
}

// events.ts's mix(sky, color, screen(...) * alpha): halftone dots covering `s`, each dot's edge antialiased by its
// coverage wherever it falls, as solar-clawd prints it (ruling R44): the dot laid at its coverage over what lies
// beneath is events.ts's mix, and a thinning screen's smallest dots show as faint specks.
static inline void dots(thread Print &pr, float3 color, float s, float alpha) {
    if (s <= 0.0) return;
    float3 laid = mix(pr.mixed, color, alpha);
    pr.mixed = mix(pr.mixed, color, s * alpha);
    pr.acc = pr.acc * (1.0 - s) + float4(laid, 1.0) * s;
    pr.cover = pr.cover * (1.0 - s) + s;
}

// The pixel as printed. Where two of the piece's edges pass within a pixel of it (an outline a little off register
// beside its shape, a seam narrower than a pixel between two parts) and its shapes cover some of it, a partly
// covered pixel lies inside the piece: it takes events.ts's colour there whole, the engine's sky showing through
// the seam as much as events.ts lets it. So of the piece's shapes only the outer edge is ever partly covered; its
// light is partly covered all over, and a pixel of light alone between two edges (by Lucia's candle, between her
// head and her flame) stays light.
#define PRINTED(pr) \
    if ((pr).acc.a <= 0.0) discard_fragment(); \
    if ((pr).acc.a < 1.0 && (pr).edges >= 2 && (pr).cover > 0.0) return float4((pr).mixed, 1.0); \
    return (pr).acc;

// --- events.ts's shapes and numbers (common.ts:156-240) -----------------------------------------

// common.ts's screen(), its dot's edge antialiased over one pixel of the layer.
static inline float screen(float2 at, float tone, float pitch, float angle, float scale) {
    if (tone <= 0.01) return 0.0;
    if (tone >= 0.99) return 1.0;
    float a = angle * M_PI_F / 180.0;
    float2 uv = float2(at.x * cos(a) + at.y * sin(a), -at.x * sin(a) + at.y * cos(a)) / pitch;
    float dist = length(uv - floor(uv + 0.5)) * pitch;
    float r = pitch * sqrt(tone / M_PI_F) * 1.1;
    return clamp((r - dist) / scale + 0.5, 0.0, 1.0);
}

// The screen as a piece's dots take it: solid wherever its tone shows when the tests ask for the screens solid,
// so a pixel partly covered there is a dot's rim and not a fade.
static inline float screenOf(thread Print &pr, float2 at, float tone, float pitch, float angle) {
    if (pr.solid) return tone > 0.01 ? 1.0 : 0.0;
    return screen(at, tone, pitch, angle, pr.scale);
}

static inline float limb(float2 p, float2 a, float2 b, float ra, float rb) {
    float2 ab = b - a;
    float h = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
    return length(p - a - ab * h) - mix(ra, rb, h);
}

static inline float smin(float a, float b, float r) {
    float h = max(r - abs(a - b), 0.0) / r;
    return min(a, b) - h * h * r * 0.25;
}

static inline float boxDistance(float2 q, float2 b) {
    float2 e = abs(q) - b;
    return length(max(e, 0.0)) + min(max(e.x, e.y), 0.0);
}

// GLSL's mod, which keeps the divisor's sign (Metal's fmod keeps the dividend's).
static inline float glslMod(float x, float y) { return x - y * floor(x / y); }

// GLSL's mat2(cos, −sin, sin, cos) * q, by columns, with the turn's cos and sin given.
static inline float2 turned(float2 q, float2 cs) { return float2x2(float2(cs.x, -cs.y), float2(cs.y, cs.x)) * q; }

// common.ts's tumble(), the spin's cos and sin given.
static inline float2 tumble(float2 q, float2 cs, float flip) {
    q = turned(q, cs);
    return float2(q.x, q.y / flip);
}

static inline float3 keyInk(float k) { return lift(INK_INDIGO, k); }
static inline float2 keyShift(float unit) { return float2(0.12, 0.1) * unit; }

// --- Behind the clouds --------------------------------------------------------------------------

// The shooting star (events.ts:30-41). at: its head and its way; a.x: its tail's length, a.y: 1 − age / 0.9.
EVENT_FRAGMENT(shootingStar) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float2 head = e.at.xy, dir = e.at.zw;
    float tail = max(e.a.x, 1e-3);
    float along = clamp(dot(head - p, dir) / tail, 0.0, 1.0);
    float dist = segmentDistance(p, head - dir * tail, head);
    Print pr = startPrint(in, p, u, d);
    shineInk(pr, mix(float3(1.0, 0.97, 0.9), INK_YELLOW, along), dist - 0.6, (1.0 - along) * e.a.y);
    PRINTED(pr)
}

// A satellite crossing (events.ts:43-48), only ever forced. at: where it is.
EVENT_FRAGMENT(satellite) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    Print pr = startPrint(in, p, u, d);
    ink(pr, float3(1.0, 0.97, 0.9), length(p - e.at.xy) - 0.14 * d.look.x, 0.9);
    PRINTED(pr)
}

// The ISS on a real pass (events.ts:765-779). at: where it is, and where it was 20 s before.
EVENT_FRAGMENT(iss) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x;
    float2 at = e.at.xy, back = e.at.zw;
    float2 way = at - back;
    float h = clamp(dot(p - back, way) / max(dot(way, way), 1e-6), 0.0, 1.0);
    float line = length(p - back - way * h);
    Print pr = startPrint(in, p, u, d);
    shineInk(pr, float3(1.0, 0.95, 0.8), line - 0.1, h * h * 0.45);
    float dist = length(p - at);
    shine(pr, float3(1.0, 0.96, 0.82), 0.4 * exp(-dist / (0.25 * unit)));
    ink(pr, float3(1.0, 0.98, 0.9), dist - 0.12 * unit, 1.0);
    PRINTED(pr)
}

// Christmas Eve's star (events.ts:697-705). at: its middle; a.x: its glow's breath, 0.9 + 0.1 sin(1.3 t).
EVENT_FRAGMENT(christmasStar) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x;
    float2 q = p - e.at.xy;
    float dist = length(q);
    if (dist > 6.0 * unit) discard_fragment();
    float rays = exp(-abs(q.x) / (0.05 * unit)) * exp(-abs(q.y) / (2.4 * unit))
               + exp(-abs(q.y) / (0.05 * unit)) * exp(-abs(q.x) / (1.6 * unit));
    float glow = exp(-dist / (0.5 * unit)) * e.a.x;
    Print pr = startPrint(in, p, u, d);
    shine(pr, float3(1.0, 0.97, 0.85), clamp(glow + rays * 0.8, 0.0, 1.0));
    PRINTED(pr)
}

// The comet (events.ts:440-500). at: its head, and the way its ion tail points (cos, sin of COMET_AWAY); a: the
// dust tail's way, the coma's breath (0.9 + 0.1 sin(1.6 t)), the ion tail's flutter phase (0.7 t); b.x: how far
// the grains have gone, in cells, wrapped by GRAINS (the grains' cells repeat there, so the wrap has no seam),
// b.y: the seed.
#define GRAINS 4096
EVENT_FRAGMENT(comet) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, pitch = d.look.y;
    float2 head = e.at.xy, ion = e.at.zw, dir = e.a.xy;
    float2 side = float2(-dir.y, dir.x);
    float pulse = e.a.z;
    float2 q = p - head;
    float along = dot(q, dir);
    float a = max(along, 0.0);
    float bend = a * a * 0.0006 / unit;
    float width = 0.5 * unit + a * 0.11;
    float across = (dot(q, side) - bend) / width;
    float ionAlong = dot(q, ion);
    float2 ionSide = float2(-ion.y, ion.x);
    float r = length(q);
    bool isDust = along > -2.0 * unit && along < 200.0 * unit && abs(across) < 4.0;
    bool isIon = ionAlong > 0.0 && ionAlong < 80.0 * unit && abs(dot(q, ionSide)) < 0.2 * unit + 0.026 * ionAlong;
    bool isComa = r < 12.0 * unit;
    if (!isDust && !isIon && !isComa) discard_fragment();
    Print pr = startPrint(in, p, u, d);
    if (isDust) {
        float fall = exp(-a / (10.0 * unit)) * smoothstep(-2.0 * unit, 0.8 * unit, along);
        float edge = exp(-pow(across - 0.45, 2.0) * 4.0) * fall * smoothstep(0.0, 4.0 * unit, a);
        dots(pr, INK_PINK, screenOf(pr, p, edge * 0.5, pitch, 75.0), 0.85);
        float spine = exp(-across * across * 2.2) * fall;
        dots(pr, INK_YELLOW, screenOf(pr, p, spine * 0.8, pitch, 0.0), 0.9);
        float2 g = float2(a / (1.6 * unit) - e.b.x, across * width / (0.9 * unit));
        float2 cell = floor(g);
        int column = int(cell.x) % GRAINS;
        if (column < 0) column += GRAINS;
        uint n = uint(column) * 7919u + uint(int(cell.y)) * 104729u + uint(int(e.b.y));
        if (rand(n) < 0.3) {
            float2 f = fract(g) - 0.2 - float2(rand(n + 1u), rand(n + 2u)) * 0.6;
            float grain = smoothstep(0.24, 0.0, length(f)) * exp(-a / (14.0 * unit)) * exp(-across * across * 1.5);
            shine(pr, float3(1.0, 0.95, 0.75), grain);
        }
    }
    if (isIon) {
        float flutter = sin(e.a.w + ionAlong * 0.05) * ionAlong * 0.012;
        float ionD = abs(dot(q, ionSide) - flutter);
        float ionCover = exp(-ionAlong / (18.0 * unit)) * smoothstep(0.2 * unit + ionAlong * 0.012, 0.0, ionD);
        dots(pr, mix(INK_BLUE, float3(1.0), 0.35), screenOf(pr, p, ionCover * 0.75, pitch, 15.0), 0.8);
    }
    if (isComa) {
        float coma = exp(-r / (0.75 * unit * pulse)) * smoothstep(3.0 * unit, 1.0 * unit, r) * 0.9;
        dots(pr, mix(INK_GREEN, float3(1.0), 0.35), screenOf(pr, p, coma, pitch, 30.0), 0.85);
        shine(pr, float3(1.0, 0.98, 0.9), 0.55 * exp(-r / (0.35 * unit * pulse)));
        ink(pr, float3(1.0, 0.98, 0.92), r - 0.25 * unit, 1.0);
    }
    PRINTED(pr)
}

// Clawd among the stars (events.ts:502-525). at: the figure's origin and its size s; a, b, c: the twelve stars'
// twinkles.
constant float2 FIGURE[12] = {
    float2(1.0, 0.0), float2(6.0, 0.0), float2(6.0, 1.4), float2(7.2, 2.0), float2(6.0, 2.6), float2(6.0, 3.2),
    float2(1.0, 3.2), float2(1.0, 2.6), float2(-0.2, 2.0), float2(1.0, 1.4), float2(2.0, 4.4), float2(5.0, 4.4),
};
EVENT_FRAGMENT(constellation) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x;
    float2 o = e.at.xy;
    float s = e.at.z;
    float line = 1e9;
    for (int i = 0; i < 10; i++) line = min(line, segmentDistance(p, o + FIGURE[i] * s, o + FIGURE[(i + 1) % 10] * s));
    line = min(line, segmentDistance(p, o + float2(2.0, 3.2) * s, o + FIGURE[10] * s));
    line = min(line, segmentDistance(p, o + float2(5.0, 3.2) * s, o + FIGURE[11] * s));
    // Dashed, as star charts draw them.
    float dash = step(0.5, fract(dot(p - o, float2(0.7, 0.7)) / (0.5 * unit)));
    Print pr = startPrint(in, p, u, d);
    ink(pr, mix(INK_BLUE, float3(1.0), 0.5), line - 0.05 * unit, 0.22 * dash);
    float twinkles[12] = { e.a.x, e.a.y, e.a.z, e.a.w, e.b.x, e.b.y, e.b.z, e.b.w, e.c.x, e.c.y, e.c.z, e.c.w };
    for (int i = 0; i < 12; i++) ink(pr, float3(1.0, 0.97, 0.9), length(p - o - FIGURE[i] * s) - 0.13 * unit, twinkles[i]);
    ink(pr, INK_YELLOW, length(p - o - float2(2.4, 1.2) * s) - 0.2 * unit, 0.95);
    ink(pr, INK_YELLOW, length(p - o - float2(4.6, 1.2) * s) - 0.2 * unit, 0.95);
    PRINTED(pr)
}

// The rainbow (events.ts:249-265): three inks screened at their own angles, orange where pink meets yellow,
// green where yellow meets blue. at: its middle, radius and band; a.x: the height sky.ts's shares are of, a.y:
// its pitch.
EVENT_FRAGMENT(rainbow) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float k = d.sky.top.w;
    float radius = e.at.z, band = e.at.w, tall = e.a.x, pitch = e.a.y;
    float r = length(p - e.at.xy);
    if (abs(r - radius) > band * 2.1 + 1.0) discard_fragment();
    float f = 0.75 * smoothstep(tall, tall * 0.55, p.y);
    if (f <= 0.0) discard_fragment();
    const float3 inks[3] = { INK_PINK, INK_YELLOW, INK_BLUE };
    const float angles[3] = { 75.0, 0.0, 15.0 };
    Print pr = startPrint(in, p, u, d);
    for (int i = 0; i < 3; i++) {
        float centre = radius + (1.0 - float(i)) * band;
        float cover = smoothstep(band * 1.1, band * 0.3, abs(r - centre)) * f;
        dots(pr, lift(inks[i], k), screenOf(pr, p, cover * 0.7, pitch, angles[i]), 0.75);
    }
    PRINTED(pr)
}

// --- In front of them -----------------------------------------------------------------------------

// A milestone's confetti (events.ts:531-549), one piece an instance. at: where it is, and its spin's cos and sin;
// a.x: which of the five inks.
EVENT_FRAGMENT(confetti) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, k = d.sky.top.w;
    const float3 inks[5] = { INK_PINK, INK_YELLOW, INK_BLUE, INK_GREEN, INK_ORANGE };
    float2 q = p - e.at.xy;
    if (dot(q, q) > unit * unit) discard_fragment();
    q = turned(q, e.at.zw);
    float2 edge = abs(q) - float2(0.45, 0.2) * unit;
    Print pr = startPrint(in, p, u, d);
    ink(pr, lift(inks[int(e.a.x) % 5], k), max(edge.x, edge.y), 1.0);
    PRINTED(pr)
}

// Maundy Thursday's påskkärring (events.ts:555-575). at: her middle; a.x: the coffee pot's swing, 0.08 sin(3 t).
EVENT_FRAGMENT(witch) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, k = d.sky.top.w;
    float size = 2.2 * unit;
    float2 q = (p - e.at.xy) / size;
    if (dot(q, q) > 9.0) discard_fragment();
    Print pr = startPrint(in, p, u, d);
    // The broom: events.ts takes the bristles as a distance of −0.01 inside a hard edge, so they are laid at that
    // coverage, a little see-through, and the stick over them.
    float stick = segmentDistance(q, float2(-1.4, -0.15), float2(1.3, 0.25)) - 0.05;
    float2 b = q - float2(1.3, 0.25);
    if (b.x > 0.0 && b.x < 0.9 && abs(b.y) < 0.12 + b.x * 0.35) lay(pr, NIGHT_INK, 0.95 * coverage(-0.01 * size, pr.scale));
    ink(pr, NIGHT_INK, stick * size, 0.95);
    // Her skirt, widening to its hem; her shawl and kerchief.
    float2 hem = q - float2(0.2, -0.25);
    hem.x /= 1.0 + 0.6 * clamp(hem.y / 0.28, -1.0, 1.0) * 0.5;
    ink(pr, lift(INK_ORANGE, k), (boxDistance(hem, float2(0.36, 0.24)) - 0.06) * size, 0.95);
    ink(pr, lift(INK_PINK, k), (boxDistance(q - float2(0.12, -0.7), float2(0.24, 0.16)) - 0.08) * size, 0.95);
    ink(pr, lift(INK_YELLOW, k), (length(q - float2(-0.02, -1.08)) - 0.2) * size, 0.95);
    // The coffee pot, swinging.
    float2 pot = q - float2(-0.9 + e.a.x, 0.35);
    ink(pr, NIGHT_INK, (length(pot / float2(1.0, 1.2)) - 0.17) * size, 0.95);
    PRINTED(pr)
}

static inline float featherShape(float2 q) {
    float vane = limb(q, float2(0.2, 0.0), float2(-0.34, 0.0), 0.09, 0.16);
    return min(vane, segmentDistance(q, float2(0.2, 0.0), float2(0.55, 0.0)) - 0.02);
}

// Easter's dyed feathers (events.ts:579-636), one an instance. at: where it is, and the cos and sin of its turn
// (its sway a quarter on); a.x: how much of its width shows, a.y: which dye.
EVENT_FRAGMENT(feathers) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, pitch = d.look.y, k = d.sky.top.w;
    const float3 dye[5] = { INK_PINK, INK_YELLOW, INK_GREEN, INK_ORANGE, INK_VIOLET };
    float s = 1.3 * unit;
    float flip = e.a.x;
    float2 q = p - e.at.xy;
    float2 f = tumble(q, e.at.zw, flip) / s;
    float scaled = s * abs(flip);
    float shaft = 0.9 * (1.0 - smoothstep(0.0, 0.07 * unit, abs(f.y) * scaled)) * step(f.x, 0.2);
    float3 color = mix(dye[int(e.a.y) % 5], CREAM, screen(p, shaft, pitch, 0.0, u.scale));
    float2 f2 = tumble(q - keyShift(unit), e.at.zw, flip) / s;
    float body = slopeDistance(featherShape(f) * scaled);
    float key = slopeDistance(abs(featherShape(f2) * scaled) - 0.05 * unit);
    Print pr = startPrint(in, p, u, d);
    inkAt(pr, lift(color, k), body, 0.95);
    inkAt(pr, keyInk(k), key, 0.45);
    PRINTED(pr)
}

// The national day's flag on a pole at the horizon or at the theme's place (events.ts:639-654). at: the pole's foot;
// a.x: the wave's phase, 3 t.
EVENT_FRAGMENT(flag) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x;
    float x = e.at.x, foot = e.at.y;
    float h = 5.0 * unit;
    Print pr = startPrint(in, p, u, d);
    ink(pr, float3(0.95, 0.94, 0.9), boxDistance(p - float2(x, foot - h * 0.5), float2(0.07 * unit, h * 0.5)), 0.95);
    float2 q = p - float2(x + 0.07 * unit, foot - h + 0.1 * unit);
    float w = 2.6 * unit;
    float fly = clamp(q.x / w, 0.0, 1.0);
    float wave = sin(fly * 5.0 - e.a.x);
    q.y -= wave * 0.16 * unit * fly;
    if (q.x >= 0.0 && q.x <= w && q.y >= 0.0 && q.y <= 1.62 * unit) {
        // The cross at 5:2:9 across and 4:2:4 down.
        bool isCross = abs(q.x / w - 0.3125) < 0.0625 || abs(q.y / (1.62 * unit) - 0.5) < 0.1;
        lay(pr, (isCross ? SWEDISH_YELLOW : SWEDISH_BLUE) * (0.85 + 0.15 * wave), 0.95);
    }
    PRINTED(pr)
}

// Midsummer's maypole (events.ts:656-677). at: its foot; a.x: the rings' sway phase, 1.2 t.
EVENT_FRAGMENT(maypole) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, k = d.sky.top.w;
    float x = e.at.x, foot = e.at.y;
    float h = 5.5 * unit;
    float3 green = lift(INK_GREEN, k);
    Print pr = startPrint(in, p, u, d);
    ink(pr, green, boxDistance(p - float2(x, foot - h * 0.5), float2(0.12 * unit, h * 0.5)), 0.95);
    ink(pr, green, boxDistance(p - float2(x, foot - h * 0.78), float2(1.3 * unit, 0.1 * unit)), 0.95);
    for (int side = -1; side <= 1; side += 2) {
        float2 ring = p - float2(x + float(side) * 1.1 * unit,
                                 foot - h * 0.78 + 0.75 * unit + sin(e.a.x + float(side)) * 0.08 * unit);
        ink(pr, green, abs(length(ring) - 0.55 * unit) - 0.09 * unit, 0.95);
        float a = atan2(ring.y, ring.x) * 1.6;
        if (fract(a) < 0.3) {
            float3 flower = glslMod(floor(a), 2.0) < 1.0 ? INK_PINK : INK_YELLOW;
            ink(pr, lift(flower, k), length(ring - normalize(ring) * 0.55 * unit) - 0.12 * unit, 0.95);
        }
    }
    PRINTED(pr)
}

// Lucia's procession (events.ts:680-694), one walker an instance. at: their foot, their flame's flicker, and 1
// for Lucia, first, with her crown of light.
EVENT_FRAGMENT(luciaTrain) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x;
    float2 q = p - e.at.xy;
    float flicker = e.at.z;
    Print pr = startPrint(in, p, u, d);
    ink(pr, float3(0.96, 0.95, 0.92), boxDistance(q - float2(0.0, -0.6 * unit), float2(0.22 * unit, 0.6 * unit)), 0.95);
    ink(pr, float3(0.98, 0.86, 0.72), length(q - float2(0.0, -1.38 * unit)) - 0.18 * unit, 0.95);
    float2 flame = e.at.w > 0.5 ? float2(0.0, -1.75 * unit) : float2(0.25 * unit, -0.95 * unit);
    shine(pr, float3(1.0, 0.82, 0.45), 0.6 * flicker * exp(-length(q - flame) / (0.35 * unit)));
    ink(pr, float3(1.0, 0.93, 0.7), length((q - flame) / float2(1.0, 1.6)) - 0.08 * unit, flicker);
    PRINTED(pr)
}

// Christmas Eve's tomte in his sleigh (events.ts:707-731). at: its middle; a.x: the reindeer's legs, 0.15 sin(9 t).
EVENT_FRAGMENT(sleigh) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, k = d.sky.top.w;
    float size = 1.7 * unit;
    float2 q = (p - e.at.xy) / size;
    if (abs(q.x) > 4.5 || abs(q.y) > 2.0) discard_fragment();
    float run = e.a.x;
    Print pr = startPrint(in, p, u, d);
    float deer = min(boxDistance(q - float2(2.6, -0.2), float2(0.55, 0.22)), length(q - float2(3.25, -0.55)) - 0.18);
    deer = min(deer, min(segmentDistance(q, float2(2.2, 0.0), float2(2.1 - run, 0.55)) - 0.06,
                         segmentDistance(q, float2(3.0, 0.0), float2(3.1 + run, 0.55)) - 0.06));
    deer = min(deer, segmentDistance(q, float2(3.3, -0.7), float2(3.5, -1.1)) - 0.04);
    ink(pr, lift(float3(0.62, 0.42, 0.26), k), deer * size, 0.95);
    ink(pr, NIGHT_INK, (segmentDistance(q, float2(0.9, -0.1), float2(2.1, -0.2)) - 0.03) * size, 0.9);
    ink(pr, lift(INK_PINK, k) * 0.9, boxDistance(q, float2(0.85, 0.3)) * size, 0.95);
    ink(pr, NIGHT_INK, (segmentDistance(q, float2(-0.9, 0.45), float2(0.9, 0.45)) - 0.05) * size, 0.95);
    float3 red = float3(0.95, 0.3, 0.28);
    ink(pr, red, (length(q - float2(-0.2, -0.55)) - 0.32) * size, 0.95);
    ink(pr, float3(0.97, 0.95, 0.92), (length(q - float2(0.0, -0.45)) - 0.16) * size, 0.95);
    float cap = segmentDistance(q, float2(-0.25, -0.8), float2(-0.55, -1.3)) - 0.12;
    ink(pr, red, cap * size, 0.95);
    PRINTED(pr)
}

// New Year's fireworks (events.ts:733-761), one burst an instance. at: its middle, its reach and (1 − age)²; a:
// its ink, lifted.
EVENT_FRAGMENT(fireworks) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x;
    float2 q = p - e.at.xy;
    float reach = max(e.at.z, 1e-3), fading = e.at.w;
    float dist = length(q);
    if (dist > reach + unit) discard_fragment();
    float3 color = e.a.rgb;
    Print pr = startPrint(in, p, u, d);
    // A glow over the burst, then the sparks: an outer ring and a trailing inner one.
    shine(pr, color, 0.18 * fading * exp(-dist / reach));
    float a = atan2(q.y, q.x) / 6.28318 * 16.0;
    float spark = length(float2((fract(a) - 0.5) * 6.28318 / 16.0 * dist, dist - reach));
    float trail = length(float2((fract(a + 0.5) - 0.5) * 6.28318 / 16.0 * dist, dist - reach * 0.62));
    shineInk(pr, color, spark - 0.2 * unit, fading);
    shineInk(pr, color, trail - 0.12 * unit, fading * 0.6);
    PRINTED(pr)
}

// A hot-air balloon (events.ts:55-87). at: its middle, and its seed mod 3 (0 to 2), which orders its gores.
EVENT_FRAGMENT(balloon) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, pitch = d.look.y, k = d.sky.top.w;
    float r = 2.2 * unit;
    float2 q = p - e.at.xy;
    if (abs(q.x) > 2.0 * r || q.y < -1.6 * r || q.y > 2.4 * r) discard_fragment();
    // The envelope: a ball tapering to its mouth; the basket under it.
    float ball = length(q / float2(1.0, 1.15)) - r;
    float fall = q.y / (1.7 * r);
    float shoulder = q.y > 0.0 && q.y < 1.55 * r ? r * (1.0 - fall * fall) : 0.0;
    float taper = shoulder > 0.0 ? abs(q.x) - shoulder : 1e9;
    float envelope = min(ball, taper);
    float across = max(r * sqrt(max(0.0, 1.0 - pow(q.y / (1.15 * r), 2.0))), shoulder);
    float2 b = abs(q - float2(0.0, 1.9 * r)) - float2(0.28, 0.16) * r;
    float basket = max(b.x, b.y);
    float ropes = min(segmentDistance(q, float2(-0.32, 1.45) * r, float2(-0.24, 1.75) * r),
                      segmentDistance(q, float2(0.32, 1.45) * r, float2(0.24, 1.75) * r)) - 0.04 * unit;
    // Gores in three inks, the seed choosing their order; shaded to the right. Blue and yellow on the national day.
    int gore = max(int(floor((q.x / max(across, 0.01) + 2.0) * 3.0)), 0) + int(e.at.z);
    float3 gores[3] = { INK_PINK, INK_YELLOW, INK_ORANGE };
    if (d.look.w > 0.5) {
        gores[0] = SWEDISH_BLUE;
        gores[2] = SWEDISH_BLUE;
    }
    // GLSL's % of a negative int is undefined and Metal's keeps the sign: kept in 0...2 whatever the seed.
    int which = gore % 3;
    if (which < 0) which += 3;
    float3 color = gores[which];
    color = mix(color, mix(color, INK_INDIGO, 0.35), screen(p, clamp(q.x / r * 0.6 + 0.2, 0.0, 1.0), pitch, 45.0, u.scale));
    Print pr = startPrint(in, p, u, d);
    ink(pr, lift(color, k), envelope, 1.0);
    ink(pr, lift(mix(INK_ORANGE, INK_INDIGO, 0.4), k), min(basket, ropes), 1.0);
    // The key plate, a little off register.
    ink(pr, keyInk(k), abs(length((q - keyShift(unit)) / float2(1.0, 1.15)) - r) - 0.08 * unit, 0.7);
    PRINTED(pr)
}

// A bird's near wing and the whole bird (events.ts:91-118), in units of its size.
static inline float birdWing(float2 q, float f1, float f2) {
    float2 shoulder = float2(0.0, -0.05);
    float2 elbow = shoulder + float2(-cos(f1), -sin(f1)) * 0.4;
    float2 tip = elbow + float2(-cos(f2), -sin(f2)) * 0.5;
    return smin(limb(q, shoulder, elbow, 0.13, 0.09), limb(q, elbow, tip, 0.09, 0.035), 0.04);
}

static inline float birdShape(float2 q, bool isCrane, float f1, float f2) {
    float body = limb(q, float2(-0.5, 0.02), float2(0.22, 0.0), 0.04, 0.15);
    float neck = isCrane ? limb(q, float2(0.22, -0.03), float2(0.8, -0.2), 0.07, 0.04)
                         : limb(q, float2(0.22, -0.03), float2(0.68, -0.16), 0.09, 0.055);
    float2 head = isCrane ? float2(0.8, -0.2) : float2(0.68, -0.16);
    float bill = limb(q, head, head + (isCrane ? float2(0.34, 0.04) : float2(0.3, 0.04)), isCrane ? 0.065 : 0.075,
                      isCrane ? 0.012 : 0.015);
    float dist = smin(smin(body, neck, 0.06), bill, 0.02);
    if (isCrane) dist = min(dist, limb(q, float2(-0.4, 0.03), float2(-0.98, 0.12), 0.05, 0.04));
    return smin(dist, birdWing(q, f1, f2), 0.04);
}

// A goose or a crane of the skein (events.ts:120-145), one bird an instance. at: where it is, its size s and the
// way the ranks trail (−1 flying east); a: its wing angles f1 and f2, and 1 for a crane.
EVENT_FRAGMENT(birds) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, k = d.sky.top.w;
    float s = e.at.z, back = e.at.w;
    float f1 = e.a.x, f2 = e.a.y;
    bool isCrane = e.a.z > 0.5;
    float2 q = p - e.at.xy;
    if (abs(q.x) > 1.5 * s || abs(q.y) > 1.4 * s) discard_fragment();
    // The plate is shifted the print's way before the bird is turned to face its own.
    float2 turn = float2(-back, 1.0) / s;
    float2 b2 = (q - float2(0.1, 0.08) * unit) * turn;
    float2 b = q * turn;
    float2 far = float2(-0.12, -0.1);
    Print pr = startPrint(in, p, u, d);
    ink(pr, lift(INK_BLUE, k), min(birdShape(b2, isCrane, f1, f2), birdWing(b2 - far, f1 + 0.2, f2 + 0.2)) * s, 0.45);
    ink(pr, keyInk(k), birdWing(b - far, f1 + 0.2, f2 + 0.2) * s, 0.6);
    ink(pr, keyInk(k), birdShape(b, isCrane, f1, f2) * s, 0.9);
    PRINTED(pr)
}

// An airliner seen from below (events.ts:189-198), x towards the nose.
static inline float airframe(float2 q, float s) {
    float2 m = float2(q.x, abs(q.y));
    float body = min(limb(q, float2(1.5, 0.0) * s, float2(1.0, 0.0) * s, 0.1 * s, 0.19 * s),
                     limb(q, float2(1.0, 0.0) * s, float2(-1.55, 0.0) * s, 0.19 * s, 0.06 * s));
    float wing = limb(m, float2(0.2, 0.0) * s, float2(-0.5, 1.65) * s, 0.3 * s, 0.07 * s);
    float tail = limb(m, float2(-1.2, 0.0) * s, float2(-1.5, 0.65) * s, 0.14 * s, 0.05 * s);
    return min(body, min(wing, tail));
}

// The airliner and its contrails (events.ts:200-247). at: where it is and its way; a: 1 by night, its strobe (0 or
// 1), its engines' ink (0 to 2) and the sun's elevation.
EVENT_FRAGMENT(plane) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, pitch = d.look.y, k = d.sky.top.w, width = d.more.x;
    float2 at = e.at.xy, dir = e.at.zw;
    float2 n = float2(-dir.y, dir.x);
    float s = 1.1 * unit;
    bool isNight = e.a.x > 0.5;
    float elevation = e.a.w;
    float behind = dot(at - p, dir);
    float across = dot(p - at, n);
    float2 v = p - at;
    float2 q = float2(dot(v, dir), dot(v, n));
    bool isTrail = behind > 0.0 && !isNight && abs(across) < 0.6 * s + 0.08 * unit + behind * 0.01 + 0.8;
    bool isBody = abs(q.x) <= 2.0 * s && abs(q.y) <= 2.0 * s;
    if (!isTrail && !isBody) discard_fragment();
    Print pr = startPrint(in, p, u, d);
    if (isTrail) {
        float spread = mix(0.6 * s, 0.22 * s, smoothstep(0.0, 0.3 * width, behind));
        float w = 0.08 * unit + behind * 0.01;
        float fading = 0.6 * exp(-behind / (0.5 * width)) * smoothstep(1.4 * s, 3.5 * s, behind);
        float cover = max(smoothstep(w + 0.8, w - 0.8, abs(across - spread)),
                          smoothstep(w + 0.8, w - 0.8, abs(across + spread))) * fading;
        float3 trail = lift(mix(float3(1.0), mix(INK_PINK, INK_ORANGE, 0.45), smoothstep(16.0, 4.0, elevation) * 0.8), k);
        dots(pr, trail, screenOf(pr, p, cover, pitch, 30.0), 0.8);
        fade(pr, trail, cover * 0.25);
    }
    if (isBody) {
        float body = airframe(q, s);
        float engines = limb(float2(q.x, abs(q.y)), float2(0.55, 0.6) * s, float2(0.0, 0.6) * s, 0.12 * s, 0.1 * s);
        if (isNight) {
            ink(pr, NIGHT_INK, min(body, engines), 0.9);
            // Red on one wingtip, green on the other, a white strobe at the tail.
            float2 tip = float2(-0.5, 1.65) * s;
            ink(pr, float3(1.0, 0.25, 0.2), length(q - float2(tip.x, -tip.y)) - 0.12 * unit, 1.0);
            ink(pr, float3(0.3, 1.0, 0.5), length(q - tip) - 0.12 * unit, 1.0);
            ink(pr, float3(1.0), length(q - float2(-1.55 * s, 0.0)) - 0.14 * unit, e.a.y);
        } else {
            // The underside pale, screened darker to one side; the engines in the seed's ink.
            float3 belly = mix(float3(0.97, 0.96, 0.93), INK_BLUE, 0.08);
            float3 color = mix(belly, mix(belly, INK_INDIGO, 0.35),
                               screen(p, clamp(0.3 - q.y / s * 0.35, 0.0, 1.0), pitch, 45.0, pr.scale));
            ink(pr, lift(color, k), body, 1.0);
            const float3 accents[3] = { INK_PINK, INK_ORANGE, INK_BLUE };
            ink(pr, lift(accents[int(e.a.z) % 3], k), engines, 1.0);
            // The key plate, a little off register.
            float2 off = v - keyShift(unit);
            ink(pr, keyInk(k), abs(airframe(float2(dot(off, dir), dot(off, n)), s)) - 0.06 * unit, 0.7);
        }
    }
    PRINTED(pr)
}

// A kite on its string (events.ts:267-288). at: where it is, and its tilt's cos and sin; a: the string's anchor,
// and the bows' phase, 2 t.
EVENT_FRAGMENT(kite) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, k = d.sky.top.w;
    float2 at = e.at.xy, anchor = e.a.xy;
    float cord = segmentDistance(p, at + float2(0.0, 1.3 * unit), anchor) - 0.03 * unit;
    // Off the string, the kite and its bows sit within 1.5u across and from 1.5u above to 4.9u below it.
    float2 off = p - at;
    if (cord > 0.5 * u.scale && (abs(off.x) > 1.5 * unit + 1.0 || off.y < -1.5 * unit - 1.0 || off.y > 4.9 * unit + 1.0)) {
        discard_fragment();
    }
    float2 q = turned(off, e.at.zw);
    float diamond = (abs(q.x) / (0.9 * unit) + abs(q.y) / (1.3 * unit) - 1.0) * 0.9 * unit;
    float3 color = (q.x < 0.0) == (q.y < 0.0) ? INK_PINK : INK_YELLOW;
    Print pr = startPrint(in, p, u, d);
    ink(pr, keyInk(k), cord, 0.5);
    for (int j = 0; j < 6; j++) {
        float2 bow = at + float2(sin(e.a.z + float(j)) * 0.5 * unit, (float(j) + 1.6) * 0.7 * unit);
        ink(pr, lift(j % 2 == 0 ? INK_BLUE : INK_PINK, k), length((p - bow) / float2(1.6, 1.0)) - 0.16 * unit, 1.0);
    }
    ink(pr, lift(color, k), diamond, 1.0);
    ink(pr, keyInk(k), abs(diamond) - 0.06 * unit, 0.6);
    PRINTED(pr)
}

// --- What the wind carries (events.ts:290-438) -----------------------------------------------------

#define LEAF_OAK 2
#define PETAL 3
#define FLOWER 4

constant float4 LEAF_RIB[3] = { float4(-0.22, 0.24, 0.11, 0.03), float4(-0.06, 0.36, 0.22, 0.04), float4(-0.3, 0.34, 0.07, 0.11) };
constant float4 LEAF_LOBE[9] = {
    float4(-0.22, 0.0, 0.14, 0.174), float4(-0.22, 0.0, -0.009, 0.266), float4(0.0, 0.0, 0.1, 0.0),
    float4(0.0, 0.0, 0.1, 0.0), float4(0.0, 0.0, 0.1, 0.0), float4(0.0, 0.0, 0.1, 0.0),
    float4(-0.18, 0.0, -0.13, 0.15), float4(0.06, 0.0, 0.11, 0.15), float4(0.0, 0.0, 0.1, 0.0),
};
constant float2 LEAF_LOBE_R[9] = {
    float2(0.1, 0.03), float2(0.09, 0.03), float2(-1.0),
    float2(-1.0), float2(-1.0), float2(-1.0),
    float2(0.08, 0.1), float2(0.08, 0.1), float2(-1.0),
};
constant float3 LEAF_STEM[3] = { float3(-0.22, -0.42, 0.08), float3(-0.28, -0.48, 0.05), float3(-0.3, -0.5, 0.05) };
constant float2 LEAF_VEIN[3] = { float2(-0.3, 0.22), float2(-0.36, 0.34), float2(-0.3, 0.36) };

static inline float leafShape(float2 q, int kind) {
    float2 m = float2(q.x, abs(q.y));
    float4 rib = LEAF_RIB[kind];
    float3 stem = LEAF_STEM[kind];
    int n = kind * 3;
    float dist = limb(q, float2(rib.x, 0.0), float2(rib.y, 0.0), rib.z, rib.w);
    for (int i = 0; i < 3; i++) {
        dist = smin(dist, limb(m, LEAF_LOBE[n + i].xy, LEAF_LOBE[n + i].zw, LEAF_LOBE_R[n + i].x, LEAF_LOBE_R[n + i].y), stem.z);
    }
    return min(dist, segmentDistance(q, float2(stem.x, 0.0), float2(stem.y, 0.0)) - 0.025);
}

static inline float blossomShape(float2 q, bool isFlower) {
    if (isFlower) {
        // The petal in this fifth of the way round, turned to lie along x.
        float sector = floor(atan2(q.y, q.x) / 1.2566 + 0.5) * 1.2566;
        float2 r = float2(q.x * cos(sector) + q.y * sin(sector), q.y * cos(sector) - q.x * sin(sector));
        return limb(r, float2(0.05, 0.0), float2(0.21, 0.0), 0.05, 0.11);
    }
    float2 f = q - float2(-0.24, 0.0);
    return smin(limb(f, float2(0.0), float2(0.395, 0.144), 0.05, 0.12), limb(f, float2(0.0), float2(0.395, -0.144), 0.05, 0.12), 0.03);
}

static inline float driftShape(float2 q, int kind) { return kind >= PETAL ? blossomShape(q, kind == FLOWER) : leafShape(q, kind); }

// A leaf or a piece of blossom (events.ts:357-403), one an instance. at: where it is, and its spin's cos and sin;
// a: how much of its width shows, its size, its kind (0 maple, 1 birch, 2 oak, 3 a petal, 4 a flower) and its
// number; b.x: 1 for blossom.
EVENT_FRAGMENT(drift) {
    float2 p = in.position.xy * u.scale;
    constant EventPiece &e = pieces[in.piece];
    float unit = d.look.x, pitch = d.look.y, k = d.sky.top.w;
    float flip = e.a.x, s = e.a.y;
    int kind = int(e.a.z), i = int(e.a.w);
    bool isBlossom = e.b.x > 0.5;
    const float3 leaf[3] = { INK_ORANGE, INK_YELLOW, mix(INK_ORANGE, INK_PINK, 0.5) };
    const float3 petal[3] = { mix(INK_PINK, CREAM, 0.55), mix(INK_PINK, CREAM, 0.7), mix(INK_PINK, CREAM, 0.4) };
    float2 q = p - e.at.xy;
    float2 f = tumble(q, e.at.zw, flip) / s;
    float scaled = s * abs(flip);
    // An oak has gone russet whatever the cycle gives the others.
    float3 color = isBlossom ? petal[i % 3] : kind == LEAF_OAK ? mix(mix(INK_ORANGE, INK_YELLOW, 0.2), INK_INDIGO, 0.22) : leaf[i % 3];
    if (flip < 0.0) {
        color = mix(color, CREAM, 0.35);
    } else {
        float tone = 0.55 * step(f.y, 0.0);
        float angle = 0.0;
        float3 over = INK_YELLOW;
        if (isBlossom) {
            tone = 0.8 * (kind == FLOWER ? smoothstep(0.32, 0.05, length(f)) : smoothstep(0.3, -0.2, f.x));
            angle = 75.0;
            over = INK_PINK;
        } else if (kind == LEAF_OAK || i % 3 == 1) {
            tone = 0.35 * step(0.0, f.y);
            angle = 45.0;
            over = mix(color, INK_INDIGO, 0.7);
        }
        color = mix(color, over, screen(p, tone, pitch, angle, u.scale));
    }
    float body = slopeDistance(driftShape(f, kind) * scaled);
    float heart = slopeDistance((length(f) - 0.09) * scaled);
    // The key plate a whole pixel or more off, so it never blurs.
    float2 f2 = tumble(q - max(float2(1.0), floor(float2(0.07, 0.06) * unit)), e.at.zw, flip) / s;
    float keyDistance = abs(driftShape(f2, kind) * scaled) - 0.035 * unit;
    if (!isBlossom) keyDistance = min(keyDistance, segmentDistance(f2, float2(LEAF_VEIN[kind].x, 0.0), float2(LEAF_VEIN[kind].y, 0.0)) * scaled - 0.015 * unit);
    float key = slopeDistance(keyDistance);
    Print pr = startPrint(in, p, u, d);
    inkAt(pr, lift(color, k), body, 0.95);
    if (kind == FLOWER) inkAt(pr, lift(INK_YELLOW, k), heart, 0.95);
    inkAt(pr, keyInk(k), key, kind == FLOWER ? 0.4 : isBlossom ? 0.3 : 0.55);
    PRINTED(pr)
}

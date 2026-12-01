#pragma once
#include <metal_stdlib>
using namespace metal;

// What every engine shader shares: the uniforms at buffer 0, the numbers and colours of solar-clawd's
// hooks/glsl/common.ts, the sky's gradient and the aurora's curtains. The bodies over them mix their colours over
// both as sky.ts does (`beneath`), so a body's fade is a colour or dots of its own colour. Light (the aurora, the
// halos, the lantern's beam, the events' glows, the lightning), the clouds' bodies and the sea's two edges fade by
// alpha, premultiplied in their own colour, as solar-clawd's do (rulings R23 and R38), and every halftone dot's
// edge is antialiased by its coverage (ruling R44). Theme colours stay opaque.
//
// Coordinates are scene pixels (1 pt), y down from the layer's top left: a layer pixel's centre times
// `scale`, so a coarse layer draws the same picture at half the resolution.

// Matches EngineUniforms in EngineUniforms.swift; engineUniformsLayoutMatches compares the two.
struct EngineUniforms {
    float2 size;        // the layer, in its own pixels
    float time;         // the scene's clock mod 3600 s, 0 when still
    float horizonRow;   // the sea's first row, in the layer's pixels
    float4 sun;         // elevation, azimuth, progress, isDay
    float4 moon;        // elevation, azimuth, illumination, waxing
    float nightness;
    float greyness;
    float cover;
    float wind;
    float precipitation;
    float stormAmount;
    float aurora;
    float scale;        // scene pixels a layer pixel
    float4 drift;
};

// The sky's gradient at this moment, worked out once on the CPU (DocScene+Sky.swift, from sky.ts:7-52):
// the stops at the sun's elevation with the evening's pink, the glow, and how the sky is toned.
struct SkyLook {
    float4 top;      // rgb; w: k, the dimming that keeps the brightest point at LUMINANCE
    float4 middle;   // rgb; w: how far toward its own grey the colour goes (greyness / 2)
    float4 horizon;  // rgb; w: the saturation tone() pushes it by
    float4 glow;     // rgb, the glow's colour; w: how strong it is
    float4 place;    // x: the glow's x as a share of the width; y: how much the look takes from the sky, 0...0.5
                     // in hundredths; zw 0
};

struct EngineOut {
    float4 position [[position]];
};

// --- Numbers (common.ts:71-96) ---------------------------------------------------

static inline uint hashu(uint x) {
    x ^= x >> 16u; x *= 0x7feb352du;
    x ^= x >> 15u; x *= 0x846ca68bu;
    x ^= x >> 16u;
    return x;
}
// GLSL's int arithmetic wraps; uint's does in Metal too, so seeds are built in uint.
static inline uint hashi(uint n) { return hashu(n); }
static inline float rand(uint n) { return float(hashu(n) >> 8u) / 16777216.0; }

// Whether what falls at x is kept: all of it clear of the text's edge, none at it, and beside it the share
// RainEdge.kept gives (RainEdge.swift), by a number of its own, so the rain thins out by losing streaks and the
// sea by losing rings.
static inline bool keptAt(float x, float edge, float fade, uint n) {
    float t = clamp((x - edge) / fade, 0.0, 1.0);
    return rand(n) < t * t * (3.0 - 2.0 * t);
}

// Smooth 1D value noise in [0, 1]. The lattice repeats every `period` steps, so a phase that moves along it
// can be wrapped by the period on the CPU with no seam.
static inline float noise(float x, int seed, int period) {
    float i = floor(x);
    int a = int(i) % period;
    if (a < 0) a += period;
    int b = (a + 1) % period;
    float ra = rand(uint(a) * 374761u + uint(seed) * 668265u);
    float rb = rand(uint(b) * 374761u + uint(seed) * 668265u);
    return mix(ra, rb, smoothstep(0.0, 1.0, x - i));
}
static inline float noise(float x, int seed) {
    float i = floor(x);
    float ra = rand(uint(int(i)) * 374761u + uint(seed) * 668265u);
    float rb = rand(uint(int(i) + 1) * 374761u + uint(seed) * 668265u);
    return mix(ra, rb, smoothstep(0.0, 1.0, x - i));
}

// --- Colours (common.ts:114-117, 202) -------------------------------------------

static inline float luminance(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }
static inline float3 grey(float3 c) { return float3(luminance(c)); }
static inline float3 vivid(float3 c, float k) { float g = luminance(c); return clamp(g + (c - g) * k, 0.0, 1.0); }

// The ordered 4 × 4 threshold of a layer pixel, (0.5 ... 15.5) / 16: a fade of amount a draws where a is above it.
static inline float bayer(float2 position) {
    const int B[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };
    uint2 i = uint2(position) & 3u;
    return (float(B[i.y * 4 + i.x]) + 0.5) / 16.0;
}

// How much of `at` a risograph halftone dot covers (common.ts:121-129): dots `pitch` apart at `angle` degrees,
// their edges antialiased.
static inline float screenDot(float2 at, float tone, float pitch, float angle) {
    if (tone <= 0.01) return 0.0;
    if (tone >= 0.99) return 1.0;
    float a = angle * M_PI_F / 180.0;
    float2 uv = float2(at.x * cos(a) + at.y * sin(a), -at.x * sin(a) + at.y * cos(a)) / pitch;
    float d = length(uv - floor(uv + 0.5)) * pitch;
    float r = pitch * sqrt(tone / M_PI_F) * 1.1;
    return clamp(r - d + 0.5, 0.0, 1.0);
}

// The same dot with its turn given as a 2 × 2 matrix (cos, −sin, sin, cos by columns, worked out on the CPU), so a
// pixel does no sin or cos, and its edge antialiased over one pixel of the layer, `scale` scene pixels.
static inline float screenTurned(float2 at, float tone, float pitch, float2x2 turn, float scale) {
    if (tone <= 0.01) return 0.0;
    if (tone >= 0.99) return 1.0;
    float2 uv = turn * at / pitch;
    float d = length(uv - floor(uv + 0.5)) * pitch;
    float r = pitch * sqrt(tone / M_PI_F) * 1.1;
    return clamp((r - d) / scale + 0.5, 0.0, 1.0);
}

static inline float2x2 turnOf(float4 t) { return float2x2(t.xy, t.zw); }

// --- The inks (hooks/paint.ts INKS, common.ts:200-210) ------------------------------

constant float3 INK_BLUE = float3(0.0, 0.4706, 0.749);
constant float3 INK_PINK = float3(1.0, 0.2824, 0.6902);
constant float3 INK_YELLOW = float3(1.0, 0.9098, 0.0);
constant float3 INK_GREEN = float3(0.0, 0.6627, 0.3608);
constant float3 INK_ORANGE = float3(1.0, 0.4235, 0.1843);
constant float3 INK_VIOLET = float3(0.4627, 0.3569, 0.6549);
constant float3 INK_INDIGO = float3(0.1804, 0.1922, 0.5725);
constant float3 CREAM = float3(0.9608, 0.9373, 0.8784);

// An ink dimmed by k and pushed from its grey by solar-clawd's SATURATION (common.ts:202): what the clouds, the
// sea and the scenery are toned by, which keep k alone and not the sky's own tune.
static inline float3 inkTone(float3 c, float k) { return vivid(c * k, 1.35); }
// Half dimmed, as the sun is, so small things stay visible on a dimmed sky (common.ts:210).
static inline float3 lift(float3 c, float k) { return mix(inkTone(c, k), c, 0.5); }

// --- The sky (sky.ts:54-59, :90-91) ---------------------------------------------

// The gradient at p: top to middle over the top 0.55 of the layer, middle to horizon below, the glow over the
// sun's foot, and half the weather's grey, dimmed by what the person's look takes from it. Before the tone. All that
// reads the sky reads it here (`skyAt`, `beneath`), so what mixes itself over the sky follows the dimming, and an
// ink of its own keeps k alone.
static inline float3 skyGradient(float2 p, float2 res, constant SkyLook &look) {
    float v = clamp(p.y / res.y, 0.0, 1.0);
    float3 base = v < 0.55 ? mix(look.top.rgb, look.middle.rgb, v / 0.55)
                           : mix(look.middle.rgb, look.horizon.rgb, (v - 0.55) / 0.45);
    float dx = p.x / res.x - look.place.x;
    float3 c = mix(base, look.glow.rgb, look.glow.w * v * v * exp(-dx * dx * 6.0) * 0.55);
    return mix(c, grey(c), look.middle.w) * (1.0 - look.place.y);
}

// The sky toned as the neutral tune does (sky.ts:91, common.ts tone()): dimmed by k, pushed from its grey.
static inline float3 skyTone(float3 c, constant SkyLook &look) {
    return vivid(c * look.top.w, look.horizon.w);
}

static inline float3 skyAt(float2 p, float2 res, constant SkyLook &look) {
    return skyTone(skyGradient(p, res, look), look);
}

// --- The aurora (sky.ts:106-120) -------------------------------------------------

// The aurora as it stands this frame: its four noises' phases (sky.ts's t × 0.02, −0.04, 0.15, −0.03, each
// wrapped by AURORA_PERIOD on the CPU) and x: its strength, y: the height its curtains are measured in. A
// strength of 0 is no aurora, or none beneath the layer that reads it.
struct AuroraLook {
    float4 phases;
    float4 band;
};

#define AURORA_PERIOD 1024

// How much of the curtains' colour sky.ts mixes over the sky at p (strength × 0.75 × ray × fold × falloff), and
// that colour, before the tone. 0 outside the curtains.
static inline float auroraAt(float2 p, float2 res, constant AuroraLook &a, thread float3 &color) {
    if (a.band.x <= 0.0) return 0.0;
    float x = p.x / res.x;
    float h = a.band.y;
    float base = h * (0.22 + 0.16 * noise(x * 4.0 + a.phases.x, 1, AURORA_PERIOD));
    float tall = h * (0.12 + 0.22 * noise(x * 9.0 + a.phases.y, 2, AURORA_PERIOD));
    float reach = tall * 0.25;
    if (p.y < base - tall || p.y > base + reach) return 0.0;
    float ray = 0.25 + 0.75 * pow(noise(x * 40.0 + a.phases.z, 3, AURORA_PERIOD), 3.0);
    float fold = smoothstep(0.25, 0.75, noise(x * 3.5 + a.phases.w, 4, AURORA_PERIOD));
    float rel = (base - p.y) / tall;
    float falloff = rel >= 0.0 ? exp(-rel * 2.4) : exp(rel * tall / (reach * 0.3)) * 0.6;
    color = mix(float3(0.239, 1.0, 0.627), float3(0.659, 0.42, 1.0), clamp(rel * 1.4, 0.0, 1.0));
    return clamp(a.band.x * ray * fold * falloff * 0.75, 0.0, 1.0);
}

// What sky.ts mixes the stars, the moon and the sun over at p, before the tone: the gradient with the aurora's
// light mixed in at its amount, as the aurora's own layer below lays it by alpha. Both are the engine's own
// kinds, so a layer over them knows them exactly.
static inline float3 beneath(float2 p, float2 res, constant SkyLook &look, constant AuroraLook &aurora) {
    float3 sky = skyGradient(p, res, look);
    float3 color;
    float amount = auroraAt(p, res, aurora, color);
    return amount > 0.0 ? mix(sky, color, amount) : sky;
}

// --- Where things are drawn -------------------------------------------------------

// A corner of a quad over `box` (x0, y0, x1, y1 in scene pixels), as a triangle strip.
static inline float4 boxCorner(uint vid, float4 box, constant EngineUniforms &u) {
    float2 corner = float2((vid & 1) != 0 ? box.z : box.x, (vid & 2) != 0 ? box.w : box.y) / u.scale;
    return float4(corner.x / u.size.x * 2.0 - 1.0, 1.0 - corner.y / u.size.y * 2.0, 0.0, 1.0);
}

// A dome point (window heights from the top centre, hooks/dome.ts) as scene pixels (common.ts:161).
static inline float2 domeToPixel(float2 d, float2 res) { return float2(res.x * 0.5 + d.x * res.y, d.y * res.y); }

static inline float segmentDistance(float2 p, float2 a, float2 b) {
    float2 ab = b - a;
    float h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
    return length(p - a - ab * h);
}

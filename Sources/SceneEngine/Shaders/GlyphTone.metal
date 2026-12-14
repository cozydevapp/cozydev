#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's tone (GlyphTones.swift), drawn only for a theme with a tone cell and a tone entry:
//   1. a tone still's plate: its tone cells drawn once for the view, a point a cell, into a texture the size of the
//      tone grid, as a still's cells are drawn into its plate (Glyphs.metal);
//   2. the tone grid's pass: every showing tone entry laid in stack order into three textures of one texel a tone cell
//      (R3): `base` (r the tone, g the surface plus one in its low six bits and the step's code in its high two, b the
//      layer's mover in its high four bits), `veil` (a sinking cell over it) and `lift` (the tone a lift adds). Each
//      attachment is blended by an alpha the fragment gives it, 1 to replace and 0 to leave, so nothing reads the
//      target and the stored bytes come through whole;
//   3. the toned image: one draw over the scene's area in the target, where each pixel finds its tone cell and is
//      given the ink its tone has against a threshold fixed to the canvas (R5, R6), and shows only where the fade's
//      weight is over that threshold (R11); where no cell lies its alpha is 0 and the target shows.

// A tone layer's draw into its plate (GlyphTones.Place): where the canvas's top-left tone cell lies in the tone grid,
// the grid's size in tone cells, and the layer's step.
struct GlyphTonePlace {
    int4 canvas;   // x, y: the canvas's top-left in the tone grid's texels
    float4 grid;   // x, y: the tone grid's size in texels
    uint4 layer;   // x: the layer's step in tone cells, 1, 2 or 4
};

struct GlyphTonePointOut {
    float4 position [[position]];
    float size [[point_size]];
    uint lo [[flat]];
    uint hi [[flat]];
};

// One tone cell as one point of its step's side: its 48 bits as GlyphToneCell packs them, `lo` bits 0–31 (column
// 0–10, row 11–23, tone 24–31) and `hi` bits 32–47 (surface 0–4, coverage 5–8). A cell off the grid lands outside the
// target and is clipped.
vertex GlyphTonePointOut glyph_tone_point_vertex(uint vid [[vertex_id]], const device ushort *cells [[buffer(0)]],
                                                 constant GlyphTonePlace &place [[buffer(1)]]) {
    uint lo = uint(cells[vid * 3u]) | (uint(cells[vid * 3u + 1u]) << 16u);
    uint hi = uint(cells[vid * 3u + 2u]);
    float step = float(place.layer.x);
    float2 at = (float2(float(lo & 0x7ffu), float((lo >> 11u) & 0x1fffu)) + 0.5) * step + float2(place.canvas.xy);
    float2 clip = at / place.grid.xy * 2.0 - 1.0;
    GlyphTonePointOut out;
    out.position = float4(clip.x, -clip.y, 0.0, 1.0);
    out.size = step;
    out.lo = lo;
    out.hi = hi;
    return out;
}

// A tone still's plate: each cell's 48 bits as they are, and bit 16 of g set where the still has a cell; the last
// cell at a place wins.
fragment uint4 glyph_tone_plate_fragment(GlyphTonePointOut in [[stage_in]]) {
    return uint4(in.lo, in.hi | 0x10000u, 0u, 0u);
}

// The tone grid's three attachments.
struct GlyphToneGridOut {
    float4 base [[color(0)]];
    float4 veil [[color(1)]];
    float4 lift [[color(2)]];
};

// One layer's lay into the tone grid (GlyphTones.Lay): x the step's code (0, 1 and 2 for a step of 1, 2 and 4), y the
// surfaces the theme has.
struct GlyphToneLay {
    uint4 layer;
};

// A still laid from its plate: a full cell replaces `base` and clears `veil` and `lift`. A cell naming a surface the
// theme lacks is not laid, and nor, until sinking is drawn, is one of less than full coverage.
fragment GlyphToneGridOut glyph_tone_plate_lay_fragment(GlyphFullOut in [[stage_in]],
                                                        constant GlyphToneLay &lay [[buffer(0)]],
                                                        texture2d<uint, access::read> plate [[texture(0)]]) {
    uint2 cell = plate.read(uint2(in.position.xy)).xy;
    if ((cell.y & 0x10000u) == 0u) discard_fragment();
    uint surface = cell.y & 0x1fu, coverage = (cell.y >> 5u) & 0xfu;
    if (surface >= lay.layer.y || coverage != 15u) discard_fragment();
    GlyphToneGridOut out;
    out.base = float4(float(cell.x >> 24u) / 255.0, float((surface + 1u) | (lay.layer.x << 6u)) / 255.0, 0.0, 1.0);
    out.veil = float4(0.0, 0.0, 0.0, 1.0);
    out.lift = float4(0.0, 0.0, 0.0, 1.0);
    return out;
}

// One surface as GlyphTones.record lays it out, every number bounded there.
struct GlyphToneSurface {
    uint4 head;     // x: the inks of its ramp, 2...8, or 0 for a surface that is not drawn; y: its threshold, 0 Bayer
                    // and 1 blue
    float4 look;    // x: dither 0...1; y: grain in the theme's points, 0.5...2
    uint4 ramp[2];  // its ramp's inks, each one of the theme's
};

// The toned image's frame (GlyphTones.Image).
struct GlyphToneImage {
    float4 place;   // x, y: the tone grid's top-left in target pixels; z, w: target pixels a tone cell across and down
    float4 span;    // x: target pixels a theme point; y: where the fade begins and z its width, in the theme's points
    int4 origin;    // x, y: the canvas's top-left in target pixels
    uint4 count;    // x: the surfaces
};

// A pixel's threshold, 0...1 exclusive (a rank plus a half, over the count): its place in the threshold is its offset
// from the canvas's top-left in whole texels of `grain` pixels, wrapped by the threshold's side, so the pattern is
// fixed to the canvas and does not swim when the window is resized.
static inline float glyphToneThreshold(uint kind, float2 pixel, int2 origin, float grain,
                                       texture2d<uint, access::read> bayer, texture2d<uint, access::read> blue) {
    int side = kind == 1u ? 64 : 8;
    int2 at = int2(floor((floor(pixel) - float2(origin)) / grain)) % side;
    at += select(int2(0), int2(side), at < 0);
    uint rank = kind == 1u ? blue.read(uint2(at)).r : bayer.read(uint2(at)).r;
    return (float(rank) + 0.5) / float(side * side);
}

static inline uint glyphToneInk(constant GlyphToneSurface &s, uint k) { return s.ramp[k >> 2u][k & 3u]; }

// Every target pixel of the scene's area: its tone cell's tone along its surface's ramp of n inks, p = t (n − 1), the
// pair of inks i and i + 1 at p mixed by w = saturate((f − threshold × dither) / (1 − dither)), a step at a dither
// of 1 and a blend at 0, f = p − i. It shows only where the fade's weight is over the threshold, so the dots drop out
// toward the text in their own steady order, the dark between them first.
fragment float4 glyph_tone_image_fragment(GlyphFullOut in [[stage_in]], constant GlyphToneImage &u [[buffer(0)]],
                                          constant GlyphToneSurface *surfaces [[buffer(1)]],
                                          texture2d<float, access::read> base [[texture(0)]],
                                          texture2d<float, access::read> inks [[texture(1)]],
                                          texture2d<uint, access::read> bayer [[texture(2)]],
                                          texture2d<uint, access::read> blue [[texture(3)]]) {
    float2 g = floor((in.position.xy - u.place.xy) / u.place.zw);
    if (any(g < 0.0) || any(g >= float2(base.get_width(), base.get_height()))) return float4(0.0);
    float4 cell = base.read(uint2(g));
    uint surface = uint(cell.g * 255.0 + 0.5) & 63u;
    if (surface == 0u || surface > u.count.x) return float4(0.0);
    constant GlyphToneSurface &s = surfaces[surface - 1u];
    uint n = s.head.x;
    if (n < 2u) return float4(0.0);

    float grain = max(1.0, round(s.look.y * u.span.x));
    float threshold = glyphToneThreshold(s.head.y, in.position.xy, u.origin.xy, grain, bayer, blue);
    if (!(glyphFadeWeight(in.position.x / u.span.x, u.span.y, u.span.z) > threshold)) return float4(0.0);

    float p = clamp(cell.r, 0.0, 1.0) * float(n - 1u);
    float i = min(floor(p), float(n - 2u)), f = p - i;
    float dither = s.look.x, soft = 1.0 - dither;
    // Below a 256th the blend would leave a few pixels between two inks; there it is the step it nears.
    float w = soft < 1.0 / 256.0 ? (f > threshold * dither ? 1.0 : 0.0) : saturate((f - threshold * dither) / soft);
    uint last = inks.get_width() - 1u;
    float3 a = inks.read(uint2(min(glyphToneInk(s, uint(i)), last), 0u)).rgb;
    float3 b = inks.read(uint2(min(glyphToneInk(s, uint(i) + 1u), last), 0u)).rgb;
    return float4(mix(a, b, w), 1.0);
}

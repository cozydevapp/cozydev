#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's clouds of points (GlyphClouds.swift): drawn among the free draws in the marks' pass, under the free
// marks' scissor and their frame (`GlyphFreeDraw`), one instanced draw a showing cloud, a four-vertex strip a point.
// The vertex stage reads a point, makes its world place, sees it through the cloud's view and lights it there: by its
// own light, the fog, its turning from the eye (`back`), the cloud's light on its normal, and the fade's weight at its
// centre, which also keeps or drops it by its number as the fade keeps a free mark. The cloud's first `emitters` points
// shine: each is drawn as a light and, in a frame with a glow, feeds it (`glyph_cloud_emit_vertex`); the others take
// the glow by the cloud's `lit`. The fragment draws a round dot with a pixel of soft edge, or a shining point's light;
// the pipeline blends one, one − source alpha, and the point gives no alpha, so its light is added onto the frame.
// Nothing is sorted and nothing hides anything. A cloud in characters is not drawn here but gathered into the cells
// (GlyphGather.metal); its shining points feed the glow here as any cloud's do.

// A point's records, its view and `glyphCloudSee`, which the gather sees a point through too, are in GlyphShared.h.

// Which reaches of the glow a cloud's point reads, set when the pipeline is made: both off for the pipeline of a frame
// without a glow, which then binds no light texture. (3 and 4 are GlyphFree.metal's.)
constant bool glyphCloudNear [[function_constant(5)]];
constant bool glyphCloudWide [[function_constant(6)]];

struct GlyphCloudOut {
    float4 position [[position]];
    // Pixels from the point's centre.
    float2 local;
    // Its ink times its light.
    float3 colour [[flat]];
    // Its radius in pixels.
    float radius [[flat]];
    // 1 for a point that shines, drawn as a light.
    float shines [[flat]];
};

// A point drawn nowhere.
static inline GlyphCloudOut glyphCloudNone() {
    GlyphCloudOut out;
    out.position = float4(-2.0, -2.0, 0.0, 1.0);
    out.local = float2(0.0);
    out.colour = float3(0.0);
    out.radius = 0.0;
    out.shines = 0.0;
    return out;
}

// The draw's `baseInstance` is the cloud's first point, so `iid` counts from it and indexes the whole buffer; the
// point's number within its cloud is `iid` less the first. `salt` is the cloud's stack index × 0x9E3779B1.
//
// A point that shines is drawn as a light, on a quad three times its size; one that does not, in the pipeline of a
// frame with a glow and in a cloud whose `lit` is above 0, adds its ink times the glow's light at its centre times
// `lit`, its fog and the fade's weight.
vertex GlyphCloudOut glyph_cloud_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                        const device GlyphCloudPoint *points [[buffer(0)]],
                                        constant GlyphFreeDraw &d [[buffer(1)]],
                                        constant GlyphCloudView &c [[buffer(2)]],
                                        constant uint &salt [[buffer(3)]],
                                        texture2d<float, access::read> inks [[texture(0)]],
                                        texture2d<float> near [[texture(1), function_constant(glyphCloudNear)]],
                                        texture2d<float> wide [[texture(2), function_constant(glyphCloudWide)]]) {
    uint number = iid - uint(c.canvas.w);
    GlyphCloudSeen s;
    if (!glyphCloudSee(points[iid], number, c, d, s)) return glyphCloudNone();
    float2 at = s.at;

    // The fade's weight at its centre, and the point kept or dropped by its number as the fade keeps a free mark.
    float w = glyphFadeWeight(at.x, d.span.y, d.span.z);
    if (w <= 0.0 || glyphRand(number ^ salt) > w * 1.15) return glyphCloudNone();
    float light = s.light * w * c.look.z;

    // What the glow gives a point that does not shine, at its centre in cells of the grid as the free marks read it.
    float3 glow = float3(0.0);
    if ((glyphCloudNear || glyphCloudWide) && !s.shines && c.look.x > 0.0) {
        constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);
        float2 g = (at - d.target.zw) / float2(d.look.w, d.place.w);
        if (glyphCloudNear) glow += near.sample(smooth, g / float2(near.get_width(), near.get_height())).rgb * d.look.x;
        if (glyphCloudWide) {
            glow += wide.sample(smooth, g * 0.5 / float2(wide.get_width(), wide.get_height())).rgb * d.look.y;
        }
        glow *= c.look.x * s.fog * w;
    }

    // Its size: its own times how much nearer than `sizeAt` it is, held to four times and to 32 pt; a dot under a
    // pixel across is drawn a pixel across and dimmed by its area.
    float pt = d.place.z;
    float size = min(s.size, 32.0) * pt;
    if (size < 1.0) {
        light *= size * size;
        glow *= size * size;
        size = 1.0;
    }
    if (light < 1.0 / 400.0 && max(glow.r, max(glow.g, glow.b)) < 1.0 / 400.0) return glyphCloudNone();

    float3 ink = inks.read(uint2(min(s.ink, inks.get_width() - 1u), 0u)).rgb;
    float radius = 0.5 * size, reach = s.shines ? 3.0 * radius : radius + 1.0;
    float2 corner = float2(float(vid & 1u), float(vid >> 1u)) * 2.0 - 1.0;
    float2 local = corner * reach;
    float2 pixel = at * pt + local;
    GlyphCloudOut out;
    out.position = float4(pixel.x / d.target.x * 2.0 - 1.0, 1.0 - pixel.y / d.target.y * 2.0, 0.0, 1.0);
    out.local = local;
    out.colour = ink * light + ink * glow;
    out.radius = radius;
    out.shines = s.shines ? 1.0 : 0.0;
    return out;
}

// A point that does not shine is a round dot with a pixel of soft edge; one that shines is a light, a narrow and a
// wide Gaussian of its radius out to three times it (R7). Added: its colour premultiplied by its cover, and no alpha.
// In a theme with a cloud in characters (`glyphHides`), a cloud that stands before the written loses what of its light
// the written hides, a shining point's as a dot's, as the free marks do (GlyphFree.metal), from the frame at buffer 1
// and the gather's `body` at texture 0.
fragment float4 glyph_cloud_fragment(GlyphCloudOut in [[stage_in]],
                                     constant GlyphFreeDraw &d [[buffer(1), function_constant(glyphHides)]],
                                     texture2d<float, access::read> body [[texture(0), function_constant(glyphHides)]]) {
    float l = length(in.local), r = in.radius;
    float left = glyphHides ? 1.0 - glyphHiddenShare(in.position.xy, d, body) : 1.0;
    if (in.shines > 0.5) {
        if (l > 3.0 * r || left <= 0.0) discard_fragment();
        float l2 = l * l, r2 = r * r;
        float shape = 0.55 * exp(-l2 / (0.35 * r2 + 0.3)) + 0.45 * exp(-l2 / (2.0 * r2 + 0.5));
        return float4(in.colour * shape * left, 0.0);
    }
    float cover = clamp(0.5 - (l - r), 0.0, 1.0) * left;
    if (cover <= 0.0) discard_fragment();
    return float4(in.colour * cover, 0.0);
}

// The glow's emit pass (GlyphLight.swift's `Emitter.cloud`): a cloud's shining points, each at its centre in cells of
// the grid, a quad two cells a side around it whose fragment weighs each cell by a tent, one at the centre and none a
// cell from it, as a grain's is. Its light is its ink times its own light, the fog and `back`, times the emit's
// strength; no fade, which the lit pass lays on every cell. The frame is the emit pass's: `span` as the marks' pass
// has it, `target` the grid's columns and rows and its column 0's left edge and row 0's top in points, `look.w` and
// `place.w` points a cell across and down. Buffers 3, 4 and 5, so the cells' at 0 and 1 stay bound for the cells' emitters.
struct GlyphCloudEmitOut {
    float4 position [[position]];
    // Cells from the point's centre.
    float2 local;
    float light [[flat]];
    uint ink [[flat]];
};

vertex GlyphCloudEmitOut glyph_cloud_emit_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                                 const device GlyphCloudPoint *points [[buffer(3)]],
                                                 constant GlyphCloudView &c [[buffer(4)]],
                                                 constant GlyphFreeDraw &d [[buffer(5)]]) {
    GlyphCloudEmitOut out;
    GlyphCloudSeen s;
    if (!glyphCloudSee(points[iid], iid - uint(c.canvas.w), c, d, s) || !(s.light > 0.0)) {
        out.position = float4(-2.0, -2.0, 0.0, 1.0);
        out.local = float2(0.0);
        out.light = 0.0;
        out.ink = 0u;
        return out;
    }
    float2 corner = float2(float(vid & 1u), float(vid >> 1u)) * 2.0 - 1.0;
    float2 cell = (s.at - d.target.zw) / float2(d.look.w, d.place.w) + corner;
    out.position = float4(cell.x / d.target.x * 2.0 - 1.0, 1.0 - cell.y / d.target.y * 2.0, 0.0, 1.0);
    out.local = corner;
    out.light = s.light;
    out.ink = s.ink;
    return out;
}

static inline GlyphEmitted glyphCloudEmitted(GlyphCloudEmitOut in, constant GlyphEmitDraw &d,
                                             texture2d<float, access::read> inks) {
    float2 tent = max(1.0 - abs(in.local), 0.0);
    float3 light = pow(inks.read(uint2(min(in.ink, inks.get_width() - 1u), 0u)).rgb, 2.2) * in.light * d.put.x
        * tent.x * tent.y * d.put.w;
    GlyphEmitted out = {float3(0.0), float3(0.0)};
    if (d.put.y > 0.5) out.wide = light; else out.near = light;
    return out;
}

fragment float4 glyph_cloud_emit_fragment(GlyphCloudEmitOut in [[stage_in]], constant GlyphEmitDraw &d [[buffer(0)]],
                                          texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedOne(glyphCloudEmitted(in, d, inks), d);
}

fragment GlyphEmitPair glyph_cloud_emit_pair_fragment(GlyphCloudEmitOut in [[stage_in]],
                                                      constant GlyphEmitDraw &d [[buffer(0)]],
                                                      texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedPair(glyphCloudEmitted(in, d, inks));
}

// The front of a cloud in tone in the glow's emit pass (GlyphLight.swift's `Emitter.toneCloud`, R10, F3): as a shining
// point's, but its light is its tone (`glyphTonePointTone`, as the gather to tone gives it) and its colour its surface's
// ramp ink at that tone, the two inks around it mixed in linear light, as a surface that emits feeds the glow from the
// tone grid (R9); the point's own ink is not read. A point the gather would not take feeds nothing. Buffers 3 to 5 as
// the shining points'; the draw of the cloud's gather at 6 and the surfaces at 7.
struct GlyphCloudToneEmitOut {
    float4 position [[position]];
    // Cells from the point's centre.
    float2 local;
    float light [[flat]];
    // The ramp's two inks around the tone, and how far toward the second it lies.
    uint2 inks [[flat]];
    float toward [[flat]];
};

vertex GlyphCloudToneEmitOut glyph_cloud_tone_emit_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                                          const device GlyphCloudPoint *points [[buffer(3)]],
                                                          constant GlyphCloudView &c [[buffer(4)]],
                                                          constant GlyphFreeDraw &d [[buffer(5)]],
                                                          constant GlyphToneGatherDraw &g [[buffer(6)]],
                                                          constant GlyphToneSurface *surfaces [[buffer(7)]]) {
    GlyphCloudToneEmitOut out;
    out.position = float4(-2.0, -2.0, 0.0, 1.0);
    out.local = float2(0.0);
    out.light = 0.0;
    out.inks = uint2(0u);
    out.toward = 0.0;
    GlyphCloudSeen s;
    uint number = iid - uint(c.canvas.w);
    GlyphCloudPoint point = points[iid];
    uint surface = glyphTonePointSurface(point);
    if (!glyphTonePointHeld(surface, number, g) || !glyphCloudSee(point, number, c, d, s)) return out;
    float tone = glyphTonePointTone(point, surface, number, s, c, g, surfaces);
    constant GlyphToneSurface &ramp = surfaces[surface];
    uint n = ramp.head.x;
    if (!(tone > 0.0) || n < 2u) return out;
    float p = tone * float(n - 1u), i = min(floor(p), float(n - 2u));
    uint k = uint(i);
    float2 corner = float2(float(vid & 1u), float(vid >> 1u)) * 2.0 - 1.0;
    float2 cell = (s.at - d.target.zw) / float2(d.look.w, d.place.w) + corner;
    out.position = float4(cell.x / d.target.x * 2.0 - 1.0, 1.0 - cell.y / d.target.y * 2.0, 0.0, 1.0);
    out.local = corner;
    out.light = tone;
    out.inks = uint2(ramp.ramp[k >> 2u][k & 3u], ramp.ramp[(k + 1u) >> 2u][(k + 1u) & 3u]);
    out.toward = p - i;
    return out;
}

static inline GlyphEmitted glyphCloudToneEmitted(GlyphCloudToneEmitOut in, constant GlyphEmitDraw &d,
                                                 texture2d<float, access::read> inks) {
    float2 tent = max(1.0 - abs(in.local), 0.0);
    uint last = inks.get_width() - 1u;
    float3 a = pow(inks.read(uint2(min(in.inks.x, last), 0u)).rgb, 2.2);
    float3 b = pow(inks.read(uint2(min(in.inks.y, last), 0u)).rgb, 2.2);
    float3 light = mix(a, b, in.toward) * in.light * d.put.x * tent.x * tent.y * d.put.w;
    GlyphEmitted out = {float3(0.0), float3(0.0)};
    if (d.put.y > 0.5) out.wide = light; else out.near = light;
    return out;
}

fragment float4 glyph_cloud_tone_emit_fragment(GlyphCloudToneEmitOut in [[stage_in]],
                                               constant GlyphEmitDraw &d [[buffer(0)]],
                                               texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedOne(glyphCloudToneEmitted(in, d, inks), d);
}

fragment GlyphEmitPair glyph_cloud_tone_emit_pair_fragment(GlyphCloudToneEmitOut in [[stage_in]],
                                                           constant GlyphEmitDraw &d [[buffer(0)]],
                                                           texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedPair(glyphCloudToneEmitted(in, d, inks));
}

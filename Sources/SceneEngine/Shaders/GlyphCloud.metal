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
// Nothing is sorted and nothing hides anything.

// Which reaches of the glow a cloud's point reads, set when the pipeline is made: both off for the pipeline of a frame
// without a glow, which then binds no light texture. (3 and 4 are GlyphFree.metal's.)
constant bool glyphCloudNear [[function_constant(5)]];
constant bool glyphCloudWide [[function_constant(6)]];

// The uniforms of one cloud, ten rows as GlyphCloudView in GlyphClouds.swift lays them out.
struct GlyphCloudView {
    float4 right;   // xyz: the camera's right
    float4 up;      // xyz: its up
    float4 forward; // xyz: the direction it looks
    float4 eye;     // xyz: where it stands
    float4 lens;    // x: the focal length in points; y, z: where `look` lands, in points from the canvas's top-left;
                    // w: `sizeAt`
    float4 canvas;  // x, y: the canvas's width and height in points; z: `unit`; w: the cloud's first point in the buffer
    float4 fog;     // x: its start; y: its length; z: `ambient`; w: `back`
    float4 light;   // xyz: the unit direction toward the light; w: 1 when the cloud has a light
    float4 turn;    // x, y: the turn's cosine and sine; z, w: the pivot's x and z
    float4 look;    // x: `lit`; y: `emitters`
};

// A point's 12 bytes as GlyphCloudPoint (CozyCore) packs them: word 0 x | y << 16, word 1 z | light << 16 | size << 24
// (eighths of a point), word 2 ink 12 | flat 1 | five spare | normal 14. Three words, not a uint3, which strides 16.
struct GlyphCloudPoint {
    uint w0, w1, w2;
};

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

// The unit direction a 14-bit octahedral code names, as GlyphCloudPoint.direction(of:) decodes it.
static inline float3 glyphCloudNormal(uint code) {
    float2 f = float2(float(code & 127u), float((code >> 7u) & 127u)) / 127.0 * 2.0 - 1.0;
    float z = 1.0 - abs(f.x) - abs(f.y);
    if (z < 0.0) f = (1.0 - abs(f.yx)) * float2(f.x < 0.0 ? -1.0 : 1.0, f.y < 0.0 ? -1.0 : 1.0);
    return normalize(float3(f, z));
}

// A point as its cloud's view sees it: where it lands, and the light it keeps before the fade.
struct GlyphCloudSeen {
    // In points from the window's top-left.
    float2 at;
    // From the eye, and how far along the view.
    float3 v;
    float depth;
    // The fog over its distance times its fading out near the eye.
    float fog;
    // Its own light times `fog`, `back` and, for a point with a normal that does not shine, the cloud's light.
    float light;
    uint ink;
    // Its size in points, before the window's pixels.
    float size;
    // Whether it is one of the cloud's first `emitters`.
    bool shines;
};

// Point `number` of its cloud seen through the cloud's view: false when it is not drawn, behind the eye, nearer than a
// sixteenth of `sizeAt` or outside the canvas. The marks' pass and the glow's emit pass both see a point through it, so
// the glow stands where its point is drawn.
static inline bool glyphCloudSee(GlyphCloudPoint point, uint number, constant GlyphCloudView &c,
                                 constant GlyphFreeDraw &d, thread GlyphCloudSeen &s) {
    uint w0 = point.w0, w1 = point.w1, w2 = point.w2;
    float3 p = float3(float(as_type<int>(w0 << 16u) >> 16), float(as_type<int>(w0) >> 16),
                      float(as_type<int>(w1 << 16u) >> 16)) * c.canvas.z;
    // The turn: the point turned about the vertical axis at the pivot, counter-clockwise seen from above (+x toward
    // +z); its normal is turned with it below, the light's direction is not.
    float2 off = p.xz - c.turn.zw;
    p.xz = c.turn.zw + float2(c.turn.x * off.x - c.turn.y * off.y, c.turn.y * off.x + c.turn.x * off.y);

    // Seen from the eye: behind it, or nearer than a sixteenth of `sizeAt`, it is not drawn.
    float3 v = p - c.eye.xyz;
    float depth = dot(v, c.forward.xyz), sizeAt = c.lens.w;
    if (!(depth > sizeAt / 16.0)) return false;
    // Where it lands, in points from the canvas's top-left; outside the canvas it is not drawn.
    float2 seen = c.lens.yz + float2(dot(v, c.right.xyz), -dot(v, c.up.xyz)) / depth * c.lens.x;
    if (!(all(seen >= 0.0) && all(seen <= c.canvas.xy))) return false;
    // In points from the window's top-left: the canvas's right edge is the window's.
    s.at = float2(d.span.x - c.canvas.x + seen.x, d.span.w + seen.y);
    s.v = v;
    s.depth = depth;
    s.shines = float(number) < c.look.y;

    // Its light: its own, the fog over its distance, fading out between an eighth and a sixteenth of `sizeAt`.
    s.fog = exp(-max(length(v) - c.fog.x, 0.0) / c.fog.y) * smoothstep(sizeAt / 16.0, sizeAt / 8.0, depth);
    float light = float((w1 >> 16u) & 0xffu) / 255.0 * s.fog;
    if (((w2 >> 12u) & 1u) == 0u) {
        // A point with a normal keeps `back` of its light as it turns from the eye, shining or not; one that does not
        // shine takes the cloud's light on it.
        float3 n = glyphCloudNormal(w2 >> 18u);
        n.xz = float2(c.turn.x * n.x - c.turn.y * n.z, c.turn.y * n.x + c.turn.x * n.z);
        light *= mix(c.fog.w, 1.0, smoothstep(-0.25, 0.35, -dot(n, normalize(v))));
        if (!s.shines && c.light.w > 0.5) light *= c.fog.z + (1.0 - c.fog.z) * max(dot(n, c.light.xyz), 0.0);
    }
    s.light = light;
    s.ink = w2 & 0xfffu;
    s.size = float(w1 >> 24u) / 8.0 * min(sizeAt / depth, 4.0);
    return true;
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
    float light = s.light * w;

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
fragment float4 glyph_cloud_fragment(GlyphCloudOut in [[stage_in]]) {
    float l = length(in.local), r = in.radius;
    if (in.shines > 0.5) {
        if (l > 3.0 * r) discard_fragment();
        float l2 = l * l, r2 = r * r;
        float shape = 0.55 * exp(-l2 / (0.35 * r2 + 0.3)) + 0.45 * exp(-l2 / (2.0 * r2 + 0.5));
        return float4(in.colour * shape, 0.0);
    }
    float cover = clamp(0.5 - (l - r), 0.0, 1.0);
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

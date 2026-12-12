#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's clouds of points (GlyphClouds.swift): drawn among the free draws in the marks' pass, under the free
// marks' scissor and their frame (`GlyphFreeDraw`), one instanced draw a showing cloud, a four-vertex strip a point.
// The vertex stage reads a point, makes its world place, sees it through the cloud's view and lights it there: by its
// own light, the fog, its turning from the eye (`back`), the cloud's light on its normal, and the fade's weight at its
// centre, which also keeps or drops it by its number as the fade keeps a free mark. The fragment draws a round dot
// with a pixel of soft edge; the pipeline blends one, one − source alpha, and the dot gives no alpha, so its light is
// added onto the frame. Nothing is sorted and nothing hides anything.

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
};

// A point drawn nowhere.
static inline GlyphCloudOut glyphCloudNone() {
    GlyphCloudOut out;
    out.position = float4(-2.0, -2.0, 0.0, 1.0);
    out.local = float2(0.0);
    out.colour = float3(0.0);
    out.radius = 0.0;
    return out;
}

// The unit direction a 14-bit octahedral code names, as GlyphCloudPoint.direction(of:) decodes it.
static inline float3 glyphCloudNormal(uint code) {
    float2 f = float2(float(code & 127u), float((code >> 7u) & 127u)) / 127.0 * 2.0 - 1.0;
    float z = 1.0 - abs(f.x) - abs(f.y);
    if (z < 0.0) f = (1.0 - abs(f.yx)) * float2(f.x < 0.0 ? -1.0 : 1.0, f.y < 0.0 ? -1.0 : 1.0);
    return normalize(float3(f, z));
}

// The draw's `baseInstance` is the cloud's first point, so `iid` counts from it and indexes the whole buffer; the
// point's number within its cloud is `iid` less the first. `salt` is the cloud's stack index × 0x9E3779B1.
vertex GlyphCloudOut glyph_cloud_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                        const device GlyphCloudPoint *points [[buffer(0)]],
                                        constant GlyphFreeDraw &d [[buffer(1)]],
                                        constant GlyphCloudView &c [[buffer(2)]],
                                        constant uint &salt [[buffer(3)]],
                                        texture2d<float, access::read> inks [[texture(0)]],
                                        texture2d<float> near [[texture(1), function_constant(glyphCloudNear)]],
                                        texture2d<float> wide [[texture(2), function_constant(glyphCloudWide)]]) {
    GlyphCloudPoint point = points[iid];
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
    if (!(depth > sizeAt / 16.0)) return glyphCloudNone();
    // Where it lands, in points from the canvas's top-left; outside the canvas it is not drawn.
    float2 seen = c.lens.yz + float2(dot(v, c.right.xyz), -dot(v, c.up.xyz)) / depth * c.lens.x;
    if (!(all(seen >= 0.0) && all(seen <= c.canvas.xy))) return glyphCloudNone();
    // In points from the window's top-left: the canvas's right edge is the window's.
    float2 at = float2(d.span.x - c.canvas.x + seen.x, d.span.w + seen.y);

    // The fade's weight at its centre, and the point kept or dropped by its number as the fade keeps a free mark.
    float w = glyphFadeWeight(at.x, d.span.y, d.span.z);
    uint number = iid - uint(c.canvas.w);
    if (w <= 0.0 || glyphRand(number ^ salt) > w * 1.15) return glyphCloudNone();

    // Its light: its own, the fog over its distance, fading out between an eighth and a sixteenth of `sizeAt`.
    float light = float((w1 >> 16u) & 0xffu) / 255.0;
    light *= exp(-max(length(v) - c.fog.x, 0.0) / c.fog.y);
    light *= smoothstep(sizeAt / 16.0, sizeAt / 8.0, depth);
    if (((w2 >> 12u) & 1u) == 0u) {
        // A point with a normal keeps `back` of its light as it turns from the eye, and takes the cloud's light on it.
        float3 n = glyphCloudNormal(w2 >> 18u);
        n.xz = float2(c.turn.x * n.x - c.turn.y * n.z, c.turn.y * n.x + c.turn.x * n.z);
        light *= mix(c.fog.w, 1.0, smoothstep(-0.25, 0.35, -dot(n, normalize(v))));
        if (c.light.w > 0.5) light *= c.fog.z + (1.0 - c.fog.z) * max(dot(n, c.light.xyz), 0.0);
    }
    light *= w;

    // Its size: its own times how much nearer than `sizeAt` it is, held to four times and to 32 pt; a dot under a
    // pixel across is drawn a pixel across and dimmed by its area.
    float pt = d.place.z;
    float size = min(float(w1 >> 24u) / 8.0 * min(sizeAt / depth, 4.0), 32.0) * pt;
    if (size < 1.0) {
        light *= size * size;
        size = 1.0;
    }
    if (light < 1.0 / 400.0) return glyphCloudNone();

    float3 ink = inks.read(uint2(min(w2 & 0xfffu, inks.get_width() - 1u), 0u)).rgb;
    float radius = 0.5 * size, reach = radius + 1.0;
    float2 corner = float2(float(vid & 1u), float(vid >> 1u)) * 2.0 - 1.0;
    float2 local = corner * reach;
    float2 pixel = at * pt + local;
    GlyphCloudOut out;
    out.position = float4(pixel.x / d.target.x * 2.0 - 1.0, 1.0 - pixel.y / d.target.y * 2.0, 0.0, 1.0);
    out.local = local;
    out.colour = ink * light;
    out.radius = radius;
    return out;
}

// A round dot with a pixel of soft edge, added: its colour premultiplied by its cover, and no alpha.
fragment float4 glyph_cloud_fragment(GlyphCloudOut in [[stage_in]]) {
    float cover = clamp(0.5 - (length(in.local) - in.radius), 0.0, 1.0);
    if (cover <= 0.0) discard_fragment();
    return float4(in.colour * cover, 0.0);
}

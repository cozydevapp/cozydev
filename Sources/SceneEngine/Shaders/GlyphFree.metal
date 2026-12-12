#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's free marks (GlyphScene.swift): marks that lie anywhere over the cells, drawn in the marks' pass after
// the marks' own draw and under its scissor, one instanced draw a showing free layer's frame, a four-vertex strip a
// mark. The vertex stage places a quad along the mark's own axes, its size plus a pixel and a half each way; it weighs
// the mark by the fade at its centre as the cells are weighed (`glyphFadeWeight`), drops it as the fade drops a cell's
// mark, by its own number, and scales its cover by the weight, so nothing is drawn left of the fade; in a frame with a
// glow it lights the mark's ink by the glow at its centre as the lit pass lights a cell's (`glyphLitColour`). The
// fragment draws the shape by its distance, premultiplied; the pipeline blends one, one − source alpha, and an added
// mark gives no alpha, so its ink is added to what lies under it. A free particles field's grains are drawn by the same
// fragment, each grain a quad its vertex stage places by its number and the tick.

// Which reaches of the glow the mark reads, set when the pipeline is made: both off for the pipeline of a frame without
// a glow, which then binds no light texture.
constant bool glyphFreeNear [[function_constant(3)]];
constant bool glyphFreeWide [[function_constant(4)]];
constant bool glyphFreeLit = glyphFreeNear || glyphFreeWide;

// The marks' numbers a free mark may have, GlyphMark's raw values.
constant uint GLYPH_FREE_LENS = 7, GLYPH_FREE_SQUARE = 8, GLYPH_FREE_RING = 9;

// One free layer's frame: where the canvas lies, the fade, the grid the glow is held in, and the glow's look.
struct GlyphFreeDraw {
    float4 place;  // x: the canvas's right edge in target pixels, y: its top in target pixels, z: target pixels a
                   // point, w: unused
    float4 span;   // x: the canvas's right edge in points from the window's left, y: where the fade begins, z: its
                   // width, w: the canvas's top in points from the window's top
    float4 target; // x, y: the target's size in pixels; z, w: column 0's left edge and row 0's top in points
    float4 look;   // x: the near reach's gain, y: the wide one's, z: the haze, w: points a cell
    uint4 salt;    // x: the layer's stack index × 0x9E3779B1, which a mark's number is mixed with
};

struct GlyphFreeOut {
    float4 position [[position]];
    // Pixels from the mark's centre along its own axes.
    float2 local;
    // rgb: the mark's ink, lit in a frame with a glow; a: its alpha times the fade's weight at its centre.
    float4 colour [[flat]];
    uint hi [[flat]];
    // Its size in pixels.
    float size [[flat]];
};

// A dot of weight 4…7 is soft: its distance divided by 1 + soft, soft up to half its size in pixels.
static inline float glyphFreeSoft(uint hi, float size) {
    return max(float((hi >> 29u) & 7u) - 3.0, 0.0) / 4.0 * 0.5 * size;
}

// A mark drawn nowhere.
static inline GlyphFreeOut glyphFreeNone() {
    GlyphFreeOut out;
    out.position = float4(-2.0, -2.0, 0.0, 1.0);
    out.local = float2(0.0);
    out.colour = float4(0.0);
    out.hi = 0u;
    out.size = 0.0;
    return out;
}

// A mark's quad, its centre at `centre` in target pixels, along its own axes (`along` a unit vector on the screen),
// its size plus a pixel and a half each way, and a soft dot's edge as far as its softness lets it.
static inline GlyphFreeOut glyphFreeQuad(uint vid, float2 centre, float2 along, float size, uint hi, float3 ink,
                                         float alpha, constant GlyphFreeDraw &d) {
    uint kind = hi & 15u;
    float reach = 0.5 * size + 1.5;
    if (kind != GLYPH_FREE_LENS && kind != GLYPH_FREE_SQUARE && kind != GLYPH_FREE_RING) {
        reach += 0.5 * glyphFreeSoft(hi, size);
    }
    float2 across = float2(-along.y, along.x);
    float2 corner = float2(float(vid & 1u), float(vid >> 1u)) * 2.0 - 1.0;
    float2 local = corner * reach;
    float2 pixel = centre + along * local.x + across * local.y;
    GlyphFreeOut out;
    out.position = float4(pixel.x / d.target.x * 2.0 - 1.0, 1.0 - pixel.y / d.target.y * 2.0, 0.0, 1.0);
    out.local = local;
    out.colour = float4(ink, alpha);
    out.hi = hi;
    out.size = size;
    return out;
}

// A free mark's 8 bytes as GlyphFreeMark (CozyCore) packs them: lo x 11 (quarter points from the canvas's right
// edge), y 13 (quarter points down from its top), size 8 (v, 32 (v / 255)² points); hi mark 4, angle 8 (1/256 of a
// turn), ink 12, alpha 4, add 1, weight 3. The draw's buffer begins at the frame's first mark, so a mark's number in
// its frame is its instance.
vertex GlyphFreeOut glyph_free_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                      const device uint2 *records [[buffer(0)]],
                                      constant GlyphFreeDraw &d [[buffer(1)]],
                                      texture2d<float, access::read> inks [[texture(0)]],
                                      texture2d<float> near [[texture(1), function_constant(glyphFreeNear)]],
                                      texture2d<float> wide [[texture(2), function_constant(glyphFreeWide)]]) {
    uint2 r = records[iid];
    uint lo = r.x, hi = r.y;
    float fromRight = float(lo & 0x7ffu) * 0.25, down = float((lo >> 11u) & 0x1fffu) * 0.25;
    float v = float(lo >> 24u) / 255.0;
    float pt = d.place.z, size = 32.0 * v * v * pt;
    float x = d.span.x - fromRight, y = d.span.w + down;

    // The fade's weight at the mark's centre, and the mark kept or dropped by its number as the fade keeps a cell's.
    float w = glyphFadeWeight(x, d.span.y, d.span.z);
    if (w <= 0.0 || glyphRand(iid ^ d.salt.x) > w * 1.15) return glyphFreeNone();

    float3 ink = inks.read(uint2(min((hi >> 12u) & 0xfffu, inks.get_width() - 1u), 0u)).rgb;
    bool add = ((hi >> 28u) & 1u) == 1u;
    if (glyphFreeLit && !add) {
        constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);
        // The mark's centre in cells of the grid, as the lit pass reads a cell's centre.
        float2 g = (float2(x, y) - d.target.zw) / d.look.w;
        float3 light = float3(0.0);
        if (glyphFreeNear) light += near.sample(smooth, g / float2(near.get_width(), near.get_height())).rgb * d.look.x;
        if (glyphFreeWide) light += wide.sample(smooth, g * 0.5 / float2(wide.get_width(), wide.get_height())).rgb * d.look.y;
        ink = glyphLitColour(ink, light * w, d.look.z);
    }

    float a = float((hi >> 4u) & 0xffu) * (2.0 * M_PI_F / 256.0);
    float2 centre = float2(d.place.x - fromRight * pt, d.place.y + down * pt);
    return glyphFreeQuad(vid, centre, float2(cos(a), -sin(a)), size, hi, ink, float((hi >> 24u) & 15u) / 15.0 * w, d);
}

// A free particles field's grains (GlyphFields.grains): instance i is grain (i / tail) × stride at place i mod tail of
// its tail, placed by its number and the field's numbers alone (`glyphGrainAt`), then drawn as a free mark is: weighed
// and dropped by the fade at its centre by its own number, lit by the glow there unless it adds, its size its field's
// less its own share of the spread, turned along its path or by the field's angle.
vertex GlyphFreeOut glyph_grain_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                       constant GlyphFreeDraw &d [[buffer(1)]],
                                       constant GlyphGrainField &f [[buffer(2)]],
                                       texture2d<float, access::read> inks [[texture(0)]],
                                       texture2d<float> near [[texture(1), function_constant(glyphFreeNear)]],
                                       texture2d<float> wide [[texture(2), function_constant(glyphFreeWide)]]) {
    uint tail = max(f.count.z, 1u), grain = (iid / tail) * f.count.w, k = iid % tail;
    if (grain >= f.count.y) return glyphFreeNone();
    GlyphGrainAt g = glyphGrainAt(f, grain, k);
    // Its centre in points from the window's top-left.
    float2 at = d.target.zw + g.at * d.look.w;
    float w = glyphFadeWeight(at.x, d.span.y, d.span.z);
    if (g.shown <= 0.0 || w <= 0.0 || glyphRand(grain ^ f.mark.w) > w * 1.15) return glyphFreeNone();

    uint hi = f.mark.x;
    float3 ink = inks.read(uint2(min(f.mark.y, inks.get_width() - 1u), 0u)).rgb;
    if (glyphFreeLit && ((hi >> 28u) & 1u) == 0u) {
        constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);
        float3 light = float3(0.0);
        if (glyphFreeNear) light += near.sample(smooth, g.at / float2(near.get_width(), near.get_height())).rgb * d.look.x;
        if (glyphFreeWide) light += wide.sample(smooth, g.at * 0.5 / float2(wide.get_width(), wide.get_height())).rgb * d.look.y;
        ink = glyphLitColour(ink, light * w, d.look.z);
    }

    float pt = d.place.z;
    float size = f.look.z * (1.0 - f.look.w * glyphUnit(glyphHash(g.own + 5u))) * pt;
    float speed = length(g.u);
    float2 along = f.turn.y > 0.5 && speed > 1e-9 ? g.u / speed : float2(cos(f.turn.x), -sin(f.turn.x));
    return glyphFreeQuad(vid, at * pt, along, size, hi, ink, g.shown * w, d);
}

// The mark's shape by its distance in pixels, its ink premultiplied by how much of the pixel it covers: a lens of
// radius 0.1 + size (0.04 + 0.02 weight) pt thinning toward its ends, a square of half side size / 2 and corner
// 0.15 size, a ring of stroke size / 5 held to 0.5 pt…size / 2, a dot of radius size / 2.
fragment float4 glyph_free_fragment(GlyphFreeOut in [[stage_in]], constant GlyphFreeDraw &d [[buffer(1)]]) {
    uint hi = in.hi, kind = hi & 15u;
    float2 q = in.local;
    float s = in.size, pt = d.place.z, dist;
    if (kind == GLYPH_FREE_LENS) {
        float weight = float((hi >> 29u) & 7u);
        float r = (0.1 + (s / pt) * (0.04 + 0.02 * weight)) * pt;
        float h = max(0.5 * s - 0.65 * r, 1e-3);
        float t = clamp(q.x / h, -1.0, 1.0);
        dist = length(q - float2(h * t, 0.0)) - r * (1.0 - 0.35 * t * t);
    } else if (kind == GLYPH_FREE_SQUARE) {
        float h = 0.5 * s, r = 0.15 * s;
        float2 e = abs(q) - (h - r);
        dist = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - r;
    } else if (kind == GLYPH_FREE_RING) {
        float stroke = min(max(0.2 * s, 0.5 * pt), 0.5 * s);
        dist = abs(length(q) - (0.5 * s - 0.5 * stroke)) - 0.5 * stroke;
    } else {
        dist = (length(q) - 0.5 * s) / (1.0 + glyphFreeSoft(hi, s));
    }
    float cover = clamp(0.5 - dist, 0.0, 1.0) * in.colour.a;
    if (cover <= 0.0) discard_fragment();
    bool add = ((hi >> 28u) & 1u) == 1u;
    return float4(in.colour.rgb * cover, add ? 0.0 : cover);
}

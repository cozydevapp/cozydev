#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's glow (GlyphLight.swift), drawn between the cells' pass and the marks' in a frame where something
// feeding it shows, all at cell resolution:
//   1. emit: each showing emitter layer's frame drawn again, as points or a still from its plate, and each showing
//      free field's grains that feed it, into one `rgba16Float` texture a reach the theme declares, added up in linear
//      light: a feeding light its ink times its strength to its reach, an emitting put its ink times its layer's emit
//      strength to its layer's reach, a grain its ink times its field's strength to its field's reach. Nothing else
//      writes there;
//   2. blur: each reach a separable Gaussian, the near one at the grid's size, the wide one at half of it, its
//      horizontal pass sampling the emit texture between texels;
//   3. lit: every cell's ink and ground with the light added, weighed by the fade, into the pair the marks' pass reads.

// 1. Emit -----------------------------------------------------------------------------------------------------------

// One emitter layer's draw: x its emitting puts' strength, y their reach (0 near, 1 wide), z the reach the pass's one
// attachment holds, when the glow has one reach.
struct GlyphEmitDraw {
    float4 put;
};

// What a cell gives each reach, in linear light: nothing unless it is a feeding light or an emitting put.
struct GlyphEmitted {
    float3 near;
    float3 wide;
};

static inline GlyphEmitted glyphEmitted(uint lo, uint hi, constant GlyphEmitDraw &d,
                                        texture2d<float, access::read> inks) {
    GlyphEmitted out = {float3(0.0), float3(0.0)};
    uint last = inks.get_width() - 1u;
    if (glyphCellIsLight(lo)) {
        // A light's feeds bit (18) and wide bit (19); its ink 12 from bit 26 and its strength 8 from bit 38.
        if (((lo >> 18u) & 1u) == 0u) return out;
        uint ink = (lo >> 26u) | ((hi & 0x3fu) << 6u);
        float strength = float((hi >> 6u) & 0xffu) / 255.0;
        float3 light = pow(inks.read(uint2(min(ink, last), 0u)).rgb, 2.2) * strength;
        if (((lo >> 19u) & 1u) == 1u) out.wide = light; else out.near = light;
        return out;
    }
    // A put's emit bit (47), and its ink 12 from bit 28.
    if (glyphCellIsShade(lo) || ((hi >> 15u) & 1u) == 0u) return out;
    uint ink = (lo >> 28u) | ((hi & 0xffu) << 4u);
    float3 light = pow(inks.read(uint2(min(ink, last), 0u)).rgb, 2.2) * d.put.x;
    if (d.put.y > 0.5) out.wide = light; else out.near = light;
    return out;
}

// The one reach a glow of one reach has.
static inline float4 glyphEmittedOne(GlyphEmitted e, constant GlyphEmitDraw &d) {
    return float4(d.put.z > 0.5 ? e.wide : e.near, 1.0);
}

struct GlyphEmitPair {
    float4 near [[color(0)]];
    float4 wide [[color(1)]];
};

static inline GlyphEmitPair glyphEmittedPair(GlyphEmitted e) {
    GlyphEmitPair out;
    out.near = float4(e.near, 1.0);
    out.wide = float4(e.wide, 1.0);
    return out;
}

// A loop's or clip's frame, a point a cell.
fragment float4 glyph_emit_fragment(GlyphPointOut in [[stage_in]], constant GlyphEmitDraw &d [[buffer(0)]],
                                    texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedOne(glyphEmitted(in.lo, in.hi, d, inks), d);
}

fragment GlyphEmitPair glyph_emit_pair_fragment(GlyphPointOut in [[stage_in]], constant GlyphEmitDraw &d [[buffer(0)]],
                                                texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedPair(glyphEmitted(in.lo, in.hi, d, inks));
}

// A still, from its plate (bit 16 of g set where the still has a cell), over the whole grid.
fragment float4 glyph_emit_plate_fragment(GlyphFullOut in [[stage_in]], constant GlyphEmitDraw &d [[buffer(0)]],
                                          texture2d<float, access::read> inks [[texture(0)]],
                                          texture2d<uint, access::read> plate [[texture(1)]]) {
    uint2 cell = plate.read(uint2(in.position.xy)).xy;
    if ((cell.y & 0x10000u) == 0u) discard_fragment();
    return glyphEmittedOne(glyphEmitted(cell.x, cell.y & 0xffffu, d, inks), d);
}

fragment GlyphEmitPair glyph_emit_plate_pair_fragment(GlyphFullOut in [[stage_in]],
                                                      constant GlyphEmitDraw &d [[buffer(0)]],
                                                      texture2d<float, access::read> inks [[texture(0)]],
                                                      texture2d<uint, access::read> plate [[texture(1)]]) {
    uint2 cell = plate.read(uint2(in.position.xy)).xy;
    if ((cell.y & 0x10000u) == 0u) discard_fragment();
    return glyphEmittedPair(glyphEmitted(cell.x, cell.y & 0xffffu, d, inks));
}

// A free particles field's grains that feed the glow (GlyphFields.grains): each drawn grain at the latest place of its
// tail, a quad two cells a side around it whose fragment weighs each cell by a tent, one at the grain's centre and
// none a cell from it, so the cells around a grain share its light by how near it is and its light moves smoothly
// between them. Its ink times the field's strength times how much it shows, to the field's reach.
struct GlyphGrainEmitOut {
    float4 position [[position]];
    // Cells from the grain's centre.
    float2 local;
    float shown [[flat]];
};

vertex GlyphGrainEmitOut glyph_grain_emit_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                                 constant GlyphGrainField &f [[buffer(2)]]) {
    GlyphGrainEmitOut out;
    uint grain = iid * f.count.w;
    GlyphGrainAt g = glyphGrainAt(f, grain, max(f.count.z, 1u) - 1u);
    if (grain >= f.count.y || g.shown <= 0.0) {
        out.position = float4(-2.0, -2.0, 0.0, 1.0);
        out.local = float2(0.0);
        out.shown = 0.0;
        return out;
    }
    float2 corner = float2(float(vid & 1u), float(vid >> 1u)) * 2.0 - 1.0;
    float2 cell = g.at + corner;
    out.position = float4(cell.x / f.turn.z * 2.0 - 1.0, 1.0 - cell.y / f.turn.w * 2.0, 0.0, 1.0);
    out.local = corner;
    out.shown = g.shown;
    return out;
}

static inline GlyphEmitted glyphGrainEmitted(GlyphGrainEmitOut in, constant GlyphEmitDraw &d,
                                             constant GlyphGrainField &f, texture2d<float, access::read> inks) {
    float2 tent = max(1.0 - abs(in.local), 0.0);
    float3 light = pow(inks.read(uint2(min(f.mark.y, inks.get_width() - 1u), 0u)).rgb, 2.2) * d.put.x * in.shown
        * tent.x * tent.y;
    GlyphEmitted out = {float3(0.0), float3(0.0)};
    if (d.put.y > 0.5) out.wide = light; else out.near = light;
    return out;
}

fragment float4 glyph_grain_emit_fragment(GlyphGrainEmitOut in [[stage_in]], constant GlyphEmitDraw &d [[buffer(0)]],
                                          constant GlyphGrainField &f [[buffer(1)]],
                                          texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedOne(glyphGrainEmitted(in, d, f, inks), d);
}

fragment GlyphEmitPair glyph_grain_emit_pair_fragment(GlyphGrainEmitOut in [[stage_in]],
                                                      constant GlyphEmitDraw &d [[buffer(0)]],
                                                      constant GlyphGrainField &f [[buffer(1)]],
                                                      texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphEmittedPair(glyphGrainEmitted(in, d, f, inks));
}

// 2. Blur -----------------------------------------------------------------------------------------------------------

// One pass of a separable Gaussian: x, y the step between taps in texels of the texture read, z the taps each side.
// `weights` holds the centre's weight and then each side's, out to z; they sum to one over the whole kernel.
struct GlyphBlur {
    float4 step;
};

// A pass at the size of the texture it reads; a texel outside it is dark.
fragment float4 glyph_blur_fragment(GlyphFullOut in [[stage_in]], constant GlyphBlur &b [[buffer(0)]],
                                    constant float *weights [[buffer(1)]],
                                    texture2d<float, access::read> from [[texture(0)]]) {
    int2 at = int2(in.position.xy), size = int2(from.get_width(), from.get_height()), step = int2(b.step.xy);
    int taps = int(b.step.z);
    float3 sum = float3(0.0);
    for (int k = -taps; k <= taps; k++) {
        int2 q = at + step * k;
        if (all(q >= 0) && all(q < size)) sum += weights[abs(k)] * from.read(uint2(q)).rgb;
    }
    return float4(sum, 1.0);
}

// The wide reach's horizontal pass, into a texture half the size each way: each tap samples the twice-larger texture
// between four texels, so the pass halves it as it blurs; a texel outside it is dark.
fragment float4 glyph_blur_down_fragment(GlyphFullOut in [[stage_in]], constant GlyphBlur &b [[buffer(0)]],
                                         constant float *weights [[buffer(1)]], texture2d<float> from [[texture(0)]]) {
    constexpr sampler between(coord::normalized, address::clamp_to_zero, filter::linear);
    float2 size = float2(from.get_width(), from.get_height());
    float2 centre = floor(in.position.xy) * 2.0 + 1.0, step = b.step.xy * 2.0;
    int taps = int(b.step.z);
    float3 sum = float3(0.0);
    for (int k = -taps; k <= taps; k++) {
        sum += weights[abs(k)] * from.sample(between, (centre + step * float(k)) / size).rgb;
    }
    return float4(sum, 1.0);
}

// 3. Lit ------------------------------------------------------------------------------------------------------------

// Which reaches the theme's glow has, set when the lit pipeline is made: a reach it lacks is neither bound nor read.
constant bool glyphGlowNear [[function_constant(1)]];
constant bool glyphGlowWide [[function_constant(2)]];

struct GlyphLit {
    float4 look;  // x: the near reach's gain, y: the wide one's, z: the haze
    float4 span;  // as GlyphFade's: x column 0's left edge in points, y where the fade begins, z its width, w points a cell
};

struct GlyphLitCells {
    float4 ink [[color(0)]];
    float4 ground [[color(1)]];
};

fragment GlyphLitCells glyph_lit_fragment(GlyphFullOut in [[stage_in]], constant GlyphLit &l [[buffer(0)]],
                                          texture2d<float, access::read> inkCells [[texture(0)]],
                                          texture2d<float, access::read> groundCells [[texture(1)]],
                                          texture2d<float, access::read> near [[texture(2), function_constant(glyphGlowNear)]],
                                          texture2d<float> wide [[texture(3), function_constant(glyphGlowWide)]]) {
    constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);
    uint2 cell = uint2(in.position.xy);
    float3 light = float3(0.0);
    if (glyphGlowNear) light += near.read(cell).rgb * l.look.x;
    if (glyphGlowWide) {
        float2 half_ = (float2(cell) + 0.5) * 0.5;
        light += wide.sample(smooth, half_ / float2(wide.get_width(), wide.get_height())).rgb * l.look.y;
    }
    light *= glyphFadeWeight(l.span.x + float(cell.x) * l.span.w, l.span.y, l.span.z);
    GlyphLitCells out;
    out.ink = float4(glyphLitColour(inkCells.read(cell).rgb, light, l.look.z), 1.0);
    out.ground = float4(glyphLitColour(groundCells.read(cell).rgb, light, l.look.z), 1.0);
    return out;
}

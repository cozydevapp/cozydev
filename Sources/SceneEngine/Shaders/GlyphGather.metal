#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's clouds in characters (GlyphGather.swift, R8): gathered into the cells, each cell its nearest point's
// character. Two steps a frame where such a cloud shows:
//   1. the gather pass, before the cells' pass: every point of each showing cloud in characters that `glyphCloudSee`
//      sees is one point of one texel, the cell its centre lies in, in a texture of one texel a cell of the grid. It
//      writes its ink's colour and, as alpha, its light times the cloud's gain, held to 1/255…1 so a dark point still
//      lands; a depth texture keeps the nearest, its depth over a reach no point of a cloud can pass;
//   2. in the cells' pass, at the stack place of the first of those clouds that shows, one full-grid draw: a cell a
//      point landed in takes mark `char`, the character of the ramp its light falls on, and the ink dimmed by `dim`;
//      its ground is masked off by the pipeline, and a cell no point landed in is discarded, so both are as they lie.

// What the gather pass reads of one cloud beside its view: x its gain, held to GlyphCaps.cloudCharGain; y the reach a
// point's depth is counted over, so that every depth a point can have lies within 0…1.
struct GlyphGatherDraw {
    float4 gather;
};

struct GlyphGatherOut {
    float4 position [[position]];
    float size [[point_size]];
    float4 colour [[flat]];
};

// The frame is the glow's emit pass's (GlyphScene's `gridFrame`): `span` the canvas's right edge and top in points,
// `target` the grid's columns and rows and its column 0's left edge and row 0's top in points, `look.w` and `place.w`
// points a cell across and down. `vertexStart` is the cloud's first point, so `vid` indexes the whole buffer.
vertex GlyphGatherOut glyph_gather_vertex(uint vid [[vertex_id]], const device GlyphCloudPoint *points [[buffer(0)]],
                                          constant GlyphFreeDraw &d [[buffer(1)]],
                                          constant GlyphCloudView &c [[buffer(2)]],
                                          constant GlyphGatherDraw &g [[buffer(3)]],
                                          texture2d<float, access::read> inks [[texture(0)]]) {
    GlyphGatherOut out;
    out.size = 1.0;
    out.colour = float4(0.0);
    GlyphCloudSeen s;
    float2 cell = float2(-1.0);
    if (glyphCloudSee(points[vid], vid - uint(c.canvas.w), c, d, s)) {
        cell = floor((s.at - d.target.zw) / float2(d.look.w, d.place.w));
    }
    // A point not seen, or whose cell is off the grid, is put outside the target.
    if (any(cell < 0.0) || any(cell >= d.target.xy)) {
        out.position = float4(-2.0, -2.0, 0.0, 1.0);
        return out;
    }
    float2 clip = (cell + 0.5) / d.target.xy * 2.0 - 1.0;
    out.position = float4(clip.x, -clip.y, clamp(s.depth / g.gather.y, 0.0, 1.0), 1.0);
    float3 ink = inks.read(uint2(min(s.ink, inks.get_width() - 1u), 0u)).rgb;
    out.colour = float4(ink, clamp(s.light * g.gather.x, 1.0 / 255.0, 1.0));
    return out;
}

fragment float4 glyph_gather_fragment(GlyphGatherOut in [[stage_in]]) {
    return in.colour;
}

// The ramp of the clouds in characters, as GlyphGather.ramp writes it: how many characters it has (0 to 64), `dim`,
// and the theme's character of each step, the least light's first.
struct GlyphGatherRamp {
    uint count;
    float dim;
    uint spare0, spare1;
    uint among[64];
};

// GlyphMark.char's number, Glyphs.metal's GLYPH_CHAR.
constant uint GLYPH_GATHER_CHAR = 10;

struct GlyphGatherCells {
    float4 ink [[color(0)]];
    float4 ground [[color(1)]];
    float4 mark [[color(2)]];
};

// A cell a point landed in: the character `among[min(n − 1, ⌊light × n⌋)]` in the point's ink times
// `dim + (1 − dim) × light`, its ground masked off by the pipeline. Any other cell is left as it lies.
fragment GlyphGatherCells glyph_gather_cells_fragment(GlyphFullOut in [[stage_in]],
                                                      constant GlyphGatherRamp &r [[buffer(0)]],
                                                      texture2d<float, access::read> gathered [[texture(1)]]) {
    float4 t = gathered.read(uint2(in.position.xy));
    uint n = min(r.count, 64u);
    if (!(t.a > 0.0) || n == 0u) discard_fragment();
    uint step = min(n - 1u, uint(t.a * float(n)));
    GlyphGatherCells out;
    out.ink = float4(t.rgb * (r.dim + (1.0 - r.dim) * t.a), 1.0);
    out.ground = float4(0.0);
    out.mark = float4(float(GLYPH_GATHER_CHAR) / 255.0, float(min(r.among[step], 63u)) / 63.0, 0.0, 1.0);
    return out;
}

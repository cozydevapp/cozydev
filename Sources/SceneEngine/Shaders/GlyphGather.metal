#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's clouds in characters (GlyphGather.swift, R8): gathered into the cells, each cell its nearest point's
// character in that point's own material (R1, R4, R5). Two steps a frame where such a cloud shows:
//   1. the gather pass, before the cells' pass: every point of each showing cloud in characters that `glyphCloudSee`
//      sees, and whose material is one of the theme's with a character, is one point of one texel, the cell its centre
//      lies in, in textures of one texel a cell of the grid. Its light times its material's gain, held to 1/255…1 so a
//      dark point still lands and rounded to the nearest 255th, picks the character `among[min(n − 1, ⌊light × n⌋)]`
//      and dims its ink by `dim + (1 − dim) × light`; it writes that ink and the character into `written`, and its
//      material's ground ink into `body`. A depth texture keeps the nearest, its depth over a reach no point of a cloud
//      can pass;
//   2. in the cells' pass, at the stack place of the first of those clouds that shows, one full-grid draw: a cell a
//      point landed in takes mark `char` of the character `written` holds, in its ink, and where `written`'s ground
//      bit says its material has a ground, `body`'s ink as its ground (R6), not dimmed by the point's light; a cell won
//      by a material without one keeps its ground, as the pipeline blends the ground by the fragment's alpha, and a
//      cell no point landed in is discarded, so it is as it lies. The fade toward the text, the cells' last pass,
//      fades a body as any ground.

// What the gather pass reads beside a cloud's view: x how many materials the buffer holds; y the reach a point's depth
// is counted over, so that every depth a point can have lies within 0…1.
struct GlyphGatherDraw {
    float4 gather;
};

// One material as GlyphGather.record writes it: its gain and `dim`, already held to their bounds; how many characters
// it has (0 to 64); its ground's ink plus one, 0 for none; and the theme's character of each step, the least light's
// first.
struct GlyphGatherMaterial {
    float gain;
    float dim;
    uint count;
    uint ground;
    uint among[64];
};

struct GlyphGatherOut {
    float4 position [[position]];
    float size [[point_size]];
    float4 written [[flat]];
    float4 body [[flat]];
};

struct GlyphGatherTexel {
    float4 written [[color(0)]];
    float4 body [[color(1)]];
};

// The frame is the glow's emit pass's (GlyphScene's `gridFrame`): `span` the canvas's right edge and top in points,
// `target` the grid's columns and rows and its column 0's left edge and row 0's top in points, `look.w` and `place.w`
// points a cell across and down. `vertexStart` is the cloud's first point, so `vid` indexes the whole buffer.
vertex GlyphGatherOut glyph_gather_vertex(uint vid [[vertex_id]], const device GlyphCloudPoint *points [[buffer(0)]],
                                          constant GlyphFreeDraw &d [[buffer(1)]],
                                          constant GlyphCloudView &c [[buffer(2)]],
                                          constant GlyphGatherDraw &g [[buffer(3)]],
                                          constant GlyphGatherMaterial *materials [[buffer(4)]],
                                          texture2d<float, access::read> inks [[texture(0)]]) {
    GlyphGatherOut out;
    out.size = 1.0;
    out.written = float4(0.0);
    out.body = float4(0.0);
    GlyphCloudSeen s;
    float2 cell = float2(-1.0);
    // The point's material, bits 13–17 of its third word (R1); one the buffer lacks, or of no character, lands
    // nowhere (R3).
    uint index = (points[vid].w2 >> 13u) & 31u;
    // `materials[index]` is read only when `index` is below the buffer's count: the `&&` stops before it otherwise.
    bool held = index < uint(g.gather.x) && materials[index].count > 0u;
    if (held && glyphCloudSee(points[vid], vid - uint(c.canvas.w), c, d, s)) {
        cell = floor((s.at - d.target.zw) / float2(d.look.w, d.place.w));
    }
    // A point not seen, of no material, or whose cell is off the grid, is put outside the target.
    if (any(cell < 0.0) || any(cell >= d.target.xy)) {
        out.position = float4(-2.0, -2.0, 0.0, 1.0);
        return out;
    }
    constant GlyphGatherMaterial &m = materials[index];
    float2 clip = (cell + 0.5) / d.target.xy * 2.0 - 1.0;
    out.position = float4(clip.x, -clip.y, clamp(s.depth / g.gather.y, 0.0, 1.0), 1.0);
    // The light held and rounded to the 255th an 8-bit alpha held it in before materials (R4).
    float light = round(clamp(s.light * m.gain, 1.0 / 255.0, 1.0) * 255.0) / 255.0;
    uint n = min(m.count, 64u);
    uint character = min(m.among[min(n - 1u, uint(light * float(n)))], 63u);
    uint width = inks.get_width();
    float3 ink = inks.read(uint2(min(s.ink, width - 1u), 0u)).rgb;
    bool ground = m.ground > 0u;
    out.written = float4(ink * (m.dim + (1.0 - m.dim) * light),
                         float(character + 1u + (ground ? 128u : 0u)) / 255.0);
    float3 under = ground ? inks.read(uint2(min(m.ground - 1u, width - 1u), 0u)).rgb : float3(0.0);
    out.body = float4(under, 1.0);
    return out;
}

fragment GlyphGatherTexel glyph_gather_fragment(GlyphGatherOut in [[stage_in]]) {
    GlyphGatherTexel out;
    out.written = in.written;
    out.body = in.body;
    return out;
}

// GlyphMark.char's number, Glyphs.metal's GLYPH_CHAR.
constant uint GLYPH_GATHER_CHAR = 10;

struct GlyphGatherCells {
    float4 ink [[color(0)]];
    float4 ground [[color(1)]];
    float4 mark [[color(2)]];
    // The word the pipeline's blend makes before or after the toned image (R8), as every draw of the cells' pass.
    float4 after [[color(3), function_constant(glyphTones)]];
};

// A cell a point landed in: the character `written` holds in the ink it holds, on `body`'s ground where the ground bit
// (128 of the alpha's 255) says its material has one; the pipeline blends the ground by its alpha, so without the bit
// the cell keeps its own. Any other cell is left as it lies. A texel of no character (which the gather does not write)
// is mark 0, none.
fragment GlyphGatherCells glyph_gather_cells_fragment(GlyphFullOut in [[stage_in]],
                                                      texture2d<float, access::read> written [[texture(1)]],
                                                      texture2d<float, access::read> body [[texture(2)]]) {
    uint2 cell = uint2(in.position.xy);
    float4 t = written.read(cell);
    if (!(t.a > 0.0)) discard_fragment();
    uint stored = uint(round(t.a * 255.0));
    uint code = stored & 127u;
    GlyphGatherCells out;
    out.ink = float4(t.rgb, 1.0);
    out.ground = float4(body.read(cell).rgb, (stored & 128u) != 0u ? 1.0 : 0.0);
    out.mark = code == 0u ? float4(0.0, 0.0, 0.0, 1.0)
                          : float4(float(GLYPH_GATHER_CHAR) / 255.0, float(min(code - 1u, 63u)) / 63.0, 0.0, 1.0);
    if (glyphTones) out.after = float4(1.0);
    return out;
}

// --- A theme's clouds in tone (GlyphToneGather in GlyphGather.swift, R10): gathered into a texture of one texel a tone
// cell of the tone grid, before the tone grid's pass, which lays it at the first such cloud's place as full cells of
// step 1 (GlyphTone.metal). Every drawn point of each showing cloud in tone that `glyphCloudSee` sees, and whose
// surface (its five material bits) is one the theme can draw, is one point of one texel, the tone cell its centre lies
// in; a depth texture keeps the nearest, its depth over the same reach as the gather to characters'. Its tone is its
// light times the draw's `light`, plus its surface's gloss times the draw's `gloss`, `strength × max(dot(n, h),
// 0)^tightness` with h the half vector of the cloud's light and the direction to the eye (only for a point with a
// normal, in a cloud with a light), plus the front's lift for a point of the front, held to 0...1.

// x: the surfaces the buffer holds; y: the reach a point's depth is counted over; z: the front's lift times its
// strength. `points` x: how many of the cloud's points are drawn; y: the first of its front; z: a bit for each surface
// that can be drawn. `look` x: what the points' light is multiplied by; y: what their surfaces' gloss is.
struct GlyphToneGatherDraw {
    float4 gather;
    uint4 points;
    float4 look;
};

struct GlyphToneGatherOut {
    float4 position [[position]];
    float size [[point_size]];
    float4 written [[flat]];
};

// The frame is the tone grid's (GlyphScene's `toneFrame`): `span` the canvas's right edge and top in points, `target`
// the tone grid's columns and rows and its column 0's left edge and row 0's top in points, `look.w` and `place.w`
// points a tone cell across and down. `vertexStart` is the cloud's first point, so `vid` indexes the whole buffer.
vertex GlyphToneGatherOut glyph_tone_gather_vertex(uint vid [[vertex_id]],
                                                   const device GlyphCloudPoint *points [[buffer(0)]],
                                                   constant GlyphFreeDraw &d [[buffer(1)]],
                                                   constant GlyphCloudView &c [[buffer(2)]],
                                                   constant GlyphToneGatherDraw &g [[buffer(3)]],
                                                   constant GlyphToneSurface *surfaces [[buffer(4)]]) {
    GlyphToneGatherOut out;
    out.size = 1.0;
    out.written = float4(0.0);
    GlyphCloudSeen s;
    float2 cell = float2(-1.0);
    uint number = vid - uint(c.canvas.w);
    GlyphCloudPoint point = points[vid];
    // Its surface, bits 13–17 of its third word; one the theme lacks, or cannot draw, is not gathered.
    uint surface = (point.w2 >> 13u) & 31u;
    bool held = number < g.points.x && surface < uint(g.gather.x) && ((g.points.z >> surface) & 1u) != 0u;
    if (held && glyphCloudSee(point, number, c, d, s)) {
        cell = floor((s.at - d.target.zw) / float2(d.look.w, d.place.w));
    }
    if (any(cell < 0.0) || any(cell >= d.target.xy)) {
        out.position = float4(-2.0, -2.0, 0.0, 1.0);
        return out;
    }
    float tone = s.light * g.look.x;
    // The gloss, on a point with a normal in a cloud with a light: its normal turned as `glyphCloudSee` turns it.
    float strength = surfaces[surface].gloss.x * g.look.y;
    if (strength > 0.0 && ((point.w2 >> 12u) & 1u) == 0u && c.light.w > 0.5) {
        float3 n = glyphCloudNormal(point.w2 >> 18u);
        n.xz = float2(c.turn.x * n.x - c.turn.y * n.z, c.turn.y * n.x + c.turn.x * n.z);
        float3 h = normalize(c.light.xyz - normalize(s.v));
        tone += strength * pow(max(dot(n, h), 0.0), surfaces[surface].gloss.y);
    }
    if (number >= g.points.y) tone += g.gather.z;
    float2 clip = (cell + 0.5) / d.target.xy * 2.0 - 1.0;
    out.position = float4(clip.x, -clip.y, clamp(s.depth / g.gather.y, 0.0, 1.0), 1.0);
    out.written = float4(clamp(tone, 0.0, 1.0), float(surface + 1u) / 255.0, 0.0, 1.0);
    return out;
}

fragment float4 glyph_tone_gather_fragment(GlyphToneGatherOut in [[stage_in]]) {
    return in.written;
}

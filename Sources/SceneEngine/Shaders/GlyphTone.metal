#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph theme's tone (GlyphTones.swift), drawn only for a theme with a tone cell and a tone entry:
//   1. a tone still's or part's plate: its tone cells drawn once for the view, a point of its step's side a cell, into
//      a texture the size of the tone grid, as a still's cells are drawn into its plate (Glyphs.metal);
//   2. the tone grid's pass: every showing tone layer laid in stack order into three textures of one texel a tone cell
//      (R3), a still and a part from its plate, a loop's and a clip's frame as points, and the clouds in tone gathered
//      (R10) at the first one's place and each tone field that writes tone at its own, as full cells of step 1:
//      `base` (r the tone, g the step's code times 65 plus the surface plus one (R9), so 0 where no cell lies and at
//      most 194, b the layer's mover in its high four bits), `veil` (a sinking cell over it, its coverage in b's low
//      four bits) and `lift` (r the tone a lift adds, g the step's code times 65). Each attachment is blended by an
//      alpha the fragment gives it, 1 to replace and 0 to leave, and a lift's r by adding, so nothing reads the target
//      and the stored bytes come through whole;
//   3. the toned image: one draw over the scene's area in the target, where each pixel finds its tone cell, reads it
//      soft by its step (R4), adds the glow's light its surface takes, and is given the ink its tone has against a
//      threshold fixed to the canvas, from its `lit` ramp where its tone is mostly the glow's (R5, R6), with the haze
//      laid over it, and shows only where the fade's weight is over that threshold (R11); where no cell lies its alpha
//      is 0 and the target shows;
//   4. the tone grid's draw into the glow's emit pass (R9): each emit texel the light of the tone cells it covers whose
//      surface emits to the draw's reach.

// A tone layer's draw into its plate or into the tone grid (GlyphTones.Place): where the canvas's top-left tone cell
// lies in the tone grid, the layer's move, the grid's size in tone cells, and the layer's step.
struct GlyphTonePlace {
    int4 canvas;   // x, y: the canvas's top-left in the tone grid's texels; z, w: the layer's move in them (R24)
    float4 grid;   // x, y: the tone grid's size in texels
    uint4 layer;   // x: the layer's step in tone cells, 1, 2 or 4
};

// A tone cell's column, 0–16 383: its low eleven bits in `lo` and its high three in bits 10–12 of `hi` (R10).
static inline uint glyphToneCellColumn(uint lo, uint hi) { return (lo & 0x7ffu) | (((hi >> 10u) & 7u) << 11u); }

// A tone cell's surface, 0–63: its low five bits in bits 0–4 of `hi` and its sixth in bit 9 (R9).
static inline uint glyphToneCellSurface(uint hi) { return (hi & 0x1fu) | (((hi >> 9u) & 1u) << 5u); }

struct GlyphTonePointOut {
    float4 position [[position]];
    float size [[point_size]];
    uint lo [[flat]];
    uint hi [[flat]];
};

// One tone cell as one point of its step's side: its 48 bits as GlyphToneCell packs them, `lo` bits 0–31 (column's
// low eleven 0–10, row 11–23, tone 24–31) and `hi` bits 32–47 (surface's low five 0–4, coverage 5–8, surface's sixth
// 9, column's high three 10–12; R9, R10). A cell off the grid lands outside the target and is clipped.
vertex GlyphTonePointOut glyph_tone_point_vertex(uint vid [[vertex_id]], const device ushort *cells [[buffer(0)]],
                                                 constant GlyphTonePlace &place [[buffer(1)]]) {
    uint lo = uint(cells[vid * 3u]) | (uint(cells[vid * 3u + 1u]) << 16u);
    uint hi = uint(cells[vid * 3u + 2u]);
    float step = float(place.layer.x);
    float2 at = (float2(float(glyphToneCellColumn(lo, hi)), float((lo >> 11u) & 0x1fffu)) + 0.5) * step
        + float2(place.canvas.xy) + float2(place.canvas.zw);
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
// surfaces the theme has, z a bit for each of the first 32 surfaces the theme can draw (one whose ramp is whole), w
// the layer's mover, 0 for a layer no number moves (R3, R6); `canvas` x, y the canvas's top-left in the tone grid's
// texels, where a plate, the canvas's size, begins, and z, w the layer's move in them; `follow` x what its cells'
// coverage is multiplied by and y what a lift's tone is, each 1 until a number follows it (R24); `more` x the bit of
// each of surfaces 32–63 the theme can draw, surface 32 at bit 0.
struct GlyphToneLay {
    uint4 layer;
    int4 canvas;
    float4 follow;
    uint4 more;
};

// The plate's cell under a tone grid texel: the plate is the canvas's, laid at its place in the grid; a texel off it
// has none (bit 16 of g clear).
static inline uint2 glyphTonePlateCell(float2 position, constant GlyphToneLay &lay,
                                       texture2d<uint, access::read> plate) {
    int2 at = int2(floor(position)) - lay.canvas.xy - lay.canvas.zw;
    if (any(at < 0) || at.x >= int(plate.get_width()) || at.y >= int(plate.get_height())) return uint2(0u);
    return plate.read(uint2(at)).xy;
}

// A tone cell laid by its own coverage, times the layer's followed cover and rounded to a whole fifteenth: a full cell
// replaces `base` and clears `veil` and `lift`; a sinking cell replaces `veil` and leaves the others (one level of
// under); a cell whose coverage comes to nothing is not laid. Each attachment's alpha says which: 1 replaces, 0 leaves.
// A cell naming a surface the theme cannot draw is not laid, so what lies under it shows. g names the cell by its
// step's code times 65 plus its surface plus one (R9). The layer's mover goes in b's high four bits, the coverage in
// its low four.
static inline GlyphToneGridOut glyphToneLayCell(uint lo, uint hi, constant GlyphToneLay &lay) {
    uint surface = glyphToneCellSurface(hi), coverage = (hi >> 5u) & 0xfu;
    uint drawn = surface < 32u ? lay.layer.z : lay.more.x;
    if (surface >= lay.layer.y || ((drawn >> (surface & 31u)) & 1u) == 0u) discard_fragment();
    // A cell a cover brings to nothing is not laid; one laid with no cover lies as it was written.
    float cover = lay.follow.x;
    if (cover < 1.0) {
        coverage = uint(round(float(coverage) * clamp(cover, 0.0, 1.0)));
        if (coverage == 0u) discard_fragment();
    }
    float tone = float(lo >> 24u) / 255.0;
    float named = float(lay.layer.x * 65u + surface + 1u) / 255.0;
    uint mover = min(lay.layer.w, 15u) << 4u;
    GlyphToneGridOut out;
    if (coverage >= 15u) {
        out.base = float4(tone, named, float(mover) / 255.0, 1.0);
        out.veil = float4(0.0, 0.0, 0.0, 1.0);
        out.lift = float4(0.0, 0.0, 0.0, 1.0);
    } else {
        out.base = float4(0.0);
        out.veil = float4(tone, named, float(mover | coverage) / 255.0, 1.0);
        out.lift = float4(0.0);
    }
    return out;
}

// A lift cell: its tone, times the layer's followed lift, added to `lift`'s r and its step's code times 65 put in g,
// as a cell of no surface is named (R9), by the lift's blend (r adds, g and b replace); `base` and `veil` are masked
// off in that pipeline. A lift names no surface and carries no mover: a moved lift is laid at its move, and the dots
// it lifts keep their own threshold.
static inline GlyphToneGridOut glyphToneLayLift(uint lo, constant GlyphToneLay &lay) {
    GlyphToneGridOut out;
    out.base = float4(0.0);
    out.veil = float4(0.0);
    float tone = float(lo >> 24u) / 255.0 * clamp(lay.follow.y, 0.0, 1.0);
    out.lift = float4(tone, float(lay.layer.x * 65u) / 255.0, 0.0, 1.0);
    return out;
}

// A still's or a part's cells laid from its plate.
fragment GlyphToneGridOut glyph_tone_plate_lay_fragment(GlyphFullOut in [[stage_in]],
                                                        constant GlyphToneLay &lay [[buffer(0)]],
                                                        texture2d<uint, access::read> plate [[texture(0)]]) {
    uint2 cell = glyphTonePlateCell(in.position.xy, lay, plate);
    if ((cell.y & 0x10000u) == 0u) discard_fragment();
    return glyphToneLayCell(cell.x, cell.y, lay);
}

// A loop's or a clip's frame laid as points, a point of its step's side a cell.
fragment GlyphToneGridOut glyph_tone_point_lay_fragment(GlyphTonePointOut in [[stage_in]],
                                                        constant GlyphToneLay &lay [[buffer(0)]]) {
    return glyphToneLayCell(in.lo, in.hi, lay);
}

// The clouds in tone gathered (GlyphGather.metal, R10), laid as full cells of step 1: a tone cell a point won
// replaces `base` with its tone and surface and clears `veil` and `lift`; any other is left as it lies. The gather
// wrote only points of a surface the theme can draw, and its g as the surface plus one over 255, which is the tone
// grid's g of a cell of step code 0 (R9), so it is laid as it stands.
fragment GlyphToneGridOut glyph_tone_gathered_lay_fragment(GlyphFullOut in [[stage_in]],
                                                           texture2d<float, access::read> gathered [[texture(0)]]) {
    float4 won = gathered.read(uint2(in.position.xy));
    if (!(won.a > 0.0)) discard_fragment();
    GlyphToneGridOut out;
    out.base = float4(won.r, won.g, 0.0, 1.0);
    out.veil = float4(0.0, 0.0, 0.0, 1.0);
    out.lift = float4(0.0, 0.0, 0.0, 1.0);
    return out;
}

// A tone field that writes tone (GlyphFields.toned, R2): its tone a tone cell by the distance from the canvas's top
// row, its left column or a point, counted in units from the tone cell's middle and taken along its line of steps,
// held flat outside them and linear between. Laid over the whole tone grid as full cells of step 1 in its surface, so
// it goes on past the canvas as a field of marks does.
struct GlyphTonedField {
    float4 from;     // x: 0 top, 1 left, 2 a point; y, z: the point in tone cells from the canvas's top-left; w: the length
    float4 place;    // x, y: the canvas's top-left in the tone grid's texels; z: how many steps; w: the surface plus one / 255
    float4 unit;     // x, y: units a tone cell across and down
    float4 step[8];  // x: at, y: tone
};

fragment GlyphToneGridOut glyph_tone_field_lay_fragment(GlyphFullOut in [[stage_in]],
                                                        constant GlyphTonedField &t [[buffer(0)]]) {
    float2 c = floor(in.position.xy) + 0.5 - t.place.xy;
    uint kind = uint(t.from.x);
    float2 k = t.unit.xy;
    float d = kind == 0u ? c.y * k.y : kind == 1u ? c.x * k.x : length((c - t.from.yz) * k);
    float value = clamp(d / max(t.from.w, 1e-6), 0.0, 1.0);
    int n = int(t.place.z);
    float tone = t.step[0].y;
    for (int s = 1; s < n; s++) {
        float4 a = t.step[s - 1], b = t.step[s];
        if (value >= b.x) {
            tone = b.y;
        } else if (value > a.x) {
            tone = mix(a.y, b.y, (value - a.x) / max(b.x - a.x, 1e-6));
        }
    }
    GlyphToneGridOut out;
    // The surface plus one over 255 is the tone grid's g of a cell of step code 0 (R9).
    out.base = float4(tone, t.place.w, 0.0, 1.0);
    out.veil = float4(0.0, 0.0, 0.0, 1.0);
    out.lift = float4(0.0, 0.0, 0.0, 1.0);
    return out;
}

fragment GlyphToneGridOut glyph_tone_plate_lift_fragment(GlyphFullOut in [[stage_in]],
                                                         constant GlyphToneLay &lay [[buffer(0)]],
                                                         texture2d<uint, access::read> plate [[texture(0)]]) {
    uint2 cell = glyphTonePlateCell(in.position.xy, lay, plate);
    if ((cell.y & 0x10000u) == 0u) discard_fragment();
    return glyphToneLayLift(cell.x, lay);
}

fragment GlyphToneGridOut glyph_tone_point_lift_fragment(GlyphTonePointOut in [[stage_in]],
                                                         constant GlyphToneLay &lay [[buffer(0)]]) {
    return glyphToneLayLift(in.lo, lay);
}

// A surface's record (`GlyphToneSurface`) is in GlyphShared.h, which the gather to tone reads it from too.

// The toned image's frame (GlyphTones.Image).
struct GlyphToneImage {
    float4 place;   // x, y: the tone grid's top-left in target pixels; z, w: target pixels a tone cell across and down
    float4 span;    // x: target pixels a theme point; y: where the fade begins and z its width, in the theme's points
    int4 origin;    // x, y: the canvas's top-left in target pixels; z, w: in the tone grid's texels
    uint4 count;    // x: the surfaces; y: tone cells a cell's side
    float4 glow;    // x: the near reach's gain, y: the wide one's, z: the haze
};

// Which of the glow's reaches the toned image reads, set when its pipeline is made: both false for the image of a
// frame without a glow, or of a theme none of whose surfaces takes the glow and whose glow has no haze, which then
// binds and reads none of it.
constant bool glyphToneNear [[function_constant(11)]];
constant bool glyphToneWide [[function_constant(12)]];
constant bool glyphToneGlow = glyphToneNear || glyphToneWide;
// Whether the theme has tone layers a number moves (R6, F12): only then does the toned image bind the movers' offsets
// and read a texel's mover; a theme without compiles none of it.
constant bool glyphToneMoved [[function_constant(13)]];

// The movers' offsets, in target pixels, by mover: index 0 is no move.
struct GlyphToneMovers {
    int4 offset[8];   // mover 2k in xy, 2k + 1 in zw
};

// Where a cell's threshold is read from: the canvas's top-left in target pixels, moved by its layer's offset when the
// texel's mover (b's high four bits) is not 0, so a moved layer's dots go with it.
static inline int2 glyphToneOrigin(int2 origin, float4 texel, constant GlyphToneMovers *movers) {
    if (!glyphToneMoved) return origin;
    uint mover = (uint(texel.b * 255.0 + 0.5) >> 4u) & 15u;
    if (mover == 0u) return origin;
    int4 pair = movers->offset[mover >> 1u];
    return origin + ((mover & 1u) == 0u ? pair.xy : pair.zw);
}

// A pixel's threshold, 0...1 exclusive (a rank plus a half, over the count): its place in the threshold is its offset
// from the canvas's top-left in whole texels of `grain` pixels, moved by `shift` texels and wrapped by the threshold's
// side, so the pattern is fixed to the canvas and does not swim when the window is resized; with `mirror`, Bayer's is
// read mirrored across, so a second read of its regular matrix does not follow the first.
static inline float glyphToneThreshold(uint kind, float2 pixel, int2 origin, float grain, int2 shift,
                                       texture2d<uint, access::read> bayer, texture2d<uint, access::read> blue,
                                       bool mirror = false) {
    int side = kind == 1u ? 64 : 8;
    int2 at = (int2(floor((floor(pixel) - float2(origin)) / grain)) + shift) % side;
    at += select(int2(0), int2(side), at < 0);
    if (mirror && kind != 1u) at.x = side - 1 - at.x;
    uint rank = kind == 1u ? blue.read(uint2(at)).r : bayer.read(uint2(at)).r;
    return (float(rank) + 0.5) / float(side * side);
}

static inline uint glyphToneInk(constant GlyphToneSurface &s, uint k) { return s.ramp[k >> 2u][k & 3u]; }
static inline uint glyphToneLitInk(constant GlyphToneSurface &s, uint k) { return s.lit[k >> 2u][k & 3u]; }

// A texel's g as a whole number, `code × 65 + surface + 1` (R9): 0 where no cell lies. Its step's code is it over 65
// and its surface plus one the rest (`glyphToneNamedSurface`), 0 for none.
static inline uint glyphToneNamed(float4 texel) { return uint(texel.g * 255.0 + 0.5); }
static inline uint glyphToneNamedSurface(uint named) { return named % 65u; }

// A texel's tone read soft by its step (R4). A cell of step s fills s × s texels with one value; the pixel at `p` (in
// texels) blends its own cell bilinearly with the three other cells of its step around it on the step's lattice from
// the canvas's corner, each read at the texel of its block nearest the pixel. A neighbour whose texel there is of
// another surface or step (`whole`), or of another step (a lift's), or lies off the grid, is left out and its weight
// goes to the pixel's own cell. A step of 1 is read hard: its cell is the tone cell, and nothing lies between.
static inline float glyphToneSoft(texture2d<float, access::read> grid, float2 p, float2 corner, float4 own,
                                  bool whole) {
    uint named = glyphToneNamed(own), code = named / 65u;
    if (code == 0u) return own.r;
    float side = float(1u << min(code, 2u));
    float2 q = (p - corner) / side;
    float2 low = floor(q - 0.5), f = q - 0.5 - low;
    float2 here = floor(q);
    float2 size = float2(grid.get_width(), grid.get_height());
    float tone = 0.0, kept = 0.0;
    for (int j = 0; j < 2; j++) {
        for (int i = 0; i < 2; i++) {
            float2 block = low + float2(i, j);
            float w = (i == 0 ? 1.0 - f.x : f.x) * (j == 0 ? 1.0 - f.y : f.y);
            if (all(block == here)) { kept += w; continue; }
            float2 first = corner + block * side;
            float2 at = clamp(floor(p), first, first + side - 1.0);
            if (any(at < 0.0) || any(at >= size)) { kept += w; continue; }
            float4 other = grid.read(uint2(at));
            uint by = glyphToneNamed(other);
            if (whole ? by != named : by / 65u != code) { kept += w; continue; }
            tone += w * other.r;
        }
    }
    return tone + kept * own.r;
}

// Every target pixel of the scene's area (R5). Its cell is the veil's where a sinking cell lies and its coverage is
// over the pixel's coverage threshold (the blue one, 13 across and 41 down, at the sinking surface's grain), else the
// base's, else none. Its tone t, the cell's read soft by its step plus the lift's plus `takes × L`, L the luminance of
// the glow's two reaches at the pixel each times its gain, held to 0...1, along its surface's ramp of n inks,
// p = t (n − 1), the pair of inks i and i + 1 at p mixed by w = saturate((f − threshold × dither) / (1 − dither)), a
// step at a dither of 1 and a blend at 0, f = p − i. With a `lit` ramp the share of the tone that is glow,
// takes × L / max(t, 1/4), picks it where it is over the second threshold (29 across and 17 down, Bayer's mirrored).
// Then the haze, the glow's light times it added in linear light, and nothing more of the glow. It shows only where
// the fade's weight is over the threshold, so the dots drop out toward the text in their own steady order, the dark
// between them first.
fragment float4 glyph_tone_image_fragment(GlyphFullOut in [[stage_in]], constant GlyphToneImage &u [[buffer(0)]],
                                          constant GlyphToneSurface *surfaces [[buffer(1)]],
                                          texture2d<float, access::read> base [[texture(0)]],
                                          texture2d<float, access::read> inks [[texture(1)]],
                                          texture2d<uint, access::read> bayer [[texture(2)]],
                                          texture2d<uint, access::read> blue [[texture(3)]],
                                          texture2d<float, access::read> veil [[texture(4)]],
                                          texture2d<float, access::read> lift [[texture(5)]],
                                          texture2d<float> near [[texture(6), function_constant(glyphToneNear)]],
                                          texture2d<float> wide [[texture(7), function_constant(glyphToneWide)]],
                                          constant GlyphToneMovers *movers [[buffer(2), function_constant(glyphToneMoved)]]) {
    float2 p = (in.position.xy - u.place.xy) / u.place.zw;
    float2 g = floor(p);
    if (any(g < 0.0) || any(g >= float2(base.get_width(), base.get_height()))) return float4(0.0);
    float2 corner = float2(u.origin.zw);

    // The veil's cell where its coverage is over the pixel's own coverage threshold.
    float4 over = veil.read(uint2(g));
    uint sunk = glyphToneNamedSurface(glyphToneNamed(over)), surface = 0u;
    float tone = 0.0;
    int2 origin = u.origin.xy;
    if (sunk != 0u && sunk <= u.count.x) {
        float grain = max(1.0, round(surfaces[sunk - 1u].look.y * u.span.x));
        float coverage = float(uint(over.b * 255.0 + 0.5) & 15u) / 15.0;
        int2 sinks = glyphToneOrigin(u.origin.xy, over, movers);
        if (coverage > glyphToneThreshold(1u, in.position.xy, sinks, grain, int2(13, 41), bayer, blue)) {
            surface = sunk;
            tone = glyphToneSoft(veil, p, corner, over, true);
            origin = sinks;
        }
    }
    if (surface == 0u) {
        float4 cell = base.read(uint2(g));
        surface = glyphToneNamedSurface(glyphToneNamed(cell));
        if (surface == 0u || surface > u.count.x) return float4(0.0);
        tone = glyphToneSoft(base, p, corner, cell, true);
        origin = glyphToneOrigin(u.origin.xy, cell, movers);
    }
    constant GlyphToneSurface &s = surfaces[surface - 1u];
    uint n = s.head.x;
    if (n < 2u) return float4(0.0);
    tone += glyphToneSoft(lift, p, corner, lift.read(uint2(g)), false);

    float grain = max(1.0, round(s.look.y * u.span.x));
    float threshold = glyphToneThreshold(s.head.y, in.position.xy, origin, grain, int2(0), bayer, blue);
    if (!(glyphFadeWeight(in.position.x / u.span.x, u.span.y, u.span.z) > threshold)) return float4(0.0);

    // The glow's light at the pixel, the two reaches each times its gain, read between the cells' texels: the near
    // reach's at the grid's size, the wide one's at half of it.
    float3 light = float3(0.0);
    if (glyphToneGlow) {
        constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);
        float2 cell = p / float(max(u.count.y, 1u));
        if (glyphToneNear) {
            light += near.sample(smooth, cell / float2(near.get_width(), near.get_height())).rgb * u.glow.x;
        }
        if (glyphToneWide) {
            light += wide.sample(smooth, cell * 0.5 / float2(wide.get_width(), wide.get_height())).rgb * u.glow.y;
        }
    }
    float taken = s.look.z * dot(light, float3(0.2126, 0.7152, 0.0722));
    float t = clamp(tone + taken, 0.0, 1.0);

    float p1 = t * float(n - 1u);
    float i = min(floor(p1), float(n - 2u)), f = p1 - i;
    float dither = s.look.x, soft = 1.0 - dither;
    // Below a 256th the blend would leave a few pixels between two inks; there it is the step it nears.
    float w = soft < 1.0 / 256.0 ? (f > threshold * dither ? 1.0 : 0.0) : saturate((f - threshold * dither) / soft);
    // The `lit` ramp where the share of the tone that is glow is over the second threshold; a faint glow on a dark
    // cell is held to a quarter so it does not turn it whole.
    bool lit = false;
    if (s.head.w != 0u && taken > 0.0) {
        float second = glyphToneThreshold(s.head.y, in.position.xy, origin, grain, int2(29, 17), bayer, blue, true);
        lit = taken / max(t, 0.25) > second;
    }
    uint last = inks.get_width() - 1u;
    uint ia = lit ? glyphToneLitInk(s, uint(i)) : glyphToneInk(s, uint(i));
    uint ib = lit ? glyphToneLitInk(s, uint(i) + 1u) : glyphToneInk(s, uint(i) + 1u);
    float3 a = inks.read(uint2(min(ia, last), 0u)).rgb;
    float3 b = inks.read(uint2(min(ib, last), 0u)).rgb;
    float3 c = mix(a, b, w);
    // The haze: the glow's light laid over the colour in linear light, and nothing else of it.
    if (glyphToneGlow && u.glow.z > 0.0) c = pow(pow(c, 2.2) + light * u.glow.z, 1.0 / 2.2);
    return float4(c, 1.0);
}

// 4. The glow fed from tone (R9) --------------------------------------------------------------------------------------

// The tone grid's draw into the glow's emit pass (GlyphLight.Emitter.tone): x tone cells a cell's side, y the
// surfaces, z the reach the draw feeds, 0 near and 1 wide.
struct GlyphToneEmit {
    uint4 head;
};

// What a tone texel of `base` or `veil` gives the draw's reach: its tone times its surface's emit strength times its
// ramp's ink at that tone, in linear light; nothing for a surface that does not emit to that reach.
static inline float3 glyphToneEmittedBy(float4 texel, constant GlyphToneEmit &e,
                                        constant GlyphToneSurface *surfaces, texture2d<float, access::read> inks) {
    uint surface = glyphToneNamedSurface(glyphToneNamed(texel));
    if (surface == 0u || surface > e.head.y) return float3(0.0);
    constant GlyphToneSurface &s = surfaces[surface - 1u];
    uint n = s.head.x;
    if (n < 2u || s.head.z != e.head.z + 1u) return float3(0.0);
    float t = texel.r, p = t * float(n - 1u);
    float i = min(floor(p), float(n - 2u));
    uint last = inks.get_width() - 1u;
    float3 a = pow(inks.read(uint2(min(glyphToneInk(s, uint(i)), last), 0u)).rgb, 2.2);
    float3 b = pow(inks.read(uint2(min(glyphToneInk(s, uint(i) + 1u), last), 0u)).rgb, 2.2);
    return t * s.look.w * mix(a, b, p - i);
}

// An emit texel, a cell of the grid: the mean of what the tone cells it covers give, each the full cell there, or
// where a sinking cell lies over it, the two mixed by the sinking cell's coverage.
static inline float3 glyphToneEmitted(float2 position, constant GlyphToneEmit &e,
                                      constant GlyphToneSurface *surfaces, texture2d<float, access::read> inks,
                                      texture2d<float, access::read> base, texture2d<float, access::read> veil) {
    uint side = max(e.head.x, 1u);
    uint2 cell = uint2(position), size = uint2(base.get_width(), base.get_height());
    float3 sum = float3(0.0);
    for (uint j = 0u; j < side; j++) {
        for (uint i = 0u; i < side; i++) {
            uint2 at = cell * side + uint2(i, j);
            if (any(at >= size)) continue;
            float3 full = glyphToneEmittedBy(base.read(at), e, surfaces, inks);
            float4 over = veil.read(at);
            if (glyphToneNamedSurface(glyphToneNamed(over)) != 0u) {
                float coverage = float(uint(over.b * 255.0 + 0.5) & 15u) / 15.0;
                full = mix(full, glyphToneEmittedBy(over, e, surfaces, inks), coverage);
            }
            sum += full;
        }
    }
    return sum / float(side * side);
}

// A glow of one reach: the draw is made only for that reach.
fragment float4 glyph_tone_emit_fragment(GlyphFullOut in [[stage_in]], constant GlyphToneEmit &e [[buffer(0)]],
                                         constant GlyphToneSurface *surfaces [[buffer(1)]],
                                         texture2d<float, access::read> inks [[texture(0)]],
                                         texture2d<float, access::read> base [[texture(1)]],
                                         texture2d<float, access::read> veil [[texture(2)]]) {
    return float4(glyphToneEmitted(in.position.xy, e, surfaces, inks, base, veil), 1.0);
}

// A glow of both reaches: the draw's reach gets the light and the other nothing.
fragment GlyphEmitPair glyph_tone_emit_pair_fragment(GlyphFullOut in [[stage_in]],
                                                     constant GlyphToneEmit &e [[buffer(0)]],
                                                     constant GlyphToneSurface *surfaces [[buffer(1)]],
                                                     texture2d<float, access::read> inks [[texture(0)]],
                                                     texture2d<float, access::read> base [[texture(1)]],
                                                     texture2d<float, access::read> veil [[texture(2)]]) {
    float3 light = glyphToneEmitted(in.position.xy, e, surfaces, inks, base, veil);
    GlyphEmitPair out;
    out.near = float4(e.head.z == 0u ? light : float3(0.0), 1.0);
    out.wide = float4(e.head.z == 1u ? light : float3(0.0), 1.0);
    return out;
}

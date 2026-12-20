#include <metal_stdlib>
#include "GlyphShared.h"
using namespace metal;

// A glyph scene's frame (GlyphScene.swift), per view:
//   1. the fields, at cell resolution, in the cells' pass in their place in the stack, so a layer after one goes over
//      it: waves a full-grid draw that writes every cell whole, a tone a full-grid draw that writes its cells' ink and
//      mark, particles a point a particle that writes its cell's ink and mark (after the layers when `over`);
//   2. the cells: the pass's clear lays ink 0 in every cell; each layer that shows is laid over in stack order, a still
//      from its plate (a texture drawn once for the view), a loop's or clip's frame as one point a cell from the one
//      buffer of cells; shades multiply, then lights add (drawn only for a layer that has one that lays), then puts
//      replace, `through` mixing with what lies under, and a put of no ground leaving the ground under it; last the
//      fade;
//      then, in a frame where a layer that feeds the theme's glow shows, the glow (GlyphLight.metal), which writes the
//      cells' ink and ground with its light added into a pair the marks read instead;
//   3. the marks: every target pixel right of the grid's left edge finds its cell and draws its mark over the ground.
//      One function draws them, compiled twice: today's fragment, which knows the marks up to the backslash, and the
//      rich one, which knows the lens, the square, the ring and the tile too; a frame in which nothing of those shows
//      is drawn by today's (GlyphScene chooses it a frame).
//
// A cell is three texels of three textures the size of the grid: `ink` (rgb: the mark's colour), `ground` (rgb: the
// colour under the mark, smooth between cells) and `mark` (r: the mark's number / 255, g: its size / 63, b: 1 for a
// tiled put; for a character, g is which of the theme's characters). Their alpha channels carry only blend factors and
// are never read. In a theme where a cell can stand after the toned image (`glyphTones`, R8) a fourth, `after`, says
// whether what the cell holds stands after it: every draw of the cells' pass writes 1 there and the pipeline's blend
// lays the draw's own word in its place (the encoder's blend colour, 1 after and 0 before), and the fade leaves it
// alone; the marks are then drawn a second time after the toned image, of the cells marked after alone.

// A triangle larger than the target, so a fragment runs once for every pixel (every cell, in the cells' pass).
vertex GlyphFullOut glyph_full_vertex(uint vid [[vertex_id]]) {
    float2 corner = float2((vid << 1) & 2, vid & 2);
    GlyphFullOut out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

// A cell in the cells' three textures, as a field or a layer writes it, and in a theme where a cell can stand after the
// toned image, the word the blend turns into before or after.
struct GlyphCells {
    float4 ink [[color(0)]];
    float4 ground [[color(1)]];
    float4 mark [[color(2)]];
    float4 after [[color(3), function_constant(glyphTones)]];
};

// The `after` a draw writes: 1, which the pipeline's blend makes the draw's own word.
static inline void glyphMarkAfter(thread GlyphCells &out) {
    if (glyphTones) out.after = float4(1.0);
}

// The marks' numbers, GlyphMark's raw values.
constant uint GLYPH_DOT = 1, GLYPH_DASH = 2, GLYPH_BAR = 3, GLYPH_LONG = 4, GLYPH_SLASH = 5, GLYPH_BACKSLASH = 6,
    GLYPH_LENS = 7, GLYPH_SQUARE = 8, GLYPH_RING = 9, GLYPH_CHAR = 10;

// --- 1. The fields ------------------------------------------------------------------------------------------------

// `waves@1`, the probe's water (Glyph.metal's glyphWaterLight and glyphWaterCell): a light a cell from up to sixteen
// travelling waves' slope toward the light and a caustic, laid out in strip widths of 240 pt counted from the window's
// right edge and the canvas's top, so a window of any size continues the same water. Its four inks mix by the water's
// depth and are lit by the light; a cell under `dashBelow` is a dash, over it a dot that grows with the light. A cell is
// written whole, mark, size, ink and ground, as a put of no `through` is; the layers after it in the stack go over it.
struct GlyphWavesField {
    float4 wave[16];   // kx, ky, the phase now (wrapped on the CPU)
    float4 slope[16];  // sx, sy: the wave's slope along its direction
    float4 caustic;    // the caustic's four phases now
    float4 place;      // x: column 0's left edge in strip widths from the strip's left edge, y: strip widths a column,
                       // z: row 0's top in strip widths from the canvas's top, w: how many waves
    float4 look;       // x: the share of cells that may spark, y: dashBelow, z: the sparks' tick, w: the grid's columns
    float4 inks;       // shallow, middle, deep, glint
    float4 rings;      // the drops (GlyphFields.rings): x: slots a square, y: a slot's period in s, z: a ring's life in
                       // s, w: its speed in units a second
    float4 rings2;     // x: its wavelength in units, y: its strength, 0 for no drops; z: the seconds into the slots'
                       // period, w: the whole periods before it, folded to 24 bits
    float4 cells;      // x: strip widths a row, y: strip widths a unit (3 of the theme's points), z: the depth's
                       // slope factor (GlyphFields.waves), 1 on a strip canvas and a screen canvas without rows
};

// The water's depth at `p`, 0 shallow and 1 deep: it deepens down the canvas, by `slope` times a strip's slope, so a
// screen canvas is deepest at its bottom edge. A slope of 1 is a strip canvas's depth, the same float as before the factor.
static inline float glyphWaterDepth(float2 p, float slope) {
    return clamp(0.12 + 0.36 * slope * p.y + 0.12 * sin(p.x * 3.1 + 1.2) * sin(p.y * 2.3 + 0.4), 0.0, 1.0);
}

// The rings of falling drops at a place `pc`, in units (3 of the theme's points) from the strip's left edge and the
// canvas's top, so a ring is as round and as large in every cell: the probe's glyphDrops. The water is cut into squares
// of `coarse` units, which hold a ring's whole reach, so a cell looks only at the 3 × 3 squares around its own, each of
// `slots` (at most 4) slots: at most 36 rings a cell, however hard it rains.
// A slot lays a ring every period at its own offset, each generation somewhere else in its square; a ring is a short
// wave train at `speed × age` from where it fell, and what it adds is the train's radial slope, falling with the
// square of its age over its life. A slot is passed over early when its ring is dead or cannot reach the cell, before
// any of the wave train is worked out.
static inline float2 glyphRings(float2 pc, constant GlyphWavesField &w) {
    int slots = min(int(w.rings.x), 4);
    float period = w.rings.y, life = w.rings.z, speed = w.rings.w;
    float lambda = w.rings2.x, strength = w.rings2.y, now = w.rings2.z;
    uint cycle = uint(w.rings2.w);
    float coarse = max(8.0, speed * life + lambda);
    float k = 2.0 * M_PI_F / lambda, sigma = 0.7 * lambda;
    float2 square = floor(pc / coarse), sum = float2(0.0);
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int2 c = int2(square) + int2(dx, dy);
            uint place = uint(c.x + 0x8000) * 73856093u ^ uint(c.y + 0x8000) * 19349663u;
            for (int s = 0; s < slots; s++) {
                uint h = glyphHash(place ^ uint(s) * 83492791u);
                // Its ring now, born `age` seconds ago in generation `born`; before its offset in this period, the
                // last period's, counted on round the 24-bit fold.
                float age = now - glyphRand(h) * period;
                uint born = cycle;
                if (age < 0.0) {
                    age += period;
                    born = (cycle + 0xFFFFFFu) & 0xFFFFFFu;
                }
                if (age >= life) continue;
                uint h2 = glyphHash(h ^ (born * 0x9E3779B1u));
                float2 d = pc - (float2(c) + float2(glyphRand(h2), glyphRand(h2 + 1u))) * coarse;
                float front = speed * age, reach = front + lambda, r2 = dot(d, d);
                if (r2 > reach * reach) continue;
                float r = sqrt(r2), x = r - front;
                float env = exp(-(x * x) / (sigma * sigma));
                float slope = (-sin(k * x) - 2.0 * x / (k * sigma * sigma) * cos(k * x)) * env;
                float fall = 1.0 - age / life;
                sum += fall * fall * slope * d / max(r, 0.5);
            }
        }
    }
    return strength * sum;
}

static inline float glyphWaterLight(float2 cell, float2 p, constant GlyphWavesField &w) {
    float2 g = float2(0.0);
    int count = int(w.place.w);
    for (int k = 0; k < count; k++) {
        g += w.slope[k].xy * cos(w.wave[k].x * p.x + w.wave[k].y * p.y + w.wave[k].z);
    }
    // The drops' rings, in units; a field without drops passes them by here and is lit as before.
    if (w.rings2.y > 0.0) g += glyphRings(p / w.cells.y, w);
    float s = g.x * -0.6 + g.y * -0.8;
    float shal = 1.0 - glyphWaterDepth(p, w.cells.z);
    float xw = p.x + 0.12 * sin(p.y * 5.1 + w.caustic.x), yw = p.y + 0.12 * cos(p.x * 4.3 - w.caustic.y);
    float f = sin(xw * 9.7 + yw * 6.1 + w.caustic.z) + sin(-xw * 7.9 + yw * 11.3 - w.caustic.w + 1.3)
        + sin(xw * 5.6 - yw * 8.8 + w.caustic.y + 2.1);
    float ca = pow(max(0.0, 1.0 - abs(f) / 3.0), 3.2);
    float light = 0.17 + 0.62 * max(0.0, s + 0.08) * (0.65 + 0.35 * shal) + 0.75 * (0.22 + 0.78 * pow(shal, 1.4)) * ca;
    // A spark's cell is numbered from the right edge and the canvas's top, so a widened window keeps its sparks.
    uint fromRight = uint(max(w.look.w - 1.0 - cell.x, 0.0));
    uint row = uint(int(cell.y) + int(round(w.place.z / w.cells.x)) + 0x10000);
    uint n = row * 8191u + fromRight + uint(w.look.z) * 0x9E3779B1u;
    if (s > 0.62 && glyphRand(n) < w.look.x) light = 1.0;
    return clamp(light, 0.0, 1.0);
}

static inline float3 glyphInk(texture2d<float, access::read> inks, float index) {
    return inks.read(uint2(min(uint(index), inks.get_width() - 1u), 0u)).rgb;
}

fragment GlyphCells glyph_waves_fragment(GlyphFullOut in [[stage_in]], constant GlyphWavesField &w [[buffer(0)]],
                                         texture2d<float, access::read> inks [[texture(0)]]) {
    float2 cell = floor(in.position.xy);
    float2 p = float2(w.place.x + (cell.x + 0.5) * w.place.y, w.place.z + (cell.y + 0.5) * w.cells.x);
    float light = glyphWaterLight(cell, p, w);
    float d = glyphWaterDepth(p, w.cells.z);
    float3 shallow = glyphInk(inks, w.inks.x), middle = glyphInk(inks, w.inks.y), deep = glyphInk(inks, w.inks.z);
    float3 colour = d < 0.5 ? mix(shallow, middle, d * 2.0) : mix(middle, deep, d * 2.0 - 1.0);
    float k = 0.85 + 1.25 * light, glint = max(0.0, light - 0.62) * 1.1;
    // The probe's dot radii, 0.15 to 0.4 of a cell, as a share of half a cell.
    float size = light < 0.38 ? 0.3 : light < 0.54 ? 0.46 : light < 0.72 ? 0.62 : 0.8;
    bool dash = light < w.look.y;
    GlyphCells out;
    out.ink = float4(clamp(colour * k + glyphInk(inks, w.inks.w) * glint, 0.0, 1.0), 1.0);
    out.ground = float4(colour * 0.42, 1.0);
    out.mark = float4(float(dash ? GLYPH_DASH : GLYPH_DOT) / 255.0, dash ? 1.0 : size, 0.0, 1.0);
    glyphMarkAfter(out);
    return out;
}

// `tone@1`: a gradient 0…1 along its direction over `length` units (3 of the theme's points), from the canvas's top
// row, its left column or a point, each cell's distance moved by up to a cell by the cell's hash so the steps' edges
// dither. Its point is in canvas cells; its distance is counted in units, so a tone is as long on the screen and a
// point's as round in every cell. A cell takes the ramp's last step at or under its value: that step's ink and mark.
// Its ground is left as it lies, so a tone's marks stand on what is under them; a cell under the first step is left
// whole.
struct GlyphToneField {
    float4 from;     // x: 0 top, 1 left, 2 a point; y, z: the point's column and row in canvas cells; w: the length
    float4 place;    // x, y: the canvas's top-left cell in the grid; z: how many steps
    float4 step[8];  // at, ink, mark, size / 63
    float4 unit;     // x, y: units a cell across and down
};

// A cell's mark and ink, its ground masked off by the pipeline.
struct GlyphMarkCells {
    float4 ink [[color(0)]];
    float4 ground [[color(1)]];
    float4 mark [[color(2)]];
    float4 after [[color(3), function_constant(glyphTones)]];
};

static inline void glyphMarkAfter(thread GlyphMarkCells &out) {
    if (glyphTones) out.after = float4(1.0);
}

fragment GlyphMarkCells glyph_tone_fragment(GlyphFullOut in [[stage_in]], constant GlyphToneField &t [[buffer(0)]],
                                            texture2d<float, access::read> inks [[texture(0)]]) {
    float2 c = floor(in.position.xy) - t.place.xy;
    uint kind = uint(t.from.x);
    float2 k = t.unit.xy;
    // The distance and a cell's length along it, in units.
    float d = kind == 0u ? c.y * k.y : kind == 1u ? c.x * k.x : length((c - t.from.yz) * k) - 0.5 * (0.5 * (k.x + k.y));
    float along = kind == 0u ? k.y : kind == 1u ? k.x : 0.5 * (k.x + k.y);
    // Numbered in canvas cells, so the dither keeps when the window changes.
    uint n = uint(int(c.y) + 0x10000) * 8191u + uint(int(c.x) + 0x10000);
    float value = clamp((d + glyphRand(n ^ 0x5bd1e995u) * along) / max(t.from.w, 1e-6), 0.0, 1.0);
    int chosen = -1;
    for (int k = 0; k < int(t.place.z); k++) {
        if (t.step[k].x <= value) chosen = k;
    }
    if (chosen < 0) discard_fragment();
    float4 s = t.step[chosen];
    GlyphMarkCells out;
    out.ink = float4(glyphInk(inks, s.y), 1.0);
    out.ground = float4(0.0);
    out.mark = float4(s.z / 255.0, s.w, 0.0, 1.0);
    glyphMarkAfter(out);
    return out;
}

// `particles@1`: each particle one point at its cell, which GlyphFields.particles works out on the CPU from its number
// and the tick (column | row << 16); its mark and ink replace the cell's, its ground is left as it lies.
struct GlyphParticleField {
    float4 grid;  // x, y: the grid's columns and rows
    float4 look;  // x: the mark, y: its size / 63, z: the ink, w: 1 when its lens is turned along its path
};

struct GlyphParticleOut {
    float4 position [[position]];
    float size [[point_size]];
};

vertex GlyphParticleOut glyph_particle_vertex(uint vid [[vertex_id]], constant uint *places [[buffer(2)]],
                                              constant GlyphParticleField &p [[buffer(3)]]) {
    uint place = places[vid];
    float2 at = float2(float(place & 0xffffu), float(place >> 16u)) + 0.5;
    float2 clip = at / p.grid.xy * 2.0 - 1.0;
    GlyphParticleOut out;
    out.position = float4(clip.x, -clip.y, 0.0, 1.0);
    out.size = 1.0;
    return out;
}

fragment GlyphMarkCells glyph_particle_fragment(GlyphParticleOut in [[stage_in]],
                                                constant GlyphParticleField &p [[buffer(0)]],
                                                texture2d<float, access::read> inks [[texture(0)]]) {
    GlyphMarkCells out;
    out.ink = float4(glyphInk(inks, p.look.z), 1.0);
    out.ground = float4(0.0);
    out.mark = float4(p.look.x / 255.0, p.look.y, 0.0, 1.0);
    glyphMarkAfter(out);
    return out;
}

// A field that fades, trails, turns or sways (GlyphFields.particlePoints): each place a point whose look holds its
// lens's angle (bits 0–3) and how much it shows (bits 4–11, 0...255). Its ink is laid over the cell's by how much
// it shows, the pipeline blending by the alpha; its mark replaces the cell's, a lens along its path taking the
// place's angle and keeping the field's weight.
struct GlyphParticleLookOut {
    float4 position [[position]];
    float size [[point_size]];
    uint look [[flat]];
};

vertex GlyphParticleLookOut glyph_particle_look_vertex(uint vid [[vertex_id]], constant uint2 *points [[buffer(2)]],
                                                       constant GlyphParticleField &p [[buffer(3)]]) {
    uint2 point = points[vid];
    float2 at = float2(float(point.x & 0xffffu), float(point.x >> 16u)) + 0.5;
    float2 clip = at / p.grid.xy * 2.0 - 1.0;
    GlyphParticleLookOut out;
    out.position = float4(clip.x, -clip.y, 0.0, 1.0);
    out.size = 1.0;
    out.look = point.y;
    return out;
}

fragment GlyphMarkCells glyph_particle_look_fragment(GlyphParticleLookOut in [[stage_in]],
                                                     constant GlyphParticleField &p [[buffer(0)]],
                                                     texture2d<float, access::read> inks [[texture(0)]]) {
    float shown = float((in.look >> 4u) & 0xffu) / 255.0;
    float size = p.look.y;
    if (p.look.w > 0.5) {
        uint weight = (uint(round(p.look.y * 63.0)) >> 4u) & 3u;
        size = float((in.look & 15u) | weight << 4u) / 63.0;
    }
    GlyphMarkCells out;
    out.ink = float4(glyphInk(inks, p.look.z), shown);
    out.ground = float4(0.0);
    out.mark = float4(p.look.x / 255.0, size, 0.0, 1.0);
    glyphMarkAfter(out);
    return out;
}

// --- 2. The cells -------------------------------------------------------------------------------------------------

// A layer's cells: where the canvas's top-left cell lies in the grid, and the grid's size in cells.
struct GlyphLayerPlace {
    int2 canvas;
    float2 grid;
};

// A cell's 48 bits as GlyphCell (GlyphTheme.swift) packs them: `lo` bits 0–31, `hi` bits 32–47. Column 7 bits, row 9,
// the shade flag 1; a put then mark 5, size 6, ink 12, through 3, ground 3, the tile 1, emits 1; a shade its factor 8;
// a light, a shade with the light flag (bit 25), whether it lays (17), feeds (18) and feeds the wide reach (19), its
// ink 12 from bit 26 and its strength 8 from bit 38. What emits and feeds is the glow's (GlyphLight.metal).
static inline uint2 glyphCellPlace(uint lo) { return uint2(lo & 0x7fu, (lo >> 7u) & 0x1ffu); }
static inline bool glyphCellLays(uint lo) { return glyphCellIsLight(lo) && ((lo >> 17u) & 1u) == 1u; }

// Whether the theme holds a light at all (GlyphTraits.anyLight), set when the shade pipelines are made: without one the
// shade fragments carry no test for a light, and a theme without lights pays nothing for them.
constant bool glyphLights [[function_constant(0)]];

// One cell of a layer's frame as one point on the grid. The buffer holds six bytes a cell, read as three halves; the
// draw's first vertex is the frame's first cell in it. A cell off the grid lands outside the target and is clipped.
vertex GlyphPointOut glyph_point_vertex(uint vid [[vertex_id]], const device ushort *cells [[buffer(0)]],
                                        constant GlyphLayerPlace &place [[buffer(1)]]) {
    uint lo = uint(cells[vid * 3u]) | (uint(cells[vid * 3u + 1u]) << 16u);
    uint hi = uint(cells[vid * 3u + 2u]);
    float2 at = float2(int2(glyphCellPlace(lo)) + place.canvas) + 0.5;
    float2 clip = at / place.grid * 2.0 - 1.0;
    GlyphPointOut out;
    out.position = float4(clip.x, -clip.y, 0.0, 1.0);
    out.size = 1.0;
    out.lo = lo;
    out.hi = hi;
    return out;
}

// A put: its ink's colour now, its mark, size and tile. The pipeline blends ink and ground as
// source × (1 − a) + under × a, with a the put's `through`, so a sunk thing shows what lies under it; the mark is
// replaced. A ground of 0 is no ground: its a is 1, so the ground under the put stays as it lies, under a tile too.
static inline GlyphCells glyphPut(uint lo, uint hi, texture2d<float, access::read> inks) {
    uint mark = (lo >> 17u) & 0x1fu, size = (lo >> 22u) & 0x3fu;
    uint ink = (lo >> 28u) | ((hi & 0xffu) << 4u);
    uint grounds = (hi >> 11u) & 0x7u;
    float through = float((hi >> 8u) & 0x7u) / 7.0, ground = float(grounds) / 7.0;
    float3 colour = inks.read(uint2(min(ink, inks.get_width() - 1u), 0u)).rgb;
    GlyphCells out;
    out.ink = float4(colour, through);
    out.ground = float4(colour * ground, grounds == 0u ? 1.0 : through);
    out.mark = float4(float(mark) / 255.0, float(size) / 63.0, float((hi >> 14u) & 1u), 1.0);
    glyphMarkAfter(out);
    return out;
}

// A shade: multiplied into ink and ground by the pipeline's blend; the mark is masked off.
static inline GlyphCells glyphShade(uint lo) {
    float k = float((lo >> 17u) & 0xffu) / 255.0;
    GlyphCells out;
    out.ink = float4(k, k, k, 1.0);
    out.ground = float4(k, k, k, 1.0);
    out.mark = float4(0.0);
    glyphMarkAfter(out);
    return out;
}

// A light that lays: its ink's colour times its strength, added to ink and ground by the pipeline's blend (plain
// addition of the encoded values); the mark is masked off, so the mark under it stands.
static inline GlyphCells glyphLight(uint lo, uint hi, texture2d<float, access::read> inks) {
    uint ink = (lo >> 26u) | ((hi & 0x3fu) << 6u);
    float strength = float((hi >> 6u) & 0xffu) / 255.0;
    float3 colour = inks.read(uint2(min(ink, inks.get_width() - 1u), 0u)).rgb * strength;
    GlyphCells out;
    out.ink = float4(colour, 1.0);
    out.ground = float4(colour, 1.0);
    out.mark = float4(0.0);
    glyphMarkAfter(out);
    return out;
}

fragment GlyphCells glyph_put_fragment(GlyphPointOut in [[stage_in]],
                                       texture2d<float, access::read> inks [[texture(0)]]) {
    return glyphPut(in.lo, in.hi, inks);
}

// A frame's shades, its lights among them: a light is the light pass's, and left as it lies here.
fragment GlyphCells glyph_shade_fragment(GlyphPointOut in [[stage_in]]) {
    if (glyphLights && glyphCellIsLight(in.lo)) discard_fragment();
    return glyphShade(in.lo);
}

// The same range of a frame's cells as its shades: only the lights that lay are drawn.
fragment GlyphCells glyph_light_fragment(GlyphPointOut in [[stage_in]],
                                         texture2d<float, access::read> inks [[texture(0)]]) {
    if (!glyphCellLays(in.lo)) discard_fragment();
    return glyphLight(in.lo, in.hi, inks);
}

// A still's plate: each cell's 48 bits as they are, and bit 16 of g set where the still has a cell. Drawn once for the
// view, the last cell of a frame at a place winning as the bake's does; read back by the passes below, two for a still
// and three for one with a light that lays, so a still costs a full-grid draw or two a frame however many cells it
// has, and its inks still follow the sun.
fragment uint4 glyph_plate_fragment(GlyphPointOut in [[stage_in]]) {
    return uint4(in.lo, in.hi | 0x10000u, 0u, 0u);
}

fragment GlyphCells glyph_plate_put_fragment(GlyphFullOut in [[stage_in]],
                                             texture2d<float, access::read> inks [[texture(0)]],
                                             texture2d<uint, access::read> plate [[texture(1)]]) {
    uint2 cell = plate.read(uint2(in.position.xy)).xy;
    if ((cell.y & 0x10000u) == 0u || glyphCellIsShade(cell.x)) discard_fragment();
    return glyphPut(cell.x, cell.y & 0xffffu, inks);
}

fragment GlyphCells glyph_plate_shade_fragment(GlyphFullOut in [[stage_in]],
                                               texture2d<uint, access::read> plate [[texture(1)]]) {
    uint2 cell = plate.read(uint2(in.position.xy)).xy;
    if ((cell.y & 0x10000u) == 0u || !glyphCellIsShade(cell.x) || (glyphLights && glyphCellIsLight(cell.x))) {
        discard_fragment();
    }
    return glyphShade(cell.x);
}

fragment GlyphCells glyph_plate_light_fragment(GlyphFullOut in [[stage_in]],
                                               texture2d<float, access::read> inks [[texture(0)]],
                                               texture2d<uint, access::read> plate [[texture(1)]]) {
    uint2 cell = plate.read(uint2(in.position.xy)).xy;
    if ((cell.y & 0x10000u) == 0u || !glyphCellLays(cell.x)) discard_fragment();
    return glyphLight(cell.x, cell.y & 0xffffu, inks);
}

// The fade, the cells' last pass: a cell's weight w counts from its left edge, 0 where the fade begins (and left of
// it), 1 where the scene's area does (`glyphFadeWeight`, which the glow's lit pass reads the same way). Its ink and
// ground go toward ink 0 by 1 − w and its mark is dropped unless its own number, counted from the right edge so it
// keeps when the window widens, says keep; a cell of weight 0 is ink 0 and nothing else. The pipeline blends
// source-over, so the pass works it out here, a cell at a time, and the marks' pass has nothing to work out about it.
struct GlyphFade {
    float4 ink0;   // rgb: ink 0
    float4 span;   // x: column 0's left edge in points, y: where the fade begins, z: its width, w: points a cell
    float4 grid;   // x: the grid's columns
};

fragment GlyphCells glyph_fade_fragment(GlyphFullOut in [[stage_in]], constant GlyphFade &f [[buffer(0)]]) {
    float2 cell = floor(in.position.xy);
    float w = glyphFadeWeight(f.span.x + cell.x * f.span.w, f.span.y, f.span.z);
    if (w >= 1.0) discard_fragment();
    uint fromRight = uint(max(f.grid.x - 1.0 - cell.x, 0.0));
    bool dropped = w <= 0.0 || glyphRand(uint(cell.y) * 8191u + fromRight) > w * 1.15;
    GlyphCells out;
    out.ink = float4(f.ink0.rgb, 1.0 - w);
    out.ground = float4(f.ink0.rgb, 1.0 - w);
    out.mark = float4(0.0, 0.0, 0.0, dropped ? 1.0 : 0.0);
    // Its pipeline masks `after` off: the fade leaves the word as it lies.
    if (glyphTones) out.after = float4(0.0);
    return out;
}

// --- 3. The marks -------------------------------------------------------------------------------------------------

struct GlyphMarks {
    float4 place;  // x, y: target pixels to column 0's left edge and row 0's top; z, w: target pixels a cell across
                   // and down
    float4 grid;   // x, y: the grid's columns and rows, z: target pixels a theme point, w: the characters' level, the
                   // log2 of their largest level's width over a cell's pixels across (GlyphScene.characterLevel)
};

static inline float glyphSegment(float2 p, float2 half_) {
    float t = clamp(dot(p, half_) / dot(half_, half_), -1.0, 1.0);
    return length(p - half_ * t);
}

// A lens: a fat short stroke whose radius thins toward its ends. Its size's low four bits are its angle (k × π/16,
// counter-clockwise on screen from lying flat), its high two its weight.
constant float GLYPH_LENS_RADIUS[4] = {0.12, 0.155, 0.19, 0.225};
constant float GLYPH_LENS_HALF[4] = {0.23, 0.25, 0.265, 0.275};

static inline float glyphLens(float2 p, uint size, float px) {
    float a = float(size & 15u) * (M_PI_F / 16.0);
    uint w = (size >> 4u) & 3u;
    float2 half_ = float2(cos(a), -sin(a)) * GLYPH_LENS_HALF[w] * px;
    float t = clamp(dot(p, half_) / dot(half_, half_), -1.0, 1.0);
    return length(p - half_ * t) - GLYPH_LENS_RADIUS[w] * px * (1.0 - 0.35 * t * t);
}

// A rounded box's distance: half its sides `h`, its corner `r`.
static inline float glyphRoundedBox(float2 p, float2 h, float r) {
    float2 q = abs(p) - (h - r);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// How dark a tile's joint is, a share of the tile's own ground, and how far its box is inset from the cell's edges on
// each axis, in the theme's points: a sixth of a 3 pt cell, and as wide in every cell.
constant float GLYPH_TILE_JOINT = 0.55, GLYPH_TILE_INSET = 0.5;

// Whether the theme's ground is hard (GlyphCanvas.Ground), set when the marks' pipelines are made: with it a pixel's
// ground is its own cell's texel, read and not sampled, so a cell's ground is its own from edge to edge; without it the
// ground is sampled smooth between cells, and a soft theme's fragment is what it was.
constant bool glyphHardGround [[function_constant(7)]];

// Whether the scene holds its theme's characters' texture (GlyphCharAtlas), set when the marks' pipelines are made:
// with it the marks' fragments take the texture at index 3 and draw a cell of mark `char` from it; without it neither
// has the texture or the branch, and a cell of mark `char` shows its ground.
constant bool glyphChars [[function_constant(8)]];

// A character's coverage at `uv`, the pixel's place within its own cell (0…1 from the cell's top-left), sampled
// trilinear at level `wanted` held to the levels the texture has; 0 for a character past the texture's slices.
static inline float glyphCharCover(texture2d_array<float> chars, uint index, float2 uv, float wanted) {
    constexpr sampler letters(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    if (index >= chars.get_array_size()) return 0.0;
    float lod = clamp(wanted, 0.0, float(chars.get_num_mip_levels() - 1u));
    return chars.sample(letters, uv, index, level(lod)).r;
}

// A target pixel: its cell's ground, smooth between cells (its own from edge to edge where the ground is hard), and
// over it the cell's mark by how much of the pixel the mark covers. A mark stands in the middle of its cell and counts
// its lengths in the cell's shorter side, so a cell that is not square draws the mark a square one of its shorter side
// draws; the ground fills the whole cell. With `rich` the lens, the square, the ring and the tile are drawn too: a tile
// is its own ground, unfiltered, inside a rounded box inset half a theme point on each axis, and darker in the joint
// around it. Without it a cell of a rich mark shows its ground. A character, where the scene has its texture
// (`glyphChars`), covers the pixel by its image there, in either fragment; `chars` is read only then.
static inline float4 glyphMarksAt(float2 position, constant GlyphMarks &m, texture2d<float, access::read> inkCells,
                                  texture2d<float> groundCells, texture2d<float, access::read> markCells,
                                  texture2d_array<float> chars, const bool rich) {
    constexpr sampler smooth(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 side = m.place.zw;
    float2 g = (position - m.place.xy) / side;
    float2 cell = clamp(floor(g), float2(0.0), m.grid.xy - 1.0);
    float3 colour = glyphHardGround
        ? groundCells.read(uint2(cell)).rgb : groundCells.sample(smooth, g / m.grid.xy).rgb;
    float4 mark = markCells.read(uint2(cell));
    uint kind = uint(mark.r * 255.0 + 0.5);
    // The cell's shorter side, which a mark counts its lengths in; `p` the pixel from the cell's centre.
    float px = min(side.x, side.y);
    float2 p = (g - cell - 0.5) * side;
    if (rich && mark.b > 0.5) {
        float3 own = groundCells.read(uint2(cell)).rgb;
        float e = glyphRoundedBox(p, 0.5 * side - GLYPH_TILE_INSET * m.grid.z, 0.18 * px);
        colour = mix(own, own * GLYPH_TILE_JOINT, clamp(0.5 + e, 0.0, 1.0));
    }
    if (glyphChars && kind == GLYPH_CHAR) {
        float cover = glyphCharCover(chars, uint(mark.g * 63.0 + 0.5), g - cell, m.grid.w);
        return float4(mix(colour, inkCells.read(uint2(cell)).rgb, cover), 1.0);
    }
    if (kind == 0u || kind > (rich ? GLYPH_RING : GLYPH_BACKSLASH)) return float4(colour, 1.0);
    float d;
    if (kind == GLYPH_DOT) {
        d = length(p) - mark.g * 0.5 * px;
    } else if (kind == GLYPH_DASH) {
        float2 q = abs(p) - float2(0.26, 0.08) * px;
        d = max(q.x, q.y);
    } else if (rich && kind == GLYPH_LENS) {
        d = glyphLens(p, uint(mark.g * 63.0 + 0.5), px);
    } else if (rich && kind == GLYPH_SQUARE) {
        float h = mark.g * 0.42 * px;
        d = glyphRoundedBox(p, float2(h), min(0.1 * px, h * 0.5));
    } else if (rich && kind == GLYPH_RING) {
        float outer = mark.g * 0.5 * px, stroke = min(0.25 * px, outer);
        d = abs(length(p) - (outer - stroke * 0.5)) - stroke * 0.5;
    } else {
        float2 half_ = kind == GLYPH_BAR ? float2(0.0, 0.44) : kind == GLYPH_LONG ? float2(0.42, 0.0)
            : kind == GLYPH_SLASH ? float2(0.3, -0.4) : float2(0.3, 0.4);
        d = glyphSegment(p, half_ * px) - 0.12 * px;
    }
    float3 ink = inkCells.read(uint2(cell)).rgb;
    return float4(mix(colour, ink, clamp(0.5 - d, 0.0, 1.0)), 1.0);
}

// Every target pixel, by today's marks. The pass is scissored to the grid; left of it the pass's clear is ink 0.
fragment float4 glyph_marks_fragment(GlyphFullOut in [[stage_in]], constant GlyphMarks &m [[buffer(0)]],
                                     texture2d<float, access::read> inkCells [[texture(0)]],
                                     texture2d<float> groundCells [[texture(1)]],
                                     texture2d<float, access::read> markCells [[texture(2)]],
                                     texture2d_array<float> chars [[texture(3), function_constant(glyphChars)]]) {
    return glyphMarksAt(in.position.xy, m, inkCells, groundCells, markCells, chars, false);
}

// Every target pixel, the lens, the square, the ring and the tile with today's marks: a frame in which one of them
// shows.
fragment float4 glyph_marks_rich_fragment(GlyphFullOut in [[stage_in]], constant GlyphMarks &m [[buffer(0)]],
                                          texture2d<float, access::read> inkCells [[texture(0)]],
                                          texture2d<float> groundCells [[texture(1)]],
                                          texture2d<float, access::read> markCells [[texture(2)]],
                                          texture2d_array<float> chars [[texture(3), function_constant(glyphChars)]]) {
    return glyphMarksAt(in.position.xy, m, inkCells, groundCells, markCells, chars, true);
}

// The second marks' draw (R8), made only in a theme where a cell can stand after the toned image: drawn over it, every
// pixel of a cell marked after is drawn as the first draw drew it, and every other is left to what lies there.
static inline bool glyphStandsAfter(float2 position, constant GlyphMarks &m, texture2d<float, access::read> after) {
    float2 cell = clamp(floor((position - m.place.xy) / m.place.zw), float2(0.0), m.grid.xy - 1.0);
    return after.read(uint2(cell)).r > 0.5;
}

fragment float4 glyph_marks_after_fragment(GlyphFullOut in [[stage_in]], constant GlyphMarks &m [[buffer(0)]],
                                           texture2d<float, access::read> inkCells [[texture(0)]],
                                           texture2d<float> groundCells [[texture(1)]],
                                           texture2d<float, access::read> markCells [[texture(2)]],
                                           texture2d_array<float> chars [[texture(3), function_constant(glyphChars)]],
                                           texture2d<float, access::read> after [[texture(4)]]) {
    if (!glyphStandsAfter(in.position.xy, m, after)) discard_fragment();
    return glyphMarksAt(in.position.xy, m, inkCells, groundCells, markCells, chars, false);
}

fragment float4 glyph_marks_rich_after_fragment(
    GlyphFullOut in [[stage_in]], constant GlyphMarks &m [[buffer(0)]],
    texture2d<float, access::read> inkCells [[texture(0)]], texture2d<float> groundCells [[texture(1)]],
    texture2d<float, access::read> markCells [[texture(2)]],
    texture2d_array<float> chars [[texture(3), function_constant(glyphChars)]],
    texture2d<float, access::read> after [[texture(4)]]) {
    if (!glyphStandsAfter(in.position.xy, m, after)) discard_fragment();
    return glyphMarksAt(in.position.xy, m, inkCells, groundCells, markCells, chars, true);
}

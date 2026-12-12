#pragma once
#include <metal_stdlib>
using namespace metal;

// What the glyph scene's shaders share across their files (Glyphs.metal, GlyphLight.metal).

// The fade's weight toward the text at a point `x` (in points from the window's left edge): 0 where the fade begins
// and left of it, 1 where the scene's area does, `begins` and `width` the fade's start and width in points. The fade
// takes a cell by the weight at its left edge, and the glow lights a cell by the same weight, so nothing the fade has
// taken is lit; whatever else is drawn toward the text is weighed by it too.
static inline float glyphFadeWeight(float x, float begins, float width) {
    return clamp((x - begins) / width, 0.0, 1.0);
}

// A full-grid draw's fragment: `glyph_full_vertex`'s triangle, larger than the target.
struct GlyphFullOut {
    float4 position [[position]];
};

// One cell as one point (`glyph_point_vertex`): its 48 bits as GlyphCell (GlyphTheme.swift) packs them, `lo` bits
// 0–31 and `hi` bits 32–47.
struct GlyphPointOut {
    float4 position [[position]];
    float size [[point_size]];
    uint lo [[flat]];
    uint hi [[flat]];
};

// The shade flag (bit 16), and a light: a shade with the light flag (bit 25).
static inline bool glyphCellIsShade(uint lo) { return ((lo >> 16u) & 1u) == 1u; }
static inline bool glyphCellIsLight(uint lo) { return glyphCellIsShade(lo) && ((lo >> 25u) & 1u) == 1u; }

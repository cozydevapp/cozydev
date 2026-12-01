#include "Engine.h"

// Fire and smoke, ported by reading solar-clawd's hooks/glsl/common.ts:266-311. Both are halftone: the fire's three
// inks are laid one over another as dots, opaque inside and antialiased at their edges, and the smoke's dots are
// thinned by a fixed dither for its 0.8, so neither fades by alpha.

// --- Fire (common.ts:268-294) -------------------------------------------------------

struct FireDraw {
    float4 foot;     // x, y in scene pixels, the tongues' spacing, how wide they are at the base
    float4 heights;  // the three tongues' heights this twelfth of a second, and their sway's phase (6 t, wrapped)
    float4 more;     // x: the dots' pitch
    float4 turns[3]; // the screens at 75°, 45° and 0° as 2 × 2 matrices
    float4 box;
};

vertex EngineOut scene_fire_vertex(uint vid [[vertex_id]], constant EngineUniforms &u [[buffer(0)]],
                                   constant FireDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// A tongue of fire rising from `foot`, `h` tall and `w` wide at its base, flickering: how much it covers p.
static inline float flame(float2 p, float2 foot, float h, float w, float phase, float swayPhase) {
    float f = (foot.y - p.y) / h;
    if (f < 0.0 || f > 1.0) return 0.0;
    float sway = sin(f * 3.0 + swayPhase + phase) * 0.18 * w * f;
    float width = w * pow(1.0 - f, 0.7) * smoothstep(0.0, 0.12, f);
    return smoothstep(width, width * 0.6, abs(p.x - foot.x - sway));
}

// Three tongues `spacing` apart in pink, orange and yellow, each ink's smaller than the last's, 1.4 to 2.3 times
// `tall` high as they flicker (their heights and the sway's phase worked out on the CPU from the clock, which steps
// twelve times a second, so the fire boils as a drawn one does).
fragment float4 scene_fire_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                    constant FireDraw &d [[buffer(1)]]) {
    float2 p = in.position.xy * u.scale;
    const float3 inks[3] = { INK_PINK, INK_ORANGE, INK_YELLOW };
    float spacing = d.foot.z, wide = d.foot.w, pitch = d.more.x;
    float heights[3] = { d.heights.x, d.heights.y, d.heights.z };
    float4 acc = float4(0.0);
    for (int layer = 0; layer < 3; layer++) {
        float scale = 1.0 - float(layer) * 0.28;
        float cover = 0.0;
        for (int i = 0; i < 3; i++) {
            cover = max(cover, flame(p, d.foot.xy + float2(float(i - 1) * spacing, 0.0), heights[i] * scale,
                                     wide * scale, float(i * 3 + layer), d.heights.w));
        }
        float c = screenTurned(p, cover * 0.95, pitch, turnOf(d.turns[layer]), u.scale);
        acc = acc * (1.0 - c) + float4(inks[layer], 1.0) * c;
    }
    if (acc.a <= 0.0) discard_fragment();
    return acc;
}

// --- Smoke (common.ts:296-311) ------------------------------------------------------

struct SmokeDraw {
    float4 from;     // x, y in scene pixels, how far a puff rises, how far the wind blows it
    float4 more;     // x: a puff's radius, y: the puffs' phase (0.15 t, wrapped by 1), z: strength, w: the dots' pitch
    float4 color;    // rgb: the smoke's ink; w: the sway's phase (0.5 t, wrapped by 2π)
    float4 turn;     // the screen at 45° as a 2 × 2 matrix
    float4 fade;     // x, y: where it has faded out and where it starts to, sideways; z, w: the same below
    float4 box;
};

vertex EngineOut scene_smoke_vertex(uint vid [[vertex_id]], constant EngineUniforms &u [[buffer(0)]],
                                    constant SmokeDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// Four puffs one after another, each swaying more and blown further off as it rises, widening and thinning out
// toward its edges and as it goes, so together they make one column, screened once in the smoke's ink. As Lighthouse's
// grill smoke, a gale lays it over until it fades out sideways, and it fades in just under where it rises.
fragment float4 scene_smoke_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                     constant SmokeDraw &d [[buffer(1)]]) {
    float2 p = in.position.xy * u.scale;
    // common.ts mixes the dots in at 0.8, and catch.ts the whole by its fades: that share of them, by dither.
    float fade = smoothstep(d.fade.x, d.fade.y, p.x) * smoothstep(d.fade.z, d.fade.w, p.y);
    if (0.8 * fade <= bayer(in.position.xy)) discard_fragment();
    float rise = d.from.z, drift = d.from.w, r = d.more.x, strength = d.more.z;
    float tone = 0.0;
    for (int j = 0; j < 4; j++) {
        float age = fract(d.more.y + float(j) * 0.25);
        float2 at = d.from.xy + float2(sin(float(j) * 2.1 + d.color.w) * 1.5 * r * age + drift * age, -age * rise);
        float puff = smoothstep(1.0, 0.1, length((p - at) / float2(1.0, 1.5)) / (r * (0.7 + 2.3 * age)));
        tone = max(tone, puff * smoothstep(0.0, 0.1, age) * pow(1.0 - age, 0.6) * strength);
    }
    float c = screenTurned(p, tone, d.more.w, turnOf(d.turn), u.scale);
    if (c <= 0.0) discard_fragment();
    return float4(d.color.rgb * c, c);
}

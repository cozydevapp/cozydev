#include "Engine.h"

// The sun, the moon and the stars, ported by reading solar-clawd's hooks/glsl/sky.ts. sky.ts mixes each of them
// over the sky with the aurora's light in it; the engine knows both exactly (Engine.h `beneath`), so a body's
// pixels are sky.ts's mix over them. Only the antialiased edges of a disc, a star or a line are partly covered,
// and the sun's glow is halftone dots, as sky.ts prints it. A halo, the moon's and the brightest stars', is light
// and fades by alpha as sky.ts's does (ruling R23): its own colour premultiplied at sky.ts's amount, which laid
// over whatever lies below is sky.ts's mix and hides nothing. A pixel nothing touches is transparent.
//
// Each quad is cut off at the horizon row by its box (DocScene+Sky.swift), so nothing is drawn under the sea.

// --- The sun, printed (sky.ts:280-310) ----------------------------------------------

struct SunDraw {
    SkyLook sky;
    AuroraLook aurora;
    float4 place;   // x, y in scene pixels, radius, the glow's pitch (whole pixels, as its screen is not turned)
    float4 disc;    // rgb: the disc's ink, lifted (yellow, orange as it sinks); w: strength
    float4 over;    // rgb: the off-register plate's ink (orange, pink as it sinks); w: its pitch, solar-clawd's
    float4 box;
};

vertex EngineOut scene_sun_vertex(uint vid [[vertex_id]], constant EngineUniforms &u [[buffer(0)]],
                                  constant SunDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// A disc with its glow of halftone dots that thin out, and the pink plate a little off register in dots of its
// own, as sky.ts mixes them over what lies beneath. The dots' edges are antialiased into it.
fragment float4 scene_sun_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                   constant SunDraw &d [[buffer(1)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    float2 at = d.place.xy;
    float radius = d.place.z, pitch = d.place.w, turnedPitch = d.over.w, strength = d.disc.w;
    float2 v = p - at;
    float dist = length(v);
    float reach = radius * 3.4;
    if (dist > reach) discard_fragment();
    float3 sky = skyTone(beneath(p, res, d.sky, d.aurora), d.sky);
    float touched = 0.0;
    if (dist > radius) {
        float density = 0.55 * exp(-(dist - radius) / (radius * 0.75)) * smoothstep(reach, reach * 0.6, dist);
        float f = screenDot(p, density, pitch, 0.0) * strength * 0.8;
        sky = mix(sky, d.disc.rgb, f);
        touched += f;
    }
    float cover = smoothstep(radius + 0.8, radius - 0.8, dist);
    if (cover > 0.0) {
        float starved = hashi(uint(int(p.x)) * 7919u + uint(int(p.y)) * 131u) % 61u == 0u ? 0.55 : 1.0;
        float f = cover * strength * starved;
        sky = mix(sky, d.disc.rgb, f);
        touched += f;
    }
    float2 o = v - radius * float2(0.09, 0.07);
    float plate = smoothstep(radius * 0.92 + 0.8, radius * 0.92 - 0.8, length(o));
    if (plate > 0.0) {
        float density = 0.25 + 0.45 * clamp((o.x + o.y) / (radius * 1.6) + 0.5, 0.0, 1.0);
        float f = plate * screenDot(p, density, turnedPitch, 75.0) * strength * 0.85;
        sky = mix(sky, d.over.rgb, f);
        touched += f;
    }
    if (touched <= 0.0) discard_fragment();
    return float4(sky, 1.0);
}

// --- The moon (sky.ts:238-276) ------------------------------------------------------

struct MoonDraw {
    SkyLook sky;
    AuroraLook aurora;
    float4 place;   // x, y in scene pixels, radius, strength
    float4 phase;   // x: the lit share; y: 1 while waxing
    float4 box;
};

// Its seas, in the disc's own units (y down): darker, a little blue.
static float seas(float2 q) {
    float s = 0.0;
    s = max(s, smoothstep(0.32, 0.18, length((q - float2(-0.32, -0.42)) * float2(1.0, 1.2))));  // Imbrium
    s = max(s, smoothstep(0.2, 0.1, length(q - float2(0.14, -0.36))));                            // Serenitatis
    s = max(s, smoothstep(0.24, 0.12, length((q - float2(0.3, -0.06)) * float2(1.0, 1.3))));     // Tranquillitatis
    s = max(s, smoothstep(0.13, 0.06, length(q - float2(0.64, -0.3))));                           // Crisium
    s = max(s, smoothstep(0.42, 0.2, length((q - float2(-0.58, 0.02)) * float2(1.4, 0.8))));     // Procellarum
    s = max(s, smoothstep(0.2, 0.08, length(q - float2(-0.16, 0.42))));                           // Nubium
    s = max(s, smoothstep(0.16, 0.07, length(q - float2(0.5, 0.16))));                            // Fecunditatis
    return s;
}

vertex EngineOut scene_moon_vertex(uint vid [[vertex_id]], constant EngineUniforms &u [[buffer(0)]],
                                   constant MoonDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// The disc is opaque, sky.ts's mix over what lies beneath, its rim antialiased by coverage. The halo around it is
// light: the moon's plain colour, toned, premultiplied at sky.ts's halo amount, so laid over whatever lies beneath
// (the stars too, which sky.ts draws before the moon) it is sky.ts's mix. On the rim the disc covers its share of
// the pixel and the halo shows in the rest, the disc laid over its halo.
fragment float4 scene_moon_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                    constant MoonDraw &d [[buffer(1)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    float radius = d.place.z, strength = d.place.w, illumination = d.phase.x;
    float2 v = p - d.place.xy;
    float r = length(v) / radius;
    if (r > 3.2) discard_fragment();
    float3 plain = float3(0.957, 0.937, 0.863);
    float halo = clamp(0.16 * exp(-max(0.0, r - 1.0) * 1.6) * illumination * strength, 0.0, 1.0);
    float4 light = float4(skyTone(plain, d.sky) * halo, halo);
    float soft = 1.5 / radius;
    float alpha = smoothstep(1.0, 1.0 - soft, r);
    if (alpha <= 0.0) {
        if (halo < 0.5 / 255.0) discard_fragment();
        return light;
    }
    // The halo lies under the disc too, so its edge meets light, not sky.
    float3 sky = mix(beneath(p, res, d.sky, d.aurora), plain, halo);
    float2 q = v / radius;
    float edge = sqrt(max(0.0, 1.0 - q.y * q.y));
    float terminator = edge * (1.0 - 2.0 * illumination);
    float side = d.phase.y > 0.5 ? q.x - terminator : -q.x - terminator;
    float lit = smoothstep(-soft, soft, side);
    // Seas, a speckle of craters, a bright Tycho and a darker limb.
    float speckle = noise(q.x * 23.0 + q.y * 7.0, 5) * noise(q.y * 19.0 - q.x * 5.0, 6);
    float3 surface = mix(plain, float3(0.69, 0.68, 0.66), seas(q) * 0.75);
    surface *= 0.92 + 0.12 * speckle;
    surface = mix(surface, float3(1.0), smoothstep(0.07, 0.0, length(q - float2(-0.1, 0.74))) * 0.5);
    surface *= 1.0 - 0.18 * pow(r, 4.0);
    float3 moon = mix(sky, mix(mix(sky, surface, 0.07), surface, lit), strength);
    return float4(skyTone(moon, d.sky) * alpha, alpha) + light * (1.0 - alpha);
}

// --- The stars (sky.ts:122-236) -----------------------------------------------------

struct StarsDraw {
    SkyLook sky;
    AuroraLook aurora;
    float4 look;    // strength, a fill star's size, the fill grid's cell, the lines' strength
    float4 more;    // the unit, a line's half width, how far into its minute the chart is, the horizon (scene pixels)
    float4 box;     // the fill pass: the sky above the horizon
};

// A catalogue star on the dome: where it is at the chart's minute and how far it goes in that minute, both in
// window heights from the top centre; its magnitude, B−V and catalogue index.
struct StarPoint {
    float2 at;
    float2 move;
    float4 look;
};

// A constellation's line between two dome points, each with its minute's move.
struct LinePoint {
    float2 a;
    float2 aMove;
    float2 b;
    float2 bMove;
};

// A star's pixels and their coverage are fixed by its shape and its strength, never by its twinkle, so a
// twinkle changes how bright a lit pixel is and never which pixels are lit or how much they cover.

// How much a star's light thins toward the horizon: sky.ts's smoothstep over shares of a window whose horizon
// is at 0.62, here over shares of the theme's horizon.
static inline float towardHorizon(float y, float horizon, float from, float to) {
    return 1.0 - smoothstep(from, to, y / horizon * 0.62);
}

vertex EngineOut scene_fill_stars_vertex(uint vid [[vertex_id]], constant EngineUniforms &u [[buffer(0)]],
                                         constant StarsDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// The faint fill (sky.ts:126-147): one star in some cells of a grid, kept away from the cell's edges. A fill
// star is a square of whole pixels (sky.ts's `disc` is 0 or 1), so each of its pixels is opaque.
fragment float4 scene_fill_stars_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                          constant StarsDraw &d [[buffer(1)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    float strength = d.look.x, size = d.look.y, cell = d.look.z, horizon = d.more.w;
    float2 c = floor(p / cell);
    uint n = uint(int(c.x)) * 7919u + uint(int(c.y)) * 104729u;
    if (rand(n) > 0.35) discard_fragment();
    float margin = size * 3.0 + 1.0;
    float2 at = c * cell + margin + float2(rand(n + 1u), rand(n + 2u)) * (cell - margin * 2.0);
    float2 v = abs(p - at);
    if (v.x > margin || v.y > margin || at.y >= horizon) discard_fragment();
    uint kind = hashi(n + 3u) % 20u;
    float3 tint = kind == 0u ? float3(1.0, 0.824, 0.659) : kind == 1u ? float3(0.722, 0.8, 1.0) : float3(1.0, 0.973, 0.925);
    float bright = kind < 3u ? 0.48 : 0.35 + float(hashi(n + 5u) % 5u) * 0.1;
    float a = strength * bright * towardHorizon(at.y, horizon, 0.45, 0.8);
    float disc = (v.x < size * 0.5 + 0.5 && v.y < size * 0.5 + 0.5) ? 1.0 : 0.0;
    float glint = kind < 3u && size > 1.0 && min(v.x, v.y) < 0.5 ? 0.35 * (1.0 - max(v.x, v.y) / (size * 2.0 + 1.0)) : 0.0;
    float amount = a * max(disc, glint);
    if (amount < 1.0 / 255.0) discard_fragment();
    float twinkle = 0.75 + 0.25 * sin(u.time * (1.5 + float(hashi(n + 4u) % 7u) * 0.4) + float(hashi(n + 6u) % 100u));
    float3 below = beneath(p, res, d.sky, d.aurora);
    return float4(skyTone(mix(below, tint, clamp(amount * twinkle, 0.0, 1.0)), d.sky), 1.0);
}

struct StarOut {
    float4 position [[position]];
    uint star [[flat]];
};

// The constellations' lines (sky.ts:217-236), dashed and faint: one quad a line over its box.
vertex StarOut scene_chart_lines_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                        constant EngineUniforms &u [[buffer(0)]],
                                        constant StarsDraw &d [[buffer(1)]],
                                        const device LinePoint *lines [[buffer(2)]]) {
    float2 res = u.size * u.scale;
    LinePoint l = lines[iid];
    float2 a = domeToPixel(l.a + l.aMove * d.more.z, res);
    float2 b = domeToPixel(l.b + l.bMove * d.more.z, res);
    float grow = d.more.y + 2.0;
    float4 box = float4(min(a, b) - grow, max(a, b) + grow);
    box.w = min(box.w, d.more.w);
    StarOut out;
    out.position = boxCorner(vid, box, u);
    out.star = iid;
    return out;
}

// The line's faintness is sky.ts's mix over what lies beneath; its width's edge is coverage.
fragment float4 scene_chart_lines_fragment(StarOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                           constant StarsDraw &d [[buffer(1)]],
                                           const device LinePoint *lines [[buffer(2)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    LinePoint l = lines[in.star];
    float2 a = domeToPixel(l.a + l.aMove * d.more.z, res);
    float2 b = domeToPixel(l.b + l.bMove * d.more.z, res);
    float unit = d.more.x;
    float dash = step(0.5, fract(length(p - a) / (0.5 * unit)));
    float faint = 0.15 * dash * d.look.w;
    float cover = clamp(0.5 - (segmentDistance(p, a, b) - d.more.y), 0.0, 1.0);
    if (cover * faint < 1.0 / 255.0) discard_fragment();
    float3 ink = mix(float3(0.0, 0.4706, 0.749), float3(1.0), 0.5);
    float3 color = skyTone(mix(beneath(p, res, d.sky, d.aurora), ink, faint), d.sky);
    return float4(color * cover, cover);
}

// The real stars (sky.ts:180-215): as bright as their magnitude, tinted by their colour index, the brightest
// with a halo. One quad a star over the reach of its halo.
static inline float starRadius(float size, float magnitude) {
    return size * (0.9 + max(0.0, 3.5 - magnitude) * 0.6);
}

vertex StarOut scene_catalogue_stars_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                            constant EngineUniforms &u [[buffer(0)]],
                                            constant StarsDraw &d [[buffer(1)]],
                                            const device StarPoint *stars [[buffer(2)]]) {
    float2 res = u.size * u.scale;
    StarPoint s = stars[iid];
    float2 at = domeToPixel(s.at + s.move * d.more.z, res);
    float reach = starRadius(d.look.y, s.look.x) * 4.0 + 1.0;
    float4 box = float4(at - reach, at + reach);
    box.w = min(box.w, d.more.w);
    StarOut out;
    out.position = boxCorner(vid, box, u);
    out.star = iid;
    return out;
}

// The disc is sky.ts's mix over what lies beneath at the star's strength, opaque where it covers a whole pixel
// and covering its edge pixels by `core`. The halo of the brightest is light: the star's own tint, toned,
// premultiplied at sky.ts's halo amount, showing too in the share of an edge pixel the disc leaves. It twinkles
// with the disc, as sky.ts's does (sky.ts:206-211), which changes how bright its pixels are and never which are
// drawn: a pixel is drawn where the halo shows at the twinkle's faintest, 0.7.
fragment float4 scene_catalogue_stars_fragment(StarOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                               constant StarsDraw &d [[buffer(1)]],
                                               const device StarPoint *stars [[buffer(2)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    float horizon = d.more.w;
    StarPoint s = stars[in.star];
    float2 at = domeToPixel(s.at + s.move * d.more.z, res);
    float magnitude = s.look.x, bv = s.look.y, i = s.look.z;
    float dist = length(p - at);
    float r = starRadius(d.look.y, magnitude);
    if (dist > r * 4.0 || at.y >= horizon) discard_fragment();
    float3 tint = bv < 0.2 ? float3(0.78, 0.86, 1.0) : bv > 1.2 ? float3(1.0, 0.8, 0.62) : float3(1.0, 0.97, 0.92);
    float bright = clamp((4.5 - magnitude) / 3.5, 0.3, 1.0);
    float a = d.look.x * bright * towardHorizon(at.y, horizon, 0.5, 0.85);
    float core = clamp(r - dist + 0.5, 0.0, 1.0);
    float twinkle = 0.85 + 0.15 * sin(u.time * (1.1 + fmod(i, 7.0) * 0.3) + i);
    float halo = magnitude < 2.0 ? a * 0.45 * exp(-dist / (r * 0.8)) : 0.0;
    float shown = clamp(halo * twinkle, 0.0, 1.0);
    float4 light = float4(skyTone(tint, d.sky) * shown, shown);
    if (core > 0.0 && a * core >= 1.0 / 255.0) {
        float3 color = skyTone(mix(beneath(p, res, d.sky, d.aurora), tint, clamp(a * twinkle, 0.0, 1.0)), d.sky);
        return float4(color * core, core) + light * (1.0 - core);
    }
    if (halo * 0.7 < 1.0 / 255.0) discard_fragment();
    return light;
}

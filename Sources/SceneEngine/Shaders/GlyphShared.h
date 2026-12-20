#pragma once
#include <metal_stdlib>
using namespace metal;

// What the glyph scene's shaders share across their files (Glyphs.metal, GlyphLight.metal, GlyphFree.metal,
// GlyphCloud.metal, GlyphGather.metal, GlyphTone.metal).

// The fade's weight toward the text at a point `x` (in points from the window's left edge): 0 where the fade begins
// and left of it, 1 where the scene's area does, `begins` and `width` the fade's start and width in points. The fade
// takes a cell by the weight at its left edge, and the glow lights a cell by the same weight, so nothing the fade has
// taken is lit; whatever else is drawn toward the text is weighed by it too.
static inline float glyphFadeWeight(float x, float begins, float width) {
    return clamp((x - begins) / width, 0.0, 1.0);
}

// A number's hash, and a share 0...1 from it: the fade's and a free mark's rule for which marks it keeps, and the
// fields' dither and sparks.
static inline uint glyphHash(uint x) {
    x ^= x >> 16u; x *= 0x7feb352du;
    x ^= x >> 15u; x *= 0x846ca68bu;
    x ^= x >> 16u;
    return x;
}

static inline float glyphRand(uint n) { return float(glyphHash(n) >> 8u) / 16777216.0; }

// A colour `c` (as the inks hold it) with the glow's light added in linear light: most where it is drawn bright, a
// little on the dark, and with haze the same on everything. The lit pass lights a cell's ink and ground by it, and a
// free mark its ink.
static inline float3 glyphLitColour(float3 c, float3 light, float haze) {
    float3 d = pow(c, 2.2);
    return pow(d + light * ((1.0 - haze) * (0.12 + 14.0 * d) + haze), 1.0 / 2.2);
}

// One free draw's frame (GlyphFreeFrame in GlyphScene.swift): where the canvas lies, the fade, the grid the glow is
// held in, and the glow's look. The free marks, the grains and the clouds read it.
struct GlyphFreeDraw {
    float4 place;  // x: the canvas's right edge in target pixels, y: its top in target pixels, z: target pixels a
                   // point, w: points a cell down
    float4 span;   // x: the canvas's right edge in points from the window's left, y: where the fade begins, z: its
                   // width, w: the canvas's top in points from the window's top
    float4 target; // x, y: the target's size in pixels; z, w: column 0's left edge and row 0's top in points
    float4 look;   // x: the near reach's gain, y: the wide one's, z: the haze, w: points a cell across
    uint4 salt;    // x: the layer's stack index × 0x9E3779B1, which a mark's number is mixed with; y: 1 for a draw
                   // that stands before the written this frame, which the written then hides (R8)
};

// Whether the free marks', the grains' and the clouds' fragments take the gather's `body` and let the written hide
// light that stands before it: set when their pipelines are made, true only in a theme with a cloud in characters, so
// a theme without one compiles none of it and reads no texture.
constant bool glyphHides [[function_constant(9)]];

// Whether a cell can stand after the toned image (GlyphTraits.cellsOverTone: the theme is drawn in tone and an entry
// that writes cells stands after its first tone entry), set with the cells' and the marks' function constants when
// their pipelines are made: the cells' fragments then write the word their pipeline's blend makes before or after
// (R8), so a theme without tone, or whose cells all stand before it, compiles none of it and has no such attachment.
constant bool glyphTones [[function_constant(10)]];

// How much of a draw's light the written hides at the fragment at `position` (target pixels, as [[position]] gives
// it), 0 for a draw that does not stand before the written (`d.salt.y` 0). `body` is the gather's, one texel a cell
// of the grid drawn, its alpha 1 where a point won. In a cell a point won all of it is hidden; outside, what is left
// rises with the distance d to the nearest cell that won, in cells along each axis, as smoothstep(0, 0.5, d), so
// nothing is left at that cell's edge and all of it half a cell out. The four texels around the place hold every
// cell within half a cell of it, and the one it lies in.
static inline float glyphHiddenShare(float2 position, constant GlyphFreeDraw &d,
                                     texture2d<float, access::read> body) {
    if (d.salt.y == 0u) return 0.0;
    // The place in points from the window's top-left, and in cells of the grid.
    float2 g = (position / d.place.z - d.target.zw) / float2(d.look.w, d.place.w);
    int2 base = int2(floor(g - 0.5));
    int2 size = int2(body.get_width(), body.get_height());
    float nearest = 1.0;
    for (int j = 0; j < 2; j++) {
        for (int i = 0; i < 2; i++) {
            int2 cell = base + int2(i, j);
            if (any(cell < 0) || any(cell >= size)) continue;
            if (body.read(uint2(cell)).a < 0.5) continue;
            float2 lo = float2(cell);
            float2 out = max(max(lo - g, g - (lo + 1.0)), 0.0);
            nearest = min(nearest, length(out));
        }
    }
    return 1.0 - smoothstep(0.0, 0.5, nearest);
}

// The glow's emit pass (GlyphLight.metal, and a cloud's shining points in GlyphCloud.metal): what one emitter's draw
// gives each reach, and its one or two attachments.

// One emitter layer's draw: x its emitting puts' strength, y their reach (0 near, 1 wide), z the reach the pass's one
// attachment holds, when the glow has one reach; w, for a grain's or a cloud's point's draw, the weight of what it
// lays into a texel, 9 pt² over the texel's area.
struct GlyphEmitDraw {
    float4 put;
};

// What an emitter gives each reach, in linear light.
struct GlyphEmitted {
    float3 near;
    float3 wide;
};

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

// A hash as a share 0..<1, as GlyphFields.unit gives it.
static inline float glyphUnit(uint h) { return float(h >> 8u) / 16777216.0; }

// A free particles field's numbers for one frame (GlyphFields.GrainUniforms), from which each grain's place is worked
// out by its number alone: the grains' draw in the marks' pass and their quads in the glow's emit pass.
struct GlyphGrainField {
    float4 area;   // x, y: the area's left column and top row in grid cells; z, w: its width and height in units
    float4 motion; // x, y: the velocity in units a second, the world's speed in it; z: the spread, the same; w: life, s
    float4 time;   // x: the tick's seconds into its cycle of lives; y: seconds between two places of a tail; z, w: the
                   // fade's in and out shares
    float4 look;   // x: the sway's amount in units, 0 for none; y: its period, s; z: a grain's size, pt; w: its spread
    float4 turn;   // x: a lens's angle in radians; y: 1 when it turns along its path; z, w: the grid's columns and rows
    uint4 count;   // x: the tick's whole lives folded to 32 bits; y: the grains; z: the places of a tail; w: every how
                   // many grains one is drawn
    uint4 mark;    // x: mark, add and weight as a free mark's high word; y: ink; z: the seed; w: the fade's salt
    float4 unit;   // x, y: grid cells a unit (3 of the theme's points), across and down
};

// One grain at one place of its tail: where it is in grid cells, its velocity in units a second (its sway's in it),
// how much it shows 0...1, and its own hash.
struct GlyphGrainAt {
    float2 at;
    float2 u;
    float shown;
    uint own;
};

// Within the span, never at its far edge.
static inline float glyphWrap(float x, float span) {
    float r = fmod(x, span);
    if (r < 0.0) r += span;
    return min(r, span * 0.99999994);
}

// Grain `grain` at place `k` of its tail, by GlyphFields.walk's arithmetic: its number gives it a phase in its life and
// each life (its generation) a birth place, a velocity within the spread and a phase of its sway. The tick's seconds
// come as `phase` and `cycle`, so its age and generation are worked out from numbers no larger than a life: the
// generation is the cycle and the carry of the phase plus its own share of a life, which is -1, 0 or 1.
static inline GlyphGrainAt glyphGrainAt(constant GlyphGrainField &f, uint grain, uint k) {
    GlyphGrainAt out;
    uint own = glyphHash(grain ^ f.mark.z);
    float life = f.motion.w;
    float t = f.time.x - float(f.count.z - 1u - k) * f.time.y + glyphUnit(own) * life;
    float carry = clamp(floor(t / life), -1.0, 1.0);
    float age = clamp(t - carry * life, 0.0, life);
    uint born = glyphHash(own ^ glyphHash(f.count.x + uint(int(carry))));
    float2 u = f.motion.xy + f.motion.z * (2.0 * float2(glyphUnit(glyphHash(born + 2u)), glyphUnit(glyphHash(born + 3u))) - 1.0);
    float2 p = float2(glyphUnit(born) * f.area.z, glyphUnit(glyphHash(born + 1u)) * f.area.w) + u * age;
    if (f.look.x > 0.0) {
        float speed = length(u);
        float2 side = speed > 1e-9 ? float2(-u.y, u.x) / speed : float2(1.0, 0.0);
        float w = 2.0 * M_PI_F / f.look.y, phase = 2.0 * M_PI_F * glyphUnit(glyphHash(born + 4u));
        p += side * (f.look.x * sin(w * age + phase));
        u += side * (f.look.x * w * cos(w * age + phase));
    }
    float lived = age / life;
    float faded = (f.time.z > 0.0 ? min(1.0, lived / f.time.z) : 1.0) * (f.time.w > 0.0 ? min(1.0, (1.0 - lived) / f.time.w) : 1.0);
    // Walked in units over the area, and back in cells.
    out.at = f.area.xy + float2(glyphWrap(p.x, f.area.z), glyphWrap(p.y, f.area.w)) * f.unit.xy;
    out.u = u;
    out.shown = clamp(faded, 0.0, 1.0) * float(k + 1u) / float(f.count.z);
    out.own = own;
    return out;
}

// --- A cloud's points (GlyphCloud.metal draws them as dots and feeds the glow from them; GlyphGather.metal gathers
// them into the cells): each sees a point through `glyphCloudSee`, so all three see it in the same place and light.

// The uniforms of one cloud, eleven rows as GlyphCloudView in GlyphClouds.swift lays them out.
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
    float4 look;    // x: `lit`; y: `emitters`; z: what a drawn point's light is multiplied by (R24), set by the draw;
                    // w: 1 for a cloud in tone, whose points' ink is eleven bits (R9), 0 for any other
    float4 tilt;    // x, y: the tilt's cosine and sine; z: the pivot's y; (1, 0, 0, 0) without a tilt
};

// A point's 12 bytes as GlyphCloudPoint (CozyCore) packs them: word 0 x | y << 16, word 1 z | light << 16 | size << 24
// (eighths of a point), word 2 ink 12 | flat 1 | material 5 | normal 14. In a cloud in tone the ink's highest bit,
// bit 11, is the surface's sixth (R9) and the ink is eleven bits. Three words, not a uint3, which strides 16.
struct GlyphCloudPoint {
    uint w0, w1, w2;
};

// The unit direction a 14-bit octahedral code names, as GlyphCloudPoint.direction(of:) decodes it.
static inline float3 glyphCloudNormal(uint code) {
    float2 f = float2(float(code & 127u), float((code >> 7u) & 127u)) / 127.0 * 2.0 - 1.0;
    float z = 1.0 - abs(f.x) - abs(f.y);
    if (z < 0.0) f = (1.0 - abs(f.yx)) * float2(f.x < 0.0 ? -1.0 : 1.0, f.y < 0.0 ? -1.0 : 1.0);
    return normalize(float3(f, z));
}

// A direction of the cloud, a point's normal, as its pose turns it (R2): tilted about the x axis, then turned about the
// vertical one, as `glyphCloudSee` moves a point about the pivot.
static inline float3 glyphCloudPosed(float3 n, constant GlyphCloudView &c) {
    // A cloud without a tilt skips the tilt's sums: they give the normal back in exact arithmetic, but the fast maths
    // the shaders are built with may round them otherwise, and a theme without a tilt is drawn to the bit as before.
    if (c.tilt.x != 1.0 || c.tilt.y != 0.0)
        n.yz = float2(n.y * c.tilt.x - n.z * c.tilt.y, n.y * c.tilt.y + n.z * c.tilt.x);
    n.xz = float2(c.turn.x * n.x - c.turn.y * n.z, c.turn.y * n.x + c.turn.x * n.z);
    return n;
}

// A point as its cloud's view sees it: where it lands, and the light it keeps before the fade.
struct GlyphCloudSeen {
    // In points from the window's top-left.
    float2 at;
    // From the eye, and how far along the view.
    float3 v;
    float depth;
    // The fog over its distance times its fading out near the eye.
    float fog;
    // Its own light times `fog`, `back` and, for a point with a normal that does not shine, the cloud's light.
    float light;
    uint ink;
    // Its size in points, before the window's pixels.
    float size;
    // Whether it is one of the cloud's first `emitters`.
    bool shines;
};

// Point `number` of its cloud seen through the cloud's view: false when it is not drawn, behind the eye, nearer than a
// sixteenth of `sizeAt` or outside the canvas. The marks' pass, the glow's emit pass and the gather all see a point
// through it, so the glow stands where its point is drawn and a cell takes the point a dot of it would be.
static inline bool glyphCloudSee(GlyphCloudPoint point, uint number, constant GlyphCloudView &c,
                                 constant GlyphFreeDraw &d, thread GlyphCloudSeen &s) {
    uint w0 = point.w0, w1 = point.w1, w2 = point.w2;
    float3 p = float3(float(as_type<int>(w0 << 16u) >> 16), float(as_type<int>(w0) >> 16),
                      float(as_type<int>(w1 << 16u) >> 16)) * c.canvas.z;
    // The pose about the pivot (R2): first the tilt about the x axis, a positive one lifting a point that stands
    // between the pivot and a camera looking along +z; then the turn about the vertical axis, counter-clockwise seen
    // from above (+x toward +z). Its normal is posed with it below, the light's direction is not.
    float2 off = p.xz - c.turn.zw;
    // A cloud without a tilt skips its sums (as `glyphCloudPosed` does), so the turn is today's to the bit; the
    // branch is the same for every point of a draw.
    if (c.tilt.x != 1.0 || c.tilt.y != 0.0) {
        float rise = p.y - c.tilt.z;
        float2 tilted = float2(rise * c.tilt.x - off.y * c.tilt.y, rise * c.tilt.y + off.y * c.tilt.x);
        p.y = c.tilt.z + tilted.x;
        off.y = tilted.y;
    }
    p.xz = c.turn.zw + float2(c.turn.x * off.x - c.turn.y * off.y, c.turn.y * off.x + c.turn.x * off.y);

    // Seen from the eye: behind it, or nearer than a sixteenth of `sizeAt`, it is not drawn.
    float3 v = p - c.eye.xyz;
    float depth = dot(v, c.forward.xyz), sizeAt = c.lens.w;
    if (!(depth > sizeAt / 16.0)) return false;
    // Where it lands, in points from the canvas's top-left; outside the canvas it is not drawn.
    float2 seen = c.lens.yz + float2(dot(v, c.right.xyz), -dot(v, c.up.xyz)) / depth * c.lens.x;
    if (!(all(seen >= 0.0) && all(seen <= c.canvas.xy))) return false;
    // In points from the window's top-left: the canvas's right edge is the window's.
    s.at = float2(d.span.x - c.canvas.x + seen.x, d.span.w + seen.y);
    s.v = v;
    s.depth = depth;
    s.shines = float(number) < c.look.y;

    // Its light: its own, the fog over its distance, fading out between an eighth and a sixteenth of `sizeAt`.
    s.fog = exp(-max(length(v) - c.fog.x, 0.0) / c.fog.y) * smoothstep(sizeAt / 16.0, sizeAt / 8.0, depth);
    float light = float((w1 >> 16u) & 0xffu) / 255.0 * s.fog;
    if (((w2 >> 12u) & 1u) == 0u) {
        // A point with a normal keeps `back` of its light as it turns from the eye, shining or not; one that does not
        // shine takes the cloud's light on it.
        float3 n = glyphCloudPosed(glyphCloudNormal(w2 >> 18u), c);
        light *= mix(c.fog.w, 1.0, smoothstep(-0.25, 0.35, -dot(n, normalize(v))));
        if (!s.shines && c.light.w > 0.5) light *= c.fog.z + (1.0 - c.fog.z) * max(dot(n, c.light.xyz), 0.0);
    }
    s.light = light;
    s.ink = w2 & (c.look.w > 0.5 ? 0x7ffu : 0xfffu);
    s.size = float(w1 >> 24u) / 8.0 * min(sizeAt / depth, 4.0);
    return true;
}

// --- Tone (GlyphTone.metal draws it; GlyphGather.metal gathers a cloud in tone into it).

// One surface as GlyphTones.record lays it out, every number bounded there.
struct GlyphToneSurface {
    uint4 head;     // x: the inks of its ramp, 2...8, or 0 for a surface that is not drawn; y: its threshold, 0 Bayer
                    // and 1 blue; z: the reach it emits to, 0 none, 1 near, 2 wide; w: 1 when it has a `lit` ramp
    float4 look;    // x: dither 0...1; y: grain in the theme's points, 0.5...2; z: takes 0...4; w: its emit strength
    uint4 ramp[2];  // its ramp's inks, each one of the theme's
    uint4 lit[2];   // its `lit` ramp's inks, as many as the ramp's
    float4 gloss;   // x: its gloss's strength 0...4, 0 for none; y: its tightness 1...64
};

// A cloud in tone's draw, the gather's (GlyphToneGather.Draw) and its front's glow's alike: `gather` x the surfaces the
// buffer holds; y the reach a point's depth is counted over; z the front's lift times its strength. `points` x how many
// of the cloud's points are drawn; y the first of its front; z a bit for each of the first 32 surfaces that can be
// drawn and w for each of surfaces 32–63, surface 32 at bit 0. `look` x what the points' light is multiplied by; y what
// their surfaces' gloss is.
struct GlyphToneGatherDraw {
    float4 gather;
    uint4 points;
    float4 look;
};

// A point's surface, 0–63: its low five bits are bits 13–17 of its third word and its sixth bit 11, the ink's highest,
// which a point in tone does not set otherwise (R9).
static inline uint glyphTonePointSurface(GlyphCloudPoint point) {
    return ((point.w2 >> 13u) & 31u) | (((point.w2 >> 11u) & 1u) << 5u);
}

// Whether point `number` of a cloud in tone is drawn, in a surface the theme has and can draw.
static inline bool glyphTonePointHeld(uint surface, uint number, constant GlyphToneGatherDraw &g) {
    uint drawn = surface < 32u ? g.points.z : g.points.w;
    return number < g.points.x && surface < uint(g.gather.x) && ((drawn >> (surface & 31u)) & 1u) != 0u;
}

// A seen point's tone (R10): its light times the draw's `light`, plus its surface's gloss times the draw's `gloss`,
// `strength × max(dot(n, h), 0)^tightness` with h the half vector of the cloud's light and the direction to the eye
// (only for a point with a normal, in a cloud with a light; its normal posed as `glyphCloudSee` poses it), plus the
// front's lift for a point of the front, held to 0...1.
static inline float glyphTonePointTone(GlyphCloudPoint point, uint surface, uint number, thread const GlyphCloudSeen &s,
                                       constant GlyphCloudView &c, constant GlyphToneGatherDraw &g,
                                       constant GlyphToneSurface *surfaces) {
    float tone = s.light * g.look.x;
    float strength = surfaces[surface].gloss.x * g.look.y;
    if (strength > 0.0 && ((point.w2 >> 12u) & 1u) == 0u && c.light.w > 0.5) {
        float3 n = glyphCloudPosed(glyphCloudNormal(point.w2 >> 18u), c);
        float3 h = normalize(c.light.xyz - normalize(s.v));
        tone += strength * pow(max(dot(n, h), 0.0), surfaces[surface].gloss.y);
    }
    if (number >= g.points.y) tone += g.gather.z;
    return clamp(tone, 0.0, 1.0);
}

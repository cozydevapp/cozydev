#include "Engine.h"

// The sea and the lantern's beam, ported by reading solar-clawd's hooks/themes/fyr/glsl/sea.ts. Both are drawn
// every tick over a good part of a full-screen window, so they are built to cost little a pixel:
// - each pass covers only its box: the sea the rows from the horizon down to where its fade ends, right of where
//   its fade toward the middle starts; a light the box round its wedge and its flash;
// - what is the same along a row of the sea is worked out once a frame on the CPU into one float4 a row;
// - the clock's phases are wrapped on the CPU, every 1 / length is a multiply, and the halftone's turn is a
//   matrix in the params;
// - a pixel the sea's fade leaves out is dropped before anything else is worked out.
// The sea's two fades, toward the middle and down into the sky, are by alpha (ruling R38, extending R23): the water
// premultiplied at sea.ts's cover, so laid over the sky it is sea.ts's mix and reads as water to its end, not as a
// mesh. The halftone dots are mixed into the water. The beam's falloff and its flash are light, and fade by alpha
// as sea.ts's do (ruling R23).

// --- The sea (sea.ts:35-95) ------------------------------------------------------

struct SeaDraw {
    SkyLook sky;     // the gradient the water mixes over, and k
    float4 box;      // x0, y0, x1, y1 in scene pixels
    float4 look;     // x: the horizon's row (scene pixels), y: the unit, z: the ripples' and the glint's pitch, whole
                     // pixels as their screens are not turned, w: the swell
    float4 water;    // rgb: the water's ink, toned and darkened by night; w: the layer's width in scene pixels
    float4 freq;     // 1 / (2.5u), 1 / (0.7u), 1 / (2.9u), 1 / (0.6u)
    float4 phases;   // the swell's 1.6 t, the dashes' 0.7 t and 0.3 t, the glint's 1.3 t, each wrapped by 2π
    float4 glint;    // x: the sun's or the moon's x, y: how strongly it glitters (0 when neither), z: the first
                     // layer row of the row buffer, w: how many rows it holds
    float4 glintInk; // rgb: gold under the sun, cream under the moon; w: the lantern's turned screen's pitch
    float4 lights;   // the x of up to four lit places
    float4 lightOn;  // 1 for each of them that is there, 0 for the rest
    float4 glow;     // rgb: the lantern's light; w: how strongly it lies on the water (0 while it is off)
    float4 turn;     // the lantern's glitter screen at 15°, as a 2 × 2 matrix
    float4 rain;     // the rain that rings it. x: the amount (0 for none or snow), y: the time, z: the text's right
                     // edge, far to the left when it has none, w: the night's share of the strength
};

// One a layer row: x: how far the swell heaves the row, y: the fade down into the sky, z: 1 / the width of the
// sun's or the moon's glitter column, w: 1 / the width of a light's.
struct SeaRow {
    float4 v;
};

vertex EngineOut scene_sea_vertex(uint vid [[vertex_id]], constant EngineUniforms &u [[buffer(0)]],
                                  constant SeaDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// The rings where the rain meets the sea, the engine's own. The strip is cut in cells, counted from the left edge
// and from the horizon, and time in slots a ring's life long, each cell's from its own start. A cell holds at most
// one ring a slot, and it is twice as wide and as high as the largest ring with its line (half 6.6 + 1 across and
// 2.2 + 1 down, on the coarse grid's two points a pixel), so a pixel is only reached by the rings of the four
// cells nearest it.
constant float2 RING_CELL = float2(16.0, 8.0);
constant float RING_LIFE = 0.5;
constant float3 RING_INK = float3(214.0, 228.0, 255.0) / 255.0;
// How far right of the text's edge the rings thin out: RainEdge.fade (RainEdge.swift).
constant float RING_EDGE_FADE = 56.0;

// One cell's ring at a pixel: 0, or its alpha here. A number of the cell and its slot says whether a drop lands
// in it, at `chance`, and where; a second, against the text's edge at the leftmost the ring will reach, whether
// the whole ring is drawn, as a streak is: one that would cross the edge never is. It is born a point, the one pixel its middle is in, until its half width passes 1.2; then
// an oval line a point wide, a third as high as it is wide, growing from 0.6 to 3.6 at the horizon and 6.6 at the
// strip's bottom, and fading from 0.6 of the night's strength to nothing. The work is the same at every pixel:
// one cell, one slot, five numbers at most.
static inline float ringAt(float2 p, float2 cell, float level, float depth, float chance, float time, float edge,
                           float strength, float scale) {
    if (cell.y < 0.0) return 0.0;
    uint n = hashi(uint(int(cell.x)) * 4099u + uint(int(cell.y)) * 7919u + 71u);
    float turns = time / RING_LIFE + float(n >> 8u) / 16777216.0;
    float slot = floor(turns);
    uint turn = hashi(n + uint(slot) * 0x9E3779B1u);
    if (float(turn >> 8u) / 16777216.0 >= chance) return 0.0;
    float2 middle = float2(cell.x + rand(turn + 1u), cell.y + rand(turn + 2u)) * RING_CELL;
    float widest = 3.6 + 3.0 * clamp(middle.y / depth, 0.0, 1.0);
    if (!keptAt(middle.x - widest - 0.5 * scale, edge, RING_EDGE_FADE, turn + 3u)) return 0.0;
    float age = turns - slot;
    float2 axes = (0.6 + (widest - 0.6) * age) * float2(1.0, 1.0 / 3.0);
    float2 v = p - float2(middle.x, middle.y + level);
    float alpha = 0.6 * strength * (1.0 - age);
    if (axes.x < 1.2) return all(abs(v) < 0.5 * scale) ? alpha : 0.0;
    // How far the pixel is from the oval, to the first order: its level there over its slope.
    float2 q = v / axes;
    float r = length(q);
    float off = abs(r - 1.0) * r / max(length(q / axes), 1e-6);
    return off < 0.5 * scale ? alpha : 0.0;
}

// Halftone ripples on rows that crowd together toward the horizon, heaving and their dashes lengthening as the
// wind rises from 4 m/s; the low sun or the moon glittering in a broken column under it, and the lantern's light
// under each lit place. The water is sea.ts's mix over the sky below the horizon, which the engine knows. In rain
// the rings lie on it right of the text, 60 a second for each 960 points of width at the amount 1, spread over
// the strip's depth, 0.08 of the height; they are mixed into the water, so they fade with its cover.
fragment float4 scene_sea_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                   constant SeaDraw &d [[buffer(1)]], constant SeaRow *rows [[buffer(2)]]) {
    int index = int(in.position.y) - int(d.glint.z);
    if (index < 0 || index >= int(d.glint.w)) discard_fragment();
    float4 row = rows[index].v;
    float2 p = in.position.xy * u.scale;
    // The fade toward the middle and down into the sky, first: a pixel it leaves out costs nothing more.
    float x = p.x / d.water.w;
    float t = clamp((x - 0.62) / 0.16, 0.0, 1.0);
    float cover = t * t * (3.0 - 2.0 * t) * row.y;
    if (cover < 0.5 / 255.0) discard_fragment();

    float level = d.look.x, unit = d.look.y, dots = d.look.z, swell = d.look.w;
    float2 res = u.size * u.scale;
    float3 sky = skyAt(p, res, d.sky);
    float3 water = mix(sky * 0.8, d.water.rgb, 0.45);
    float heave = row.x * sin(p.x * d.freq.x - d.phases.x);
    float rowAt = sqrt(max(0.0, (p.y + heave - level + 1.0) / (0.05 * unit)));
    float onRow = smoothstep(0.2, 0.0, abs(fract(rowAt) - 0.5));
    float n = floor(rowAt);
    float dash = smoothstep(0.35 - 0.3 * swell, 0.9,
                            sin(p.x * d.freq.y + n * 2.3 + d.phases.y) * sin(p.x * d.freq.z - n * 1.1 + d.phases.z));
    const float2x2 unturned = float2x2(float2(1.0, 0.0), float2(0.0, 1.0));
    water = mix(water, mix(water, sky * 1.25 + 0.05, 0.6), screenTurned(p, onRow * dash * 0.8, dots, unturned, u.scale));
    // The sun or the moon (its strength already 0 when neither glitters).
    float column = exp(-abs(p.x - d.glint.x) * row.z);
    float glint = column * onRow * smoothstep(0.2, 0.7, sin(p.x * d.freq.w + n * 1.7 - d.phases.w));
    water = mix(water, d.glintInk.rgb, screenTurned(p, glint, dots, unturned, u.scale) * d.glint.y);
    // The lit places, their columns one over another, with no branch for the ones that are not there.
    float4 off = abs(p.x - d.lights) * row.w;
    float4 columns = exp(-off) * d.lightOn;
    float lit = max(max(columns.x, columns.y), max(columns.z, columns.w));
    water = mix(water, d.glow.rgb, screenTurned(p, lit * onRow * d.glow.w, d.glintInk.w, turnOf(d.turn), u.scale) * 0.9);
    if (d.rain.x > 0.0 && p.x - 0.5 * u.scale >= d.rain.z) {
        float depth = 0.08 * res.y;
        float chance = d.rain.x * 60.0 * RING_LIFE * RING_CELL.x * RING_CELL.y / (960.0 * depth);
        // The cell the pixel is in and the nearer one each way.
        float2 first = floor(float2(p.x, p.y - level) / RING_CELL - 0.5);
        float ring = 0.0;
        for (int i = 0; i < 4; i++) {
            float2 cell = first + float2(float(i & 1), float(i >> 1));
            ring = max(ring, ringAt(p, cell, level, depth, chance, d.rain.y, d.rain.z, d.rain.w, u.scale));
        }
        water = mix(water, RING_INK, ring);
    }
    return float4(water * cover, cover);
}

// --- The beam (sea.ts:97-119, 139-153) -----------------------------------------------

// One beam: the calm one or the hurried one, which sweeps twice as fast and replaces it once urgent.
struct BeamLight {
    float4 place;   // x, y: the lantern in scene pixels; z: cos of the turn, w: sin of it
    float4 look;    // x: strength, y: its share of the mix (each fades into the other over 2 s)
};

struct BeamDraw {
    float4 light;   // rgb: the light's colour; w: the lighthouse unit s
    float4 more;    // x: how far the beam reaches when it points straight across (0.45 of the height), y: the
                    // horizon's row, under which no beam is seen (scene pixels), z: how many lights there are,
                    // w: how much of the light the lamp holds (0 with no lamp)
    BeamLight lights[2];
    float4 box;     // x0, y0, x1, y1 in scene pixels: round every light's wedge and flash, and the lamp
    float4 lamp;    // x0, y0, x1, y1 in scene pixels: the lantern's glass, filled while the light is on
};

vertex EngineOut scene_beam_vertex(uint vid [[vertex_id]], constant EngineUniforms &u [[buffer(0)]],
                                   constant BeamDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// How much of a light's colour sea.ts mixes in at p: the beam behind the tower, reaching out left or right as long
// as it points across, then the flash as it comes round toward you, one over the other.
static inline float beamAt(float2 p, constant BeamLight &l, constant BeamDraw &d) {
    float2 v = p - l.place.xy;
    float s = d.light.w, strength = l.look.x;
    float across = l.place.z, toward = max(0.0, l.place.w);
    float wedge = 0.0;
    float2 dir = normalize(float2(across >= 0.0 ? 1.0 : -1.0, -0.05));
    float along = dot(v, dir);
    float reach = d.more.x * abs(across);
    if (along > 0.0 && along < reach && p.y < d.more.y) {
        float off = abs(dot(v, float2(-dir.y, dir.x)));
        float spread = along * 0.105 + 0.15 * s;
        wedge = clamp(pow(1.0 - along / reach, 1.5) * smoothstep(spread, spread * 0.35, off) * 0.5 * strength, 0.0, 1.0);
    }
    float glow = exp(-length(v) / (s * (0.5 + 1.4 * toward * toward)));
    float flash = clamp(glow * (0.35 + 0.55 * toward) * (0.6 + 0.4 * strength), 0.0, 1.0);
    return (1.0 - (1.0 - wedge) * (1.0 - flash)) * l.look.y;
}

// The beams mixed as sea.ts mixes the calm one and the hurried one (each its share of the mix), and over them the
// lamp, the glass full of the light whichever way they point, its edges antialiased over a layer pixel. It is
// light, and fades by alpha as sea.ts's does: the light's own colour premultiplied at the amount, so laid over
// whatever lies beneath it is sea.ts's mix over that.
fragment float4 scene_beam_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                    constant BeamDraw &d [[buffer(1)]]) {
    float2 p = in.position.xy * u.scale;
    float amount = beamAt(p, d.lights[0], d);
    if (d.more.z > 1.5) amount += beamAt(p, d.lights[1], d);
    amount = clamp(amount, 0.0, 1.0);
    float2 inside = clamp(min(p - d.lamp.xy, d.lamp.zw - p) / u.scale + 0.5, 0.0, 1.0);
    amount = 1.0 - (1.0 - amount) * (1.0 - inside.x * inside.y * d.more.w);
    if (amount < 0.5 / 255.0) discard_fragment();
    return float4(d.light.rgb * amount, amount);
}

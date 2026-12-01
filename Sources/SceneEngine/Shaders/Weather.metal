#include "Engine.h"

// The clouds, the rain, the snow and the lightning, ported by reading solar-clawd's hooks/glsl/clouds.ts. Where
// a cloud stands, how large it is and what it is (its slot's lap, seed, kind and puffs) is worked out on the CPU
// once a frame in `Double` (DocScene+Weather.swift), and each cloud is drawn as its own quad over the box its
// puffs can reach, so a pixel only works out the cloud over it. Its x moves unstepped, a float, while
// the screen stays fixed to the window, as solar-clawd's does: the dots stay put and the cloud's coverage slides
// under them.
//
// clouds.ts mixes a cloud's pale body over the sky, then its two plates of halftone dots. Here the body fades by
// alpha, as light does (ruling R38, extending R23): its colour premultiplied at clouds.ts's amount, so laid over the
// sky it is clouds.ts's mix, it reads as cloud and not as a mesh, and whatever lies behind it (a star, the tower)
// shows through it. The dots are inked in clouds.ts's colour over the engine's sky with the body mixed in
// (`beneath`), each dot's edge antialiased by its coverage, so the whole is clouds.ts's colour pixel by pixel
// (`cloudsAreTheMix`). The rain and the snow are the engine's own, not solar-clawd's: the rain thin streaks and the
// snow soft round flakes, each at three depths, fading by alpha as the clouds' bodies do. The lightning is light,
// and fades by alpha (ruling R23).

// --- Clouds (clouds.ts:6-140) ---------------------------------------------------------

struct CloudsDraw {
    SkyLook sky;
    AuroraLook aurora;   // the aurora's light beneath, which the clouds take their colour over
    float4 look;         // x: the dots' pitch, y: opacity, z: day, w: golden
    float4 topInk;       // rgb: the lit tops' plate; w: how strongly the plates are inked
    float4 underInk;     // rgb: the undersides' plate; w: the unit
    float4 grey;         // the toned grey-blue of a cloud by night
    float4 white;        // the toned white of a cloud by day
    float4 shade;        // the toned pink of a low sun's underside
    float4 gold;         // the toned gold of a golden cloud
    float4 turns[3];     // the screens at 75°, 15° and 45° as 2 × 2 matrices
    float4 box;          // x0, y0, x1, y1 in scene pixels
    float4 more;         // x: a cloud's base size, y: how many clouds are drawn
    float4 saucer;       // a saucer's rock (1.3 t) and bob (1.7 t), each wrapped by 2π, and which of its lights is lit
};

// One cloud, placed on the CPU.
struct CloudSlot {
    float4 at;       // x, y of its origin in scene pixels, its size, its kind (0 cumulus, 1–4 a shape, 5 golden, 6 a saucer)
    float4 radii;    // a cumulus's first four puffs
    float4 more;     // its fifth and sixth puffs, the top of its puffs (minY) and its flat bottom
    uint4 ids;       // its seed, its number of puffs and its slot
    float4 box;      // x0, y0, x1, y1 in scene pixels: every pixel it can touch, its quad
};

// The rare shapes, a row a uint, the first cell in the lowest bit (hooks/sky.ts RARE_SHAPES).
constant uint CLOUD_SHAPES[4][6] = {
    { 0x7Eu, 0x5Au, 0xFFu, 0x7Eu, 0x5Au, 0x00u },                     // clawd
    { 0x36u, 0x7Fu, 0x7Fu, 0x3Eu, 0x1Cu, 0x08u },                     // heart
    { 0x2800u, 0x207Eu, 0x31FFu, 0x1FFFu, 0x07FEu, 0x0000u },         // whale
    { 0x0Au, 0x0Au, 0x0Fu, 0x7Fu, 0xFEu, 0x44u },                     // rabbit
};

struct CloudOut {
    float4 position [[position]];
    uint slot [[flat]];
};

// A quad a cloud, over its box.
vertex CloudOut scene_clouds_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                    constant EngineUniforms &u [[buffer(0)]], constant CloudSlot *slots [[buffer(2)]]) {
    CloudOut out;
    out.position = boxCorner(vid, slots[iid].box, u);
    out.slot = iid;
    return out;
}

// premultiplied `acc` takes `color` over it at coverage c.
static inline void over(thread float4 &acc, float3 color, float c) {
    acc = acc * (1.0 - c) + float4(color, 1.0) * c;
}

// An ink laid by distance d over the composite: opaque inside, antialiased at the edge.
static inline void inked(thread float4 &acc, thread float3 &mixed, float3 color, float d, float strength, float scale) {
    float c = clamp(0.5 - d / scale, 0.0, 1.0);
    if (c <= 0.0) return;
    float3 laid = mix(mixed, color, strength);
    mixed = mix(mixed, color, c * strength);
    over(acc, laid, c);
}

// One cloud: its body and its two plates of dots, or a saucer, laid over the sky as clouds.ts mixes them and returned
// premultiplied, so the clouds before it in slot order show through it as the blend lays it over them.
fragment float4 scene_clouds_fragment(CloudOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                      constant CloudsDraw &d [[buffer(1)]], constant CloudSlot *slots [[buffer(2)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    float dots = d.look.x, opacity = d.look.y, day = d.look.z, golden = d.look.w;
    float strength = d.topInk.w * opacity;
    float2 shift = float2(dots * 0.45, dots * 0.3);
    // clouds.ts's colour so far, over the engine's sky, and what this cloud draws.
    float3 mixed = skyTone(beneath(p, res, d.sky, d.aurora), d.sky);
    float4 acc = float4(0.0);
    constant CloudSlot &c = slots[in.slot];
    float size = c.at.z;
    float2 q = p - c.at.xy;
    int kind = int(c.at.w);
    uint seed = c.ids.x;

    if (kind == 6) {
        // A saucer, printed as the balloon is, rocking a little, its lights running round its rim.
        float px = max(1.0, size / 6.0);
        float2 v = q - float2(3.5, 2.3) * px;
        if (abs(v.x) > 5.0 * px || abs(v.y) > 4.0 * px) discard_fragment();
        float tilt = sin(d.saucer.x + float(seed % 97u)) * 0.08;
        // GLSL's mat2(cos, −sin, sin, cos), whose columns are (cos, −sin) and (sin, cos).
        v = float2x2(float2(cos(tilt), -sin(tilt)), float2(sin(tilt), cos(tilt))) * v;
        v.y += sin(d.saucer.y + float(seed % 89u)) * 0.25 * px;
        float k = d.sky.top.w;
        float hull = (length(v / float2(3.6, 0.95)) - px) * 0.95;
        float dome = v.y < -0.3 * px ? length(v - float2(0.0, -0.55 * px)) - 1.55 * px : 1e9;
        float3 steel = mix(float3(0.82, 0.84, 0.9), INK_BLUE, 0.15);
        float3 body = mix(steel, mix(steel, INK_INDIGO, 0.45),
                          screenTurned(p, clamp(0.15 + v.y / px * 0.45, 0.0, 1.0), dots, turnOf(d.turns[2]), u.scale));
        float3 glass = mix(mix(INK_BLUE, float3(1.0), 0.35), float3(1.0),
                           screenTurned(p, clamp(0.5 - (v.x + v.y) / px * 0.3, 0.0, 1.0), dots, turnOf(d.turns[1]), u.scale) * 0.6);
        inked(acc, mixed, lift(glass, k), dome, 1.0, u.scale);
        inked(acc, mixed, lift(body, k), hull, 1.0, u.scale);
        for (int j = 0; j < 5; j++) {
            bool isLit = int(d.saucer.z) == j;
            inked(acc, mixed, isLit ? INK_YELLOW : lift(INK_PINK, k),
                  length(v - float2(float(j - 2) * 1.25 * px, 0.25 * px)) - 0.3 * px, 1.0, u.scale);
        }
        // The key plate, a little off register.
        float2 w = v - float2(0.12, 0.1) * px;
        float key = min(abs((length(w / float2(3.6, 0.95)) - px) * 0.95),
                        w.y < -0.3 * px ? abs(length(w - float2(0.0, -0.55 * px)) - 1.55 * px) : 1e9);
        inked(acc, mixed, lift(INK_INDIGO, k), key - 0.06 * px, 0.6, u.scale);
        if (acc.a < 0.5 / 255.0) discard_fragment();
        return acc;
    }

    float cover = 0.0;
    float minY = c.more.z, bottom = c.more.w;
    if (kind == 0 || kind == 5) {
        // A cumulus: a row of puffs, the middle ones tallest, flat below.
        int puffs = int(c.ids.y);
        float radii[6] = { c.radii.x, c.radii.y, c.radii.z, c.radii.w, c.more.x, c.more.y };
        for (int i = 0; i < 6; i++) {
            if (i >= puffs) break;
            float r = radii[i];
            float2 centre = float2(float(i) * size * 0.55, -r * 0.45);
            cover = max(cover, smoothstep(r, r - max(1.0, r * 0.35), length(q - centre)));
        }
    } else {
        // A shape: puffs melted together, the cloud where r² / d² sums past 1.
        float cell = size * 0.42;
        float r = cell * 0.62;
        float sum = 0.0;
        for (int row = 0; row < 6; row++) {
            uint bits = CLOUD_SHAPES[kind - 1][row];
            if (bits == 0u) continue;
            for (int col = 0; col < 14; col++) {
                if ((bits & (1u << uint(col))) == 0u) continue;
                float2 e = q - float2(float(col), float(row)) * cell;
                sum += r * r / (dot(e, e) + 0.5);
            }
        }
        cover = smoothstep(0.85, 1.6, sum);
    }
    if (cover <= 0.0 || q.y > bottom) discard_fragment();

    float3 behind = mixed;
    float lower = clamp((q.y - minY) / max(1.0, bottom - minY), 0.0, 1.0);
    float3 lit = mix(mix(behind, d.grey.rgb, 0.22), mix(behind, d.white.rgb, 0.6), day);
    float3 shaded = mix(lit, d.shade.rgb, golden * 0.55);
    float3 color = mix(lit, mix(shaded, grey(behind), 0.25), lower);
    if (kind == 5) color = mix(color, d.gold.rgb, 0.55 * (1.0 - lower * 0.5));

    // The pale body, by alpha in its own colour.
    float body = clamp(cover * opacity * 0.55, 0.0, 1.0);
    over(acc, color, body);
    mixed = mix(mixed, color, body);
    // The two plates in halftone, over the body.
    float top = screenTurned(p, cover * (1.0 - lower) * 0.65, dots, turnOf(d.turns[0]), u.scale);
    if (top > 0.0) {
        float3 laid = mix(mixed, d.topInk.rgb, clamp(strength, 0.0, 1.0));
        mixed = mix(mixed, d.topInk.rgb, clamp(top * strength, 0.0, 1.0));
        over(acc, laid, top);
    }
    float under = screenTurned(p - shift, cover * lower * 0.6, dots, turnOf(d.turns[1]), u.scale);
    if (under > 0.0) {
        float3 laid = mix(mixed, d.underInk.rgb, clamp(strength, 0.0, 1.0));
        mixed = mix(mixed, d.underInk.rgb, clamp(under * strength, 0.0, 1.0));
        over(acc, laid, under);
    }
    if (acc.a < 0.5 / 255.0) discard_fragment();
    return acc;
}

// --- Rain, snow and lightning (the lightning from clouds.ts:165-191) -----------------------

struct WeatherDraw {
    float4 look;        // x: every how many columns one is lit by lightning, y: unused, z: the slant, w: those
                        // columns' width
    float4 more;        // x: unused, y: 1 for snow, z: the lightning's amount, w: the unit
    float4 color;       // rgb: the rain's pale blue or the snow's white
    float4 flash;       // rgb: the lightning's pale yellow
    float4 chances;     // the depths, the furthest first: how many streaks or flakes stand in a point of width at
                        // once; w: how many splashes a point of a land throws up a tick
    float4 lengths;     // a streak's length or a flake's diameter at each depth; w: the text's right edge, far to the
                        // left when it has none
    float4 falls;       // how fast each depth falls; w: how far right of the edge the rain thins out
    float4 strengths;   // a streak's alpha at its lower end or a flake's at its middle, at each depth
    float4 box;         // x0, y0, x1, y1 in scene pixels: where it falls; read by the Swift side's scissor only
    float4 splash;      // rgb: a splash's colour; w: how many of `lands` are lines
    float4 splashes;    // a splash's alpha on its first, second and third tick; w: the tick it is now
    float4 landsBox;    // x0, y0, x1, y1 in scene pixels: every pixel a splash can light
    float4 lands[8];    // the lines the rain splashes on: x0, y0, x1, y1 in scene pixels
    float4 sways;       // how far a flake sways to each side at each depth; w: the snow's drift, sideways a point down
    float4 periods;     // the middle of a flake's sway's period at each depth, in seconds
};

// One depth's streak at a pixel: 0, or how strong it is here, 1 at its lower end and fading upward to nothing
// over its length. Each leaned column falls at its own pace from its own start, round and round a window and a
// streak's length; on each pass a number of the column, the depth and the pass says whether it carries a streak,
// so one that has fallen out starts again in another column. A second such number, against the edge at the x its
// lower end is at now, says whether the whole streak is drawn: the rest of it is above and to the right. The
// work is the same at every pixel: one column, one pass, three numbers at most.
static inline float streakAt(float row, float column, uint depth, float chance, float len, float fall, float lean,
                             float height, float time, float edge, float fade) {
    uint n = hashi(uint(int(column)) * 4099u + depth * 7919u + 29u);
    float span = height + len;
    float travelled = float(n >> 8u) / 16777216.0 * span + time * fall * (0.85 + 0.3 * float(n & 255u) / 255.0);
    float pass = floor(travelled / span);
    float head = floor(travelled - pass * span);
    float k = head - row;
    if (k < 0.0 || k >= len) return 0.0;
    uint turn = hashi(n + uint(pass) * 0x9E3779B1u);
    if (rand(turn) >= chance) return 0.0;
    if (!keptAt(column - head * lean, edge, fade, turn + 1u)) return 0.0;
    return 1.0 - k / len;
}

// One depth's flakes at the pixel p: 0, or the coverage of the strongest one over it. The flakes stand in columns
// across the snow's drift, three flakes to a column `cell` × 3 wide, falling down it together at the column's own
// pace, each in its own band a third of the way round a window, a little up or down in it and somewhere across
// the column by a number of the column, the depth and the flake. So one that has fallen out begins again
// elsewhere, and its own sway's period and phase keep any row of flakes from swaying in step. Its middle is its
// place across the column, plus its sway, less its drift for the way it has fallen. A pixel asks only the columns
// whose flakes can reach it, a fixed number set by the sway, the flake's size and the drift, and in each only the
// flake whose band holds its row; one not in the pixel's rows is left before its number. A flake is round and
// soft, the nearer ones softer at the rim; one that reaches left of the text's edge is not drawn, and beside the
// edge a second number against where its sway can take it says whether it is drawn, whole.
static inline float flakesAt(float2 p, uint depth, float cell, float size, float fall, float sway, float period,
                             float drift, float height, float time, float scale, float edge, float fade) {
    float radius = max(size * 0.5, 0.5 * scale);
    float soft = (0.25 * size + 0.05) * scale;
    float reach = radius + soft;
    float band = (height + 2.0 * reach) / 3.0;
    float wide = cell * 3.0;
    float leaned = p.x + p.y * drift;
    float side = sway + reach * (1.0 + drift);
    int first = int(floor((leaned - side) / wide)), last = int(floor((leaned + side) / wide));
    float found = 0.0;
    for (int c = first; c <= last; c++) {
        uint n = hashi(uint(c) * 4099u + depth * 7919u + 101u);
        float travelled = float(n >> 8u) / 16777216.0 * band + time * fall * (0.9 + 0.2 * float(n & 255u) / 255.0);
        float k = floor((travelled - p.y) / band);
        float off = fract(k * 0.6180339 + float(n & 1023u) / 1024.0) - 0.5;
        float y = travelled - (k + 0.5 + off * (1.0 - 2.0 * reach / band)) * band;
        float dy = p.y - y;
        if (abs(dy) >= reach) continue;
        uint turn = hashi(n + uint(int(k)) * 0x9E3779B1u);
        float own = period * (0.8 + 0.4 * rand(turn + 2u));
        float base = (float(c) + rand(turn)) * wide - y * drift;
        float x = base + sway * sin(time * 6.2831853 / own + rand(turn + 3u) * 6.2831853);
        float d = length(float2(p.x - x, dy));
        float cover = 1.0 - smoothstep(max(radius - soft, 0.0), reach, d);
        if (cover <= found) continue;
        // Decided at the leftmost point its sway reaches, so it is kept or left out for the whole sway, and the
        // thinning starts from none at the edge.
        if (!keptAt(base - sway - reach, edge, fade, turn + 1u)) continue;
        found = cover;
    }
    return found;
}

// Where a splash's pixels stand from the pixel on the line it rose from, x across and y down, and the tick of its
// life each is lit on: one straight above, then two a pixel out to the sides and two up, then two another pixel
// out and one up.
constant float2 SPLASH_AT[5] = { float2(0.0, -1.0), float2(-1.0, -2.0), float2(1.0, -2.0), float2(-2.0, -1.0), float2(2.0, -1.0) };
constant uint SPLASH_TICK[5] = { 0u, 1u, 1u, 2u, 2u };

// One land's splashes at the layer pixel g: 0, or the alpha of the strongest one that lights it. The line runs
// from a to b in layer pixels, a pixel of it for each step along the way it runs furthest, both ends with them.
// Each of those pixels, each tick, a number of the land, the pixel and the tick says whether a splash rises from
// it, and a second such number, against the text's edge at the x its leftmost pixel starts at, whether it is
// drawn: whole or not at all. A pixel is lit by a splash at one of five places under it and beside it, each at one age, so the work is
// those five looks at most, and none at all outside the box the land's splashes can reach; outside the box round
// every land's, a pixel does not ask the lands at all.
static inline float splashAt(float2 g, float4 land, uint index, float scale, float tick, float rate, float3 alphas,
                             float edge, float fade) {
    float2 a = floor(land.xy / scale), b = floor(land.zw / scale);
    float2 lo = min(a, b), hi = max(a, b);
    if (g.x < lo.x - 2.0 || g.x > hi.x + 2.0 || g.y < lo.y - 2.0 || g.y > hi.y - 1.0) return 0.0;
    float2 ab = b - a;
    bool wide = abs(ab.x) >= abs(ab.y);
    float along = wide ? ab.x : ab.y, aside = wide ? ab.y : ab.x;
    float steps = abs(along);
    float chance = rate * length(land.zw - land.xy) / (steps + 1.0);
    float found = 0.0;
    for (uint i = 0u; i < 5u; i++) {
        float2 q = g - SPLASH_AT[i];
        float2 from = q - a;
        float t = (wide ? from.x : from.y) * (along < 0.0 ? -1.0 : 1.0);
        if (t < 0.0 || t > steps) continue;
        float across = floor(t * aside / max(steps, 1.0) + 0.5);
        if ((wide ? from.y : from.x) != across) continue;
        uint n = hashi(index * 7919u + uint(t) * 4099u + uint(int(tick) - int(SPLASH_TICK[i])) * 0x9E3779B1u + 53u);
        if (rand(n) >= chance) continue;
        if (!keptAt((q.x - 2.0) * scale, edge, fade, n + 1u)) continue;
        found = max(found, alphas[SPLASH_TICK[i]]);
    }
    return found;
}

// Rain leans with the wind and falls at three depths, the far streaks short, slow and faint, the near ones long,
// fast and bright, each a scene pixel wide; where two meet the stronger shows. It is written premultiplied by its
// alpha, one write a pixel. Where the theme says the rain lands hard it splashes, a little paler, over any streak
// there: at most eight lines, the one loop here whose length the theme sets. Snow falls at three depths too, soft
// white flakes, the far ones small, slow and faint, the near ones large, quick and bright, swaying as they fall and
// driven to the left by the wind; it does not splash. Neither falls in the text: a pixel that reaches left of its
// right edge stays clear, and a streak, a splash or a flake beside the edge is drawn whole or not at all.
// Lightning, over the rain or the snow, lights every third of clouds.ts's columns for a moment, down their whole
// height, as its code does (its comment says the whole sky, but it returns before the flash in the other columns):
// a third of the sky in thunder, no more than solar-clawd's, since a night's lightning
// that lit every pixel distracted. Light, so by alpha (ruling R23), its pale yellow premultiplied at its amount,
// laid over a streak or a flake where there is one.
fragment float4 scene_weather_fragment(EngineOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                       constant WeatherDraw &d [[buffer(1)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    float time = u.time;
    float every = d.look.x, slant = d.look.z, gap = d.look.w;
    float edge = d.lengths.w, fade = d.falls.w;
    if (p.x - 0.5 * u.scale < edge) discard_fragment();

    float lean = slant * 0.15;
    float x = p.x + p.y * lean;
    float a = 0.0;
    float4 rain;
    if (d.more.y > 0.5) {
        for (uint i = 0u; i < 3u; i++) {
            float here = flakesAt(p, i, 1.0 / d.chances[i], d.lengths[i], d.falls[i], d.sways[i], d.periods[i],
                                  d.sways.w, res.y, time, u.scale, edge, fade);
            a = max(a, d.strengths[i] * here);
        }
        rain = float4(d.color.rgb * a, a);
    } else {
        float column = floor(x), row = floor(p.y);
        for (uint i = 0u; i < 3u; i++) {
            float here = streakAt(row, column, i, d.chances[i], d.lengths[i], d.falls[i], lean, res.y, time, edge, fade);
            a = max(a, d.strengths[i] * here);
        }
        rain = float4(d.color.rgb * a, a);
        float splash = 0.0;
        bool reached = p.x >= d.landsBox.x && p.x <= d.landsBox.z && p.y >= d.landsBox.y && p.y <= d.landsBox.w;
        uint lands = reached ? min(uint(d.splash.w), 8u) : 0u;
        for (uint i = 0u; i < lands; i++) {
            splash = max(splash, splashAt(floor(in.position.xy), d.lands[i], i, u.scale, d.splashes.w, d.chances.w,
                                          d.splashes.xyz, edge, fade));
        }
        if (splash > 0.0) rain = float4(d.splash.rgb * splash, splash) + rain * (1.0 - splash);
    }
    float flash = clamp(d.more.z, 0.0, 1.0);
    if (flash > 0.0 && hashi(uint(int(floor(x / gap))) * 4099u + 3u) % uint(every) == 0u) {
        return float4(d.flash.rgb * flash, flash) + rain * (1.0 - flash);
    }
    if (rain.a <= 0.0) discard_fragment();
    return rain;
}

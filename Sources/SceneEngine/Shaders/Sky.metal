#include "Engine.h"

// The sky's gradient and the aurora, ported by reading solar-clawd's hooks/glsl/sky.ts.

// --- The gradient (sky.ts:7-59, toned as the neutral tune does, :90-91) -----------------

// The whole layer, opaque. The stops, the evening's pink, the glow's place and strength and k are the
// moment's, worked out on the CPU (DocScene+Sky.swift); a pixel only mixes them.
fragment float4 scene_sky_fragment(EngineOut in [[stage_in]],
                                   constant EngineUniforms &u [[buffer(0)]],
                                   constant SkyLook &look [[buffer(1)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    return float4(skyAt(p, res, look), 1.0);
}

// --- The aurora (sky.ts:106-120) --------------------------------------------------

struct AuroraDraw {
    SkyLook sky;          // for the tone only: the aurora never takes the sky's colour
    AuroraLook aurora;
    float4 box;           // the rows the curtains can reach
};

vertex EngineOut scene_aurora_vertex(uint vid [[vertex_id]],
                                     constant EngineUniforms &u [[buffer(0)]],
                                     constant AuroraDraw &d [[buffer(1)]]) {
    EngineOut out;
    out.position = boxCorner(vid, d.box, u);
    return out;
}

// The curtains are light, and fade by alpha as sky.ts's do: the curtain's own colour, toned, premultiplied at
// sky.ts's amount, so laid over whatever lies beneath it is sky.ts's mix over that.
fragment float4 scene_aurora_fragment(EngineOut in [[stage_in]],
                                      constant EngineUniforms &u [[buffer(0)]],
                                      constant AuroraDraw &d [[buffer(1)]]) {
    float2 res = u.size * u.scale;
    float2 p = in.position.xy * u.scale;
    float3 color;
    float amount = auroraAt(p, res, d.aurora, color);
    if (amount < 0.5 / 255.0) discard_fragment();
    return float4(skyTone(color, d.sky) * amount, amount);
}

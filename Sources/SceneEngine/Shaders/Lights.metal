#include "Engine.h"

// The lights layer: a soft gaussian light a place, added to what lies under it. Each light is its own quad over its
// box, and returns its colour with alpha 0, so the stack's blend (source plus destination times one minus the
// source's alpha) adds it to what is already there, light over light in the layer and the layer over the scene.

// Matches LightSlot in DocScene+Lights.swift.
struct LightSlot {
    float4 at;     // x, y in scene pixels (a pixel's corner), sigma (radius / 2), 0
    float4 color;  // the colour × the level × the presence, each channel stepped to 1/255; w 0
    float4 box;    // x0, y0, x1, y1 in scene pixels, on whole pixels
};

struct LightOut {
    float4 position [[position]];
    uint slot [[flat]];
};

// A quad a light, over its box.
vertex LightOut scene_lights_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                    constant EngineUniforms &u [[buffer(0)]], constant LightSlot *slots [[buffer(2)]]) {
    LightOut out;
    out.position = boxCorner(vid, slots[iid].box, u);
    out.slot = iid;
    return out;
}

// The light's colour falling as exp(−d² / 2σ²) from its place, d measured from the pixel's middle, with an ordered
// dither of under half a level so its soft edge shows no rings in 8 bits.
fragment float4 scene_lights_fragment(LightOut in [[stage_in]], constant EngineUniforms &u [[buffer(0)]],
                                      constant LightSlot *slots [[buffer(2)]]) {
    constant LightSlot &s = slots[in.slot];
    float2 p = in.position.xy * u.scale;
    float2 d = p - s.at.xy;
    float sigma = s.at.z;
    float fall = exp(-dot(d, d) / (2.0 * sigma * sigma));
    float dither = (bayer(in.position.xy) - 0.5) / 255.0;
    float3 rgb = max(s.color.rgb * fall + dither, 0.0);
    if (all(rgb < 0.5 / 255.0)) discard_fragment();
    return float4(rgb, 0.0);
}

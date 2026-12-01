#include <metal_stdlib>
using namespace metal;

// The compositor: every layer is one triangle that covers the whole target,
// and each target pixel takes the texel it lands on. The texel is read
// directly rather than sampled, which is nearest filtering with no rounding
// at the edges, so a coarse layer covers exactly two target pixels a texel:
// texel i lands on target pixels 2i and 2i + 1.

struct FullTargetOut {
    float4 position [[position]];
};

// A triangle larger than the target, so it covers every pixel with no seam.
// Scenes use it too, to run a fragment shader over a whole layer.
vertex FullTargetOut scene_full_target_vertex(uint vid [[vertex_id]]) {
    float2 corner = float2((vid << 1) & 2, vid & 2);
    FullTargetOut out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

// One layer, premultiplied, blended source-over by the pipeline.
// `texelSize` is 1 for a layer on the base grid and 2 on the coarse one.
fragment float4 scene_compose_fragment(FullTargetOut in [[stage_in]],
                                       texture2d<float, access::read> layer [[texture(0)]],
                                       constant uint &texelSize [[buffer(0)]]) {
    uint2 texel = uint2(in.position.xy) / texelSize;
    texel = min(texel, uint2(layer.get_width() - 1, layer.get_height() - 1));
    return layer.read(texel);
}

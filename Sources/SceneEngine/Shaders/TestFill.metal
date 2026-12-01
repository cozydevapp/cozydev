#include <metal_stdlib>
using namespace metal;

// Only the tests use this. They have no Metal compilation of their own, so
// their shader lives in the SceneEngine library.

struct TestFill {
    float4 color;   // premultiplied
    uint4 rect;     // x0, y0, x1, y1 in the layer's pixels, half-open
};

// Fills one rect with a solid colour and leaves the rest of the layer as it was cleared.
fragment float4 test_fill_fragment(float4 position [[position]],
                                   constant TestFill &fill [[buffer(0)]]) {
    uint2 p = uint2(position.xy);
    if (p.x < fill.rect.x || p.y < fill.rect.y || p.x >= fill.rect.z || p.y >= fill.rect.w) {
        discard_fragment();
    }
    return fill.color;
}

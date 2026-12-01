#include <metal_stdlib>
using namespace metal;

// A layer that only costs, to try the guard (COZYDEV_SCENE_LOAD). Each pixel
// runs a loop the compiler cannot drop, and the layer stays transparent.

struct Load {
    uint iterations;
    float zero;   // always 0, but only known when the scene runs
};

fragment float4 scene_load_fragment(float4 position [[position]], constant Load &load [[buffer(0)]]) {
    float x = fract(position.x * 0.013 + position.y * 0.007);
    for (uint i = 0; i < load.iterations; i++) {
        x = fract(sin(x * 12.9898 + float(i)) * 43758.5453);
    }
    // The loop's result reaches the output through a factor the compiler
    // cannot see is zero, so the loop stays and the pixel is transparent.
    return float4(x * load.zero);
}

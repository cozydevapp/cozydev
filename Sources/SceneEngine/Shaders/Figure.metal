#include <metal_stdlib>
using namespace metal;

// A figure in its overlay's pixels, a pixel a point in the app (Checkpoint A): his sprite of palette indices, each
// of its pixels a scene pixel, `backing` of the view's pixels on a side, with the scene's layers above the man's layer blended over
// him, in order and premultiplied as the compositor stacks them. Each of those layers is read at the scene pixel under the view's pixel, halved again
// for a layer on the coarse grid. Outside his pixels nothing is drawn, so the scene shows through.

struct FigurePlace {
    int2 offset;      // the target's top left pixel in the view's pixels
    int2 origin;      // the sprite's top left in the view's pixels
    uint2 size;       // the sprite's width and height
    uint backing;     // the view's pixels one scene pixel, and one sprite pixel, covers on each side
    uint mirrored;    // nonzero when the sprite faces left
    uint colors;      // how many entries the palette holds
    uint aboveCount;  // how many layers above him are bound
    uint coarse;      // bit i set when layer i above him is on the coarse grid
};

// Index 0 is transparent. A palette entry is 0xRRGGBBAA, straight alpha.
fragment float4 scene_figure_fragment(float4 position [[position]],
                                      constant FigurePlace &place [[buffer(0)]],
                                      constant uchar *pixels [[buffer(1)]],
                                      constant uint *palette [[buffer(2)]],
                                      array<texture2d<float, access::read>, 16> above [[texture(0)]]) {
    int2 view = int2(floor(position.xy)) + place.offset;
    int2 offset = view - place.origin;
    // Checked before dividing, since an integer division rounds toward zero.
    if (offset.x < 0 || offset.y < 0) discard_fragment();
    int2 p = offset / int(max(place.backing, 1u));
    int width = int(place.size.x), height = int(place.size.y);
    if (p.x >= width || p.y >= height) discard_fragment();
    if (place.mirrored != 0) p.x = width - 1 - p.x;
    uint index = pixels[p.y * width + p.x];
    if (index == 0 || index >= place.colors) discard_fragment();
    uint entry = palette[index];
    float alpha = float(entry & 0xFF) / 255.0;
    float3 rgb = float3((entry >> 24) & 0xFF, (entry >> 16) & 0xFF, (entry >> 8) & 0xFF) / 255.0;
    float4 color = float4(rgb * alpha, alpha);

    uint2 scene = uint2(max(view, int2(0))) / max(place.backing, 1u);
    for (uint i = 0; i < min(place.aboveCount, 16u); i++) {
        texture2d<float, access::read> layer = above[i];
        uint2 texel = ((place.coarse >> i) & 1u) != 0 ? scene / 2 : scene;
        texel = min(texel, uint2(layer.get_width() - 1, layer.get_height() - 1));
        float4 front = layer.read(texel);
        color = front + color * (1.0 - front.a);
    }
    return color;
}

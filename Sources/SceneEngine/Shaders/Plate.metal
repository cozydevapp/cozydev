#include <metal_stdlib>
using namespace metal;

// A theme's plates and flipbook frames: lists of smooth shapes in one palette,
// painted in list order, later over earlier, with antialiased edges. One draw
// is one plate or one frame, instanced, one instance a shape, from buffers the
// scene fills once. Each shape covers only its own box grown by a pixel, so a
// pixel runs one shape's distance and nothing else. Only the pixels on a
// shape's edge (or a halftone dot's) are partly covered; a shape's ink is
// opaque, and a screen tones it with dots, never with alpha.

// Matches `PlateShape` in DocScene+Theme.swift; a test compares the two layouts.
struct PlateShape {
    uint kind;        // 0 ellipse, 1 box, 2 polygon (a taper too), 3 line
    uint ink;         // the palette index, 1...31
    uint flags;       // bit 0: screened; bit 1: the screen's level follows a ramp
    uint firstPoint;  // a polygon's points in `points`
    uint pointCount;
    float4 a;         // ellipse: cx, cy, rx, ry; box: x, y, w, h; polygon: its box x0, y0, x1, y1; line: x0, y0, x1, y1
    float4 b;         // line: half its width
    float4 screen;    // pitch, cos and sin of the angle, level; pitch 0 when the shape has no screen
    float4 ramp;      // gx, gy, offset, to: the level at p is mix(level, to, clamp(gx·p.x + gy·p.y + offset, 0, 1))
};

// Where the draw's shapes go: the item's top left in the layer's pixels, and the layer's size; with a mirror width,
// its box's width, the shapes are turned left for right about the box's middle. A fading item's ink runs from
// nought at window x fadeGone to whole at fadeSolid; with the two equal nothing fades.
struct PlateDraw {
    float2 origin;
    float2 layerSize;
    float mirrorWidth;
    float fadeGone;
    float fadeSolid;
    float unused;
};

// A point of the draw's box as its shapes see it: turned about the box's middle when the draw is mirrored.
static float2 seenFrom(float2 p, constant PlateDraw &draw) {
    return draw.mirrorWidth > 0.0 ? float2(draw.mirrorWidth - p.x, p.y) : p;
}

struct PlateOut {
    float4 position [[position]];
    uint shape [[flat]];
};

constant uint kEllipse = 0;
constant uint kBox = 1;
constant uint kLine = 3;

// The shape's box in its plate: x0, y0, x1, y1.
static float4 shapeBox(PlateShape s) {
    switch (s.kind) {
    case kEllipse: return float4(s.a.xy - s.a.zw, s.a.xy + s.a.zw);
    case kBox: return float4(s.a.xy, s.a.xy + s.a.zw);
    case kLine: return float4(min(s.a.xy, s.a.zw) - s.b.x, max(s.a.xy, s.a.zw) + s.b.x);
    default: return s.a;
    }
}

// Four corners as a strip, over the shape's box grown by one pixel and moved to the item.
vertex PlateOut scene_plate_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                                   const device PlateShape *shapes [[buffer(0)]],
                                   constant PlateDraw &draw [[buffer(1)]]) {
    float4 box = shapeBox(shapes[iid]);
    if (draw.mirrorWidth > 0.0) box = float4(draw.mirrorWidth - box.z, box.y, draw.mirrorWidth - box.x, box.w);
    box = float4(floor(box.xy) - 1.0, ceil(box.zw) + 1.0) + draw.origin.xyxy;
    float2 corner = float2((vid & 1) != 0 ? box.z : box.x, (vid & 2) != 0 ? box.w : box.y);
    PlateOut out;
    out.position = float4(corner.x / draw.layerSize.x * 2.0 - 1.0, 1.0 - corner.y / draw.layerSize.y * 2.0, 0.0, 1.0);
    out.shape = iid;
    return out;
}

// Signed distances in the plate's pixels, negative inside.

static float ellipseDistance(float2 p, float4 a) {
    float2 r = a.zw;
    float2 q = (p - a.xy) / r;
    float k = length(q);
    if (k < 1e-4) return -min(r.x, r.y);
    // The implicit function's value over its gradient: exact for a circle, close near any ellipse's edge.
    return (k - 1.0) * k / length(q / r);
}

static float boxDistance(float2 p, float4 a) {
    float2 half_ = a.zw * 0.5;
    float2 q = abs(p - (a.xy + half_)) - half_;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}

static float segmentDistance(float2 p, float2 a, float2 b) {
    float2 e = b - a, w = p - a;
    float along = dot(e, e) > 0.0 ? clamp(dot(w, e) / dot(e, e), 0.0, 1.0) : 0.0;
    return length(w - e * along);
}

// Filled by the nonzero rule: the distance to the nearest edge, negative where the winding number is not 0.
static float polygonDistance(float2 p, const device float2 *points, uint first, uint count) {
    float nearest = 1e9;
    int winding = 0;
    for (uint i = 0; i < count; i++) {
        float2 a = points[first + i];
        float2 b = points[first + (i + 1 == count ? 0 : i + 1)];
        nearest = min(nearest, segmentDistance(p, a, b));
        float2 e = b - a, w = p - a;
        float side = e.x * w.y - e.y * w.x;
        if (a.y <= p.y) {
            if (b.y > p.y && side > 0.0) winding += 1;
        } else {
            if (b.y <= p.y && side < 0.0) winding -= 1;
        }
    }
    return winding != 0 ? -nearest : nearest;
}

// The level band either side of half over which the dots and the holes square up (ruling R32a): the narrowest
// that keeps a ramp's coverage rising with no seam at pitch 3, 6 and 10.
constant float kSquaring = 0.05;

// The distance to the screen's ink, covering `level` of the area: round dots in the middles of a turned grid's
// cells up to half, and above it ink everywhere but round holes on the cells' corners, between where the dots
// were. Within `kSquaring` of half their round edge squares up into a diamond's, so at half the dots and the holes
// are the same squares meeting at their corners, a checkerboard, and a ramp runs on across it with no seam
// (ruling R31); outside that band they are the round dots and holes as they always were, to the bit. The edge is
// the blend (1 − w) |q| + w (|q.x| + |q.y|) of a circle's and a diamond's, w rising smoothly from 0 at the band's
// edge to 1 at half, for the dot's or the hole's share m of a cell, at the size that covers m: sqrt(m) times
// 1 / sqrt(the blend's unit area), which runs from 1 / sqrt(π) at w = 0 to 1 / sqrt(2) at w = 1 and is fitted to
// within 1e−5 between.
static float screenDistance(float2 p, PlateShape s) {
    float level = s.screen.w;
    if ((s.flags & 2u) != 0) level = mix(level, s.ramp.w, saturate(dot(s.ramp.xy, p) + s.ramp.z));
    if (level <= 0.0) return 1e9;
    if (level >= 1.0) return -1e9;
    float pitch = s.screen.x;
    float c = s.screen.y, sn = s.screen.z;
    float2 u = float2(c * p.x + sn * p.y, -sn * p.x + c * p.y) / pitch;
    bool holes = level > 0.5;
    float m = holes ? 1.0 - level : level;
    if (m <= 0.5 - kSquaring) {
        if (!holes) {
            float2 cell = fract(u) - 0.5;
            return length(cell) * pitch - pitch * sqrt(level / M_PI_F);
        }
        float2 corner = fract(u + 0.5) - 0.5;
        return pitch * sqrt((1.0 - level) / M_PI_F) - length(corner) * pitch;
    }
    float w = smoothstep(0.5 - kSquaring, 0.5, m);
    float r = sqrt(m) * (0.5641896 + 0.1429172 * w + w * (w - 1.0) * (-0.0111744 + 0.0015240 * w));
    float2 q = holes ? fract(u + 0.5) - 0.5 : fract(u) - 0.5;
    float round_ = length(q);
    float edge = mix(round_, abs(q.x) + abs(q.y), w);
    // Over the blend's slope, so the edge is antialiased over one pixel whichever way it faces.
    float2 slope = (1.0 - w) * q / max(round_, 1e-6) + w * sign(q);
    float d = (edge - r) / max(length(slope), 1e-3) * pitch;
    return holes ? -d : d;
}

// The ink, premultiplied, at the pixel's coverage: clamp(0.5 − distance, 0, 1), times the item's fade toward the
// text's edge where it has one, as the rain fades there: the engine's fade, not the theme's alpha.
fragment float4 scene_plate_fragment(PlateOut in [[stage_in]],
                                     const device PlateShape *shapes [[buffer(0)]],
                                     const device float2 *points [[buffer(1)]],
                                     constant float4 *palette [[buffer(2)]],
                                     constant PlateDraw &draw [[buffer(3)]]) {
    PlateShape s = shapes[in.shape];
    float2 p = seenFrom(in.position.xy - draw.origin, draw);
    float d;
    switch (s.kind) {
    case kEllipse: d = ellipseDistance(p, s.a); break;
    case kBox: d = boxDistance(p, s.a); break;
    case kLine: d = segmentDistance(p, s.a.xy, s.a.zw) - s.b.x; break;
    default: d = polygonDistance(p, points, s.firstPoint, s.pointCount); break;
    }
    if ((s.flags & 1u) != 0) d = max(d, screenDistance(p, s));
    float coverage = saturate(0.5 - d);
    if (draw.fadeSolid > draw.fadeGone) {
        coverage *= saturate((in.position.x - draw.fadeGone) / (draw.fadeSolid - draw.fadeGone));
    }
    if (coverage <= 0.0) discard_fragment();
    return float4(palette[min(s.ink, 31u)].rgb * coverage, coverage);
}

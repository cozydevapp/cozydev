#include <metal_stdlib>
using namespace metal;
struct V { float4 p [[position]]; };
struct U { float2 size; float time; float sun; float cloud; float night; float dim; float textRight; };
vertex V vs(uint vid [[vertex_id]]) { float2 q = float2((vid << 1) & 2, vid & 2); V v; v.p = float4(q * 2.0 - 1.0, 0, 1); return v; }
float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
float noise(float2 p) {
  float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}
float fbm(float2 p) { float s = 0, a = 0.5; for (int i = 0; i < 5; i++) { s += a * noise(p); p *= 2.03; a *= 0.5; } return s; }
fragment float4 fs(V in [[stage_in]], constant U &u [[buffer(0)]]) {
  float2 px = floor(in.p.xy);
  float2 uv = float2(px.x / u.size.x, 1.0 - px.y / u.size.y);
  float horizon = 0.32;
  float3 dayTop = float3(0.36, 0.55, 0.93), dayLow = float3(0.80, 0.78, 0.88);
  float3 nightTop = float3(0.04, 0.06, 0.16), nightLow = float3(0.16, 0.14, 0.30);
  float3 top = mix(dayTop, nightTop, u.night), low = mix(dayLow, nightLow, u.night);
  float3 c = mix(low, top, smoothstep(horizon, 1.0, uv.y));
  float aspect = u.size.x / u.size.y;
  float2 q = float2(uv.x * aspect, uv.y);
  if (u.night > 0.5) {
    float2 cell = floor(px / 2.0);
    if (hash(cell) > 0.996 && uv.y > horizon) c = mix(c, float3(1.0), 0.6 + 0.4 * sin(u.time * 2.0 + hash(cell + 3.0) * 6.28));
  } else {
    float2 sun = float2(0.62 * aspect, horizon + u.sun);
    float d = length(q - sun);
    c = mix(c, float3(1.0, 0.85, 0.45), smoothstep(0.055, 0.05, d));
    c += float3(1.0, 0.7, 0.4) * 0.15 * exp(-d * 8.0);
  }
  if (uv.y > horizon) {
    float n = fbm(float2(q.x * 3.0 + u.time * 0.02, q.y * 6.0));
    float cl = smoothstep(0.75 - u.cloud * 0.35, 0.95 - u.cloud * 0.35, n) * smoothstep(horizon + 0.05, 0.7, uv.y);
    c = mix(c, mix(float3(0.93, 0.66, 0.84), float3(0.30, 0.28, 0.45), u.night), cl * 0.85);
  } else {
    float depth = (horizon - uv.y) / horizon;
    float3 sea = mix(float3(0.22, 0.42, 0.78), float3(0.10, 0.20, 0.45), depth);
    sea = mix(sea, float3(0.05, 0.08, 0.2), u.night * 0.7);
    float row = floor(uv.y * u.size.y / 2.0);
    float glint = step(0.93, noise(float2(px.x * 0.08 + u.time * (0.6 + hash(float2(row, 1.0))), row)));
    c = mix(sea, float3(0.85, 0.9, 1.0), glint * 0.45 * (1.0 - depth));
  }
  float x0 = 0.86 * aspect, foot = horizon + 0.01, h = 0.34, s = 0.03;
  float t = (q.y - foot) / h;
  float halfW = mix(0.6, 0.38, clamp(t, 0.0, 1.0)) * s;
  if (t >= 0.0 && t <= 1.0 && abs(q.x - x0) < halfW) {
    bool coral = int(floor(t * 4.0)) % 2 == 0;
    c = coral ? float3(0.86, 0.36, 0.40) : float3(0.95, 0.93, 0.92);
    c *= 0.75 + 0.25 * step(0.0, x0 - q.x);
  }
  float rocks = length((q - float2(x0, foot)) / float2(2.6, 0.7)) - s;
  if (rocks < 0.0 && q.y < foot + 0.01) c = float3(0.30, 0.30, 0.55);
  float2 lamp = float2(x0, foot + h + 0.02);
  if (u.night > 0.5) {
    float2 v = q - lamp;
    float ang = atan2(v.y, v.x), sweep = u.time * 0.6;
    float beam = smoothstep(0.12, 0.0, abs(sin(ang - sweep))) * exp(-length(v) * 1.2) * step(0.0, cos(ang - sweep));
    c += float3(1.0, 0.95, 0.75) * beam * 0.5;
    c = mix(c, float3(1.0, 0.9, 0.6), smoothstep(0.012, 0.008, length(v)));
  }
  // The text area, left of the lighthouse's strip, mixed toward the ink.
  if (uv.x < u.textRight) c = mix(c, float3(0.055, 0.078, 0.188), u.dim);
  return float4(c, 1);
}

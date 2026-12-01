// cozydev spike, part 1 (throwaway): a lighthouse scene in its own CAMetalLayer,
// drawn at 1/scale of the backing size and upscaled by Core Animation with
// nearest filtering, paced by the view's display link, with a static text
// panel on its own layer above it. Prints the scene's own GPU time.
//
// args: --scale 4 --fps 24 --secs 10 --width 1512 --height 900 --text --night --hour 14
import AppKit
import Metal
import QuartzCore

var opts: [String: String] = [:]
var flags: Set<String> = []
do {
  var it = CommandLine.arguments.dropFirst().makeIterator()
  while let a = it.next() {
    if a.hasPrefix("--") {
      let k = String(a.dropFirst(2))
      if ["text", "night"].contains(k) { flags.insert(k) } else { opts[k] = it.next() }
    }
  }
}
let scale = Double(opts["scale"] ?? "4")!
let fps = Float(opts["fps"] ?? "24")!
let secs = Double(opts["secs"] ?? "10")!
let width = CGFloat(Double(opts["width"] ?? "1512")!)
let height = CGFloat(Double(opts["height"] ?? "900")!)

let shader = """
#include <metal_stdlib>
using namespace metal;
struct V { float4 p [[position]]; };
struct U { float2 size; float time; float sun; float cloud; float night; };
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
  return float4(c, 1);
}
"""

struct U { var size: SIMD2<Float>; var time: Float; var sun: Float; var cloud: Float; var night: Float }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = NSWindow(contentRect: NSRect(x: 60, y: 60, width: width, height: height), styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "cozydev spike: scale \(Int(scale)), \(Int(fps)) fps"
let device = MTLCreateSystemDefaultDevice()!
let library = try! device.makeLibrary(source: shader, options: nil)
let pd = MTLRenderPipelineDescriptor()
pd.vertexFunction = library.makeFunction(name: "vs")
pd.fragmentFunction = library.makeFunction(name: "fs")
pd.colorAttachments[0].pixelFormat = .bgra8Unorm
let pipeline = try! device.makeRenderPipelineState(descriptor: pd)
let queue = device.makeCommandQueue()!

let root = CALayer()
let view = NSView(frame: window.contentView!.bounds)
view.layer = root
view.wantsLayer = true
window.contentView = view
let backing = window.backingScaleFactor
let scene = CAMetalLayer()
scene.device = device
scene.pixelFormat = .bgra8Unorm
scene.isOpaque = true
scene.frame = view.bounds
scene.contentsScale = backing
scene.drawableSize = CGSize(width: (width * backing / scale).rounded(), height: (height * backing / scale).rounded())
scene.magnificationFilter = .nearest
root.addSublayer(scene)
if flags.contains("text") {
  let panel = CATextLayer()
  panel.frame = view.bounds.insetBy(dx: 24, dy: 24)
  panel.contentsScale = backing
  panel.fontSize = 13
  panel.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
  panel.isWrapped = true
  panel.foregroundColor = NSColor.white.cgColor
  panel.backgroundColor = NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.18, alpha: 0.35).cgColor
  panel.string = String(repeating: "❯ claude  ·  Reading hooks/pace.ts … Editing scene.swift (+42 −7)  ·  Brewed for 45s\n", count: 40)
  root.addSublayer(panel)
}

let started = CACurrentMediaTime()
var stats: [Double] = []
let lock = NSLock()
var frames = 0
let night: Float = flags.contains("night") ? 1 : 0
func frame() {
  guard let drawable = scene.nextDrawable() else { return }
  var u = U(size: SIMD2(Float(scene.drawableSize.width), Float(scene.drawableSize.height)), time: Float(CACurrentMediaTime() - started), sun: 0.18, cloud: 0.5, night: night)
  let cb = queue.makeCommandBuffer()!
  let rp = MTLRenderPassDescriptor()
  rp.colorAttachments[0].texture = drawable.texture
  rp.colorAttachments[0].loadAction = .dontCare
  rp.colorAttachments[0].storeAction = .store
  let enc = cb.makeRenderCommandEncoder(descriptor: rp)!
  enc.setRenderPipelineState(pipeline)
  enc.setFragmentBytes(&u, length: MemoryLayout<U>.stride, index: 0)
  enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
  enc.endEncoding()
  cb.addCompletedHandler { b in
    let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
    lock.lock(); stats.append(ms); lock.unlock()
  }
  cb.present(drawable)
  cb.commit()
  frames += 1
}
final class Tick: NSObject { @objc func tick(_ l: CADisplayLink) { frame() } }
let tick = Tick()
window.orderFrontRegardless()
let link = view.displayLink(target: tick, selector: #selector(Tick.tick(_:)))
link.preferredFrameRateRange = CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
link.add(to: .main, forMode: .common)

// Skip the first two seconds (pipeline warm-up, window appearing), then report.
DispatchQueue.main.asyncAfter(deadline: .now() + 2) { lock.lock(); stats.removeAll(); lock.unlock() }
DispatchQueue.main.asyncAfter(deadline: .now() + secs) {
  lock.lock(); let s = stats.sorted(); lock.unlock()
  let measured = secs - 2
  let total = s.reduce(0, +)
  func pct(_ p: Double) -> Double { s.isEmpty ? 0 : s[min(s.count - 1, Int(Double(s.count) * p))] }
  print(String(format: "scale %.0f  drawable %.0fx%.0f  frames/s %.1f  gpu ms/frame median %.3f p90 %.3f max %.3f  gpu ms/s %.1f",
               scale, scene.drawableSize.width, scene.drawableSize.height, Double(s.count) / measured, pct(0.5), pct(0.9), s.last ?? 0, total / measured))
  exit(0)
}
app.run()

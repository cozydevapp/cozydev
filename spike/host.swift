// cozydev spike, part 2 (throwaway): Ghostty's real terminal (GhosttyKit 1.4.0,
// built from source, unpatched) in a transparent view on top of our own scene
// layer, drawn at 1/scale and upscaled with nearest filtering.
//
// args: --scale 4 --fps 24 --night --opacity 0 --log /path/to/log
//   --preset day|cloudy|night  --dim 0..1 (the text area mixed toward the ink)
//   --extra file (lines appended to the Ghostty config)  --no-terminal
//   --shot file.png --after seconds (a shot of the window, then quit)  --size 1300x820
// The log gets one line every 5 s with the scene's own GPU time.
import AppKit
import GhosttyKit
import Metal
import QuartzCore

var opts: [String: String] = [:]
var flags: Set<String> = []
do {
  var it = CommandLine.arguments.dropFirst().makeIterator()
  while let a = it.next() {
    guard a.hasPrefix("--") else { continue }
    let k = String(a.dropFirst(2))
    if ["night", "no-terminal"].contains(k) { flags.insert(k) } else { opts[k] = it.next() }
  }
}
let scale = Double(opts["scale"] ?? "4")!
let fps = Float(opts["fps"] ?? "24")!
let opacity = opts["opacity"] ?? "0"
let logPath = opts["log"]
// Scene presets: the sun's height, the cloud cover and night.
let preset: (sun: Float, cloud: Float, night: Float) = {
  switch opts["preset"] {
  case "cloudy": return (0.18, 1.0, 0)
  case "night": return (0.18, 0.5, 1)
  case "day": return (0.18, 0.5, 0)
  default: return (0.18, 0.5, flags.contains("night") ? 1 : 0)
  }
}()
let dim = Float(opts["dim"] ?? "0")!
let size: NSSize = {
  let p = (opts["size"] ?? "1300x820").split(separator: "x").map { Double($0)! }
  return NSSize(width: p[0], height: p[1])
}()
let extra = opts["extra"].map { try! String(contentsOfFile: $0, encoding: .utf8) } ?? ""

// MARK: Ghostty

let configPath = NSTemporaryDirectory() + "cozydev-spike.ghostty"
try! """
background-opacity = \(opacity)
background = #0e1430
foreground = #f4f1ea
font-size = 13
cursor-style-blink = false
window-padding-x = 18
window-padding-y = 14
faint-opacity = 1
\(extra)
""".write(toFile: configPath, atomically: true, encoding: .utf8)

guard ghostty_init(UInt(CommandLine.argc), CommandLine.unsafeArgv) == GHOSTTY_SUCCESS else { fatalError("ghostty_init") }
let config = ghostty_config_new()!
ghostty_config_load_file(config, configPath)
ghostty_config_finalize(config)
// A config line Ghostty refuses would leave the default in place without a
// word, so every diagnostic is printed and the spike stops.
let diagnostics = ghostty_config_diagnostics_count(config)
for i in 0..<diagnostics {
  FileHandle.standardError.write((String(cString: ghostty_config_get_diagnostic(config, i).message) + "\n").data(using: .utf8)!)
}
if diagnostics > 0 { exit(2) }

var gApp: ghostty_app_t?
var gSurface: ghostty_surface_t?

var runtime = ghostty_runtime_config_s()
runtime.supports_selection_clipboard = false
runtime.wakeup_cb = { _ in DispatchQueue.main.async { if let a = gApp { ghostty_app_tick(a) } } }
runtime.action_cb = { _, _, action in
  if action.tag == GHOSTTY_ACTION_QUIT { DispatchQueue.main.async { NSApp.terminate(nil) }; return true }
  return false
}
runtime.read_clipboard_cb = { _, _, state, _, _, _ in
  guard let s = gSurface, let text = NSPasteboard.general.string(forType: .string) else { return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE }
  "text/plain".withCString { mime in
    text.withCString { data in
      var content = ghostty_clipboard_content_s(mime: mime, data: data, len: strlen(data))
      withUnsafePointer(to: &content) { cp in
        var done = ghostty_clipboard_complete_s(contents: cp, contents_len: 1, available: nil, available_len: 0, confirmed: true, remember: false)
        ghostty_surface_complete_clipboard_request(s, &done, state)
      }
    }
  }
  return GHOSTTY_CLIPBOARD_READ_STARTED
}
runtime.confirm_read_clipboard_cb = { _, _, state, _ in if let s = gSurface { ghostty_surface_deny_clipboard_request(s, state) } }
runtime.write_clipboard_cb = { _, _, contents, count, _ in
  guard let contents, count > 0, let data = contents[0].data else { return }
  let text = String(decoding: UnsafeRawBufferPointer(start: data, count: contents[0].len), as: UTF8.self)
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(text, forType: .string)
}
runtime.close_surface_cb = { _, _ in DispatchQueue.main.async { NSApp.terminate(nil) } }
gApp = ghostty_app_new(&runtime, config)

func mods(_ f: NSEvent.ModifierFlags) -> ghostty_input_mods_e {
  var m: UInt32 = GHOSTTY_MODS_NONE.rawValue
  if f.contains(.shift) { m |= GHOSTTY_MODS_SHIFT.rawValue }
  if f.contains(.control) { m |= GHOSTTY_MODS_CTRL.rawValue }
  if f.contains(.option) { m |= GHOSTTY_MODS_ALT.rawValue }
  if f.contains(.command) { m |= GHOSTTY_MODS_SUPER.rawValue }
  if f.contains(.capsLock) { m |= GHOSTTY_MODS_CAPS.rawValue }
  return ghostty_input_mods_e(m)
}

// Text for a key event, without control characters or AppKit's private-use
// function-key codepoints: Ghostty encodes those from the keycode.
func keyText(_ e: NSEvent) -> String? {
  guard let c = e.characters, !c.isEmpty else { return nil }
  if c.unicodeScalars.count == 1, let s = c.unicodeScalars.first {
    if s.value < 0x20 || s.value == 0x7f || (0xF700...0xF8FF).contains(s.value) { return nil }
  }
  return c
}

final class TerminalView: NSView {
  override var acceptsFirstResponder: Bool { true }
  override var isFlipped: Bool { false }

  func start() {
    var sc = ghostty_surface_config_new()
    sc.platform_tag = GHOSTTY_PLATFORM_MACOS
    sc.platform = ghostty_platform_u(macos: ghostty_platform_macos_s(nsview: Unmanaged.passUnretained(self).toOpaque()))
    sc.userdata = Unmanaged.passUnretained(self).toOpaque()
    sc.scale_factor = Double(window!.backingScaleFactor)
    if let cmd = opts["cmd"] { gSurface = cmd.withCString { c in sc.command = c; return ghostty_surface_new(gApp, &sc) } } else { gSurface = ghostty_surface_new(gApp, &sc) }
    sync()
    if let id = window?.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
      ghostty_surface_set_display_id(gSurface, id.uint32Value)
    }
    ghostty_app_set_focus(gApp, true)
    ghostty_surface_set_focus(gSurface, true)
  }

  func sync() {
    guard let s = gSurface else { return }
    let fb = convertToBacking(bounds)
    ghostty_surface_set_content_scale(s, fb.width / bounds.width, fb.height / bounds.height)
    ghostty_surface_set_size(s, UInt32(fb.width), UInt32(fb.height))
  }

  override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); sync() }

  private func key(_ action: ghostty_input_action_e, _ e: NSEvent, text: String?) {
    guard let s = gSurface else { return }
    var k = ghostty_input_key_s()
    k.action = action
    k.keycode = UInt32(e.keyCode)
    k.mods = mods(e.modifierFlags)
    k.consumed_mods = mods(e.modifierFlags.subtracting([.control, .command]))
    k.composing = false
    if let u = e.characters(byApplyingModifiers: [])?.unicodeScalars.first, u.value >= 0x20, !(0xF700...0xF8FF).contains(u.value) { k.unshifted_codepoint = u.value }
    if let text { text.withCString { k.text = $0; _ = ghostty_surface_key(s, k) } } else { _ = ghostty_surface_key(s, k) }
  }

  override func keyDown(with e: NSEvent) {
    if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "q" { NSApp.terminate(nil); return }
    key(e.isARepeat ? GHOSTTY_ACTION_REPEAT : GHOSTTY_ACTION_PRESS, e, text: keyText(e))
  }
  override func keyUp(with e: NSEvent) { key(GHOSTTY_ACTION_RELEASE, e, text: nil) }
  override func performKeyEquivalent(with e: NSEvent) -> Bool {
    guard window?.firstResponder === self, e.type == .keyDown else { return false }
    keyDown(with: e)
    return true
  }

  private func pos(_ e: NSEvent) {
    let p = convert(e.locationInWindow, from: nil)
    ghostty_surface_mouse_pos(gSurface, p.x, bounds.height - p.y, mods(e.modifierFlags))
  }
  override func mouseMoved(with e: NSEvent) { pos(e) }
  override func mouseDragged(with e: NSEvent) { pos(e) }
  override func mouseDown(with e: NSEvent) { window?.makeFirstResponder(self); pos(e); _ = ghostty_surface_mouse_button(gSurface, GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_LEFT, mods(e.modifierFlags)) }
  override func mouseUp(with e: NSEvent) { pos(e); _ = ghostty_surface_mouse_button(gSurface, GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_LEFT, mods(e.modifierFlags)) }
  override func scrollWheel(with e: NSEvent) {
    var x = e.scrollingDeltaX, y = e.scrollingDeltaY
    if e.hasPreciseScrollingDeltas { x *= 2; y *= 2 }
    ghostty_surface_mouse_scroll(gSurface, x, y, e.hasPreciseScrollingDeltas ? 1 : 0)
  }
  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    super.updateTrackingAreas()
  }
}

// MARK: Scene

let shader = try! String(contentsOfFile: (CommandLine.arguments[0] as NSString).deletingLastPathComponent + "/scene.metal", encoding: .utf8)
struct U { var size: SIMD2<Float>; var time: Float; var sun: Float; var cloud: Float; var night: Float; var dim: Float; var textRight: Float }
let device = MTLCreateSystemDefaultDevice()!
let library = try! device.makeLibrary(source: shader, options: nil)
let pd = MTLRenderPipelineDescriptor()
pd.vertexFunction = library.makeFunction(name: "vs")
pd.fragmentFunction = library.makeFunction(name: "fs")
pd.colorAttachments[0].pixelFormat = .bgra8Unorm
let pipeline = try! device.makeRenderPipelineState(descriptor: pd)
let queue = device.makeCommandQueue()!

final class SceneView: NSView {
  let scene = CAMetalLayer()
  var started = CACurrentMediaTime()
  var times: [Double] = []
  let lock = NSLock()
  override init(frame: NSRect) {
    super.init(frame: frame)
    scene.device = device
    scene.pixelFormat = .bgra8Unorm
    scene.isOpaque = true
    scene.magnificationFilter = .nearest
    layer = scene
    wantsLayer = true
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    let b = window?.backingScaleFactor ?? 2
    scene.contentsScale = b
    scene.drawableSize = CGSize(width: (bounds.width * b / scale).rounded(), height: (bounds.height * b / scale).rounded())
  }
  @objc func tick(_ l: CADisplayLink) {
    guard let d = scene.nextDrawable() else { return }
    var u = U(size: SIMD2(Float(scene.drawableSize.width), Float(scene.drawableSize.height)), time: Float(CACurrentMediaTime() - started), sun: preset.sun, cloud: preset.cloud, night: preset.night, dim: dim, textRight: 0.78)
    let cb = queue.makeCommandBuffer()!
    let rp = MTLRenderPassDescriptor()
    rp.colorAttachments[0].texture = d.texture
    rp.colorAttachments[0].loadAction = .dontCare
    rp.colorAttachments[0].storeAction = .store
    let enc = cb.makeRenderCommandEncoder(descriptor: rp)!
    enc.setRenderPipelineState(pipeline)
    enc.setFragmentBytes(&u, length: MemoryLayout<U>.stride, index: 0)
    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    enc.endEncoding()
    cb.addCompletedHandler { [weak self] b in
      guard let self else { return }
      self.lock.lock(); self.times.append((b.gpuEndTime - b.gpuStartTime) * 1000); self.lock.unlock()
    }
    cb.present(d)
    cb.commit()
  }
  func report() -> String {
    lock.lock(); let t = times.sorted(); times.removeAll(); lock.unlock()
    let total = t.reduce(0, +)
    let median = t.isEmpty ? 0 : t[t.count / 2]
    return String(format: "%@ scene frames %d (%.1f/s) median %.3f ms max %.3f ms, %.1f ms/s", ISO8601DateFormatter().string(from: Date()), t.count, Double(t.count) / 5, median, t.last ?? 0, total / 5)
  }
}

// MARK: Window

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect: NSRect(x: 80, y: 60, width: size.width, height: size.height), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
window.title = "cozydev spike"
let container = NSView(frame: window.contentView!.bounds)
container.autoresizingMask = [.width, .height]
window.contentView = container
let sceneView = SceneView(frame: container.bounds)
sceneView.autoresizingMask = [.width, .height]
container.addSubview(sceneView)
let term = TerminalView(frame: container.bounds)
term.autoresizingMask = [.width, .height]
if !flags.contains("no-terminal") { container.addSubview(term) }
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
if !flags.contains("no-terminal") {
  term.start()
  window.makeFirstResponder(term)
}
// A shot of this window alone, after the given time, and then quit.
if let shot = opts["shot"] {
  let after = Double(opts["after"] ?? "2")!
  Timer.scheduledTimer(withTimeInterval: after, repeats: false) { _ in
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l", String(window.windowNumber), shot]
    try! p.run()
    p.waitUntilExit()
    exit(p.terminationStatus == 0 ? 0 : 3)
  }
}
let link = sceneView.displayLink(target: sceneView, selector: #selector(SceneView.tick(_:)))
link.preferredFrameRateRange = CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
link.add(to: .main, forMode: .common)
// Pause the scene when the window is hidden behind others or minimized.
NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { _ in
  link.isPaused = !window.occlusionState.contains(.visible)
}
if let logPath {
  FileManager.default.createFile(atPath: logPath, contents: nil)
  let fh = FileHandle(forWritingAtPath: logPath)!
  Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in fh.write((sceneView.report() + "\n").data(using: .utf8)!) }
}
final class Delegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}
let delegate = Delegate()
app.delegate = delegate
app.run()

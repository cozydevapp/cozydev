import AppKit
// Draws a backdrop window and a borderless, nonactivating panel made as the app's panel is, then captures the region
// with screencapture for each pair of backdrop and form colour, black and white. Arguments: <folder> <dark|light>
// <width>x<height> <right|left> [<art folder>|none]. Without the fifth the panel casts macOS's own shadow; with an art
// folder it shows the app's pictures from there instead, as PanelSurface lays them; with none it casts no shadow, so
// the captures give the corner mask alone. scripts/panel-shadow/remake runs it.
final class P: NSPanel { override var canBecomeKey: Bool { false }; override var canBecomeMain: Bool { false } }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
if CommandLine.arguments.count > 2 { app.appearance = NSAppearance(named: CommandLine.arguments[2] == "light" ? .aqua : .darkAqua) }
let wh = CommandLine.arguments.count > 3 ? CommandLine.arguments[3].split(separator: "x").map { Double($0)! } : [240, 400]
let screen = NSScreen.main!.frame
let formRect = NSRect(x: 400, y: 200, width: wh[0], height: wh[1])
let pad = 60.0
let region = formRect.insetBy(dx: -pad, dy: -pad)
let back = NSWindow(contentRect: region.insetBy(dx: -40, dy: -40), styleMask: .borderless, backing: .buffered, defer: false)
back.hasShadow = false; back.level = .normal; back.isOpaque = true
let form = P(contentRect: formRect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
let own = CommandLine.arguments.count > 5
form.isOpaque = false; form.backgroundColor = .clear; form.hasShadow = !own; form.level = .normal
form.collectionBehavior = [.ignoresCycle, .canJoinAllApplications, .fullScreenNone]
let content = NSView(); content.wantsLayer = true
content.layer?.cornerRadius = 12; content.layer?.masksToBounds = true
content.layer?.maskedCorners = (CommandLine.arguments.count > 4 && CommandLine.arguments[4] == "left") ? [.layerMinXMinYCorner, .layerMinXMaxYCorner] : [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
let left = CommandLine.arguments.count > 4 && CommandLine.arguments[4] == "left"
let dark = CommandLine.arguments[2] != "light"
let artDir = CommandLine.arguments.count > 5 ? CommandLine.arguments[5] : ""
func art(_ part: String) -> CGImage { let u = URL(fileURLWithPath: "\(artDir)/panel-\(part)-\(dark ? "dark" : "light")\(left ? "-left" : "")@2x.png"); let s = CGImageSourceCreateWithURL(u as CFURL, nil)!; return CGImageSourceCreateImageAtIndex(s, 0, nil)! }
func artLayer(_ part: String, _ v: NSView) { v.wantsLayer = true; v.layerContentsRedrawPolicy = .never; let l = v.layer!; l.contentsGravity = .resize; l.contentsScale = 2; l.contentsCenter = CGRect(x: 110.0/222, y: 106.0/214, width: 2.0/222, height: 2.0/214); l.contents = art(part) }
let frameView = NSView(frame: NSRect(origin: .zero, size: formRect.size))
content.frame = frameView.bounds; frameView.addSubview(content)
if own && artDir != "none" {
  let rim = NSView(frame: frameView.bounds.insetBy(dx: -24, dy: -24)); artLayer("rim", rim); frameView.addSubview(rim)
  let shade = P(contentRect: formRect.insetBy(dx: -24, dy: -24), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  shade.isOpaque = false; shade.backgroundColor = .clear; shade.hasShadow = false
  let sv = NSView(); artLayer("shadow", sv); shade.contentView = sv
  form.addChildWindow(shade, ordered: .below)
}
form.contentView = frameView
back.orderFrontRegardless(); form.order(.above, relativeTo: back.windowNumber)
let dir = CommandLine.arguments[1]
let cases: [(String, NSColor, NSColor)] = [("bk_fk", .black, .black), ("bw_fk", .white, .black), ("bk_fw", .black, .white), ("bw_fw", .white, .white)]
var i = 0
func step() {
  guard i < cases.count else { exit(0) }
  let (name, b, f) = cases[i]; i += 1
  back.backgroundColor = b; content.layer?.backgroundColor = f.cgColor; form.invalidateShadow(); form.display(); back.display()
  DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
    // screencapture -R counts from the top-left of the main screen.
    let y = screen.height - region.maxY
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-R\(Int(region.minX)),\(Int(y)),\(Int(region.width)),\(Int(region.height))", "\(dir)/\(name).png"]
    try! p.run(); p.waitUntilExit(); step()
  }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { step() }
app.run()

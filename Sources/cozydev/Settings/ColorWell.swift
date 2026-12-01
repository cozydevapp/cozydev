import AppKit
import CozyCore
import SwiftUI

/// A colour well without alpha, which hands on each colour the panel sends while it is dragged; the app's pace holds
/// the reloads that follow. It shows `color`, so a colour the gate moved shows as it was taken.
struct ColorWell: NSViewRepresentable {
    let title: String
    let color: RGB
    let chosen: (RGB) -> Void

    func makeNSView(context: Context) -> NSColorWell {
        let well = NSColorWell(style: .default)
        well.supportsAlpha = false
        well.color = Self.nsColor(color)
        well.target = context.coordinator
        well.action = #selector(Coordinator.changed(_:))
        well.setAccessibilityLabel(title)
        return well
    }

    func updateNSView(_ well: NSColorWell, context: Context) {
        context.coordinator.chosen = chosen
        if Self.rgb(well.color) != color { well.color = Self.nsColor(color) }
        // A locked well takes nothing, but shows the file's colour at full strength, since that is what is drawn; its
        // row's lock and line say it is locked. SwiftUI may have set `isEnabled` already, so it is set here.
        let enabled = context.environment.isEnabled
        if !enabled, well.isActive { well.deactivate() }
        well.isEnabled = enabled
    }

    static func dismantleNSView(_ well: NSColorWell, coordinator: Coordinator) {
        well.deactivate()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSColorWell, context: Context) -> CGSize? {
        CGSize(width: 44, height: 22)
    }

    func makeCoordinator() -> Coordinator { Coordinator(chosen: chosen) }

    final class Coordinator: NSObject {
        var chosen: (RGB) -> Void

        init(chosen: @escaping (RGB) -> Void) { self.chosen = chosen }

        @objc func changed(_ well: NSColorWell) {
            guard let rgb = ColorWell.rgb(well.color) else { return }
            chosen(rgb)
        }
    }

    static func nsColor(_ c: RGB) -> NSColor {
        NSColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1)
    }

    /// The colour in sRGB at 8 bits, or nil for one that has no sRGB form (a pattern).
    static func rgb(_ color: NSColor) -> RGB? {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> UInt8 { UInt8(max(0, min(255, (v * 255).rounded()))) }
        return RGB(r: byte(c.redComponent), g: byte(c.greenComponent), b: byte(c.blueComponent))
    }
}

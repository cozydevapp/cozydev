import AppKit
import QuartzCore
import CozyCore

/// The developer view's layer over a window's scene: each stacked layer's box outlined, with its number at its
/// corner, and the HUD's lines in a panel at the top left. Core Animation draws it as any other layer of the
/// window, outside the scene's command buffers, so the guard never counts it.
///
/// It has the metal layer's frame. The boxes count their pixels down from the scene's top left, and the layer's
/// points count up from its bottom left unless the view's layer is flipped, so each is turned over by `flip`.
final class HUDOverlay {
    let layer = CALayer()
    private let boxes = CAShapeLayer()
    private let cached = CAShapeLayer()
    private let panel = CATextLayer()
    private var labels: [CATextLayer] = []

    static let font = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)

    init() {
        layer.zPosition = 1
        for (shape, color) in [(boxes, NSColor.systemYellow), (cached, NSColor.systemTeal)] {
            shape.fillColor = nil
            shape.strokeColor = color.withAlphaComponent(0.9).cgColor
            shape.lineWidth = 1
            layer.addSublayer(shape)
        }
        cached.lineDashPattern = [3, 2]
        panel.font = Self.font
        panel.fontSize = Self.font.pointSize
        panel.foregroundColor = NSColor.white.cgColor
        panel.backgroundColor = NSColor.black.withAlphaComponent(0.66).cgColor
        panel.isWrapped = false
        panel.alignmentMode = .left
        layer.addSublayer(panel)
    }

    /// Lays the view out for these rows and lines; `scale` is the backing scale, `points` the points a scene
    /// pixel of the base grid covers, and `flipped` whether the layer it sits in counts down from the top.
    func show(rows: [HUDRow], lines: [String], frame: CGRect, scale: CGFloat, points: CGFloat, flipped: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.frame = frame
        layer.contentsScale = scale
        let height = frame.height
        func flip(_ rect: CGRect) -> CGRect {
            flipped ? rect : CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
        }
        let stacked = CGMutablePath(), fromCache = CGMutablePath()
        var labelled: [(HUDRow, HUDRow.Box)] = []
        for row in rows {
            guard let box = row.box else { continue }
            let rect = flip(CGRect(
                x: CGFloat(box.x) * points + 0.5, y: CGFloat(box.y) * points + 0.5,
                width: max(CGFloat(box.width) * points - 1, 0), height: max(CGFloat(box.height) * points - 1, 0)))
            (row.state == .cached ? fromCache : stacked).addRect(rect)
            labelled.append((row, box))
        }
        boxes.frame = layer.bounds
        cached.frame = layer.bounds
        boxes.path = stacked
        cached.path = fromCache

        while labels.count < labelled.count {
            let label = CATextLayer()
            label.font = Self.font
            label.fontSize = Self.font.pointSize
            label.foregroundColor = NSColor.black.cgColor
            label.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.9).cgColor
            label.alignmentMode = .center
            layer.addSublayer(label)
            labels.append(label)
        }
        for (i, label) in labels.enumerated() {
            guard i < labelled.count else {
                label.isHidden = true
                continue
            }
            let (row, box) = labelled[i]
            label.isHidden = false
            label.contentsScale = scale
            label.string = "\(row.index)"
            label.backgroundColor = (row.state == .cached ? NSColor.systemTeal : NSColor.systemYellow)
                .withAlphaComponent(0.9).cgColor
            let width = CGFloat(String(row.index).count) * 7 + 4
            label.frame = flip(CGRect(x: CGFloat(box.x) * points, y: CGFloat(box.y) * points, width: width, height: 13))
        }

        let attributes: [NSAttributedString.Key: Any] = [.font: Self.font]
        let width = lines.map { ($0 as NSString).size(withAttributes: attributes).width }.max() ?? 0
        let lineHeight = ceil(Self.font.ascender - Self.font.descender + Self.font.leading)
        panel.string = lines.joined(separator: "\n")
        panel.contentsScale = scale
        panel.frame = flip(CGRect(x: 8, y: 8, width: ceil(width) + 4, height: CGFloat(lines.count) * lineHeight + 2))
        CATransaction.commit()
    }
}

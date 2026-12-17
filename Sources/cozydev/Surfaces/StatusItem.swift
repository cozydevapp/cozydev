import AppKit

/// cozydev's icon in the menu bar, made only when the app offers the scene's places outside the terminal. Its menu
/// is made anew each time it opens, by whoever made the icon.
final class StatusItem: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private let fill: (NSMenu) -> Void

    init(fill: @escaping (NSMenu) -> Void) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.fill = fill
        super.init()
        item.button?.image = Self.mark()
        item.button?.toolTip = "cozydev"
        let menu = NSMenu(title: "cozydev")
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) { fill(menu) }

    /// The app's mark as a template image: the icon's cabin with the prompt cut out of its wall, from the icon's
    /// drawing (site/src/img/icon.svg), in its 22-point box, so the menu bar tints it as it tints its own.
    static func mark() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            let scale = rect.width / 22
            let transform = AffineTransform(scaleByX: scale, byY: scale)
            let cabin = NSBezierPath()
            cabin.move(to: NSPoint(x: 10.9, y: 1.9))
            cabin.line(to: NSPoint(x: 14.4, y: 5.4))
            cabin.line(to: NSPoint(x: 14.4, y: 3.5))
            cabin.line(to: NSPoint(x: 16.5, y: 3.5))
            cabin.line(to: NSPoint(x: 16.5, y: 7.6))
            cabin.line(to: NSPoint(x: 20.9, y: 11.9))
            cabin.line(to: NSPoint(x: 19.2, y: 11.9))
            cabin.line(to: NSPoint(x: 19.2, y: 19.5))
            cabin.curve(to: NSPoint(x: 18.4, y: 20.3), controlPoint1: NSPoint(x: 19.2, y: 20.3),
                        controlPoint2: NSPoint(x: 19.2, y: 20.3))
            cabin.line(to: NSPoint(x: 3.5, y: 20.3))
            cabin.curve(to: NSPoint(x: 2.7, y: 19.5), controlPoint1: NSPoint(x: 2.7, y: 20.3),
                        controlPoint2: NSPoint(x: 2.7, y: 20.3))
            cabin.line(to: NSPoint(x: 2.7, y: 11.9))
            cabin.line(to: NSPoint(x: 1, y: 11.9))
            cabin.close()
            cabin.transform(using: transform)
            NSColor.black.setFill()
            cabin.fill()
            // The prompt, cut out of the wall.
            guard let context = NSGraphicsContext.current else { return true }
            context.compositingOperation = .clear
            let chevron = NSBezierPath()
            chevron.move(to: NSPoint(x: 5.6, y: 11.1))
            chevron.line(to: NSPoint(x: 8.8, y: 14.9))
            chevron.line(to: NSPoint(x: 5.6, y: 18.7))
            chevron.lineWidth = 2.1
            chevron.lineJoinStyle = .miter
            chevron.transform(using: transform)
            chevron.lineWidth = 2.1 * scale
            chevron.stroke()
            let cursor = NSBezierPath()
            cursor.move(to: NSPoint(x: 10.8, y: 18))
            cursor.line(to: NSPoint(x: 16.4, y: 18))
            cursor.transform(using: transform)
            cursor.lineWidth = 1.8 * scale
            cursor.stroke()
            context.compositingOperation = .sourceOver
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "cozydev"
        return image
    }
}

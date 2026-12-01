import Foundation

/// The widths in the tab row, which sits in the title bar beside the
/// window's buttons. The tabs share the room equally between 100 and 260 pt;
/// when they would be narrower, the row scrolls sideways. The `+` button
/// follows the last tab, and to its right there is always an empty part at
/// least `minEmptyWidth` wide, which moves the window: the tabs' names are
/// cut short before that part gets smaller. The update mark sits at the
/// right and folds to its compact form before the tabs narrow.
public struct TabRowLayout: Equatable, Sendable {
    public static let minTabWidth = 100.0
    public static let maxTabWidth = 260.0
    public static let spacing = 4.0
    public static let plusSize = 24.0
    /// Between the row and the window's right edge, and between the window's
    /// left edge and the first tab in full screen, where there are no buttons.
    public static let trailingInset = 8.0
    /// The part of the row that is neither a tab nor a button.
    public static let minEmptyWidth = 140.0

    /// The row's width, the window's.
    public let width: Double
    /// Where the first tab begins: after the window's buttons, or at
    /// `trailingInset` in full screen.
    public let leading: Double
    public let count: Int

    /// The widest the update mark may be (`markFull`) and the width it folds
    /// to (`markCompact`); 0 for no mark.
    public let markFull: Double
    public let markCompact: Double

    public init(width: Double, leading: Double, count: Int, markFull: Double = 0, markCompact: Double = 0) {
        self.width = width
        self.leading = leading
        self.count = count
        self.markFull = markFull
        self.markCompact = markCompact
    }

    public enum MarkForm: Equatable, Sendable { case none, compact, full }

    /// The room for tabs before any mark has taken its part, unclamped.
    private var rawRoom: Double {
        width - leading - Self.spacing - Self.plusSize - Self.minEmptyWidth - Self.trailingInset
    }

    private func taken(_ markWidth: Double) -> Double {
        markWidth > 0 ? markWidth + Self.spacing : 0
    }

    private func tabWidth(inRoom room: Double) -> Double {
        guard count > 0 else { return Self.maxTabWidth }
        let n = Double(count)
        let share = (room - Self.spacing * (n - 1)) / n
        return min(max(share, Self.minTabWidth), Self.maxTabWidth)
    }

    private func visibleWidth(inRoom room: Double) -> Double {
        guard count > 0 else { return 0 }
        let n = Double(count)
        return min(n * tabWidth(inRoom: room) + (n - 1) * Self.spacing, room)
    }

    /// The mark folds before the tabs narrow, and goes only when the room left
    /// beside it would be less than one tab at its narrowest. With many tabs
    /// the row scrolls and the mark stays, so a waiting version is still said.
    public var markForm: MarkForm {
        let compactRoom = rawRoom - taken(markCompact)
        guard markCompact > 0, compactRoom >= Self.minTabWidth else { return .none }
        let fullRoom = rawRoom - taken(markFull)
        let compact = max(0, compactRoom)
        if markFull > 0, fullRoom >= Self.minTabWidth,
           tabWidth(inRoom: fullRoom) == tabWidth(inRoom: compact),
           visibleWidth(inRoom: fullRoom) == visibleWidth(inRoom: compact) {
            return .full
        }
        return .compact
    }

    public var markWidth: Double {
        switch markForm {
        case .none: 0
        case .compact: markCompact
        case .full: markFull
        }
    }

    /// The mark's left edge in the row.
    public var markX: Double { width - Self.trailingInset - markWidth }

    /// The room for tabs once the `+` button, the mark and the empty part
    /// have theirs.
    public var room: Double {
        max(0, rawRoom - taken(markWidth))
    }

    public var tabWidth: Double { tabWidth(inRoom: room) }

    /// All the tabs side by side.
    public var rowWidth: Double {
        guard count > 0 else { return 0 }
        let n = Double(count)
        return n * tabWidth + (n - 1) * Self.spacing
    }

    /// How much of the row shows.
    public var visibleWidth: Double { min(rowWidth, room) }

    public var scrolls: Bool { rowWidth > visibleWidth }

    /// A tab's left edge in the row.
    public func slotX(_ index: Int) -> Double {
        Double(index) * (tabWidth + Self.spacing)
    }

    /// The place a dragged tab whose left edge is at `left` takes: the one
    /// its middle is over.
    public func index(forLeft left: Double) -> Int {
        guard count > 0 else { return 0 }
        let pitch = tabWidth + Self.spacing
        return min(max(Int(((left + tabWidth / 2) / pitch).rounded(.down)), 0), count - 1)
    }
}

/// How the tab row looks. By default there is no row: the window's buttons
/// and the tabs lie straight on the scene, each tab a small piece of dark
/// glass. When the `tabRowGlass` default is true, the same tabs sit on a row
/// of frosted glass with the scene behind it. Plan 7's settings window
/// exposes the switch; a new window reads it.
public enum TabRowStyle: Equatable, Sendable {
    case onScene, glassRow

    public static let glassKey = "tabRowGlass"

    public static func current(_ defaults: UserDefaults = .standard) -> TabRowStyle {
        defaults.bool(forKey: glassKey) ? .glassRow : .onScene
    }
}

/// How the selected tab stands out when the tabs lie on the scene, the
/// `tabLook` default: by default it is lighter, bluer
/// glass and the others' names dimmer. The other looks are a light tab with
/// dark text, as Safari's; a clear light edge around it; glass on the
/// selected tab only, the others being names on the sky; or no glass at
/// all, every tab see-through with a thin light edge. Anything else
/// gives the default. Plan 7 decides which of them its settings show; a new
/// window reads it. The glass row has a look of its own.
public enum TabLook: String, CaseIterable, Sendable {
    case lighter, light, outline, nameOnly, clear

    public static let key = "tabLook"

    public static func current(_ defaults: UserDefaults = .standard) -> TabLook {
        defaults.string(forKey: key).flatMap(TabLook.init(rawValue:)) ?? .lighter
    }
}

import Foundation

public struct Tab: Identifiable, Equatable, Codable {
    public let id: UUID
    /// What the terminal set.
    public var title: String
    /// What the user set; wins over `title`.
    public var customName: String?
    public var pwd: String?

    public init(id: UUID = UUID(), title: String = "", customName: String? = nil, pwd: String? = nil) {
        self.id = id
        self.title = title
        self.customName = customName
        self.pwd = pwd
    }

    /// The custom name, else the title, else the last path component of `pwd`, else `~`.
    public var displayName: String {
        if let customName, !customName.isEmpty { return customName }
        if !title.isEmpty { return title }
        if let pwd, !pwd.isEmpty {
            let last = (pwd as NSString).lastPathComponent
            if !last.isEmpty { return last }
        }
        return "~"
    }
}

/// The ordered tabs of one window and which of them is selected, with the Mac's
/// rules for adding, closing, selecting and moving.
public struct TabStrip: Equatable {
    public private(set) var tabs: [Tab]
    public private(set) var selectedID: Tab.ID?

    /// A selection that names no tab in `tabs` falls to the first tab, or
    /// to none in an empty strip. No selection stays no selection.
    public init(tabs: [Tab] = [], selectedID: Tab.ID? = nil) {
        self.tabs = tabs
        if let selectedID, !tabs.contains(where: { $0.id == selectedID }) {
            self.selectedID = tabs.first?.id
        } else {
            self.selectedID = selectedID
        }
    }

    public var selectedIndex: Int? {
        guard let selectedID else { return nil }
        return tabs.firstIndex { $0.id == selectedID }
    }

    private func index(of id: Tab.ID) -> Int? {
        tabs.firstIndex { $0.id == id }
    }

    /// Inserts right after the selected tab, or at the end when nothing is selected,
    /// and selects the new tab.
    public mutating func add(_ tab: Tab) {
        let at = selectedIndex.map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: at)
        selectedID = tab.id
    }

    /// Closes the tab. Closing the selected tab selects the one to its right, or else
    /// the one to its left. Returns the selection afterwards, nil when the strip is empty.
    @discardableResult
    public mutating func close(_ id: Tab.ID) -> Tab.ID? {
        guard let i = index(of: id) else { return selectedID }
        let wasSelected = id == selectedID
        tabs.remove(at: i)
        if wasSelected {
            if i < tabs.count {
                selectedID = tabs[i].id
            } else {
                selectedID = tabs.last?.id
            }
        }
        return selectedID
    }

    /// Selects the tab; an unknown id does nothing.
    public mutating func select(_ id: Tab.ID) {
        guard index(of: id) != nil else { return }
        selectedID = id
    }

    /// 1 to 8 are positions; 9 is always the last tab. Anything out of range does nothing.
    public mutating func select(number: Int) {
        guard (1...9).contains(number), !tabs.isEmpty else { return }
        if number == 9 {
            selectedID = tabs[tabs.count - 1].id
        } else if number <= tabs.count {
            selectedID = tabs[number - 1].id
        }
    }

    public mutating func selectNext() {
        step(1)
    }

    public mutating func selectPrevious() {
        step(-1)
    }

    private mutating func step(_ delta: Int) {
        guard !tabs.isEmpty else { return }
        guard let i = selectedIndex else {
            selectedID = tabs[delta > 0 ? 0 : tabs.count - 1].id
            return
        }
        selectedID = tabs[(i + delta + tabs.count) % tabs.count].id
    }

    /// Moves the tab to `index`, clamped to the bounds.
    public mutating func move(_ id: Tab.ID, to index: Int) {
        guard let from = self.index(of: id) else { return }
        let to = min(max(index, 0), tabs.count - 1)
        guard to != from else { return }
        let tab = tabs.remove(at: from)
        tabs.insert(tab, at: to)
    }

    /// Moves the tab by a signed offset, clamped to the bounds.
    public mutating func move(_ id: Tab.ID, by offset: Int) {
        guard let from = index(of: id) else { return }
        let (sum, overflow) = from.addingReportingOverflow(offset)
        move(id, to: overflow ? (offset > 0 ? tabs.count - 1 : 0) : sum)
    }

    /// Sets the user's name. Whitespace is trimmed and an empty result clears it.
    public mutating func rename(_ id: Tab.ID, to name: String?) {
        guard let i = index(of: id) else { return }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        tabs[i].customName = (trimmed?.isEmpty ?? true) ? nil : trimmed
    }

    /// Updates what the terminal reports; nil leaves a field unchanged.
    public mutating func update(_ id: Tab.ID, title: String? = nil, pwd: String? = nil) {
        guard let i = index(of: id) else { return }
        if let title { tabs[i].title = title }
        if let pwd { tabs[i].pwd = pwd }
    }
}

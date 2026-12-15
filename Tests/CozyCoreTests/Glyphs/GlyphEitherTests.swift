import Foundation
import Testing
@testable import CozyCore

/// Layers that exclude each other (R16): of an `either` group only the first member whose `when` holds shows, the group
/// takes one place of the stack, a cap on what a frame draws counts its largest member and the memory's cap every
/// member, and a group that does not fit is refused.
@Suite struct GlyphEitherTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Helpers

    /// A still of one put, in group `either` when it is given.
    static func still(_ name: String, when: [String] = [], either: String? = nil) -> GlyphEntry {
        var data = Data()
        GlyphCell.put(column: 4, row: 4, mark: .dot, size: 3, ink: 1, through: 0, ground: 0).append(to: &data)
        return .layer(GlyphLayer(
            name: name, kind: .still, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 1)], cells: data,
            when: when, either: either))
    }

    /// `entry`, a layer, in group `either` with `when`.
    static func member(_ entry: GlyphEntry, either: String, when: [String]) -> GlyphEntry {
        guard case .layer(var layer) = entry else { return entry }
        layer.either = either
        layer.when = when
        return .layer(layer)
    }

    /// A loop of one frame of `count` puts.
    static func loop(_ name: String, count: Int) -> GlyphEntry {
        var data = Data()
        for i in 0..<count {
            GlyphCell.put(column: i % 8, row: (i / 8) % 8, mark: .dot, size: 1, ink: 0, through: 0, ground: 0)
                .append(to: &data)
        }
        return .layer(GlyphLayer(
            name: name, kind: .loop, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: count)], cells: data))
    }

    private func world(nightness: Double) -> WorldSnapshot {
        WorldSnapshot(
            date: Self.now, sun: SkyPosition(elevation: nightness > 0.5 ? -20 : 30, azimuth: 180), arc: nil,
            moon: MoonState(position: SkyPosition(elevation: -10, azimuth: 0), illumination: 0.3, isWaxing: true),
            nightness: nightness, sky: .clear, greyness: 0, cover: 0.3, temperature: 10, wind: 0,
            precipitation: 0, storm: false, stormAmount: 0, aurora: 0, events: [], skyDays: [],
            occasion: nil, activity: .work, rainbow: false, comet: nil, iss: nil, fullMoon: false)
    }

    private func conditions(asking: Bool, night: Bool) -> GlyphConditions {
        var signals = SceneSignals()
        if asking {
            signals.waiting = .asking
            signals.waitingSince = Self.now
        }
        return GlyphConditions(world: world(nightness: night ? 1 : 0), signals: signals, at: Self.now)
    }

    private func refusal(_ theme: GlyphTheme) throws -> String? {
        let file = try GlyphFile.write(theme)
        let error = #expect(throws: GlyphFileError.self) { _ = try GlyphFile.read(file) }
        return error?.description
    }

    private func read(_ theme: GlyphTheme) throws -> GlyphTheme { try GlyphFile.read(GlyphFile.write(theme)) }

    private func used(_ row: String, _ theme: GlyphTheme) -> Int? {
        GlyphCaps.use(of: theme, fileBytes: 0).first { $0.name == row }?.used
    }

    // MARK: The player

    @Test func ofAGroupOnlyTheFirstMemberWhoseConditionHoldsShows() {
        let group = [
            Self.still("lamp", when: ["asking"], either: "window"),
            Self.still("moon", when: ["dark"], either: "window"),
            Self.still("sun", either: "window"),
        ]
        let theme = GlyphCloudTests.base(layers: group)
        let members: Set<String> = ["lamp", "moon", "sun"]
        func shows(_ theme: GlyphTheme, asking: Bool, night: Bool) -> [String] {
            var player = GlyphPlayer(theme: theme)
            let draws = player.step(tick: 0, conditions: conditions(asking: asking, night: night), still: true)
            let drawn = draws.map { theme.stack[$0.entry].name }.filter(members.contains)
            #expect(drawn == player.shown.filter(members.contains))
            return drawn
        }
        #expect(shows(theme, asking: true, night: true) == ["lamp"])
        #expect(shows(theme, asking: false, night: true) == ["moon"])
        #expect(shows(theme, asking: false, night: false) == ["sun"])

        // Without the member that always holds, a group none of whose members holds draws nothing.
        var without = theme
        without.stack.removeAll { $0.name == "sun" }
        #expect(shows(without, asking: false, night: false) == [])
    }

    // MARK: The stack

    @Test func aGroupTakesOnePlaceOfTheStack() throws {
        func theme(singles: Int) -> GlyphTheme {
            // `base` holds two singles of its own: the question and the alarm.
            let more = (0..<singles - 2).map { Self.still("single-\($0)") }
            let group = [
                Self.still("first", when: ["asking"], either: "row"),
                Self.still("second", when: ["dark"], either: "row"),
                Self.still("third", either: "row"),
            ]
            return GlyphCloudTests.base(layers: more + group)
        }
        let fits = theme(singles: GlyphCaps.stack - 1)
        #expect(try read(fits) == fits)
        #expect(used("stack entries", fits) == GlyphCaps.stack)

        let line = try refusal(theme(singles: GlyphCaps.stack))
        #expect(line?.contains("stack") == true && line?.contains("\(GlyphCaps.stack)") == true, "\(line ?? "")")
    }

    // MARK: The caps

    @Test func aCapOnWhatAFrameDrawsCountsAGroupsLargestMember() throws {
        // Two clouds in characters that together pass the cap on points gathered.
        let half = GlyphCaps.charCloudPoints / 2 + 1
        let near = GlyphCloudTests.lettered(half, name: "near"), far = GlyphCloudTests.lettered(half, name: "far")
        let apart = GlyphCloudTests.letteredTheme([near, far])
        let line = try refusal(apart)
        #expect(line?.contains("\(GlyphCaps.charCloudPoints)") == true, "\(line ?? "")")
        let grouped = GlyphCloudTests.letteredTheme([
            Self.member(near, either: "sky", when: ["dark"]), Self.member(far, either: "sky", when: []),
        ])
        #expect(try read(grouped) == grouped)
        #expect(used("points gathered", grouped) == half)

        // Two loops of cells, each at the cap on cells a frame.
        let full = GlyphCaps.cellsAFrame
        let ripples = Self.loop("ripples", count: full), reeds = Self.loop("reeds", count: full)
        let loops = try refusal(GlyphCloudTests.base(layers: [ripples, reeds]))
        #expect(loops?.contains("\(GlyphCaps.cellsAFrame)") == true, "\(loops ?? "")")
        let either = GlyphCloudTests.base(layers: [
            Self.member(ripples, either: "water", when: ["day"]), Self.member(reeds, either: "water", when: []),
        ])
        #expect(try read(either) == either)
        #expect(used("cells a frame", either) == full)
    }

    @Test func theMemorysCapCountsEveryMember() throws {
        let half = GlyphCaps.charCloudPoints / 2 + 1
        let near = GlyphCloudTests.lettered(half, name: "near"), far = GlyphCloudTests.lettered(half - 7, name: "far")
        let grouped = GlyphCloudTests.letteredTheme([
            Self.member(near, either: "sky", when: ["dark"]), Self.member(far, either: "sky", when: []),
        ])
        let alone = GlyphCloudTests.letteredTheme([])
        let members = [near, far].reduce(0) { sum, entry in
            guard case .layer(let layer) = entry else { return sum }
            return sum + layer.cells.count
        }
        let without = try #require(used("decoded bytes", alone))
        #expect(used("decoded bytes", grouped) == without + members)
    }

    // MARK: Refusals

    enum Misfit: String, CaseIterable, CustomTestStringConvertible {
        case together, always, clip, name
        var testDescription: String { rawValue }
    }

    @Test(arguments: Misfit.allCases)
    func aGroupThatDoesNotFitIsRefused(_ misfit: Misfit) throws {
        let layers: [GlyphEntry]
        let says: String
        switch misfit {
        case .together:
            layers = [
                Self.still("lamp", when: ["asking"], either: "window"), Self.still("between"),
                Self.still("sun", either: "window"),
            ]
            says = "next to each other"
        case .always:
            layers = [Self.still("lamp", either: "window"), Self.still("sun", when: ["dark"], either: "window")]
            says = "without when"
        case .clip:
            let clip = GlyphEntry.layer(GlyphLayer(
                name: "flash", kind: .clip, every: 1, frames: [GlyphFrame(first: 0, shades: 0, puts: 0)], cells: Data(),
                when: ["asking"], either: "window"))
            layers = [clip, Self.still("sun", either: "window")]
            says = "clip"
        case .name:
            layers = [Self.still("lamp", when: ["asking"], either: "Window!"), Self.still("sun", either: "Window!")]
            says = "Window!"
        }
        let line = try refusal(GlyphCloudTests.base(layers: layers))
        #expect(line?.contains(says) == true && line?.contains("either") == true, "\(line ?? "")")
    }
}

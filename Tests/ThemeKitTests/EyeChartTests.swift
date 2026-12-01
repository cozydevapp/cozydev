import Foundation
import Testing
@testable import ThemeKit

/// The eye chart's packets: one a case, a kind of picture and a planting, under names that give nothing away.
@Suite struct EyeChartTests {
    /// The chart reads only its region on each tick; that must be the same pixels as a crop of the whole frame, the
    /// figures' included, and a region over the frame's edge is clipped as a crop is.
    @Test func aRegionReadIsACropOfTheWholeFrame() throws {
        let planted = try BakedPlanted.shared.get()
        try Shot.withRenderer { renderer in
            let run = try StudioRun(file: planted.file, source: .recipe(try EyeChart.moment()), renderer: renderer)
            try run.advance(to: 0.5)
            let whole = try run.frame()
            for rect in [
                PixelRect(x: 192, y: 152, w: 32, h: 20), PixelRect(x: 0, y: 0, w: run.width, h: run.height),
                PixelRect(x: run.width - 10, y: run.height - 10, w: 30, h: 30),
            ] {
                #expect(try run.frame(in: rect) == whole.cropped(rect), "\(rect)")
            }
            // The man's box, so a figure drawn over the copy is in the region too.
            if let box = run.manBox() { #expect(try run.frame(in: box) == whole.cropped(box)) }
        }
    }

    @Test func thePacketsDoNotGiveThemselvesAway() throws {
        let planted = try BakedPlanted.shared.get()
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("eyes-\(UUID().uuidString)")
        let folder = try Shot.withRenderer { try EyeChart.write(scene: planted.file, out: out, renderer: $0) }
        let key = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("key.json"))) as? [String: [String: Any]])
        let packets = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("p-") }
        #expect(packets.count == 2 * EyeChart.cases.map(\.kinds.count).reduce(0, +))
        #expect(Set(packets) == Set(key.keys))
        for packet in packets {
            let files = try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(packet).path)
            #expect(try String(contentsOf: folder.appendingPathComponent(packet).appendingPathComponent("QUESTION.md"), encoding: .utf8) == EyeChart.question)
            for name in files + [packet] {
                for word in ["clean", "plant", "uneven", "held", "blink", "jump", "stray"] { #expect(!name.lowercased().contains(word), "\(name)") }
            }
        }

        // Each case's kinds have exactly one clean and one planted packet, every entry has all its fields, and every
        // picture keeps to the longest side.
        var byPair: [String: [String: String]] = [:]
        for (packet, entry) in key {
            let chartCase = try #require(entry["case"] as? String, "\(packet)")
            let kind = try #require(entry["kind"] as? String, "\(packet)")
            let planting = try #require(entry["planting"] as? String, "\(packet)")
            let ticks = try #require(entry["ticks"] as? [Int], "\(packet)")
            #expect(!ticks.isEmpty, "\(packet)")
            #expect(["clean", "planted"].contains(planting), "\(packet)")
            let pair = "\(chartCase) \(kind)"
            #expect(byPair[pair]?[planting] == nil, "two \(planting) packets for \(pair)")
            byPair[pair, default: [:]][planting] = packet
            let files = try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(packet).path)
            for name in files where name.hasSuffix(".png") {
                let picture = try Raster.load(folder.appendingPathComponent(packet).appendingPathComponent(name))
                #expect(max(picture.width, picture.height) <= Pictures.longestSide, "\(packet)/\(name)")
            }
        }
        let expected = Set(EyeChart.cases.flatMap { c in c.kinds.map { "\(c.name) \($0)" } })
        #expect(Set(byPair.keys) == expected)
        #expect(expected.count == 17)

        // The plant shows: for each case and kind the clean and the planted packet differ in at least one file.
        for (pair, packets) in byPair.sorted(by: { $0.key < $1.key }) {
            guard let clean = packets["clean"], let faulty = packets["planted"] else {
                Issue.record("\(pair) lacks a clean or a planted packet")
                continue
            }
            let cleanFolder = folder.appendingPathComponent(clean), faultyFolder = folder.appendingPathComponent(faulty)
            let names = try FileManager.default.contentsOfDirectory(atPath: cleanFolder.path).sorted()
            #expect(names == (try FileManager.default.contentsOfDirectory(atPath: faultyFolder.path).sorted()), "\(pair)")
            let differs = try names.contains { name in
                try Data(contentsOf: cleanFolder.appendingPathComponent(name))
                    != Data(contentsOf: faultyFolder.appendingPathComponent(name))
            }
            #expect(differs, "\(pair): the clean and the planted packets are the same")
        }
    }
}

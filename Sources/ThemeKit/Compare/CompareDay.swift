import CozyCore
import Foundation

/// `--day`: both renderers every so many minutes through the moment's day, and the dusk at shorter steps, as two
/// aligned strips of thumbnails, cozydev's row over solar-clawd's, so the palette's drift shows at a glance.
enum CompareDay {
    static func run(
        moment: CompareMoment, sceneFile: URL, solar: SolarPreview, dayStep: Double, twilightStep: Double, out: URL
    ) throws -> [String] {
        let date = String(moment.at.prefix(10))
        let zone = ShotOptions.stockholmZone
        let day = stride(from: 0.0, to: 1440, by: dayStep).map { Int($0) }
        // Sunset: the first minute after noon with the sun under the horizon.
        var sunset = 18 * 60
        for minute in (12 * 60)..<(24 * 60) {
            guard let at = ShotOptions.date(String(format: "%@T%02d:%02d", date, minute / 60, minute % 60), in: zone) else { continue }
            if Astro.sun(at: at, place: Astro.stockholm).elevation < 0 {
                sunset = minute
                break
            }
        }
        let dusk = stride(from: Double(sunset - 30), through: Double(sunset + 60), by: twilightStep).map { Int($0) }
        var files: [String] = []
        for (name, minutes) in [("day", day), ("dusk", dusk)] {
            var thumbs: [(String, Raster, Raster)] = []
            for minute in minutes where minute >= 0 && minute < 1440 {
                var m = moment
                let clock = String(format: "%02d:%02d", minute / 60, minute % 60)
                m.at = "\(date)T\(clock)"
                let a = try Compare.cozydevFrame(file: sceneFile, moment: m)
                let b = try Raster.load(try solar.render(m.solarArguments(), name: "\(name)-\(clock.replacingOccurrences(of: ":", with: ""))").png)
                let shrink = max(1, a.width / 240)
                thumbs.append((clock, a.shrunk(shrink), b.shrunk(shrink)))
            }
            var rows: [(String, Raster)] = []
            for start in stride(from: 0, to: thumbs.count, by: 12) {
                let chunk = thumbs[start..<min(start + 12, thumbs.count)]
                rows.append(("cozydev", CompareImages.strip(chunk.map { ($0.0, $0.1) })))
                rows.append(("solar-clawd", CompareImages.strip(chunk.map { ($0.0, $0.2) })))
            }
            let file = "day/\(name).png"
            try CompareImages.panels(rows, vertical: true).write(out.appendingPathComponent(file))
            files.append(file)
        }
        return files
    }
}

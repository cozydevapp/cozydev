import Foundation

extension Compare {
    /// The motion: N frames of both from the moment's time on, cropped to the cloud (or what --motion names),
    /// side by side in an animated PNG, and the cloud's per-frame displacement on both sides.
    static func runMotion(
        _ options: CompareOptions, moment: CompareMoment, sceneFile: URL, solar: SolarPreview, layout: CompareLayout,
        pick: CloudPick?, mask: PixelMask
    ) throws -> (String, [MeasureRow]) {
        let cloud = pick?.region
        let k = Double(moment.scale)
        let travel = CompareLayout.cloudSpeeds(width: layout.width, wind: moment.wind).upperBound * Double(options.frames) / options.fps
        var area: PointRect
        switch options.motion {
        case "full": area = PointRect(x: 0, y: 0, w: layout.width, h: layout.height)
        case "cloud":
            area = cloud.map { PointRect(x0: $0.x - 6, y0: $0.y - 6, x1: $0.maxX + travel + 6, y1: $0.maxY + 6) }
                ?? PointRect(x: 0, y: 0, w: layout.width, h: layout.height)
        default:
            if let part = ComparePart(rawValue: options.motion), let r = part.region(layout, cloud: cloud) {
                area = r
            } else {
                area = try CompareOptions.rect(options.motion, flag: "--motion")
            }
        }
        let p = area.pixels(moment.scale).clipped(Int(layout.width * k), Int(layout.height * k))
        let zoom = options.motion == "full" ? 1 : max(1, min(4, 1600 / max(p.w, 1)))
        let dir = options.out.appendingPathComponent("motion")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var pairs: [Raster] = []
        // Each frame's place, or nil where the cloud was not found in it, so a missed frame is a gap and never one
        // step twice as long.
        var positions: ([Double?], [Double?]) = ([], [])
        // Each side's cloud over the run, for its displacement, whatever the motion shows.
        func swept(_ box: PixelRect?) -> PixelRect? {
            box.map { PixelRect(x: $0.x - Int(6 * k), y: $0.y - Int(6 * k), w: $0.w + Int((travel + 12) * k), h: $0.h + Int(12 * k)) }
        }
        let cloudArea = swept(pick?.cozydev), solarCloudArea = swept(pick?.solar)
        for f in 0..<options.frames {
            var m = moment
            m.advance(by: Double(f) / options.fps)
            let a = try cozydevFrame(file: sceneFile, moment: m)
            let render = try solar.render(m.solarArguments(), name: String(format: "motion-%03d", f))
            let b = try Raster.load(render.png)
            let rows = 0..<a.width
            positions.0.append(cloudArea.flatMap { Measure.centroidX(a, area: $0, reference: rows, mask: mask) })
            positions.1.append(solarCloudArea.flatMap { Measure.centroidX(b, area: $0, reference: rows, mask: mask) })
            let ca = a.cropped(p).magnified(zoom), cb = b.cropped(p).magnified(zoom)
            try ca.write(dir.appendingPathComponent(String(format: "cozydev-%03d.png", f)))
            try cb.write(dir.appendingPathComponent(String(format: "solar-%03d.png", f)))
            let t = String(format: "%.3f", m.time)
            pairs.append(CompareImages.panels([("cozydev t = \(t) s", ca), ("solar-clawd t = \(t) s", cb)], vertical: ca.width > 2 * ca.height))
        }
        try CompareImages.apng(pairs, fps: options.fps, to: options.out.appendingPathComponent("motion.png"))
        var rows: [MeasureRow] = []
        if cloudArea != nil || solarCloudArea != nil {
            let mc = Measure.motion(positions.0), ms = Measure.motion(positions.1)
            let fps = options.fps
            rows = [
                MeasureRow("cloud", "motion: speed", "pt/s", cozydev: mc.map { $0.mean * fps / k }, solar: ms.map { $0.mean * fps / k },
                           tolerance: max(0.05, 0.05 * abs((ms?.mean ?? 0) * fps / k))),
                MeasureRow("cloud", "motion: median step", "pt", cozydev: mc.map { $0.median / k }, solar: ms.map { $0.median / k },
                           tolerance: max(0.005, 0.1 * abs((ms?.median ?? 0) / k))),
                MeasureRow("cloud", "motion: unevenness (sd/mean of steps)", "", cozydev: mc?.unevenness, solar: ms?.unevenness, tolerance: 0.15),
                MeasureRow("cloud", "motion: frames standing still", "share", cozydev: mc?.stalls, solar: ms?.stalls, tolerance: 0.1),
            ]
        }
        return ("motion.png", rows)
    }
}

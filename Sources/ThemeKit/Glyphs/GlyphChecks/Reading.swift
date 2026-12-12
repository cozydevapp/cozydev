import CozyCore
import Foundation
import SceneEngine

/// R1 and R-strip: the text over the scene stays readable. Format 1's measure (`Contrast.fifthPercentile` of
/// `Contrast.foreground`, without the rim and with the theme's rim at the hour, the higher of the two), taken over the
/// columns the text covers in the check's window of the density (`window(at:)`), which fails, and over the strip right of it, which only warns: in a
/// window narrower than the text and the strip the text reaches into the scene.
extension GlyphCheck {
    /// The findings for one frame with no signal, of those of R1 and R-strip in `rules`, at `at` (the moment as told),
    /// the text ending at `textRight` points.
    static func reading(_ image: RGBAImage, rim: Double, at: String, rules: Set<String>, textRight: Double) -> [Finding] {
        let edge = Int(textRight) * GlyphShot.scale
        var findings: [Finding] = []
        for (rule, rect, severity, place) in [
            ("R1", PixelRect(x: 0, y: 0, w: edge, h: image.height), Severity.fail, "under the text"),
            ("R-strip", PixelRect(x: edge, y: 0, w: image.width - edge, h: image.height), .warn, "over the strip"),
        ] where rules.contains(rule) && !rect.clipped(image.width, image.height).isEmpty {
            let part = GlyphShot.crop(image, to: rect)
            let bare = Contrast.fifthPercentile(text: Contrast.foreground, over: part, rimAlpha: 0)
            let rimmed = Contrast.fifthPercentile(text: Contrast.foreground, over: part, rimAlpha: rim)
            guard max(bare, rimmed) < Contrast.target else { continue }
            findings.append(Finding(
                rule: rule, severity: severity,
                detail: "\(at): #f4f1ea \(place) reaches \(Contrast.fixed(bare)) without the rim and "
                    + "\(Contrast.fixed(rimmed)) with its alpha \(Contrast.fixed(rim)), under \(Contrast.target)"))
        }
        return findings
    }
}

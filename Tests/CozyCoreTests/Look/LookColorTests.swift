import Testing
@testable import CozyCore

@Suite struct LookColorTests {
    @Test func contrastIsWCAGs() {
        let ink = RGB(hex: "#0e1430")!
        #expect(abs(ColorContrast.ratio(RGB(hex: "#ffffff")!, RGB(hex: "#000000")!) - 21) < 1e-9)
        #expect(abs(ColorContrast.ratio(RGB(hex: "#f4f1ea")!, ink) - 16.03) < 0.01)   // track 2's number
        #expect(ColorContrast.ratio(ink, RGB(hex: "#f4f1ea")!) == ColorContrast.ratio(RGB(hex: "#f4f1ea")!, ink))
    }

    @Test func aColourIsReadFromHexAndNothingElse() {
        #expect(RGB(hex: "#1d5236") == RGB(r: 0x1d, g: 0x52, b: 0x36) && RGB(hex: "#FA0")?.hex == "#ffaa00")
        for bad in ["", "blue", "#12", "1d5236", "#1d52361", "#gg0000", "rgb(1,2,3)"] { #expect(RGB(hex: bad) == nil, "\(bad)") }
    }

    @Test func aFaintTextColourIsMovedOnlyAsFarAsItMustBe() {
        let ink = RGB(hex: "#0e1430")!
        let faint = RGB(hex: "#646b96")!                      // the draft's colour 8, 3.5:1
        let got = LookGate.nearest(faint) { ColorContrast.ratio($0, ink) }
        #expect(ColorContrast.ratio(got, ink) >= LookGate.bar)
        #expect(ColorContrast.ratio(got.lightness(shiftedBy: -0.01), ink) < LookGate.bar)   // no further than needed
        let fine = RGB(hex: "#b9b7cf")!
        #expect(LookGate.nearest(fine) { ColorContrast.ratio($0, ink) } == fine)             // a colour that reads is left alone
    }

    @Test func againstAGreyNoColourReachesTheSearchEndsOnTheBestThereIs() {
        // Review Focus 1: white and black both give about 4.6 against this grey.
        let grey = RGB(hex: "#777777")!
        let got = LookGate.nearest(RGB(hex: "#ff0000")!) { ColorContrast.ratio($0, grey) }
        #expect(ColorContrast.ratio(got, grey) < LookGate.bar)
        #expect(ColorContrast.ratio(got, grey) >= max(ColorContrast.ratio(RGB(hex: "#ffffff")!, grey), ColorContrast.ratio(RGB(hex: "#000000")!, grey)) - 0.01)
    }

    @Test func movingLightnessKeepsTheHue() {
        let green = RGB(hex: "#1d5236")!, lighter = green.lightness(shiftedBy: 0.05)
        #expect(lighter.g > lighter.r && lighter.g > lighter.b && ColorContrast.ratio(lighter, green) > 1)
        #expect(RGB(hex: "#ffffff")!.lightness(shiftedBy: 0.5) == RGB(hex: "#ffffff")!)   // held at the end
    }
}

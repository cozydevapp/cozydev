import CozyCore
import Foundation
import Testing
@testable import ThemeKit

/// `cozydev-theme compare`'s moment: one set of flags, mapped to cozydev's shot and to solar-clawd's preview, and
/// refused where one side cannot honour it.
struct CompareMomentTests {
    @Test func defaultsAreTheCheckpointDayAtRetina() throws {
        let moment = try CompareMoment.parse([])
        #expect(moment.at == "2026-10-26T13:00")
        #expect(moment.time == 20)
        #expect(moment.width == 960 && moment.height == 600)
        #expect(moment.scale == 2)
        #expect(moment.cozydevArguments() == ["--at", "2026-10-26T13:00", "--time", "20", "--size", "960x600"])
        #expect(
            moment.solarArguments() == [
                "--at", "2026-10-26T13:00", "--time", "20", "--width", "1920", "--height", "1200", "--stage", "480",
                "--retina",
            ])
    }

    @Test func aKnownMomentMapsToBothSidesFlags() throws {
        let moment = try CompareMoment.parse([
            "--at", "2026-10-26T16:30", "--time", "22.5", "--size", "full", "--weather", "2,6,4,40", "--kp", "7",
            "--signals", "asking,urgent,fish=6,tool=edit,agents=2", "--light",
        ])
        #expect(
            moment.cozydevArguments() == [
                "--at", "2026-10-26T16:30", "--time", "22.5", "--size", "1512x982", "--weather", "2,6,4,40", "--kp", "7",
                "--signals", "asking,urgent,fish=6,tool=edit,agents=2", "--light",
            ])
        #expect(
            moment.solarArguments() == [
                "--at", "2026-10-26T16:30", "--time", "22.5", "--width", "3024", "--height", "1964", "--stage", "480",
                "--retina", "--weather", "2,6,4,40", "--kp", "7", "--waiting", "asking", "--urgent", "--fish", "6",
                "--tool", "edit", "--agents", "2", "--light",
            ])
        // cozydev's side goes through the shot's own reader unchanged.
        let options = try moment.shotOptions()
        #expect(options.width == 1512 && options.height == 982)
        #expect(options.seconds == 22.5)
        #expect(options.kp == 7)
        #expect(options.light)
    }

    @Test func doneAndOneXMap() throws {
        let moment = try CompareMoment.parse(["--signals", "done", "--scale", "1", "--size", "800x500"])
        #expect(moment.cozydevArguments().suffix(2) == ["--signals", "done"])
        #expect(
            moment.solarArguments() == [
                "--at", "2026-10-26T13:00", "--time", "20", "--width", "800", "--height", "500", "--stage", "240",
                "--waiting", "done",
            ])
    }

    @Test func stockholmIsTheOnlyPlace() throws {
        #expect(try CompareMoment.parse(["--place", "59.33,18.07"]).cozydevArguments().contains("--place") == false)
        #expect(try CompareMoment.parse(["--place", "stockholm"]).at == "2026-10-26T13:00")
        let error = #expect(throws: CompareError.self) { try CompareMoment.parse(["--place", "57.7,11.97"]) }
        #expect(error?.message.contains("Stockholm") == true)
        #expect(throws: CompareError.self) { try CompareMoment.parse(["--tz", "Europe/London"]) }
    }

    @Test func inputsOneSideCannotHonourAreRefused() throws {
        for (flags, word) in [
            (["--event", "kite"], "--event"),
            (["--iss"], "--iss"),
            (["--still"], "--still"),
            (["--coarse"], "--coarse"),
            (["--text"], "--text"),
            (["--rained", "20"], "--rained"),
            (["--signals", "asking,catch"], "catch"),
            (["--signals", "grill"], "grill"),
            (["--signals", "embers"], "embers"),
            (["--signals", "milestone"], "milestone"),
            (["--scale", "3"], "--scale"),
            (["--bogus"], "--bogus"),
        ] {
            let error = #expect(throws: CompareError.self, "\(flags)") { try CompareMoment.parse(flags) }
            #expect(error?.message.contains(word) == true, "\(flags): \(error?.message ?? "")")
        }
    }

    /// A catch or a grill is a scene on both sides: solar-clawd's preview plays it by --scene from its start that many
    /// seconds before --time, and the shot takes the catch at that age as a share of its script's length, and the
    /// grill from its clock's start, so a grill's age is --time. One fish of the catch is landed; frames of motion
    /// move the age with the time.
    @Test func aSceneMapsToBothSides() throws {
        var moment = try CompareMoment.parse(["--signals", "fish=3", "--scene", "catch@2.5"])
        moment.catchSeconds = 5
        #expect(moment.cozydevArguments().suffix(4) == ["--signals", "fish=3,catch", "--event-age", "0.5"])
        #expect(moment.solarArguments().suffix(4) == ["--scene", "catch:1@2.5", "--fish", "3"])
        moment.advance(by: 1)
        #expect(moment.time == 21 && moment.sceneAge == 3.5)
        #expect(moment.cozydevArguments().suffix(2) == ["--event-age", "0.7"])
        #expect(moment.solarArguments().contains("catch:1@3.5"))
        // Past its length the catch is over on both sides.
        moment.advance(by: 2)
        #expect(!moment.cozydevArguments().contains("--event-age"))
        #expect(moment.cozydevArguments().contains("fish=3"))
        #expect(!moment.solarArguments().contains("--scene"))

        // solar-clawd's mark counts a scene's age from the quarter second it began in (timeline.ts:368-372), so a
        // catch 0.3 s into a scene clock at 20 s is drawn there 0.5 s in; the shot is given that age.
        var early = try CompareMoment.parse(["--signals", "fish=3", "--scene", "catch@0.3"])
        early.catchSeconds = 5
        #expect(early.solarSceneAge == 0.5)
        #expect(early.cozydevArguments().suffix(2) == ["--event-age", "0.1"])
        #expect(early.solarArguments().contains("catch:1@0.3"))
        early.advance(by: 1.0 / 12)
        #expect(abs(early.solarSceneAge - (0.5 + 1.0 / 12)) < 1e-9)

        var grill = try CompareMoment.parse(["--time", "20", "--signals", "fish=9", "--scene", "grill"])
        #expect(grill.cozydevArguments().suffix(2) == ["--signals", "fish=9,grill"])
        #expect(grill.solarArguments().suffix(4) == ["--scene", "grill@20", "--fish", "9"])
        grill.advance(by: 0.5)
        #expect(grill.solarArguments().contains("grill@20.5"))

        for (flags, word) in [
            (["--scene", "ufo@2"], "--scene"), (["--scene", "catch"], "catch@"), (["--scene", "catch@-1"], "catch@"),
            (["--scene", "grill@5"], "grill"),
        ] {
            let error = #expect(throws: CompareError.self, "\(flags)") { try CompareMoment.parse(flags) }
            #expect(error?.message.contains(word) == true, "\(flags): \(error?.message ?? "")")
        }
        let told = #expect(throws: CompareError.self) { try CompareMoment.parse(["--signals", "catch"]) }
        #expect(told?.message.contains("--scene") == true)
    }

    @Test func badValuesAreRefusedByTheShotsReader() throws {
        #expect(throws: CompareError.self) { try CompareMoment.parse(["--at", "yesterday"]) }
        #expect(throws: CompareError.self) { try CompareMoment.parse(["--weather", "1,2"]) }
        #expect(throws: CompareError.self) { try CompareMoment.parse(["--kp", "12"]) }
        #expect(throws: CompareError.self) { try CompareMoment.parse(["--signals", "fish=11"]) }
        #expect(throws: CompareError.self) { try CompareMoment.parse(["--time"]) }
    }

    @Test func theAppSidesEnvironmentPinsTheSameMoment() throws {
        let moment = try CompareMoment.parse([
            "--at", "2026-10-26T23:00", "--weather", "0,5,2,10", "--kp", "3", "--signals", "asking",
        ])
        let env = try moment.appEnvironment()
        // Stockholm is on winter time from 25 October 2026.
        #expect(env["COZYDEV_SCENE_DATE"] == "2026-10-26T22:00:00Z")
        #expect(env["COZYDEV_WEATHER"] == "0,5,2,10")
        #expect(env["COZYDEV_KP"] == "3")
        #expect(env["COZYDEV_SCENE_SIGNALS"] == "asking")
        #expect(env["COZYDEV_WORLD"] == "offline")
        // The app's window is its own: a size it cannot take is refused.
        #expect(throws: CompareError.self) { try CompareMoment.parse(["--size", "full"]).appEnvironment() }
    }
}

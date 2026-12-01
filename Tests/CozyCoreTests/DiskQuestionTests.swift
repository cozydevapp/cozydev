import Foundation
import Testing
@testable import CozyCore

@Suite struct DiskQuestionTests {
    let home = URL(fileURLWithPath: "/Users/someone")
    var downloads: URL { home.appendingPathComponent("Downloads") }
    let running = CodeIdentity(identifier: "app.cozydev", team: "T", cdhash: "aa", build: 5, version: "1.0")
    let other = CodeIdentity(identifier: "app.cozydev", team: "T", cdhash: "bb", build: 4, version: "0.9")
    let signed = DiskPolicy(trashes: true, statsFile: true, proof: .signature, reveals: true)

    func image(file: String? = "/Users/someone/Downloads/cozydev.dmg", volume: String = "/Volumes/cozydev",
               name: String = "cozydev", app: CodeIdentity? = nil) -> MountedImage {
        MountedImage(volume: URL(fileURLWithPath: volume), name: name,
                     imageFile: file.map { URL(fileURLWithPath: $0) }, hasApp: true, app: app ?? running)
    }
    func step(_ images: [MountedImage], policy: DiskPolicy? = nil, exists: @escaping (URL) -> Bool = { _ in true }) -> DiskQuestion.Step {
        DiskQuestion.step(running: running, images: images, downloads: downloads, policy: policy ?? signed, fileExists: exists)
    }

    @Test func oneDiskOfOursWithItsFileInDownloadsIsOfferedEjectAndTrash() {
        let file = URL(fileURLWithPath: "/Users/someone/Downloads/cozydev.dmg")
        #expect(step([image()]) == .ask(volume: URL(fileURLWithPath: "/Volumes/cozydev"), form: .ejectAndTrash(file: file)))
    }

    @Test func theFileNamedIsTheOneBehindTheDisk() {
        let renamed = "/Users/someone/Downloads/cozydev (1).dmg"
        #expect(step([image(file: renamed)]) == .ask(volume: URL(fileURLWithPath: "/Volumes/cozydev"),
                                                      form: .ejectAndTrash(file: URL(fileURLWithPath: renamed))))
    }

    @Test func theAppIsSilentWithNoDiskOfOurs() {
        #expect(step([]) == .nothing)
        #expect(step([image(app: other)]) == .nothing)
        #expect(step([image(file: nil)]) == .nothing)
    }

    @Test func theAppIsSilentWithTwoDisksOfOurs() {
        #expect(step([image(), image(file: "/Users/someone/Downloads/cozydev (1).dmg", volume: "/Volumes/cozydev 1")]) == .nothing)
    }

    @Test func theAppIsSilentWhenTheFileIsGone() {
        #expect(step([image()], exists: { _ in false }) == .nothing)
    }

    @Test func aFileOutsideDownloadsIsNeverTouched() {
        for path in ["/Users/someone/Desktop/cozydev.dmg",
                     "/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/cozydev.dmg",
                     "/Volumes/Stick/Downloads/cozydev.dmg",
                     "/Users/someone/Downloads2/cozydev.dmg"] {
            var looked = false
            let result = step([image(file: path)], exists: { _ in looked = true; return true })
            #expect(result == .ask(volume: URL(fileURLWithPath: "/Volumes/cozydev"), form: .eject(reveal: nil)), "\(path)")
            #expect(!looked, "\(path)")
        }
    }

    @Test func aMacThatWouldAskAboutDownloadsOnlyEjectsAndShowsTheFile() {
        let file = URL(fileURLWithPath: "/Users/someone/Downloads/cozydev.dmg")
        let volume = URL(fileURLWithPath: "/Volumes/cozydev")
        var noTrash = signed; noTrash.trashes = false
        #expect(step([image()], policy: noTrash) == .ask(volume: volume, form: .eject(reveal: file)))
        // Without stat the file is never looked at, even when the volume is gone the question is still the plain one.
        var noStat = noTrash; noStat.statsFile = false
        var looked = false
        #expect(step([image()], policy: noStat, exists: { _ in looked = true; return false }) == .ask(volume: volume, form: .eject(reveal: file)))
        #expect(!looked)
        var noReveal = noStat; noReveal.reveals = false
        #expect(step([image()], policy: noReveal) == .ask(volume: volume, form: .eject(reveal: nil)))
    }

    @Test func aMacThatWouldAskAboutTheVolumeGoesByWhatItCanSeeWithoutReading() {
        let unread = MountedImage(volume: URL(fileURLWithPath: "/Volumes/cozydev"), name: "cozydev",
                                  imageFile: URL(fileURLWithPath: "/Users/someone/Downloads/cozydev.dmg"), hasApp: true, app: nil)
        var presence = signed; presence.proof = .presence
        #expect(DiskQuestion.ours(running: running, images: [unread], policy: presence) == [unread])
        var noApp = unread; noApp.hasApp = false
        #expect(DiskQuestion.ours(running: running, images: [noApp], policy: presence).isEmpty)
        var named = signed; named.proof = .name
        #expect(DiskQuestion.ours(running: running, images: [noApp], policy: named) == [noApp])
        var other = noApp; other.name = "Something"
        #expect(DiskQuestion.ours(running: running, images: [other], policy: named).isEmpty)
        #expect(DiskQuestion.ours(running: running, images: [unread], policy: signed).isEmpty)
    }

    @Test func onlyAStartFromApplicationsWithAFeedAsksAndCounts() {
        func counts(_ path: String, asks: Bool = true, asked: Bool = false, feed: Bool = true) -> Bool {
            DiskQuestion.counts(asks: asks, asked: asked, bundlePath: path, home: home, hasFeed: feed)
        }
        #expect(counts("/Applications/cozydev.app"))
        #expect(counts("/Users/someone/Applications/cozydev.app"))
        #expect(!counts("/Volumes/cozydev/cozydev.app"))
        #expect(!counts("/private/var/folders/8y/x/T/AppTranslocation/6F0C/d/cozydev.app"))
        #expect(!counts("/Users/someone/Desktop/cozydev.app"))
        #expect(!counts("/Users/someone/cozydev/build/cozydev.app"))
        #expect(!counts("/Applications/Utilities/cozydev.app"))
        #expect(!counts("/Applications/cozydev.app", feed: false))
        #expect(!counts("/Applications/cozydev.app", asks: false))
        #expect(!counts("/Applications/cozydev.app", asked: true))
    }

    struct Failure: Error {}

    @Test func aDiskThatWillNotEjectLosesNothing() {
        var trashed = false, revealed = false
        let volume = URL(fileURLWithPath: "/Volumes/cozydev")
        let file = URL(fileURLWithPath: "/Users/someone/Downloads/cozydev.dmg")
        for form in [DiskQuestion.Form.ejectAndTrash(file: file), .eject(reveal: file)] {
            let outcome = DiskQuestion.carryOut(form, volume: volume, eject: { _ in throw Failure() },
                                                trash: { _ in trashed = true }, reveal: { _ in revealed = true })
            #expect(outcome == .busy)
        }
        #expect(!trashed && !revealed)
    }

    @Test func aFileThatWillNotGoToTheTrashIsSaidSo() {
        let file = URL(fileURLWithPath: "/Users/someone/Downloads/cozydev.dmg")
        let outcome = DiskQuestion.carryOut(.ejectAndTrash(file: file), volume: URL(fileURLWithPath: "/Volumes/cozydev"),
                                            eject: { _ in }, trash: { _ in throw Failure() }, reveal: { _ in })
        #expect(outcome == .notTrashed)
    }

    @Test func aDiskThatEjectedIsFollowedByTheTrashOrTheReveal() {
        var order: [String] = []
        let file = URL(fileURLWithPath: "/Users/someone/Downloads/cozydev.dmg")
        let volume = URL(fileURLWithPath: "/Volumes/cozydev")
        #expect(DiskQuestion.carryOut(.ejectAndTrash(file: file), volume: volume, eject: { _ in order.append("eject") },
                                      trash: { _ in order.append("trash") }, reveal: { _ in order.append("reveal") }) == .done)
        #expect(DiskQuestion.carryOut(.eject(reveal: file), volume: volume, eject: { _ in order.append("eject") },
                                      trash: { _ in order.append("trash") }, reveal: { _ in order.append("reveal") }) == .done)
        #expect(order == ["eject", "trash", "eject", "reveal"])
    }
}

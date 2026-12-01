import Foundation
import Testing
@testable import CozyCore

/// Bundles here are signed ad hoc with `codesign`, as anyone can sign one without a certificate.
@Suite final class CodeSigningTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("signing-\(UUID().uuidString)")

    deinit { try? FileManager.default.removeItem(at: root) }

    func adHocBundle(identifier: String) throws -> URL {
        let app = root.appendingPathComponent("cozydev.app")
        let fm = FileManager.default
        try fm.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        try fm.copyItem(atPath: "/usr/bin/true", toPath: app.appendingPathComponent("Contents/MacOS/cozydev").path)
        let plist: [String: Any] = ["CFBundleIdentifier": identifier, "CFBundleExecutable": "cozydev",
                                    "CFBundleVersion": "99", "CFBundleShortVersionString": "9.9"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["-s", "-", "-f", "--identifier", identifier, app.path]
        sign.standardError = FileHandle.nullDevice
        try sign.run(); sign.waitUntilExit()
        #expect(sign.terminationStatus == 0)
        return app
    }

    /// A signature's team is only a field its signer wrote; without a certificate behind it, it is not ours.
    @Test func anAdHocSignatureThatClaimsOurTeamIsNotValidAsOurs() throws {
        let app = try adHocBundle(identifier: "app.cozydev")
        let read = try #require(CodeSigning.identity(of: app))
        #expect(CodeSigning.isValid(app, as: read))
        var claimed = read
        claimed.team = "TEAM123456"
        #expect(!CodeSigning.isValid(app, as: claimed))
    }
}

import Foundation
import Security

/// What a signed bundle says about itself.
public struct CodeIdentity: Equatable, Sendable {
    public var identifier: String   // the signature's identifier
    public var team: String?        // nil for an ad hoc signature
    public var cdhash: String       // hex
    public var build: Int           // CFBundleVersion
    public var version: String      // CFBundleShortVersionString

    public init(identifier: String, team: String?, cdhash: String, build: Int, version: String) {
        self.identifier = identifier
        self.team = team
        self.cdhash = cdhash
        self.build = build
        self.version = version
    }
}

public enum CodeSigning {
    /// Read from the bundle's signature and Info.plist; nil when either cannot be read. Validates nothing.
    public static func identity(of bundle: URL) -> CodeIdentity? {
        guard let code = staticCode(bundle), let signing = signing(of: code) else { return nil }
        // Info.plist is read as data rather than through Bundle, so that nothing of the bundle is cached or loaded.
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let buildText = plist["CFBundleVersion"] as? String, let build = Int(buildText),
              let version = plist["CFBundleShortVersionString"] as? String else { return nil }
        return CodeIdentity(identifier: signing.identifier, team: signing.team, cdhash: signing.cdhash,
                            build: build, version: version)
    }

    /// The signature is valid, nested code and every resource with it, and its cdhash is `identity`'s. When
    /// `identity` names a team, the signature must also come from a certificate Apple issued to that team: the team
    /// field alone is only what the signer wrote, and an ad hoc signature can write any.
    public static func isValid(_ bundle: URL, as identity: CodeIdentity) -> Bool {
        guard let code = staticCode(bundle) else { return false }
        var requirement: SecRequirement?
        if let team = identity.team {
            guard team.allSatisfy({ $0.isLetter || $0.isNumber }),
                  SecRequirementCreateWithString(
                      "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\"" as CFString, [], &requirement
                  ) == errSecSuccess else { return false }
        }
        // Nested code (Sparkle's framework and its helpers) is checked in full rather than given the basic check,
        // every architecture of a universal binary is checked, and a bundle laid out so that it could be tampered with is refused.
        let flags = SecCSFlags(rawValue: kSecCSCheckNestedCode | kSecCSCheckAllArchitectures | kSecCSStrictValidate)
        guard SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else { return false }
        return signing(of: code)?.cdhash == identity.cdhash
    }

    private static func staticCode(_ bundle: URL) -> SecStaticCode? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &code) == errSecSuccess else { return nil }
        return code
    }

    private static func signing(of code: SecStaticCode) -> (identifier: String, team: String?, cdhash: String)? {
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any],
              let identifier = dict[kSecCodeInfoIdentifier as String] as? String,
              let unique = dict[kSecCodeInfoUnique as String] as? Data else { return nil }
        let cdhash = unique.map { String(format: "%02x", $0) }.joined()
        return (identifier, dict[kSecCodeInfoTeamIdentifier as String] as? String, cdhash)
    }
}

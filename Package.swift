// swift-tools-version:6.2
import Foundation
import PackageDescription

// The debug build optimises the three heavy targets and QuickJS, so that the suite takes minutes; with
// COZYDEV_DEBUG_UNOPTIMIZED=1 in the environment it does not, for a session in lldb.
let unoptimized = ProcessInfo.processInfo.environment["COZYDEV_DEBUG_UNOPTIMIZED"] == "1"
let fastDebug: [SwiftSetting] = unoptimized ? [] : [.unsafeFlags(["-O"], .when(configuration: .debug))]
let fastDebugC: [CSetting] = unoptimized ? [] : [.unsafeFlags(["-O2"], .when(configuration: .debug))]

let package = Package(
    name: "cozydev",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "cozydev", targets: ["cozydev"]),
        .executable(name: "cozydev-theme", targets: ["cozydev-theme"]),
        .executable(name: "cozydev-hook", targets: ["cozydev-hook"]),
    ],
    targets: [
        // Built by scripts/ghostty.sh.
        .binaryTarget(name: "GhosttyKit", path: "build/ghostty/GhosttyKit.xcframework"),
        // The updater. scripts/bundle.sh puts Sparkle.framework in Contents/Frameworks, without its XPC services,
        // and its tools (generate_keys, sign_update, generate_appcast) lie at .build/artifacts/*/Sparkle/bin.
        .binaryTarget(
            name: "Sparkle",
            url: "https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-for-Swift-Package-Manager.zip",
            checksum: "4c2e48a3e50ebcc2c88a58a4c7264a1a99c3c31857ce754357afb9cdb323022a"),
        // Pure Swift. Imports neither AppKit nor GhosttyKit.
        .target(
            name: "CozyCore", resources: [.copy("Resources/Man"), .copy("Resources/Glyphs"), .copy("Resources/PanelShadow")], swiftSettings: fastDebug),
        // The only target that imports GhosttyKit.
        .target(
            name: "TerminalKit",
            dependencies: ["CozyCore", "GhosttyKit"],
            linkerSettings: [
                .linkedLibrary("c++"),
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("IOSurface"),
                .linkedFramework("Carbon"),
                .linkedFramework("UniformTypeIdentifiers"),
            ]
        ),
        // The animated scene behind the terminals, in its own Metal layer.
        // Never imports GhosttyKit.
        .target(
            name: "SceneEngine",
            dependencies: ["CozyCore"],
            resources: [.process("Shaders")],
            swiftSettings: fastDebug,
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
            ]
        ),
        // The app, the only target that links Sparkle; it finds the framework in Contents/Frameworks.
        .executableTarget(
            name: "cozydev", dependencies: ["CozyCore", "TerminalKit", "SceneEngine", "Sparkle"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        // Run by Claude Code's hooks: reads the hook's JSON and sends the app one line. CozyCore only, no AppKit,
        // so it starts quickly; scripts/bundle.sh puts it in Contents/Helpers.
        .executableTarget(name: "cozydev-hook", dependencies: ["CozyCore"]),
        // QuickJS-ng, vendored by scripts/quickjs-update.sh. Only the engine:
        // quickjs-libc, which gives scripts files, processes and timers, is
        // not vendored.
        .target(
            name: "CQuickJS",
            exclude: ["LICENSE", "VERSION"],
            cSettings: [
                .define("_GNU_SOURCE"),
                // QuickJS-ng narrows 64-bit integers on purpose throughout; the
                // warning is SwiftPM's default, not upstream's, and would bury
                // the test output in some three hundred lines.
                .disableWarning("shorten-64-to-32"),
            ] + fastDebugC
        ),
        // The bake, the checks, the renders and the cost runs. The only
        // target that links CQuickJS; the app never depends on it. Its shots
        // draw through the app's own SceneEngine, offscreen.
        // cozy.js, the library a theme is written against, runs before the theme's own sources; page.js is the script of the
        // page the theme tool makes. Fonts holds JetBrains Mono Regular, from which the bake draws a theme's characters.
        .target(
            name: "ThemeKit", dependencies: ["CozyCore", "CQuickJS", "SceneEngine"],
            resources: [.copy("Resources/cozy.js"), .copy("Resources/page.js"), .copy("Resources/Fonts")],
            swiftSettings: fastDebug),
        .executableTarget(name: "cozydev-theme", dependencies: ["ThemeKit", "CozyCore"]),
        .testTarget(
            name: "CozyCoreTests", dependencies: ["CozyCore"],
            resources: [.copy("World/Fixtures"), .copy("SceneDoc/Fixtures/minimal.scene.json"),
                .copy("SceneDoc/Fixtures/JSONTestSuite"), .copy("Fixtures/one-density.scene.bin"),
                .copy("Fixtures/hooks"), .copy("Fixtures/codex-rollout.jsonl"), .copy("Fixtures/codex-rollout.name"),
                .copy("Fixtures/claude-agents.json")]),
        .testTarget(name: "TerminalKitTests", dependencies: ["TerminalKit", "CozyCore"]),
        .testTarget(name: "SceneEngineTests", dependencies: ["SceneEngine", "CozyCore"], exclude: ["References"]),
        .testTarget(name: "ThemeKitTests", dependencies: ["ThemeKit", "CozyCore"], resources: [.copy("Fixtures")]),
    ],
    // Ghostty calls back on its own threads, and Swift 6's strict checking
    // would fight every callback.
    swiftLanguageModes: [.v5]
)

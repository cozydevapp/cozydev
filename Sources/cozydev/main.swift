import AppKit
import CozyCore
import TerminalKit

/// When the process started: a wait from before it was not seen arriving, and gets no swarm (`LightCues`).
let launched = Date()

// cozydev runs only from its app bundle: the terminal's TERM, terminfo and
// shell integration all come from the bundle's resources.
guard let resources = Bundle.main.resourceURL,
      FileManager.default.fileExists(
          atPath: resources.appendingPathComponent("terminfo/78/xterm-ghostty").path)
else {
    FileHandle.standardError.write(Data("cozydev must run from its app bundle: scripts/bundle.sh\n".utf8))
    exit(1)
}

// Whatever started cozydev (a terminal, an agent session) must not leak its
// markers into the shells in it: every terminal inherits this environment.
for name in ParentSession.namesToRemove(from: ProcessInfo.processInfo.environment) {
    unsetenv(name)
}

// Before any config exists: libghostty reads its resources directory once,
// when it starts, and the bundle's must win over whatever the environment had.
GhosttyRuntime.prepare(resourcesDirectory: resources.appendingPathComponent("ghostty"))

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

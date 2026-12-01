import Testing
@testable import CozyCore

@Suite struct ParentSessionTests {
    private func removed(_ names: [String], value: String = "x") -> Set<String> {
        let env = Dictionary(uniqueKeysWithValues: names.map { ($0, value) })
        return Set(ParentSession.namesToRemove(from: env))
    }

    @Test func claudeCodeMarkersGo() {
        let names = ["CLAUDECODE", "CLAUDE_CODE_CHILD_SESSION", "CLAUDE_CODE_MESSAGING_TOKEN",
                     "CLAUDE_EFFORT", "CLAUDE_PID", "AI_AGENT"]
        #expect(removed(names) == Set(names))
    }

    @Test func ghosttyVariablesGoExceptResourcesDir() {
        let env = ["GHOSTTY_SURFACE_ID": "1", "GHOSTTY_BIN_DIR": "/b",
                   "GHOSTTY_SHELL_FEATURES": "cursor", "GHOSTTY_RESOURCES_DIR": "/r"]
        #expect(Set(ParentSession.namesToRemove(from: env))
            == ["GHOSTTY_SURFACE_ID", "GHOSTTY_BIN_DIR", "GHOSTTY_SHELL_FEATURES"])
        #expect(ParentSession.scrubbed(env)["GHOSTTY_RESOURCES_DIR"] == "/r")
    }

    @Test func otherTerminalsVariablesGo() {
        let names = ["TERM_SESSION_ID", "ITERM_SESSION_ID", "ITERM_PROFILE", "KITTY_WINDOW_ID",
                     "WEZTERM_PANE", "VSCODE_INJECTION", "TMUX", "TMUX_PANE", "STY"]
        #expect(removed(names) == Set(names))
    }

    @Test func terminalIdentityGoes() {
        let names = ["TERM_PROGRAM", "TERM_PROGRAM_VERSION", "TERM", "COLORTERM"]
        #expect(removed(names) == Set(names))
    }

    @Test func gitEditorGoesOnlyAsClaudeCodesMarker() {
        #expect(removed(["GIT_EDITOR"], value: "true") == ["GIT_EDITOR"])
        #expect(removed(["GIT_EDITOR"], value: "vim").isEmpty)
        #expect(removed(["GIT_EDITOR"], value: "").isEmpty)
        #expect(removed(["GIT_EDITOR"], value: "true --wait").isEmpty)
    }

    @Test func everythingElseStays() {
        let env = ["PATH": "/usr/bin", "HOME": "/Users/v", "LANG": "sv_SE.UTF-8", "SHELL": "/bin/zsh",
                   "SSH_AUTH_SOCK": "/s", "EDITOR": "vim", "CLAUDE": "x", "TERMINFO": "/t",
                   "GIT_EDITOR": "vim", "__CFBundleIdentifier": "com.x"]
        #expect(ParentSession.namesToRemove(from: env).isEmpty)
        #expect(ParentSession.scrubbed(env) == env)
    }

    @Test func scrubbedKeepsTheRest() {
        let env = ["PATH": "/usr/bin", "HOME": "/h", "CLAUDECODE": "1", "TERM_PROGRAM": "x"]
        #expect(ParentSession.scrubbed(env) == ["PATH": "/usr/bin", "HOME": "/h"])
    }
}

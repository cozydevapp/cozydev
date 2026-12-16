import CozyCore
import SwiftUI

/// The agents: cozydev's hooks, the context's status line and cozydev's colours in Claude Code's settings, cozydev's
/// hooks in Codex's hooks file, and cozydev's own notifications. A switch is the consent, its line naming the file, and it shows what the file holds
/// now: hooks taken out by hand, or another theme picked in Claude Code, show as off the next time the pane is shown.
struct ClaudePane: View {
    @Bindable var model: SettingsModel

    var body: some View {
        SettingsForm {
            Section {
                SettingsRow(
                    title: String(localized: "Show Claude's tools and subagents"),
                    lines: model.claudeToolsLines
                ) {
                    HStack(spacing: 8) {
                        if model.claudeNewSignals {
                            Button(String(localized: "Turn On")) { model.turnOnNewSignals() }
                        }
                        Toggle(String(localized: "Show Claude's tools and subagents"), isOn: $model.claudeTools)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
                }
                SettingsRow(
                    title: String(localized: "Show Claude's context in the scene"),
                    lines: takenOver ? [String(localized: "Another status line has taken over")] : []
                ) {
                    HStack(spacing: 8) {
                        if takenOver {
                            Button(String(localized: "Reconnect")) { model.reconnectClaudeContext() }
                                .disabled(!model.contextSwitchable)
                        }
                        Toggle(String(localized: "Show Claude's context in the scene"), isOn: $model.claudeContext)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .disabled(!model.contextSwitchable)
                    }
                }
                SettingsRow(
                    title: String(localized: "Fit Claude's colors to cozydev"),
                    lines: [model.claudeColorsLine]
                ) {
                    Toggle(String(localized: "Fit Claude's colors to cozydev"), isOn: $model.claudeColors)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
            Section {
                SettingsRow(
                    title: String(localized: "Show Codex in the scene"),
                    lines: model.codexLines
                ) {
                    Toggle(String(localized: "Show Codex in the scene"), isOn: $model.codex)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
            Section {
                SettingsRow(
                    title: String(localized: "Notify when a tab waits or is done"),
                    lines: [String(localized: "The tab's dot and the man tell you already.")],
                    lock: model.lock(for: AgentNotificationSetting.key)
                ) {
                    Toggle(String(localized: "Notify when a tab waits or is done"), isOn: $model.agentNotifications)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            } footer: {
                SettingsFooter(text: String(localized: "Needs Claude Code 2.1.326 or later."))
            }
        }
    }

    private var takenOver: Bool { model.claudeRows.context == .takenOver }
}

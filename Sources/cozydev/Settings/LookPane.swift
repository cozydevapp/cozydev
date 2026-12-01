import AppKit
import CozyCore
import SwiftUI

/// Look: the part of the day with the theme's line, the preview of a tab over the theme at that part, and under it
/// the text's nine wells with the gate's line, the part's sky and shadow, the diff's two rows, and Reset. With
/// Claude Code on its own colours a line on top says so and offers cozydev's. A well the person's config file decides
/// shows the file's colour, locked.
struct LookPane: View {
    @Bindable var model: LookModel

    private static let textRoles: [LookRole] = [.text, .dim, .accent, .blue, .done, .warning, .error, .plan, .accept]
    private static let rowRoles: [LookRole] = [.added, .removed]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.claudeUsesCozydevs {
                SettingsGroup {
                    // The button is the switch's yes, so it carries the switch's line naming what it writes.
                    SettingsRow(title: String(localized: "Claude Code is using its own colors."),
                                lines: [model.settings.claudeColorsLine]) {
                        Button(String(localized: "Use cozydev's")) { model.useCozydevs() }
                    }
                    .groupRow()
                }
            }
            HStack {
                Picker(String(localized: "Part of the day"), selection: $model.part) {
                    ForEach(DayPart.allCases, id: \.self) { part in
                        Text(part.title).tag(part)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer(minLength: 12)
                if let line = model.themeLine {
                    Text(line).font(.caption).foregroundStyle(.secondary)
                }
            }
            LookPreviewHost(preview: model.preview)
                .frame(width: LookPreview.size.width, height: LookPreview.size.height)
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    heading(String(localized: "Colors"))
                    SettingsGroup { wells(Self.textRoles) }
                    // The line keeps its height when empty, so the pane does not jump when the gate speaks.
                    Text(model.note ?? " ")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    heading(model.part.title)
                    SettingsGroup {
                        SettingsRow(title: String(localized: "Sky"),
                                    lines: [String(localized: "Only dimmer than the theme draws it.")]) {
                            Slider(value: $model.sky, in: LookValues.skyRange).frame(width: 130)
                        }
                        .groupRow()
                        Divider()
                        SettingsRow(title: String(localized: "Shadow behind text"),
                                    lines: [String(localized: "Only stronger than the theme sets it.")]) {
                            Slider(value: $model.shadow, in: LookValues.shadowRange).frame(width: 130)
                        }
                        .groupRow()
                    }
                    heading(String(localized: "Added and removed rows")).padding(.top, 6)
                    SettingsGroup { wells(Self.rowRoles) }
                    Button(String(localized: "Reset to cozydev's Look")) { model.reset() }
                        .padding(.top, 4)
                    SettingsFooter(text: String(localized: "The colors reach Claude Code through its theme “cozydev”, and every program through the terminal's palette. Your config file wins over this window."))
                        .fixedSize(horizontal: false, vertical: true)
                    SettingsFooter(text: String(localized: "A few of Claude's hints follow Text. cozydev writes this theme again at each start; for colors of your own, save a copy under another name with\u{00A0}/\u{2060}theme in Claude Code."))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(width: SettingsPane.look.width)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: model.claudeUsesCozydevs) { _, _ in model.linesChanged?() }
    }

    private func heading(_ text: String) -> some View {
        Text(text).fontWeight(.semibold).padding(.horizontal, 4)
    }

    @ViewBuilder private func wells(_ roles: [LookRole]) -> some View {
        ForEach(Array(roles.enumerated()), id: \.element) { index, role in
            if index > 0 { Divider() }
            SettingsRow(title: role.title,
                        lock: model.isLocked(role) ? String(localized: "Set in your config file") : nil) {
                ColorWell(title: role.title, color: model.color(of: role)) { model.choose($0, for: role) }
            }
            .groupRow()
        }
    }
}

/// Holds the model's preview while there is one; an empty place of the same size while there is not.
private struct LookPreviewHost: NSViewRepresentable {
    let preview: LookPreview?

    func makeNSView(context: Context) -> NSView {
        NSView(frame: NSRect(origin: .zero, size: LookPreview.size))
    }

    func updateNSView(_ host: NSView, context: Context) {
        guard host.subviews.first !== preview else { return }
        host.subviews.forEach { $0.removeFromSuperview() }
        guard let preview else { return }
        preview.frame = host.bounds
        preview.autoresizingMask = [.width, .height]
        host.addSubview(preview)
    }
}

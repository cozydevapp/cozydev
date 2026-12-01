import SwiftUI

/// One row of a pane: its name with its control at the right, and the lines under them as wide as the row. A locked
/// row's control is greyed and shows the value that holds, and a line with a lock says why.
struct SettingsRow<Control: View>: View {
    let title: String
    var lines: [String] = []
    var lock: String?
    @ViewBuilder var control: () -> Control

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center) {
                Text(title)
                Spacer(minLength: 12)
                control().disabled(lock != nil)
            }
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let lock {
                Label(lock, systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// A pane's form: the system's grouped settings look, as wide as the window and as tall as its rows, never scrolled.
struct SettingsForm<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        Form { content() }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(width: SettingsLayout.width)
            .fixedSize(horizontal: false, vertical: true)
    }
}

enum SettingsLayout {
    /// The window's width in points, as in the sketch it was chosen from.
    static let width: CGFloat = 520
}

/// A group of rows outside a form, for a pane laid out in columns: the grouped settings look's box, the rows parted
/// by the caller's dividers, each row padded by `groupRow()`.
struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
    }
}

extension View {
    /// A row's room inside a `SettingsGroup`.
    func groupRow() -> some View {
        padding(.horizontal, 12).padding(.vertical, 3).frame(minHeight: 28)
    }
}

/// The line under a pane's last group.
struct SettingsFooter: View {
    let text: String

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }
}

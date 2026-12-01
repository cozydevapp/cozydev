import CozyCore
import SwiftUI

/// Tabs: how the selected tab stands out on the scene, and whether the tabs sit on a row of glass. Both change every
/// open window at once.
struct TabsPane: View {
    @Bindable var model: SettingsModel

    var body: some View {
        SettingsForm {
            Section {
                SettingsRow(title: String(localized: "Selected tab"), lock: model.lock(for: TabLook.key)) {
                    TabLookChoice(selection: $model.tabLook)
                }
                SettingsRow(title: String(localized: "Tabs on a row of glass"), lock: model.lock(for: TabRowStyle.glassKey)) {
                    Toggle(String(localized: "Tabs on a row of glass"), isOn: $model.tabRowGlass)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
        }
    }
}

/// The five looks of the selected tab as five small pictures, the chosen one ringed.
private struct TabLookChoice: View {
    @Binding var selection: TabLook

    var body: some View {
        HStack(spacing: 6) {
            ForEach(TabLook.allCases, id: \.self) { look in
                Button { selection = look } label: {
                    TabLookPicture(look: look)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(look == selection ? Color.accentColor : Color.primary.opacity(0.18),
                                              lineWidth: look == selection ? 2 : 0.5)
                        }
                }
                .buttonStyle(.plain)
                .help(look.name)
                .accessibilityLabel(look.name)
                .accessibilityAddTraits(look == selection ? .isSelected : [])
            }
        }
    }
}

/// A selected tab and another beside it on a night sky, painted as `TabItemView` paints the look on the scene.
private struct TabLookPicture: View {
    let look: TabLook

    private struct Paint {
        var fill: Color
        var edge: Color = .clear
        var edgeWidth: CGFloat = 0.75
        var text: Color
    }

    private static let dark = Color(red: 0.043, green: 0.059, blue: 0.165)

    private var selected: Paint {
        switch look {
        case .lighter: Paint(fill: Color(red: 0.27, green: 0.33, blue: 0.62).opacity(0.88), edge: .white.opacity(0.38), text: .white)
        case .light: Paint(fill: .white.opacity(0.86), text: Color(red: 0.07, green: 0.09, blue: 0.22))
        case .outline: Paint(fill: Color(red: 0.165, green: 0.192, blue: 0.376).opacity(0.69), edge: .white.opacity(0.8),
                             edgeWidth: 1.25, text: .white)
        case .nameOnly: Paint(fill: Self.dark.opacity(0.75), edge: .white.opacity(0.22), text: .white)
        case .clear: Paint(fill: .white.opacity(0.16), edge: .white.opacity(0.55), text: .white)
        }
    }

    private var other: Paint {
        switch look {
        case .lighter: Paint(fill: Self.dark.opacity(0.55), edge: .white.opacity(0.11), text: .white.opacity(0.6))
        case .light, .outline: Paint(fill: Self.dark.opacity(0.55), edge: .white.opacity(0.11), text: .white.opacity(0.72))
        case .nameOnly: Paint(fill: .clear, text: .white.opacity(0.9))
        case .clear: Paint(fill: .clear, edge: .white.opacity(0.28), text: .white.opacity(0.85))
        }
    }

    var body: some View {
        HStack(spacing: 3) {
            tab(selected)
            tab(other)
        }
        .padding(.horizontal, 5)
        .frame(width: 60, height: 32)
        .background(LinearGradient(colors: [Color(red: 0.153, green: 0.208, blue: 0.42), Color(red: 0.235, green: 0.31, blue: 0.561)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func tab(_ paint: Paint) -> some View {
        RoundedRectangle(cornerRadius: 3.5)
            .fill(paint.fill)
            .overlay { RoundedRectangle(cornerRadius: 3.5).strokeBorder(paint.edge, lineWidth: paint.edgeWidth) }
            .overlay { Capsule().fill(paint.text).frame(width: 11, height: 2) }
            .frame(height: 13)
    }
}

extension TabLook {
    /// The look's name, as the picture's tooltip and for VoiceOver.
    var name: String {
        switch self {
        case .lighter: String(localized: "Lighter")
        case .light: String(localized: "Light")
        case .outline: String(localized: "Outline")
        case .nameOnly: String(localized: "Name only")
        case .clear: String(localized: "Clear")
        }
    }
}

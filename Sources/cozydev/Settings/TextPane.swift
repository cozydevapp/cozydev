import CozyCore
import SwiftUI

/// Text: the face, its size and weight, which open tabs take at once through a reload of the config; how wide the
/// text may be and how much room the scene keeps, which open windows follow through the store; and the config file.
/// A row the person's config file decides shows the file's value, locked.
struct TextPane: View {
    @Bindable var model: SettingsModel

    var body: some View {
        SettingsForm {
            Section {
                SettingsRow(title: String(localized: "Font"), lock: model.lock(for: "fontFamily")) {
                    Picker(String(localized: "Font"), selection: $model.fontFamily) {
                        Text(String(localized: "Built in")).tag(String?.none)
                        Divider()
                        ForEach(families, id: \.self) { family in
                            Text(family).tag(String?.some(family))
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SettingsRow(title: String(localized: "Size"), lock: model.lock(for: "fontSize")) {
                    HStack(spacing: 10) {
                        // Without a step, so the track has no ticks; the model keeps whole points.
                        Slider(value: $model.fontSize, in: SettingsModel.sizes)
                            .frame(width: 180)
                        Text(Self.points(model.fontSize))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                SettingsRow(title: String(localized: "Thicker letters"), lock: model.lock(for: "fontThicken")) {
                    Toggle(String(localized: "Thicker letters"), isOn: $model.fontThicken)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
            Section {
                SettingsRow(title: String(localized: "Widest text"),
                            lines: [String(localized: "Wider windows give the rest to the scene.")],
                            lock: model.lock(for: TextWidth.columnsKey)) {
                    HStack(spacing: 6) {
                        Text(String(localized: "\(model.textColumns) columns")).monospacedDigit()
                        Stepper(String(localized: "Widest text"), value: $model.textColumns, in: 40...400, step: 10)
                            .labelsHidden()
                    }
                }
                SettingsRow(
                    title: String(localized: "Room for the scene"), lines: [String(localized: "For a window 600 points high; a glyph theme's window gives its scene more as it grows taller.")],
                    lock: model.lock(for: TextWidth.gapKey)
                ) {
                    HStack(spacing: 6) {
                        Text(String(localized: "\(Int(model.sceneGap)) pt")).monospacedDigit()
                        Stepper(String(localized: "Room for the scene"), value: $model.sceneGap, in: 0...600, step: 20)
                            .labelsHidden()
                    }
                }
            }
            Section {
                SettingsRow(
                    title: String(localized: "Config file"),
                    lines: [String(localized: "Everything else a terminal can be set to, by Ghostty's names. Its “theme” is a color theme for the text, not the scene.")]
                ) {
                    Button(String(localized: "Open…")) { model.openConfigFile?() }
                }
            }
        }
    }

    /// The installed families of fixed width, and the one in use when it is not among them (a family the file or the
    /// remote names), so the picker can show it.
    private var families: [String] {
        let installed = model.fixedPitchFamilies
        guard let shown = model.fontFamily, !installed.contains(shown) else { return installed }
        return [shown] + installed
    }

    private static func points(_ size: Double) -> String {
        size == size.rounded() ? "\(Int(size)) pt" : String(format: "%.1f pt", size)
    }
}

import CozyCore
import SwiftUI

/// Scene: how the scene moves, and which place its sun and weather are seen from. The theme itself is chosen in the
/// menu, which the place section's footer says. A package with an updater ends with its switch.
struct ScenePane: View {
    @Bindable var model: SettingsModel
    @FocusState private var cityFocused: Bool

    /// Which place is in use, the caption, and when the Mac's location is off, that.
    private var placeLines: [String] {
        [
            model.placeLine,
            String(localized: "For the sun, the moon and the weather. Your place goes to Open-Meteo for the weather, and a city's name as you type it. NOAA and CelesTrak are asked about the aurora and the space station, and are sent no place."),
        ] + (model.locationOffLine.map { [$0] } ?? [])
    }

    var body: some View {
        SettingsForm {
            Section {
                SettingsRow(
                    title: String(localized: "Motion"),
                    lines: [String(localized: "Still is one picture. cozydev starts in Still when Reduce Motion is on.")],
                    lock: model.lock(for: "motion")
                ) {
                    Picker(String(localized: "Motion"), selection: $model.motion) {
                        Text(String(localized: "Full")).tag(MotionSetting.full)
                        Text(String(localized: "Still")).tag(MotionSetting.still)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                SettingsRow(
                    title: String(localized: "Keep moving"),
                    lines: [String(localized: "Either way the scene stops when you are away, when the Mac runs warm and in Low Power Mode.")]
                        + (model.surfacesOffered
                            ? [String(localized: "Applies to terminal windows. A scene outside the terminal moves whenever it can be seen.")]
                            : []),
                    lock: model.lock(for: "saving")
                ) {
                    Picker(String(localized: "Keep moving"), selection: $model.saving) {
                        Text(String(localized: "Only in front and plugged in")).tag(SavingMode.saver)
                        Text(String(localized: "Also in the background and on battery")).tag(SavingMode.full)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                if model.surfacesOffered {
                    SettingsRow(
                        title: String(localized: "Start cozydev at login"),
                        lines: model.loginRefusal.map { [$0] } ?? [],
                        lock: model.loginCanChange ? nil : String(localized: "Not in a run with its own state")
                    ) {
                        Toggle(String(localized: "Start cozydev at login"), isOn: $model.startsAtLogin)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
                    SettingsRow(
                        title: String(localized: "Rest when covered"),
                        lines: [String(localized: "Turn off if a see-through window lies over the scene: it is then drawn all the time.")],
                        lock: model.lock(for: BackgroundSurface.restsKey)
                    ) {
                        Toggle(String(localized: "Rest when covered"), isOn: $model.backgroundRests)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
                }
                SettingsRow(
                    title: String(localized: "The scene follows"),
                    lines: [String(localized: "A theme made of glyphs can show every agent on this Mac, in cozydev or in another terminal. The man's themes follow the window's tabs.")],
                    lock: model.lock(for: SceneSourceSetting.key)
                ) {
                    Picker(String(localized: "The scene follows"), selection: $model.sceneSource) {
                        Text(String(localized: "This window's tabs")).tag(SceneSourceSetting.Source.tabs)
                        Text(String(localized: "Every agent on this Mac")).tag(SceneSourceSetting.Source.all)
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            Section {
                SettingsRow(
                    title: String(localized: "Place"),
                    lines: model.placeIsCity ? [] : placeLines
                ) {
                    Picker(String(localized: "Place"), selection: $model.placeIsCity) {
                        Text(String(localized: "Automatic")).tag(false)
                        Text(String(localized: "City")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                if model.placeIsCity {
                    SettingsRow(title: String(localized: "City"), lines: placeLines) {
                        // A grouped form draws a text field without a border, and with its label hidden an empty
                        // one is not there to see: it gets the border and a prompt of its own, and the cursor.
                        TextField(String(localized: "City"), text: $model.cityDraft, prompt: Text(String(localized: "City")))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 200)
                            .focused($cityFocused)
                            .onAppear { if model.cityDraft.isEmpty { cityFocused = true } }
                            .onSubmit { model.commitCity(fromReturn: true) }
                            .onChange(of: cityFocused) { _, focused in
                                if !focused { model.commitCity(fromReturn: false) }
                            }
                            .onChange(of: model.cityDraft) { _, _ in model.cityTyped() }
                    }
                    if !model.suggestions.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(model.suggestions) { suggestion in
                                Button(suggestion.line) { model.pick(suggestion) }
                                    .buttonStyle(.plain)
                                    .padding(.vertical, 2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                }
            } footer: {
                SettingsFooter(text: String(localized: "The scene itself is chosen under cozydev › Themes."))
            }
            if model.hasUpdater {
                Section {
                    SettingsRow(
                        title: String(localized: "Look for a new version once a day"),
                        lines: [String(localized: "Asks updates.cozydev.io. Nothing about you or your work is sent.")]
                    ) {
                        Toggle(String(localized: "Look for a new version once a day"), isOn: $model.checksForUpdates)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }
                } header: {
                    Text(String(localized: "Updates"))
                }
            }
        }
    }
}

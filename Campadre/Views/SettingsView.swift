import SwiftUI

/// The Settings window: how the app looks, how it's kept up to date, and what to do with the saved history.
struct SettingsView: View {
    @Environment(TravelStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @AppStorage(PreferenceKey.theme) private var theme = AppTheme.auto
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard
    @AppStorage(PreferenceKey.mapStyle) private var mapStyle = StateMapStyle.standard
    @AppStorage(PreferenceKey.longDrive) private var longDrive = PreferenceKey.usualLongDrive
    /// Its own, so the questions appear over this window.
    @State private var files: MapFiles
    @State private var isSettingHome = false
    @Bindable private var updates: AppUpdates

    init(store: TravelStore, updates: AppUpdates) {
        _files = State(initialValue: MapFiles(store: store))
        self.updates = updates
    }

    var body: some View {
        // Extra large text makes it taller than a small laptop's screen, so there it scrolls. The 40 leaves room for the title bar.
        CappedHeight(limit: (NSScreen.main?.visibleFrame.height ?? 800) - 40) { form }
            .fileWindows(for: files)
            .sheet(isPresented: $isSettingHome) { AddressSheet.home(in: store) }
    }

    private var form: some View {
        Form {
            Section {
                Picker("Theme", selection: $theme) {
                    ForEach(AppTheme.allCases) { Text($0.name) }
                }
                Picker("Text size", selection: $textSize) {
                    ForEach(TextSize.allCases) { Text($0.name) }
                }
                Picker("Maps", selection: $mapStyle) {
                    ForEach(StateMapStyle.allCases) { Text($0.name) }
                }
            } header: {
                Text("Appearance").text(.heading)
            }
            .pickerStyle(.segmented)

            Section {
                LabeledContent {
                    Button(sized: store.data.home == nil ? "Set…" : "Change…") { isSettingHome = true }
                        .accessibilityLabel(store.data.home == nil ? "Set home address" : "Change home address")
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Home address")
                        Text(store.data.home?.label ?? "Your trips will start from here.").note()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                Stepper(value: $longDrive, in: 1 ... 12) {
                    LabeledContent("Point out drives longer than", value: "\(longDrive) hour\(longDrive == 1 ? "" : "s")")
                }
            } header: {
                Text("Trips").text(.heading)
            }

            Section {
                Toggle(isOn: $updates.isAutomatic) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update automatically")
                        Text(updates.canInstall ? "Checks GitHub once a day. New versions install when you quit Campadre."
                            : "To get updates, quit Campadre, move it to your Applications folder and open it from there.").note()
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .disabled(!updates.canInstall)
                LabeledContent {
                    Button(sized: "Check for Updates…") { updates.check() }.disabled(!updates.canCheck)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AboutView.version)
                        Text(lastCheck).note()
                    }
                }
                row("See where Campadre comes from, and the work of others it uses.", "About Campadre") { openWindow(id: AboutView.window) }
            } header: {
                Text("Updates").text(.heading)
            }

            Section {
                row("Save a copy you can restore later, with your photos and home address.", "Back Up…") { files.backUp() }
                row("Replace your map with one you backed up.", "Restore…") { files.restore() }
                row("Save the states and places you've visited as a spreadsheet for Numbers or Excel.", "Export…") { files.export() }
                    .disabled(!files.canExport)
            } header: {
                Text("Your data").text(.heading)
            } footer: {
                Text("Your map has \(store.data.summary). It's stored only on this Mac.").note()
            }

            Section {
                row("Remove all states, places and trips. Your visit types and home address stay.", "Clear Map…") { files.clearMap() }
                    .disabled(files.isMapEmpty)
                row("Remove everything, home address included, and go back to the original visit types.", "Clear Everything…") { files.clearEverything() }
            } header: {
                Text("Clear data").text(.heading)
            }
        }
        .formStyle(.grouped)
        .text(.body)
        .frame(width: 480 + textSize.extraWidth * 1.8)
    }

    private var lastCheck: String {
        guard let date = updates.lastCheck else { return "Not checked yet" }
        let format = DateFormatter()
        format.dateStyle = .medium
        format.timeStyle = .short
        format.doesRelativeDateFormatting = true
        format.formattingContext = .middleOfSentence
        return "Last checked \(format.string(from: date))"
    }

    private func row(_ text: String, _ button: String, action: @escaping () -> Void) -> some View {
        LabeledContent {
            Button(sized: button, action: action)
        } label: {
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

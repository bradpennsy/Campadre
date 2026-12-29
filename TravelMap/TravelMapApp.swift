import SwiftUI

@main
struct TravelMapApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var store: TravelStore
    @State private var pin: PinDraft
    @State private var files: MapFiles
    @State private var window = MainWindow()
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    init() {
        let store = TravelStore(folder: TravelStore.defaultFolder)
        _store = State(initialValue: store)
        _pin = State(initialValue: PinDraft(store: store))
        _files = State(initialValue: MapFiles(store: store))
    }

    var body: some Scene {
        Window("Travel Map", id: MainWindow.id) {
            ContentView()
                .environment(store)
                .environment(pin)
                .environment(window)
                .frame(minWidth: 960 + textSize.extraWidth * 2, minHeight: 600)
                .fileWindows(for: files)
                .followsTheme()
                .onAppear { delegate.store = store }
        }
        .defaultSize(width: 1240, height: 780)
        .commands { AppCommands(store: store, files: files, window: window) }

        Window("Travel Map Help", id: HelpView.window) {
            HelpView().followsTheme()
        }
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        // The Help menu already opens it.
        .commandsRemoved()

        Settings {
            SettingsView(store: store)
                .environment(store)
                .followsTheme()
        }
    }
}

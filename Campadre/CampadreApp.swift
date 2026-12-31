import SwiftUI

@main
struct CampadreApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var store: TravelStore
    @State private var pin: PinDraft
    @State private var files: MapFiles
    @State private var planner: TripPlanner
    @State private var window = MainWindow()
    @State private var updates = AppUpdates()
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    init() {
        let store = TravelStore(folder: TravelStore.defaultFolder)
        _store = State(initialValue: store)
        _pin = State(initialValue: PinDraft(store: store))
        _files = State(initialValue: MapFiles(store: store))
        let drives = DriveTimes(folder: TravelStore.defaultFolder)
        // Quitting does this too, but not when the Mac loses power.
        drives.keepOnly(store.data.routes)
        _planner = State(initialValue: TripPlanner(store: store, drives: drives))
    }

    var body: some Scene {
        Window("Campadre", id: MainWindow.id) {
            ContentView()
                .environment(store)
                .environment(pin)
                .environment(planner)
                .environment(window)
                .frame(minWidth: 960 + textSize.extraWidth * 2, minHeight: 600)
                .fileWindows(for: files)
                .followsTheme()
                .onAppear {
                    delegate.store = store
                    delegate.unsaved = UnsavedWork(pin: pin, planner: planner)
                }
        }
        .defaultSize(width: 1240, height: 780)
        .commands { AppCommands(store: store, files: files, planner: planner, window: window, updates: updates) }

        Window("Campadre Help", id: HelpView.window) {
            HelpView().followsTheme()
        }
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        // The Help menu already opens it.
        .commandsRemoved()

        Window("About Campadre", id: AboutView.window) {
            AboutView().windowMinimizeBehavior(.disabled).followsTheme()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings {
            SettingsView(store: store, updates: updates)
                .environment(store)
                .followsTheme()
        }
    }
}

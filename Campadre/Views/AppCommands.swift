import AppKit
import SwiftUI

/// What the menu bar asks of the main window. The window answers each request as its count goes up.
@MainActor @Observable
final class MainWindow {
    static let id = "main"

    /// Whether a state is open, so there is a US map to go back to.
    var isShowingState = false
    var backRequests = 0
    var findRequests = 0
    /// The side of the app picked from the menu, until the window gets to it.
    var wanted: AppMode?
    /// What to do once it's there.
    var next: (() -> Void)?
}

/// The app's own menu bar commands.
struct AppCommands: Commands {
    let store: TravelStore
    let files: MapFiles
    let planner: TripPlanner
    let window: MainWindow
    let updates: AppUpdates

    @AppStorage(PreferenceKey.mode) private var mode = AppMode.visited
    @Environment(\.openWindow) private var openWindow
    @AppStorage(PreferenceKey.textSize) private var textSize = TextSize.standard

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Campadre", systemImage: "info.circle") { openWindow(id: AboutView.window) }
            Button("Check for Updates…", systemImage: "arrow.triangle.2.circlepath") { updates.check() }
                .disabled(!updates.canCheck)
        }
        CommandGroup(replacing: .newItem) {
            Button("New Trip…", systemImage: "plus") { onTrips { planner.newTrip() } }
                .keyboardShortcut("n")
        }
        CommandGroup(replacing: .importExport) {
            Button("Back Up…", systemImage: "externaldrive") { withWindow { files.backUp() } }
            Button("Restore from Backup…", systemImage: "clock.arrow.circlepath") { withWindow { files.restore() } }
            Divider()
            Button("Export Spreadsheet…", systemImage: "square.and.arrow.up") { withWindow { files.export() } }
                .disabled(!files.canExport)
        }
        CommandGroup(replacing: .undoRedo) {
            let editing = Editing(history: store.history)
            Button(editing.undoTitle, systemImage: "arrow.uturn.backward") { editing.undo() }
                .keyboardShortcut("z")
                .disabled(!editing.canUndo)
            Button(editing.redoTitle, systemImage: "arrow.uturn.forward") { editing.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!editing.canRedo)
        }
        CommandGroup(after: .textEditing) {
            Button("Find a Place", systemImage: "magnifyingglass") {
                // Help or Settings may be in front of it.
                openWindow(id: MainWindow.id)
                window.findRequests += 1
            }
            .keyboardShortcut("f")
        }
        SidebarCommands()
        CommandGroup(before: .toolbar) {
            Button("Visited", systemImage: "map") { show(.visited) }
                .keyboardShortcut("1")
            Button("Trips", systemImage: "point.topleft.down.to.point.bottomright.curvepath") { show(.trips) }
                .keyboardShortcut("2")
            Divider()
            Button("Back to US Map", systemImage: "chevron.backward") { window.backRequests += 1 }
                .keyboardShortcut("[")
                .disabled(!window.isShowingState)
            Divider()
            Button("Bigger Text", systemImage: "textformat.size.larger") { textSize = textSize.bigger ?? textSize }
                .keyboardShortcut("+")
                .disabled(textSize.bigger == nil)
            Button("Smaller Text", systemImage: "textformat.size.smaller") { textSize = textSize.smaller ?? textSize }
                .keyboardShortcut("-")
                .disabled(textSize.smaller == nil)
            Divider()
        }
        CommandMenu("Trip") {
            Group {
                Button("Add a Stop", systemImage: "mappin.and.ellipse") { onTrips { planner.place() } }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Edit Trip…", systemImage: "pencil") { onTrips { planner.editTrip() } }
                Button("Show Whole Trip", systemImage: "arrow.down.right.and.arrow.up.left") { onTrips { planner.showWholeTrip() } }
            }
            .disabled(planner.trip == nil)
            Divider()
            moveButton("Move Stop Up", systemImage: "arrow.up", by: -1).keyboardShortcut(.upArrow, modifiers: [.command, .option])
            moveButton("Move Stop Down", systemImage: "arrow.down", by: 1).keyboardShortcut(.downArrow, modifiers: [.command, .option])
        }
        CommandGroup(replacing: .help) {
            Button("Campadre Help", systemImage: "questionmark.circle") { openWindow(id: HelpView.window) }
                .keyboardShortcut("?")
        }
    }

    /// The file windows belong to the main one, which may have been closed.
    private func withWindow(_ action: @escaping () -> Void) {
        openWindow(id: MainWindow.id)
        Task { action() }
    }

    private func show(_ mode: AppMode) {
        openWindow(id: MainWindow.id)
        window.wanted = mode
    }

    /// Goes to the trips first. An unsaved pin is asked about on the way.
    private func onTrips(_ action: @escaping () -> Void) {
        window.next = action
        show(.trips)
    }

    private func moveButton(_ title: String, systemImage: String, by step: Int) -> some View {
        let stop = mode == .trips && planner.draft == nil ? planner.selection : nil
        return Button(title, systemImage: systemImage) { if let stop { planner.move(stop, by: step) } }
            .disabled(!(stop.map { planner.canMove($0, by: step) } ?? false))
    }
}

/// Decides what Undo and Redo act on: text being typed, or the map and any open pin, whichever changed last.
@MainActor
struct Editing {
    let history: UndoHistory
    var typing = Typing.shared

    /// Text being typed that changed after the latest step on the map.
    private func text(since step: UndoHistory.Step?) -> UndoManager? {
        guard let changed = typing.lastChange, changed > step?.date ?? .distantPast else { return nil }
        return typing.text?.undoManager
    }

    private var textUndo: UndoManager? { text(since: history.undos.last).flatMap { $0.canUndo ? $0 : nil } }
    private var textRedo: UndoManager? { text(since: history.redos.last).flatMap { $0.canRedo ? $0 : nil } }

    var canUndo: Bool { textUndo != nil || !history.undos.isEmpty }
    var canRedo: Bool { textRedo != nil || !history.redos.isEmpty }
    var undoTitle: String { title("Undo", textUndo != nil ? "Typing" : history.undos.last?.name) }
    var redoTitle: String { title("Redo", textRedo != nil ? "Typing" : history.redos.last?.name) }

    private func title(_ verb: String, _ change: String?) -> String { change.map { "\(verb) \($0)" } ?? verb }

    func undo() { if let textUndo { textUndo.undo() } else { history.undo() } }
    func redo() { if let textRedo { textRedo.redo() } else { history.redo() } }
}

/// Knows which text is being typed in, if any.
@MainActor @Observable
final class Typing {
    static let shared = Typing()

    @ObservationIgnored private(set) weak var text: NSTextView?
    /// When it last changed. Nil when nothing is being typed.
    private(set) var lastChange: Date?

    private init() {
        for name in [NSText.didChangeNotification, NSText.didEndEditingNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                // Delivered on the main thread, as asked for above.
                let view = note.object as? NSTextView
                let ended = note.name == NSText.didEndEditingNotification
                MainActor.assumeIsolated {
                    if !ended {
                        self?.text = view
                        self?.lastChange = .now
                    } else if self?.text === view {
                        self?.text = nil
                        self?.lastChange = nil
                    }
                }
            }
        }
    }
}

import AppKit

/// Makes sure the last changes are on disk before the app quits. The window itself asks about an unsaved pin.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var store: TravelStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SwiftUI brings a menu up to date only as it opens. Without this, pressing Command-Z could find Undo still turned off.
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains(.command) {
                for menu in NSApp.mainMenu?.items.compactMap(\.submenu) ?? [] { menu.delegate?.menuNeedsUpdate?(menu) }
            }
            return event
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard let store else { return }
        store.finishRename()
        while store.isUnsaved, askToTryAgain(store.problem) { store.retrySaving() }
        store.finishForGood()
    }

    private func askToTryAgain(_ problem: String?) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Your last changes aren't saved"
        alert.informativeText = (problem ?? "They couldn't be written to disk.") + " If you quit now, they will be lost."
        alert.addButton(withTitle: "Try Again")
        alert.addButton(withTitle: "Quit Anyway").hasDestructiveAction = true
        return alert.runModal() == .alertFirstButtonReturn
    }
}

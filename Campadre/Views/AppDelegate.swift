import AppKit

/// Makes sure nothing is lost when the app quits.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var store: TravelStore?
    var unsaved: UnsavedWork?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SwiftUI brings a menu up to date only as it opens. Without this, pressing Command-Z could find Undo still turned off.
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.modifierFlags.contains(.command) {
                for menu in NSApp.mainMenu?.items.compactMap(\.submenu) ?? [] { menu.delegate?.menuNeedsUpdate?(menu) }
            }
            return event
        }
    }

    /// The window's own question only comes up on the desktop in view. Quitting from the Dock or logging out while another app
    /// fills the screen would lose what's unsaved without a word.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let unsaved, !unsaved.isEmpty else { return .terminateNow }
        if !sender.isActive { sender.activate() }
        let choices = unsaved.choices
        let alert = NSAlert()
        alert.messageText = unsaved.question
        alert.informativeText = unsaved.detail
        for choice in choices { alert.addButton(withTitle: choice.title).hasDestructiveAction = choice.loses }
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        let answer = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        guard choices.indices.contains(answer) else { return .terminateCancel }
        choices[answer].action()
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard let store else { return }
        store.finishRename()
        while store.isUnsaved, askToTryAgain(store.problem) { store.retrySaving() }
        store.finishForGood()
        unsaved?.planner.drives.keepOnly(store.data.routes)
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

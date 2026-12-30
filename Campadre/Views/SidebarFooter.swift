import SwiftUI

/// The bottom of the sidebar: one way to add something, then Help and Settings.
struct SidebarFooter: View {
    let title: String
    let add: (() -> Void)?

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack {
            if let add { Button(title, systemImage: "plus", action: add) }
            Spacer()
            Button("Help", systemImage: "questionmark.circle") { openWindow(id: HelpView.window) }
                .labelStyle(.iconOnly)
                .help("How to use Campadre")
            SettingsLink { Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly) }
                .help("Settings")
        }
        .buttonStyle(.borderless)
        .padding(16)
    }
}

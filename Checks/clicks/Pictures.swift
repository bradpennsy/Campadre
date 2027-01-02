import AppKit
import SwiftUI
@main struct Main { @MainActor static func main() {
    let k = Kit(); let store = k.store, pin = k.pin, window = k.window
    if k.part != "first" { k.fill() }
    window.orderBack(nil); k.spin(2)
    switch k.part {
    case "first": k.shot("1-empty"); k.open("Missouri"); k.shot("2-state"); k.click(620, 420); k.spin(1.5); k.shot("3-new-pin")
    case "us":
        k.shot("us"); window.setContentSize(NSSize(width: 960, height: 600)); k.spin(1); k.shot("us-small")
        store.update { d in for (i, s) in StateAtlas.shared.states.enumerated() { d.setMark(d.types[i % 6].id, in: s.code, to: true) } }; k.spin(1); k.shot("us-small-full")
        window.setContentSize(NSSize(width: 1240, height: 780)); k.spin(1); k.shot("us-full")
    case "state": k.open("Missouri"); k.shot("state"); pin.edit(store.data.places[0]); k.spin(2); k.shot("edit"); if k.press("Move Pin") { k.shot("moving") }; pin.delete(); k.spin(1); k.shot("deleted")
    case "xl": k.shot("us"); k.open("Missouri"); k.shot("state"); pin.edit(store.data.places[0]); k.spin(1.5); k.shot("edit")
    case "windows":
        k.fillTrip(); for (n, v) in [("settings", AnyView(SettingsView(store: store, updates: AppUpdates()).environment(store).followsTheme())), ("help", AnyView(HelpView().followsTheme()))] {
            let w = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 540, height: 640), styleMask: [.titled, .closable], backing: .buffered, defer: false); w.title = n; let h = NSHostingView(rootView: v); w.contentView = h; w.orderBack(nil); k.spin(1)
            if n == "settings" { w.setContentSize(h.fittingSize) } else { w.setContentSize(NSSize(width: h.fittingSize.width > 0 ? max(540, h.fittingSize.width) : 540, height: 1500)) }; k.spin(0.6); k.shot(n, w)
        }
    case "why":
        // Every state opens from its label, and small ones from their side label.
        k.spin(0.5)
        for e in k.elements().filter({ $0.role == "AXButton" }).prefix(80) { print(e.label, "|", e.value, "|", Int(e.frame.minX - window.frame.minX), Int(window.frame.maxY - e.frame.midY)) }
        k.click(741, 580); k.wait(4) { window.title == "Texas" }; print("after click:", window.title)
    default: k.check(false, "there is a part called \(k.part)")
    }
    k.finish()
} }

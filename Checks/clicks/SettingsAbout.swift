import AppKit
import SwiftUI
@main struct Round4 { @MainActor static func main() {
    let k = Kit(), s = k.store; k.fillTrip()
    func show<V: View>(_ v: V, _ name: String, _ size: NSSize) -> NSWindow { let h = NSHostingView(rootView: v.environment(s).followsTheme()), w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -6000, y: -6000), size: size), styleMask: [.titled, .closable], backing: .buffered, defer: false); w.contentView = h; w.setContentSize(h.fittingSize); w.orderBack(nil); k.spin(1.2); k.shot(name, w); print(name, w.frame.size); return w }
    switch k.part {
    case "settings": let u = AppUpdates(), w = show(SettingsView(store: s, updates: u), "settings", NSSize(width: 600, height: 900)); k.check(k.says("Not checked yet", in: w), "says it hasn't checked"); u.check(); k.spin(0.5); k.check(k.says("Last checked today at", in: w), "then when it did", "\(k.texts(w))")
    case "readonly": let u = AppUpdates(); u.canInstall = false; u.canCheck = false; _ = show(SettingsView(store: s, updates: u), "readonly", NSSize(width: 600, height: 900))
    case "about": let w = show(AboutView(), "about", NSSize(width: 400, height: 400)); k.press("Credits", in: w); k.spin(1); if let c = w.attachedSheet { k.shot("credits", c); print("credits", c.frame.size) } else { k.check(false, "credits open") }
    default: k.check(false, "there is a part called \(k.part)")
    }
    k.finish()
} }

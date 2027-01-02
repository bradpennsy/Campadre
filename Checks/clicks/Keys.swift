import AppKit
import SwiftUI
@main struct Main { @MainActor static func main() {
    let k = Kit(); let window = k.window; k.fill(); window.orderBack(nil); k.spin(2)
    func who() -> String { guard let r = window.firstResponder else { return "nil" }; return String(String(describing: Swift.type(of: r)).prefix(70)) }
    func right() { k.key(124, "\u{F703}", [.function, .numericPad]) }
    print("full keyboard access:", NSApp.isFullKeyboardAccessEnabled, "start:", who())
    switch k.part {
    case "tab": window.makeFirstResponder(nil); for i in 1...8 { k.key(48, "\t"); k.spin(0.2); print("tab", i, who()) }
    case "loop": window.makeFirstResponder(nil); for i in 1...8 { window.selectNextKeyView(nil); k.spin(0.2); print("next", i, who()) }
    case "click":
        k.warmUp(); let l = k.usLayout(); k.click(l.x + 5, l.y + l.scale * 0.55); k.spin(0.3); print("after click:", who(), window.title); right(); right(); k.shot("after"); k.key(36, "\r"); k.wait(3) { window.title != "Campadre" }; print("title:", window.title)
    case "search":
        window.makeFirstResponder(k.searchBox()); k.spin(0.3); print("in search:", who()); for i in 1...6 { k.key(48, "\t"); k.spin(0.2); print("tab", i, who()); right(); if i == 1 { k.shot("s1") } }; k.shot("after")
    case "find":
        for (name, go) in [("from the search box", { window.makeFirstResponder(k.searchBox()) }), ("from the map", { window.makeFirstResponder(k.searchBox()); k.key(48, "\t") }), ("from nowhere", { window.makeFirstResponder(nil) }), ("after a click on the map", { k.warmUp(); let l = k.usLayout(); k.click(l.x + 5, l.y + l.scale * 0.55) })] as [(String, () -> Void)] {
            go(); k.spin(0.4); let was = who(); k.main.findRequests += 1; k.spin(0.5); k.check(window.firstResponder is NSText, "find " + name, "\(was) -> \(who())") }
        k.open("Missouri"); k.press("Table Rock State Park"); k.spin(1); if let notes = k.views().compactMap({ $0 as? NSTextView }).first(where: { !$0.isFieldEditor && $0.isEditable }) { window.makeFirstResponder(notes) }; k.main.findRequests += 1; k.spin(0.5); let f = k.searchBox(); k.check(f?.currentEditor() != nil && window.firstResponder === f?.currentEditor(), "find in a state, from the notes box", who())
    case "hover":
        // Tells the map's own tracking area that the mouse is over Missouri.
        k.warmUp(); let l = k.usLayout(), q = k.usPoint("MO", l), at = NSPoint(x: q.x, y: window.frame.height - q.y); var sent = 0
        for v in k.views() { for a in v.trackingAreas where a.options.contains(.mouseMoved) { let r = a.options.contains(.inVisibleRect) ? v.visibleRect : a.rect; if r.contains(v.convert(at, from: nil)), let o = a.owner as? NSResponder { sent += 1; o.mouseMoved(with: NSEvent.mouseEvent(with: .mouseMoved, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!) } } }
        k.spin(0.5); k.shot("hover"); print("sent to", sent)
    default: k.check(false, "there is a part called \(k.part)")
    }
    k.finish()
} }

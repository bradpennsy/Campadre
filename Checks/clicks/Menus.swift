import AppKit
import SwiftUI
import MapKit
@MainActor var caught: NSMenu?
@main struct Main { @MainActor static func main() {
    let part = CommandLine.arguments[3], home = URL(filePath: CommandLine.arguments[1]).appending(path: "map")
    if part.hasPrefix("real") { try? FileManager.default.createDirectory(at: home, withIntermediateDirectories: true); for f in (try? FileManager.default.contentsOfDirectory(at: URL(filePath: CommandLine.arguments[2]).deletingLastPathComponent().deletingLastPathComponent().appending(path: "realcopy"), includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.copyItem(at: f, to: home.appending(path: f.lastPathComponent)) } }
    let k = Kit(); let store = k.store, pin = k.pin, window = k.window
    if !part.hasPrefix("real") && part != "firstmin" { k.fill() }
    // Menus are caught before they would show on screen.
    let show: @convention(block) (AnyObject, NSMenuItem?, NSPoint, NSView?) -> Bool = { m, _, _, _ in nonisolated(unsafe) let menu = m as? NSMenu; MainActor.assumeIsolated { caught = menu }; return true }
    method_setImplementation(class_getInstanceMethod(NSMenu.self, NSSelectorFromString("popUpMenuPositioningItem:atLocation:inView:"))!, imp_implementationWithBlock(show))
    let context: @convention(block) (AnyObject, AnyObject, NSEvent, NSView) -> Void = { _, m, _, _ in nonisolated(unsafe) let menu = m as? NSMenu; MainActor.assumeIsolated { caught = menu } }
    method_setImplementation(class_getClassMethod(NSMenu.self, NSSelectorFromString("popUpContextMenu:withEvent:forView:"))!, imp_implementationWithBlock(context))
    NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { n in nonisolated(unsafe) let m = n.object as? NSMenu; MainActor.assumeIsolated { caught = m; RunLoop.main.add(Timer(timeInterval: 0.05, repeats: false) { _ in MainActor.assumeIsolated { caught?.cancelTrackingWithoutAnimation() } }, forMode: .common) } }
    window.orderBack(nil); k.spin(2); k.warmUp()
    func items(_ m: NSMenu) -> [String] { m.delegate?.menuNeedsUpdate?(m); m.update(); return m.items.filter { !$0.isSeparatorItem }.map { "\($0.title)\($0.state == .on ? " ✓" : "")\($0.isEnabled ? "" : " (off)")" } }
    func choose(_ m: NSMenu, _ t: String) { if let i = m.items.firstIndex(where: { $0.title.hasPrefix(t) }) { m.performActionForItem(at: i) } else { k.check(false, "menu has \(t)", "\(items(m))") }; k.spin(0.5) }
    func rightClick(_ p: CGPoint) -> NSMenu? {
        caught = nil; let at = NSPoint(x: p.x, y: window.frame.height - p.y)
        let e = NSEvent.mouseEvent(with: .rightMouseDown, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 900, clickCount: 1, pressure: 1)!
        var v = window.contentView!.superview!.hitTest(at); while let h = v { if let m = h.menu(for: e) { return m }; v = h.superview }; return caught
    }
    switch part {
    case "rightclick":
        let l = k.usLayout(); guard let m = rightClick(k.usPoint("TX", l)) else { k.check(false, "right-clicking Texas gives a menu"); break }
        print(items(m)); choose(m, "Boondocked"); k.check(store.data.marks(in: "TX").count == 1, "choosing a type marks Texas"); k.check(store.history.undos.last?.name == "Mark Texas", "and Undo knows it as", store.history.undos.last?.name ?? "-")
        if let m = rightClick(k.usPoint("MO", l)) { print(items(m)) }
        if let m = rightClick(k.chipPoint("DE", l)!) { print("DE", items(m).prefix(3)); choose(m, "Lived"); k.check(store.data.marks(in: "DE").count == 1, "side labels have the menu too") } else { k.check(false, "DE label has a menu") }
    case "rowmenu":
        guard let e = k.elements().filter({ $0.role.contains("enu") }).sorted(by: { $0.frame.midY > $1.frame.midY }).dropFirst(2).first else { k.check(false, "the … button is there"); break }
        print(e.role); let p = window.convertPoint(fromScreen: NSPoint(x: e.frame.midX, y: e.frame.midY)); k.click(p.x, window.frame.height - p.y); k.spin(0.5)
        guard let m = caught ?? rightClick(CGPoint(x: p.x - 120, y: window.frame.height - p.y)) else { k.check(false, "it opens a menu"); break }
        print(caught == nil ? "from right-click" : "from the button", items(m)); choose(m, "Move Up"); k.check(store.data.types[1].name == "Dry Camped", "Move Up moves it", "\(store.data.types.map(\.name))"); store.history.undo(); k.check(store.data.types[2].name == "Dry Camped", "Undo puts it back")
        choose(m, "Delete"); k.spin(0.8); k.check(store.data.types.count == 6 && window.attachedSheet != nil, "Delete asks what its places should become"); if let s = window.attachedSheet { k.shot("delete-type", s) }
    case "samemap":
        let was = store.data; k.shot("us"); k.spin(1.5); k.shot("us-later"); print("types", was.types.count, "places", was.places.count)
        for code in Set(was.places.map(\.stateCode)).sorted().prefix(3) { let s = StateAtlas.shared[code]!; k.open(s.name); k.shot("state-\(code)"); k.back() }
        k.check(store.data == was, "looking around changes nothing"); store.update("x") { $0.setMark($0.types[0].id, in: "AK", to: true) }; store.history.undo(); k.check(store.data == was, "a change and Undo give back exactly the same map")
        store.finishForGood(); k.spin(0.5); let again = TravelStore(folder: home, photos: PhotoFiles(folder: home.appending(path: "Photos")) { _ in }); k.check(again.data == was, "and the saved file reads back the same")
    case "firstmin": window.setContentSize(NSSize(width: 1120, height: 600)); k.spin(1); k.shot("first")
    case "editor": k.open("Missouri"); pin.edit(store.data.places[0]); k.spin(1.5); k.shot("edit"); pin.discard(); let w = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: 700, height: 900), styleMask: [.titled], backing: .buffered, defer: false); let h = NSHostingView(rootView: SettingsView(store: store, updates: AppUpdates()).environment(store).followsTheme()); w.contentView = h; w.orderBack(nil); k.spin(1); w.setContentSize(h.fittingSize); k.spin(0.6); k.shot("settings", w)
    default: k.check(false, "there is a part called \(k.part)")
    }
    k.finish()
} }

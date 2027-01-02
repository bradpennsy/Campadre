import AppKit
import SwiftUI
import MapKit
// Home and starting points, on a made-up map with a famous public address. Drives come from a stand-in: 60 mph as the crow flies.
@MainActor var caught: NSMenu?
@main struct Main { @MainActor static func main() {
    let live = CommandLine.arguments[3] == "look"
    let k = live ? Kit() : Kit(find: { a, b in let m = MKMapPoint(a).distance(to: MKMapPoint(b)); return Drive(seconds: m / 18, meters: m, line: [[a.latitude, a.longitude], [b.latitude, b.longitude]]) })
    let part = k.part, p = k.planner, s = k.store, today = CalendarDay.today
    let kc = StartPoint(name: "1 Arrowhead Dr", address: "1 Arrowhead Dr, Kansas City, MO 64129", latitude: 39.0489, longitude: -94.4839)
    let tulsa = StartPoint(name: "Tulsa", address: "Tulsa, OK", latitude: 36.154, longitude: -95.993)
    k.fillTrip()
    if part != "none" { s.update { $0.home = kc }; s.history.clear() }
    if part == "long" { s.update { d in
        func st(_ n: String, _ c: String, _ a: Double, _ b: Double) -> Stop { Stop(stateCode: c, name: n, latitude: a, longitude: b, nights: 2) }
        d.trips = [Trip(name: "Ahead", start: today.adding(10), stops: [st("Santa Fe", "NM", 35.687, -105.938), st("Moab", "UT", 38.573, -109.549)])] }; s.history.clear() }
    UserDefaults.standard.set("trips", forKey: "mode")
    k.window.setContentSize(NSSize(width: 1240, height: part == "look" ? 860 : 1050)); k.window.orderBack(nil); k.spin(2.5); k.warmUp()
    func field(_ w: NSWindow, _ start: String) -> NSTextField? { k.views(w).compactMap { $0 as? NSTextField }.first { $0.isEditable && ($0.placeholderString ?? $0.placeholderAttributedString?.string ?? "").hasPrefix(start) } }
    func find(_ text: String, in w: NSWindow, expecting: String) { guard let f = field(w, "Type a") else { return k.check(false, "the address box", "\(k.views(w).compactMap { ($0 as? NSTextField)?.placeholderString })") }
        w.makeFirstResponder(f); for n in 1 ... 6 { f.currentEditor()?.selectAll(nil); f.currentEditor()?.insertText(n % 2 == 1 ? text : text + " "); k.wait(9) { k.elements(w).contains { $0.role == "AXButton" && $0.label.contains(expecting) } || k.says("Search isn't working", in: w) }; if !k.says("Search isn't working", in: w) { break }; print("    no connection, try", n + 1); k.spin(1) }; k.spin(0.8); k.shot("results-\(text.prefix(4))", w)
        (w.firstResponder as? NSTextView)?.insertNewline(nil); k.wait(10) { k.element("Save", role: "AXButton", in: w)?.enabled == true }; k.spin(0.5) }
    // Menus are caught as they open, and their items chosen without showing them.
    NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { n in nonisolated(unsafe) let m = n.object as? NSMenu; MainActor.assumeIsolated { caught = m; RunLoop.main.add(Timer(timeInterval: 0.05, repeats: false) { _ in MainActor.assumeIsolated { caught?.cancelTrackingWithoutAnimation() } }, forMode: .common) } }
    func choose(_ title: String, in w: NSWindow) { caught = nil; guard let e = k.elements(w).last(where: { $0.role == "AXMenuButton" }) else { return k.check(false, "the menu") }
        let q = w.convertPoint(fromScreen: NSPoint(x: e.frame.midX, y: e.frame.midY)); k.click(q.x, w.frame.height - q.y, w); k.spin(0.5); guard let m = caught else { return k.check(false, "the menu opens", "\(e.frame)") }
        m.delegate?.menuNeedsUpdate?(m); m.update(); let names = m.items.filter { !$0.isSeparatorItem }.map { "\($0.title)\($0.state == .on ? " ✓" : "")" }; print("    menu:", names); guard let i = m.items.firstIndex(where: { $0.title == title }) else { return k.check(false, "menu item \(title)", "\(names)") }; m.performActionForItem(at: i); k.spin(0.8) }
    let first = p.trip!.stops[0]
    switch part {
    case "none":
        let without = k.window.subtitle; k.check(k.says("Set Home Address…") && p.start == nil, "without a home, the list offers to set it", without); k.shot("offer")
        k.press("Set Home Address…"); k.spin(1); guard let w = k.window.attachedSheet else { k.check(false, "the address window opens"); break }
        k.check(k.element("Save", role: "AXButton", in: w)?.enabled == false && !k.says("Remove", in: w), "there is nothing to save or remove yet"); find("1 Arrowhead Drive, Kansas City", in: w, expecting: "Arrowhead")
        k.check(k.says("Arrowhead", in: w) && k.element("Save", role: "AXButton", in: w)?.enabled == true, "Return picks the first address and shows it", "\(k.texts(w))"); k.spin(9); k.shot("chosen", w); k.press("Save", in: w); k.spin(1.5)
        k.check(s.data.home.map { abs($0.latitude - 39.05) < 0.05 && abs($0.longitude + 94.48) < 0.05 } ?? false, "it's saved, in the right spot", "\(s.data.home.debugDescription)"); print("   ", s.data.home?.label ?? "-")
        k.check(k.window.attachedSheet == nil && k.says("Home") && !k.says("Set Home Address…"), "the trip now starts from Home"); k.wait(4) { s.data.home.map { k.drives.drive(from: $0, to: first) != nil } ?? true }; k.spin(0.5)
        k.check(k.window.subtitle != without && k.window.subtitle.hasPrefix("8 stops"), "the miles go up, and the stops stay the same", "\(without) > \(k.window.subtitle)"); k.shot("home"); s.history.undo(); k.spin(0.6); k.check(s.data.home == nil && k.window.subtitle == without && k.says("Set Home Address…"), "Undo takes it all back", k.window.subtitle)
    case "form":
        k.wait(4) { k.window.subtitle.contains("miles") }; let from = k.window.subtitle; k.press("Change where this trip starts"); k.spin(0.8); guard let w = k.window.attachedSheet else { k.check(false, "Change opens the trip form"); break }; k.shot("form", w)
        choose("The First Stop", in: w); k.press("Save", in: w); k.spin(1); k.check(p.trip?.origin == .firstStop && p.start == nil && k.window.subtitle != from && !k.says("Set Home Address…"), "The First Stop leaves that drive out", "\(from) > \(k.window.subtitle)")
        s.update { $0.trips[0].origin = .place(tulsa) }; k.spin(0.8); k.check(p.start == tulsa && k.says("Tulsa"), "a trip can start somewhere else"); k.shot("tulsa")
        p.editTrip(); k.spin(0.8); if let w = k.window.attachedSheet { choose("Home", in: w); k.press("Cancel", in: w); k.spin(0.6); k.check(p.start?.name.hasPrefix("Tulsa") == true, "Cancel changes nothing") }
        p.editTrip(); k.spin(0.8); if let w = k.window.attachedSheet { choose("Home", in: w); k.press("Save", in: w); k.spin(1); k.check(p.trip?.origin == nil && p.start == kc && k.window.subtitle == from, "and Home puts it back", k.window.subtitle) }
        p.newTrip(); k.spin(0.8); if let w = k.window.attachedSheet { for e in k.elements(w) where e.role == "AXMenuButton" { let o = e.object as! NSObject; print("    menu button:", ["accessibilityLabel", "accessibilityTitle", "accessibilityValue", "accessibilityHelp", "accessibilityAttributedLabel", "accessibilityValueDescription"].map { "\($0)=\(o.responds(to: NSSelectorFromString($0)) ? "\(o.value(forKey: $0) ?? "nil")" : "n/a")" }, "children", (o.value(forKey: "accessibilityChildren") as? [NSObject] ?? []).map { "\($0.value(forKey: "accessibilityRole") ?? "-") \($0.value(forKey: "accessibilityLabel") ?? "-") \($0.value(forKey: "accessibilityValue") ?? "-")" }) }; k.shot("newform", w); k.check(k.says("Home", in: w), "a new trip starts from Home by default"); k.press("Create Trip", in: w); k.spin(1); k.check(p.trip?.stops.isEmpty == true && p.start == kc && k.says("Home") && k.says("Click Add a Stop"), "and shows it before there are any stops"); k.shot("new") }
    case "else":
        p.editTrip(); k.spin(0.8); guard let w2 = k.window.attachedSheet else { k.check(false, "form again"); break }; choose("Somewhere Else…", in: w2); guard let a = w2.attachedSheet else { k.check(false, "Somewhere Else opens the address window"); break }
        find("Tulsa, OK", in: a, expecting: "Tulsa"); k.press("Save", in: a); k.spin(1); k.check(k.says("Tulsa", in: w2), "the form shows the place picked"); k.shot("form-tulsa", w2); k.press("Save", in: w2); k.spin(1.2)
        k.check(p.start?.name.hasPrefix("Tulsa") == true && s.data.home == kc && k.says("Tulsa"), "this trip starts there, and home hasn't changed", "\(p.start.debugDescription)"); k.shot("tulsa")
    case "long":
        k.wait(4) { k.says("hr drive") }; let longs = k.elements().filter { $0.role == "AXButton" && $0.label.hasPrefix("Add a stop between") }; k.check(longs.count == 2, "the long drive from home offers a stop, like the other", "\(longs.count)"); k.shot("long")
        let e = longs.max { $0.frame.midY < $1.frame.midY }!, q = k.window.convertPoint(fromScreen: NSPoint(x: e.frame.midX, y: e.frame.midY)); k.click(q.x, k.window.frame.height - q.y); k.spin(2)
        k.check(p.between?.to.id == first.id && k.says("To stop between Home and Santa Fe"), "it says between Home and the first stop", "\(k.texts().first { $0.contains("between") } ?? "-")"); k.shot("between"); k.click(785, 535); k.spin(1.2); k.check(p.draftDay?.arrival == today.adding(10), "a stop there would be on the first day", "\(p.draftDay?.arrival.text ?? "-")"); k.press("Add Stop"); k.spin(0.8)
        k.check(p.trip!.stops.count == 3 && p.trip!.stops[1].id == first.id && p.plan!.days[1].arrival == today.adding(11), "it goes before the first stop, which moves a day", "\(p.trip!.stops.map(\.name))"); k.wait(3) { k.window.subtitle.contains("miles") }; k.check(k.window.subtitle.contains("miles"), "with new drives", k.window.subtitle)
        p.select(nil); s.update("Change Order") { $0.moveStops(in: p.trip!.id, from: [2], to: 0) }; k.spin(1); k.check(k.drives.drive(from: kc, to: p.trip!.stops[0]) != nil && p.trip!.stops[0].name == "Moab", "another first stop gets its own drive from home")
    case "settings":
        let host = NSHostingView(rootView: SettingsView(store: s, updates: AppUpdates()).environment(s).followsTheme()), w = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: 600, height: 700), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.contentView = host; w.setContentSize(host.fittingSize); w.orderBack(nil); k.spin(1.5); k.click(200, 8, w); k.shot("settings", w); k.check(k.says("Home address", in: w) && k.says("1 Arrowhead Dr, Kansas City, MO 64129", in: w), "Settings shows the address")
        k.press("Change home address", in: w); k.spin(1); guard let a = w.attachedSheet else { k.check(false, "Change opens the address window"); break }; k.spin(4); k.shot("sheet", a); find("Springfield, MO", in: a, expecting: "Springfield"); k.press("Save", in: a); k.spin(1)
        k.check(s.data.home?.name.hasPrefix("Springfield") == true && k.says("Springfield", in: w), "a town works too", "\(s.data.home.debugDescription)"); print("   ", s.data.home?.label ?? "-"); k.check(p.start == s.data.home, "and the trip follows it")
        k.press("Change home address", in: w); k.spin(1); if let a = w.attachedSheet { k.press("Remove", in: a); k.spin(1) }; k.check(s.data.home == nil && k.says("Your trips will start from here.", in: w) && p.start == nil, "Remove takes it away"); s.history.undo(); k.spin(0.5); k.check(s.data.home != nil, "and Undo brings it back")
        let had = s.data.home; s.update("Clear Map") { $0.clearTravels() }; k.check(s.data.home == had && s.data.trips.isEmpty, "Clear Map keeps home"); k.files.clearEverything(); k.spin(0.8); if let q = k.window.attachedSheet { k.check(k.says("and your home address", in: q), "Clear Everything says home goes too", "\(k.texts(q))"); k.shot("clear", q); k.press("Clear Everything", in: q); k.spin(0.8) }; k.check(s.data.home == nil, "and it does")
    case "look":
        k.spin(5); k.wait(20) { k.window.subtitle.contains("miles") }; k.spin(3); k.shot("trip"); print("   ", k.window.subtitle); p.editTrip(); k.spin(1.2); if let w = k.window.attachedSheet { k.shot("form", w) }; p.form = nil; k.spin(0.8); s.update { $0.trips[0].origin = .place(tulsa) }; k.spin(5); k.shot("tulsa")
        s.update { $0.home = nil; $0.trips[0].origin = nil }; k.spin(1.5); k.shot("unset"); p.isSettingHome = true; k.spin(1.2); if let w = k.window.attachedSheet { k.shot("address", w) }
    default: k.check(false, "no part \(part)")
    }
    k.finish()
} }
